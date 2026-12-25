//! The encoding_rs differential (`just oracle`): every implemented
//! encoding's decoder and encoder, and the label table, against
//! encoding_rs, through the oracle in test/oracle/rs.
//!
//!     oracle-compare ORACLE [--random N] [--seed N] [--encoding NAME]
//!
//! The generated tests hold the package to our reading of the standard
//! (test/reference.zig); this holds it to someone else's. Decoders get N
//! generated inputs each and the short sequences of test/props.zig, to
//! UTF-8 and to UTF-16, in replacement and fatal mode, with the byte order
//! mark sniffed, removed, and kept: the output, and in fatal mode the input
//! and output offsets of each error, must equal encoding_rs's. Encoders get
//! N generated texts with ill-formed parts, and planes 0 to 2, from UTF-8
//! and UTF-16, in html and fatal mode. Labels: every label in the standard's
//! table and variants of each.
//!
//! Any difference is a mismatch, and the program exits 1 after printing the
//! first few of each kind.

const std = @import("std");
const Io = std.Io;

const encoding = @import("encoding");
const Encoding = encoding.Encoding;
const vendor = @import("vendor");

const props = @import("props.zig");
const Reference = @import("reference.zig").Reference;

var io: Io = undefined;
const gpa = std.heap.smp_allocator;
/// What one batch's comparisons allocate, freed after the batch.
var scratch_state: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
const scratch = scratch_state.allocator();
var oracle_path: []const u8 = undefined;

const Op = enum(u8) { decode8 = 1, decode16 = 2, encode8 = 3, encode16 = 4, label = 5 };

const Request = struct {
    op: Op,
    flags: u8,
    enc: Encoding,
    input: []const u8,
};

const Response = struct {
    output: []const u8,
    events: []const Event,
};

const Event = struct { in: u64, out: u64, cp: u32 };

/// Runs a batch through the oracle; one response per request, in order.
fn run(requests: []const Request) ![]Response {
    var batch: std.ArrayList(u8) = .empty;
    defer batch.deinit(gpa);
    for (requests) |r| {
        const name = r.enc.name();
        try batch.appendSlice(gpa, &.{ @backingInt(r.op), r.flags, @intCast(name.len) });
        try batch.appendSlice(gpa, name);
        var len: [4]u8 = undefined;
        std.mem.writeInt(u32, &len, @intCast(r.input.len), .little);
        try batch.appendSlice(gpa, &len);
        try batch.appendSlice(gpa, r.input);
    }
    var child = try std.process.spawn(io, .{ .argv = &.{oracle_path}, .stdin = .pipe, .stdout = .pipe });
    defer if (child.id != null) child.kill(io);
    try child.stdin.?.writeStreamingAll(io, batch.items);
    child.stdin.?.close(io);
    child.stdin = null;
    var buf: [64 * 1024]u8 = undefined;
    var reader = child.stdout.?.readerStreaming(io, &buf);
    const bytes = try reader.interface.allocRemaining(scratch, .unlimited);
    const term = try child.wait(io);
    if (term != .exited or term.exited != 0) return error.OracleFailed;
    const out = try scratch.alloc(Response, requests.len);
    var at: usize = 0;
    for (out) |*resp| {
        const len = std.mem.readInt(u32, bytes[at..][0..4], .little);
        resp.output = bytes[at + 4 ..][0..len];
        at += 4 + len;
        const n = std.mem.readInt(u32, bytes[at..][0..4], .little);
        at += 4;
        const errors = try scratch.alloc(Event, n);
        for (errors) |*e| {
            e.* = .{
                .in = std.mem.readInt(u64, bytes[at..][0..8], .little),
                .out = std.mem.readInt(u64, bytes[at + 8 ..][0..8], .little),
                .cp = std.mem.readInt(u32, bytes[at + 16 ..][0..4], .little),
            };
            at += 20;
        }
        resp.events = errors;
    }
    if (at != bytes.len) return error.BadResponse;
    return out;
}

