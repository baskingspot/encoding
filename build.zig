const std = @import("std");

const sources = @import("gen/sources.zig");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Every option is declared before the early return for a package not
    // fetched yet, or that first pass rejects it.
    //
    // utf's run-time choice of x86-64 SIMD kernels; unset, utf's default:
    // on for a generic x86-64 CPU, off for a native or named one.
    const dispatch = b.option(bool, "dispatch", "Pick utf's x86-64 SIMD kernels at run time (default: utf's)");
    // Zig 0.17 dropped Build.Graph.random_seed, so the randomized checks get
    // a fixed seed, reproducibly, unless -Dseed names another.
    const seed = b.fmt("--seed=0x{x}", .{b.option(u32, "seed", "The randomized checks' seed") orelse 0x5eed});
    // The backend that compiles the tests. single_byte.zig's byte shuffles
    // need LLVM, which is not Zig's default for x86-64 in Debug.
    const llvm = b.option(bool, "llvm", "Compile the tests with LLVM (default: Zig's choice for the target)");
    // Another set of detection tables, for `just detect-variants`.
    const variant_tables = b.option(
        []const u8,
        "detect-tables",
        "Tables for the detection scoring harness (default: src/detect/tables.zig)",
    );

    // The one exported module. Everything below is a developer step, so a
    // consumer's fetch graph stops at this module and utf.
    const utf_dep = b.dependency("utf", .{ .target = target, .optimize = optimize, .dispatch = dispatch });
    const utf = utf_dep.module("utf");
    const mod = b.addModule("encoding", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "utf", .module = utf }},
    });

    if (b.pkg_hash.len != 0) return;

    // Every step below needs testingx, which is lazy so a consumer never
    // fetches it. On the first configure pass it is not fetched yet, and the
    // build runner fetches it and reruns this script.
    const testingx_dep = (b.dependencyLazy("testingx", .{ .target = target }) catch null) orelse return;
    const runner: std.Build.Step.Compile.TestRunner = .{
        .path = testingx_dep.path("src/runner.zig"),
        .mode = .simple,
    };
    const vendor: std.Build.Module.Import = .{
        .name = "vendor",
        .module = b.createModule(.{ .root_source_file = b.path("vendor/embed.zig") }),
    };
    const test_step = b.step("test", "Run the unit tests, the table checks, and the generated tests");

    const mod_tests = b.addTest(.{ .root_module = mod, .test_runner = runner, .use_llvm = llvm });
    test_step.dependOn(&b.addRunArtifact(mod_tests).step);

    // The multi-byte tables by themselves, each against its index
    // (test/tables.zig).
    const tables = b.createModule(.{
        .root_source_file = b.path("test/tables.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{vendor},
    });
    for (sources.multi_byte) |src| {
        tables.addAnonymousImport(src.name, .{ .root_source_file = b.path(b.fmt("src/tables/{s}.zig", .{src.name})) });
    }
    const tables_tests = b.addTest(.{ .root_module = tables, .test_runner = runner, .use_llvm = llvm });
    test_step.dependOn(&b.addRunArtifact(tables_tests).step);

    // The codecs, adapters, and detector through the public API, against
    // reference codecs and on generated input (test/root.zig).
    const generated = b.createModule(.{
        .root_source_file = b.path("test/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{ .{ .name = "encoding", .module = mod }, vendor },
    });
    const generated_tests = b.addTest(.{
        .name = "generated-tests",
        .root_module = generated,
        .test_runner = runner,
        .use_llvm = llvm,
    });
    const run_generated = b.addRunArtifact(generated_tests);
    run_generated.addArg(seed);
    // A run takes seconds: a codec that stops making progress fails soon, by
    // the test's name. Under qemu the runner's ten minutes stand.
    if (target.result.cpu.arch == b.graph.host.result.cpu.arch) run_generated.addArg("--timeout=60s");
    test_step.dependOn(&run_generated.step);
    b.step("generated-tests", "Install the generated tests' binary, for `just fuzz` to run with other seeds")
        .dependOn(&b.addInstallArtifact(generated_tests, .{}).step);

    // The benchmark suite. testingx builds it fast; the library gets its own
    // `.fast` module so rows never measure Debug code or Debug utf kernels.
    if (b.lazyImport(@This(), "testingx")) |testingx| {
        const bench_utf_dep = b.dependency("utf", .{
            .target = target,
            .optimize = .fast,
            .dispatch = dispatch,
        });
        const bench_mod = b.createModule(.{
            .root_source_file = b.path("src/root.zig"),
            .target = target,
            .optimize = .fast,
            .imports = &.{.{ .name = "utf", .module = bench_utf_dep.module("utf") }},
        });
        const run_bench = testingx.addBench(b, .{
            .module = testingx_dep.module("testingx"),
            .root_source_file = b.path("src/bench.zig"),
            .imports = &.{.{ .name = "encoding", .module = bench_mod }},
            .target = target,
        });
        run_bench.addPassthruArgs();
        const bench_step = b.step("bench", "Run benchmarks (fast by default)");
        bench_step.dependOn(&run_bench.step);
    }

    // The table generator (gen/main.zig) runs on the host.
    const host = b.graph.host;
    const gen = b.addExecutable(.{
        .name = "gen",
        .root_module = b.createModule(.{ .root_source_file = b.path("gen/main.zig"), .target = host }),
    });
    for ([_][2][]const u8{
        .{ "gen", "write" },
        .{ "gen-check", "check" },
    }) |s| {
        const run = b.addRunArtifact(gen);
        run.setCwd(b.path("."));
        run.addArg(s[1]);
        run.has_side_effects = true;
        const desc = if (std.mem.eql(u8, s[1], "write"))
            "Write the tables under src/tables/ from vendor/"
        else
            "Fail if a committed table differs from what `zig build gen` writes";
        b.step(s[0], desc).dependOn(&run.step);
    }

    // `zig build rodata -- BINARY...`: the generated tables' bytes in
    // each binary, for `just bench-rodata`.
    const rodata = b.addRunArtifact(gen);
    rodata.setCwd(b.path("."));
    rodata.addArg("rodata");
    rodata.addPassthruArgs();
    b.step("rodata", "Count the generated tables' bytes in each binary given after --").dependOn(&rodata.step);

    // The encoding_rs differential (test/oracle.zig), for `just oracle`; the
    // Rust side is built by cargo.
    const oracle_mod = b.createModule(.{
        .root_source_file = b.path("test/oracle.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{ .{ .name = "encoding", .module = mod }, vendor },
    });
    const oracle = b.addExecutable(.{ .name = "oracle-compare", .root_module = oracle_mod });
    b.step("oracle", "Build the encoding_rs differential driver").dependOn(&b.addInstallArtifact(oracle, .{}).step);

    // The package as WebAssembly, for the web-platform-tests harness
    // (test/wpt/), which runs it under Node.
    const wasm_target = b.resolveTargetQuery(.{ .cpu_arch = .wasm64, .os_tag = .freestanding });
    const wasm_utf = b.dependency("utf", .{ .target = wasm_target }).module("utf");
    const wasm = b.addExecutable(.{
        .name = "encoding",
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/wpt/wasm.zig"),
            .target = wasm_target,
            .imports = &.{.{ .name = "encoding", .module = b.createModule(.{
                .root_source_file = b.path("src/root.zig"),
                .target = wasm_target,
                .imports = &.{.{ .name = "utf", .module = wasm_utf }},
            }) }},
        }),
    });
    wasm.entry = .disabled;
    wasm.rdynamic = true;
    b.step("wpt-wasm", "Build zig-out/bin/encoding.wasm for the web-platform-tests harness")
        .dependOn(&b.addInstallArtifact(wasm, .{}).step);

    // Detection's trainer (gen/detect/train.zig), on the host, for `just
    // detect-gen` and its variants.
    const detect_train = b.addExecutable(.{
        .name = "detect-train",
        .root_module = b.createModule(.{
            .root_source_file = b.path("gen/detect/train.zig"),
            .target = host,
            .imports = &.{
                .{ .name = "index", .module = b.createModule(.{
                    .root_source_file = b.path("gen/index.zig"),
                    .target = host,
                }) },
                .{ .name = "classes", .module = b.createModule(.{
                    .root_source_file = b.path("src/detect/classes.zig"),
                    .target = host,
                }) },
            },
        }),
    });
    b.step("detect-train", "Build detection's trainer").dependOn(&b.addInstallArtifact(detect_train, .{}).step);

    // Detection's scoring harness (test/detect/score.zig), for `just
    // detect-score`, with the committed tables or, with -Ddetect-tables, a
    // variant's.
    const score_mod = b.createModule(.{
        .root_source_file = b.path("test/detect/score.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "encoding", .module = mod }},
    });
    const score_opts = b.addOptions();
    score_opts.addOption(bool, "variant", variant_tables != null);
    score_mod.addOptions("score_options", score_opts);
    if (variant_tables) |p| score_mod.addAnonymousImport("tables", .{ .root_source_file = b.path(p) });
    const score = b.addExecutable(.{ .name = "detect-score", .root_module = score_mod });
    b.step("detect-score", "Build the detection scoring harness").dependOn(&b.addInstallArtifact(score, .{}).step);
}
