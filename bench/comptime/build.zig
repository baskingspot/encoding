//! The link-size programs' build (bench/README.md). Run from this directory:
//!
//!     zig build sizes -Doptimize=M    size-* into zig-out/bin
//!
//! The package comes from this checkout.

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // One program per variant, each reading stdin and writing stdout.
    const sizes = b.step("sizes", "Build the link-size programs");
    const strip = b.option(bool, "strip", "Strip the link-size programs (default: the mode's default)");
    const dispatch = b.option(bool, "dispatch", "Forwarded to the package's -Ddispatch (default: utf's)");
    for (std.enums.values(Variant)) |v| {
        const opts = b.addOptions();
        opts.addOption(Variant, "variant", v);
        const mod = b.createModule(.{
            .root_source_file = b.path("size.zig"),
            .target = target,
            .optimize = optimize,
            .strip = strip,
        });
        mod.addOptions("options", opts);
        if (v != .none) mod.addImport("encoding", package(b, target, optimize, dispatch));
        const exe = b.addExecutable(.{ .name = b.fmt("size-{t}", .{v}), .root_module = mod });
        sizes.dependOn(&b.addInstallArtifact(exe, .{}).step);
    }
}

pub const Variant = enum {
    /// Copies stdin to stdout: the baseline.
    none,
    /// Looks up the label in argv[1] and writes the encoding's name: the
    /// label table, which the `_label` variants link besides a codec.
    label,
    /// `Decoder` for the label in argv[1].
    rt_label,
    /// `Encoder` for the label in argv[1].
    rt_enc_label,
    /// `DecoderFor(&.{.windows_1252})`, `.bom = .remove`.
    ct_1252,
    /// `DecoderFor(&(.{.windows_1252} ++ bom_encodings))`, `.sniff`.
    ct_1252_sniff,
    /// `DecoderFor(&.{.shift_jis})`.
    ct_sjis,
    /// `DecoderFor(&.{.gb18030})`.
    ct_gb18030,
    /// `DecoderFor(&.{.euc_kr})`.
    ct_euc_kr,
    /// `DecoderFor(&.{ .utf_8, .windows_1252 })` for the label in argv[1]:
    /// UTF-8 with a windows-1252 fallback, as a mail or subtitle reader
    /// has.
    ct_utf8_1252,
    /// `DecoderFor(&no_cjk)` for the label in argv[1].
    ct_nocjk_label,
    /// `EncoderFor(&.{.windows_1252})`.
    ct_enc_1252,
    /// `EncoderFor(&.{.shift_jis})`.
    ct_enc_sjis,
};

/// The package's module, as a consumer gets it.
fn package(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.lang.Optimize,
    dispatch: ?bool,
) *std.Build.Module {
    const dep = b.dependency("encoding", .{ .target = target, .optimize = optimize, .dispatch = dispatch });
    return dep.module("encoding");
}