/// What this package does with a request, in the oracle's format.
fn ours(r: Request) !Response {
    const fatal = r.flags & 1 != 0;
    switch (r.op) {
        inline .decode8, .decode16 => |op| {
            const Unit = if (op == .decode8) u8 else u16;
            var d: encoding.Decoder = .init(r.enc, .{
                .mode = if (fatal) .fatal else .replacement,
                .bom = @fromBackingInt(@intCast(r.flags >> 1)),
            });
            const got = try props.convert(u8, Unit, scratch, &d, r.input, .{}, null);
            return .{
                .output = if (Unit == u8) got.units else try le16(scratch, got.units),
                .events = try events(got.errors),
            };
        },
        inline .encode8, .encode16 => |op| {
            const Unit = if (op == .encode8) u8 else u16;
            const src = if (Unit == u8) r.input else blk: {
                const units = try scratch.alloc(u16, r.input.len / 2);
                for (units, 0..) |*u, i| u.* = std.mem.readInt(u16, r.input[2 * i ..][0..2], .little);
                break :blk units;
            };
            var e: encoding.Encoder = .init(r.enc, .{ .mode = if (fatal) .fatal else .html });
            const got = try props.convert(Unit, u8, scratch, &e, src, .{}, null);
            return .{ .output = got.units, .events = try events(got.errors) };
        },
        .label => {
            const name = if (Encoding.forLabel(r.input)) |e| e.name() else "";
            return .{ .output = name, .events = &.{} };
        },
    }
}

fn events(marks: []const props.Mark) ![]Event {
    const out = try scratch.alloc(Event, marks.len);
    for (marks, out) |m, *e| e.* = .{ .in = m.in, .out = m.out, .cp = m.cp };
    return out;
}

const Tally = struct {
    compared: u64 = 0,
    mismatches: u64 = 0,
    printed: std.AutoHashMapUnmanaged(u64, u32) = .empty,
};

fn sameEvents(r: Request, mine: []const Event, theirs: []const Event) bool {
    if (mine.len != theirs.len) return false;
    for (mine, theirs) |x, y| switch (r.op) {
        .encode8, .encode16 => if (x.cp != y.cp) return false,
        else => {
            // ESC where ISO-2022-JP wants a trail byte is read with the
            // error, and starts an escape. encoding_rs counts it as after
            // the error, which the standard does not say either way.
            const esc = r.enc == .iso_2022_jp and x.in == y.in + 1 and r.input[y.in] == 0x1B;
            if ((x.in != y.in and !esc) or x.out != y.out) return false;
        },
    };
    return true;
}

fn compareBatch(requests: []const Request, tally: *Tally) !void {
    defer _ = scratch_state.reset(.retain_capacity);
    const theirs = try run(requests);
    for (requests, theirs) |r, t| {
        const mine = try ours(r);
        tally.compared += 1;
        if (std.mem.eql(u8, mine.output, t.output) and sameEvents(r, mine.events, t.events)) continue;
        tally.mismatches += 1;
        const key = @as(u64, @backingInt(r.enc)) << 16 | @as(u64, @backingInt(r.op)) << 8 | r.flags;
        const gop = try tally.printed.getOrPut(gpa, key);
        if (!gop.found_existing) gop.value_ptr.* = 0;
        gop.value_ptr.* += 1;
        if (gop.value_ptr.* > 3) continue;
        std.debug.print("MISMATCH {s} {t} flags {d}\n  input  {x}\n  ours   {x} {any}\n  theirs {x} {any}\n", .{
            r.enc.name(), r.op, r.flags, r.input, mine.output, mine.events, t.output, t.events,
        });
    }
}

const Texts = struct { utf8: []const u8, utf16: []const u8 };

/// Every scalar value up to plane 2, the last that any index reaches, in
/// runs of 4096.
fn scalarRuns() ![]Texts {
    var list: std.ArrayList(Texts) = .empty;
    var cp: u21 = 0;
    while (cp < 0x30000) {
        var t8: std.ArrayList(u8) = .empty;
        const end = cp + 4096;
        while (cp < end) : (cp += 1) {
            if (cp >= 0xD800 and cp <= 0xDFFF) continue;
            var b: [4]u8 = undefined;
            try t8.appendSlice(gpa, b[0 .. std.unicode.utf8Encode(cp, &b) catch unreachable]);
        }
        const t16 = try std.unicode.utf8ToUtf16LeAlloc(gpa, t8.items);
        try list.append(gpa, .{ .utf8 = t8.items, .utf16 = std.mem.sliceAsBytes(t16) });
    }
    return list.items;
}

fn le16(arena: std.mem.Allocator, units: []const u16) ![]const u8 {
    const out = try arena.dupe(u16, units);
    for (out) |*u| u.* = std.mem.nativeToLittle(u16, u.*);
    return std.mem.sliceAsBytes(out);
}

fn labelInputs() ![][]const u8 {
    var list: std.ArrayList([]const u8) = .empty;
    const text = vendor.embed("whatwg-encoding/encodings.json");
    const Json = []const struct {
        heading: []const u8,
        encodings: []const struct { name: []const u8, labels: []const []const u8 },
    };
    const groups = try std.json.parseFromSliceLeaky(Json, gpa, text, .{});
    for (groups) |g| for (g.encodings) |e| {
        try list.append(gpa, e.name);
        for (e.labels) |l| {
            try list.append(gpa, l);
            try list.append(gpa, try std.ascii.allocUpperString(gpa, l));
            try list.append(gpa, try std.mem.concat(gpa, u8, &.{ " \t\n\x0c\r", l, "\r\n " }));
            try list.append(gpa, try std.mem.concat(gpa, u8, &.{ "\x0b", l }));
            try list.append(gpa, try std.mem.concat(gpa, u8, &.{ l, "\xc2\xa0" }));
            try list.append(gpa, l[0 .. l.len - 1]);
            try list.append(gpa, try std.mem.concat(gpa, u8, &.{ l, "x" }));
        }
    };
    for (
        [_][]const u8{ "", " ", "utf-7", "utf-32", "ucs-2", "cp437", "ibm437", "lat\xc4\xb1n1", "\xe2\x84\xaatf-8" },
    ) |l| try list.append(gpa, l);
    return list.items;
}

pub fn main(init: std.process.Init) !u8 {
    io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len < 2) {
        std.debug.print("usage: oracle-compare ORACLE [--random N] [--seed N] [--encoding NAME]\n", .{});
        return 2;
    }
    oracle_path = args[1];
    var random: usize = 2000;
    var seed: u64 = 1;
    var only: ?Encoding = null;
    var i: usize = 2;
    while (i + 1 < args.len) : (i += 2) {
        if (std.mem.eql(u8, args[i], "--random")) random = try std.fmt.parseInt(usize, args[i + 1], 10);
        if (std.mem.eql(u8, args[i], "--seed")) seed = try std.fmt.parseInt(u64, args[i + 1], 10);
        if (std.mem.eql(u8, args[i], "--encoding")) only = Encoding.forLabel(args[i + 1]) orelse return 2;
    }
    var prng: std.Random.DefaultPrng = .init(seed);
    const rng = prng.random();
    var tally: Tally = .{};
    var batch: std.ArrayList(Request) = .empty;

    const labels = try labelInputs();
    for (labels) |l| try batch.append(gpa, .{ .op = .label, .flags = 0, .enc = .utf_8, .input = l });
    try compareBatch(batch.items, &tally);
    std.debug.print("labels: {d} compared\n", .{labels.len});

    const ref: Reference = try .init(gpa);
    const sequences = try props.sequences(gpa);
    const scalars = try scalarRuns();
    for (encoding.implemented) |enc| {
        if (only != null and only.? != enc) continue;
        // An encoding outside the standard, such as IBM437, has no label,
        // and encoding_rs does not have it.
        if (Encoding.forLabel(enc.name()) != enc) {
            std.debug.print("{s}: not in the standard, so not compared\n", .{enc.name()});
            continue;
        }
        const before = tally.compared;
        const mismatches = tally.mismatches;
        batch.clearRetainingCapacity();
        const short = if (props.multiByte(enc)) sequences else sequences[0 .. 3 << 15];
        for (0..random + 1) |n| {
            const input = if (n == random) short else try props.decoderInput(gpa, rng, &ref, enc, 300);
            for ([_]u8{ 0, 1, 2 }) |bom| for ([_]u8{ 0, 1 }) |fatal| for ([_]Op{ .decode8, .decode16 }) |op| {
                try batch.append(gpa, .{ .op = op, .flags = fatal | bom << 1, .enc = enc, .input = input });
            };
        }
        if (enc.outputEncoding() == enc) for ([_]u8{ 0, 1 }) |fatal| {
            for (0..random) |_| {
                const utf8 = try props.encoderInput(u8, gpa, rng, &ref, enc, 200);
                const utf16 = try le16(gpa, try props.encoderInput(u16, gpa, rng, &ref, enc, 200));
                try batch.append(gpa, .{ .op = .encode8, .flags = fatal, .enc = enc, .input = utf8 });
                try batch.append(gpa, .{ .op = .encode16, .flags = fatal, .enc = enc, .input = utf16 });
            }
            for (scalars) |t| try batch.append(gpa, if (fatal == 0)
                .{ .op = .encode8, .flags = fatal, .enc = enc, .input = t.utf8 }
            else
                .{ .op = .encode16, .flags = fatal, .enc = enc, .input = t.utf16 });
        };
        try compareBatch(batch.items, &tally);
        std.debug.print(
            "{s}: {d} compared, {d} mismatches\n",
            .{ enc.name(), tally.compared - before, tally.mismatches - mismatches },
        );
    }
    std.debug.print(
        "oracle: {d} comparisons with encoding_rs, {d} mismatches\n",
        .{ tally.compared, tally.mismatches },
    );
    return if (tally.mismatches == 0) 0 else 1;
}
