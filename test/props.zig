//! What every codec must do, checked on generated input against the
//! reference codecs (test/reference.zig):
//!
//! - One call in a buffer of the max length gives the reference's output,
//!   and in fatal mode its errors at the same offsets.
//! - So does any split of the input into calls and any sizes of output
//!   buffer, a call short of room making progress once it has the minimum.
//!
//! A test's input comes from its seed alone, so a failure prints the seed
//! and a shrunk input, and `just fuzz` runs the same tests with new seeds.

const std = @import("std");
const Allocator = std.mem.Allocator;
const testing = std.testing;
const builtin = @import("builtin");

const encoding = @import("encoding");
const Decoder = encoding.Decoder;
const Encoder = encoding.Encoder;
const Encoding = encoding.Encoding;

const reference = @import("reference.zig");
const Reference = reference.Reference;

pub const Error = error{PropertyFailed} || Allocator.Error;

/// Set while a failing input is shrunk, whose failures are not news.
var quiet = false;

pub fn fail(comptime fmt: []const u8, args: anytype) error{PropertyFailed} {
    if (!quiet) std.debug.print("property failed: " ++ fmt ++ "\n", args);
    return error.PropertyFailed;
}

/// Where fatal mode reported an error: the input read and the output
/// written up to it.
pub const Mark = struct { in: usize, out: usize, cp: u21 = 0 };

/// How a stream is cut into calls.
pub const Calls = struct {
    /// Ascending offsets where a call's input ends, besides its own end.
    cuts: []const usize = &.{},
    room: union(enum) {
        /// What the max-length function says, which must be enough.
        max,
        /// This many units.
        exactly: usize,
        /// Any number up to this many, below the minimum too.
        random: struct { std.Random, usize },
    } = .max,

    fn random(arena: Allocator, rng: std.Random, len: usize) !Calls {
        const cuts = try arena.alloc(usize, rng.uintAtMost(usize, @min(len, 16)));
        for (cuts) |*c| c.* = rng.uintAtMost(usize, len);
        std.mem.sort(usize, cuts, {}, std.sort.asc(usize));
        const most = 1 + rng.uintLessThan(usize, 80);
        return .{ .cuts = cuts, .room = if (rng.boolean()) .max else .{ .random = .{ rng, most } } };
    }

    fn everyUnit(arena: Allocator, len: usize, room: usize) !Calls {
        const cuts = try arena.alloc(usize, len);
        for (cuts, 0..) |*c, i| c.* = i;
        return .{ .cuts = cuts, .room = .{ .exactly = room } };
    }
};

/// What a stream converts to: the output, and fatal mode's errors.
pub fn Converted(comptime Out: type) type {
    return struct { units: []const Out, errors: []const Mark };
}

/// Runs `src` through `coder`, a decoder writing `Out` or an encoder
/// reading `In`, in `calls`, going on after each error. An error's `in` is
/// never before its call's input: what earlier calls read stays read. So
/// with `want`, each error's offset must be the one there, or its call's
/// start if that is later, and a decoder may not say `output_full` when an
/// error or the end is all that is left.
pub fn convert(
    comptime In: type,
    comptime Out: type,
    arena: Allocator,
    coder: anytype,
    src: []const In,
    calls: Calls,
    want: ?Converted(Out),
) Error!Converted(Out) {
    const decoding = @hasDecl(@TypeOf(coder.*), "decodeToUtf8");
    const name = coder.encoding.name();
    const min_room: usize = if (!decoding) encoding.max_ncr_len else 4 / @sizeOf(Out);
    var units: std.ArrayList(Out) = .empty;
    var errors: std.ArrayList(Mark) = .empty;
    var pos: usize = 0;
    var stalled = false;
    for (0..calls.cuts.len + 1) |k| {
        const last = k == calls.cuts.len;
        const end = if (last) src.len else calls.cuts[k];
        while (true) {
            const rest = src[pos..end];
            const room = switch (calls.room) {
                .max => (if (decoding and Out == u8)
                    coder.maxUtf8Len(rest.len)
                else if (decoding)
                    coder.maxUtf16Len(rest.len)
                else if (In == u8)
                    coder.maxLenFromUtf8(rest.len)
                else
                    coder.maxLenFromUtf16(rest.len)).?,
                .exactly => |n| n,
                .random => |r| @max(r[0].uintAtMost(usize, r[1]), if (stalled) min_room else 0),
            };
            const dst = try units.addManyAsSlice(arena, room);
            const r = if (decoding and Out == u8)
                coder.decodeToUtf8(rest, dst, last)
            else if (decoding)
                coder.decodeToUtf16(rest, dst, last)
            else if (In == u8)
                coder.encodeFromUtf8(rest, dst, last)
            else
                coder.encodeFromUtf16(rest, dst, last);
            if (r.read > rest.len or r.written > room)
                return fail("{s}: read {d} of {d}, wrote {d} of {d}", .{
                    name, r.read, rest.len, r.written, room,
                });
            units.items.len -= room - r.written;
            const start = pos;
            pos += r.read;
            switch (r.status) {
                .input_empty => {
                    if (pos != end) return fail("{s}: input_empty with {d} units unread", .{ name, end - pos });
                    break;
                },
                .output_full => {
                    if (calls.room == .max) return fail("{s}: output_full in the max length, {d}", .{ name, room });
                    if (want) |w| if (decoding) {
                        const full = units.items.len;
                        const k_err = errors.items.len;
                        const next = if (k_err < w.errors.len) w.errors[k_err].out else w.units.len;
                        if (full == next) return fail("{s}: output_full with nothing to write", .{name});
                    };
                    stalled = r.read == 0 and r.written == 0;
                    if (stalled and room >= min_room)
                        return fail("{s}: no progress with room for {d}", .{ name, room });
                },
                else => {
                    const mark: Mark = .{
                        .in = pos,
                        .out = units.items.len,
                        .cp = if (decoding) 0 else r.unmappable,
                    };
                    if (want) |w| {
                        const marks = w.errors;
                        if (errors.items.len == marks.len)
                            return fail("{s}: more errors than {d}", .{ name, marks.len });
                        var expected = marks[errors.items.len];
                        expected.in = @max(expected.in, start);
                        if (!std.meta.eql(expected, mark))
                            return fail("{s}: error {any}, not {any}", .{ name, mark, expected });
                    }
                    try errors.append(arena, mark);
                },
            }
        }
    }
    return .{ .units = units.items, .errors = errors.items };
}

/// `units` for printing in hexadecimal, UTF-16 in the machine's byte order.
fn bytesOf(units: anytype) []const u8 {
    return std.mem.sliceAsBytes(units);
}

fn check(
    comptime In: type,
    comptime Out: type,
    arena: Allocator,
    init: anytype,
    src: []const In,
    calls: Calls,
    want: Converted(Out),
) Error!void {
    var coder = init;
    const got = try convert(In, Out, arena, &coder, src, calls, want);
    if (got.errors.len != want.errors.len)
        return fail("{s}: {d} errors, not {d}", .{ init.encoding.name(), got.errors.len, want.errors.len });
    if (std.mem.eql(Out, got.units, want.units)) return;
    return fail("{s} from {s} to {s}, {t}, {any}:\n  got  {x}\n  want {x}", .{
        init.encoding.name(), @typeName(In), @typeName(Out), init.mode, calls, bytesOf(got.units), bytesOf(want.units),
    });
}

fn appendUnits(comptime Unit: type, arena: Allocator, list: *std.ArrayList(Unit), cp: u21) !void {
    if (Unit == u8) {
        var buf: [4]u8 = undefined;
        return list.appendSlice(arena, buf[0 .. std.unicode.utf8Encode(cp, &buf) catch unreachable]);
    }
    if (cp < 0x10000) return list.append(arena, @intCast(cp));
    try list.append(arena, @intCast(0xD800 + (cp - 0x10000 >> 10)));
    try list.append(arena, @intCast(0xDC00 + (cp & 0x3FF)));
}

/// The reference's output for `src` in `Unit`s, with the byte order mark
/// rules applied to its start.
fn wantDecoded(
    comptime Unit: type,
    arena: Allocator,
    ref: *const Reference,
    enc_in: Encoding,
    options: Decoder.Options,
    src: []const u8,
) !Converted(Unit) {
    var enc = enc_in;
    var skip: usize = 0;
    for (encoding.bom_encodings, [_][]const u8{ "\xEF\xBB\xBF", "\xFE\xFF", "\xFF\xFE" }) |e, mark| {
        if (options.bom == .keep or (options.bom == .remove and e != enc_in)) continue;
        if (!std.mem.startsWith(u8, src, mark)) continue;
        enc = e;
        skip = mark.len;
    }
    var events: std.ArrayList(reference.Event) = .empty;
    try ref.decode(arena, enc, src[skip..], &events);
    var units: std.ArrayList(Unit) = .empty;
    var errors: std.ArrayList(Mark) = .empty;
    for (events.items) |e| {
        if (e.cp == null and options.mode == .fatal) {
            try errors.append(arena, .{ .in = skip + e.read, .out = units.items.len });
        } else try appendUnits(Unit, arena, &units, e.cp orelse 0xFFFD);
    }
    return .{ .units = units.items, .errors = errors.items };
}

/// `enc`'s decoder on `src`, in both modes and to both outputs, with each
/// byte order mark option.
fn checkDecoder(
    arena: Allocator,
    ref: *const Reference,
    enc: Encoding,
    src: []const u8,
    seed: u64,
) Error!void {
    var prng: std.Random.DefaultPrng = .init(seed);
    const rng = prng.random();
    inline for (.{ u8, u16 }) |Unit| for ([_]Decoder.Mode{ .replacement, .fatal }) |mode| {
        for ([_]Decoder.Bom{ .sniff, .keep, .remove }) |bom| {
            const options: Decoder.Options = .{ .mode = mode, .bom = bom };
            const init: Decoder = .init(enc, options);
            const want = try wantDecoded(Unit, arena, ref, enc, options, src);
            try check(u8, Unit, arena, init, src, .{}, want);
            // The options differ at the start only.
            if (bom != .sniff and src.len > 8) continue;
            try check(u8, Unit, arena, init, src, try .everyUnit(arena, src.len, 4 / @sizeOf(Unit)), want);
            if (src.len <= 24) for (0..src.len + 1) |cut| {
                try check(u8, Unit, arena, init, src, .{ .cuts = &.{cut} }, want);
            };
            for (0..4) |_| try check(u8, Unit, arena, init, src, try .random(arena, rng, src.len), want);
        }
    };
}

/// The scalar values an encoder reads from `src`, ill-formed parts as
/// U+FFFD, and the offset in `src` after each.
fn scalarsOf(
    comptime Unit: type,
    arena: Allocator,
    ref: *const Reference,
    src: []const Unit,
) !struct { []u21, []usize } {
    var cps: std.ArrayList(u21) = .empty;
    var ends: std.ArrayList(usize) = .empty;
    if (Unit == u8) {
        var events: std.ArrayList(reference.Event) = .empty;
        try ref.decode(arena, .utf_8, src, &events);
        for (events.items) |e| {
            try cps.append(arena, e.cp orelse 0xFFFD);
            try ends.append(arena, e.read);
        }
        return .{ cps.items, ends.items };
    }
    // The standard's "convert" of a string to scalar values.
    var i: usize = 0;
    while (i < src.len) {
        const pair = i + 1 < src.len and std.unicode.utf16IsHighSurrogate(src[i]) and
            std.unicode.utf16IsLowSurrogate(src[i + 1]);
        const surrogate = src[i] & 0xF800 == 0xD800;
        try cps.append(arena, if (pair)
            std.unicode.utf16DecodeSurrogatePair(src[i..][0..2]) catch unreachable
        else if (surrogate) 0xFFFD else src[i]);
        i += if (pair) 2 else 1;
        try ends.append(arena, i);
    }
    return .{ cps.items, ends.items };
}

/// The reference's output for `src`, which it reads as `scalarsOf` does.
fn wantEncoded(
    comptime Unit: type,
    arena: Allocator,
    ref: *const Reference,
    enc: Encoding,
    mode: Encoder.Mode,
    src: []const Unit,
) !Converted(u8) {
    const cps, const ends = try scalarsOf(Unit, arena, ref, src);
    var bytes: std.ArrayList(u8) = .empty;
    var unmappable: std.ArrayList(reference.Unmappable) = .empty;
    try ref.encode(arena, enc, cps, if (mode == .html) .html else .fatal, &bytes, &unmappable);
    const errors = try arena.alloc(Mark, unmappable.items.len);
    for (errors, unmappable.items) |*e, u| e.* = .{ .in = ends[u.read - 1], .out = u.written, .cp = u.cp };
    return .{ .units = bytes.items, .errors = errors };
}

/// `enc`'s encoder on `src`, in both modes.
fn checkEncoder(
    comptime Unit: type,
    arena: Allocator,
    ref: *const Reference,
    enc: Encoding,
    src: []const Unit,
    /// For the calls besides one with all of `src`; null for none.
    seed: ?u64,
) Error!void {
    var prng: std.Random.DefaultPrng = .init(seed orelse 0);
    const rng = prng.random();
    for ([_]Encoder.Mode{ .html, .fatal }) |mode| {
        const want = try wantEncoded(Unit, arena, ref, enc, mode, src);
        const init: Encoder = .init(enc, .{ .mode = mode });
        try check(Unit, u8, arena, init, src, .{}, want);
        if (seed == null) continue;
        try check(Unit, u8, arena, init, src, try .everyUnit(arena, src.len, encoding.max_ncr_len), want);
        if (src.len <= 24) for (0..src.len + 1) |cut| {
            try check(Unit, u8, arena, init, src, .{ .cuts = &.{cut} }, want);
        };
        for (0..4) |_| try check(Unit, u8, arena, init, src, try .random(arena, rng, src.len), want);
    }
}

// Inputs.

/// A scalar value: ASCII, one of `known`, or from the ranges encoders care
/// about.
fn randomScalar(rng: std.Random, known: []const u21) u21 {
    while (true) {
        const cp: u21 = switch (rng.uintLessThan(u8, 10)) {
            0, 1 => rng.uintLessThan(u21, 0x80),
            2 => 0x80 + rng.uintLessThan(u21, 0x780),
            3 => 0x2000 + rng.uintLessThan(u21, 0x600),
            4 => 0xF700 + rng.uintLessThan(u21, 0x900),
            5 => 0x10000 + rng.uintLessThan(u21, 0x100000),
            6 => rng.uintLessThan(u21, 0x10000),
            else => if (known.len != 0) known[rng.uintLessThan(usize, known.len)] else rng.uintLessThan(u21, 0x10000),
        };
        if (cp < 0xD800 or cp > 0xDFFF) return cp;
    }
}

/// Mostly short, sometimes up to `max`.
fn randomLen(rng: std.Random, max: usize) usize {
    return rng.uintAtMost(usize, if (rng.uintLessThan(u8, 4) == 0) max else @min(max, 80));
}

/// Text for an encoder, or for a decoder once encoded: runs of ASCII and
/// of the encoding's characters, among any others.
fn randomText(arena: Allocator, rng: std.Random, known: []const u21, max: usize) ![]u21 {
    var cps: std.ArrayList(u21) = .empty;
    const len = randomLen(rng, max);
    while (cps.items.len < len) switch (rng.uintLessThan(u8, 4)) {
        0 => try cps.append(arena, randomScalar(rng, known)),
        1 => for (0..rng.uintLessThan(usize, 40)) |_| try cps.append(arena, 0x20 + rng.uintLessThan(u21, 0x5F)),
        else => if (known.len != 0) for (0..rng.uintLessThan(usize, 40)) |_| {
            try cps.append(arena, known[rng.uintLessThan(usize, known.len)]);
        },
    };
    return cps.items;
}

/// Bytes for `enc`'s decoder: random, ASCII runs that cross SIMD blocks,
/// UTF-8, UTF-16, the bytes that start and end sequences, or text in `enc`,
/// with byte order marks in front and bytes changed.
pub fn decoderInput(arena: Allocator, rng: std.Random, ref: *const Reference, enc: Encoding, max: usize) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    const marks = [_][]const u8{ "\xEF\xBB\xBF", "\xFE\xFF", "\xFF\xFE", "\xEF", "\xEF\xBB", "\xFE", "\xFF" };
    if (rng.uintLessThan(u8, 4) == 0) try out.appendSlice(arena, marks[rng.uintLessThan(usize, marks.len)]);
    const known = ref.repertoire(enc);
    const style = rng.uintLessThan(u8, 8);
    const len = randomLen(rng, max);
    while (out.items.len < len) switch (style) {
        0 => try out.append(arena, rng.int(u8)),
        1 => {
            for (0..rng.uintLessThan(usize, 80)) |_| try out.append(arena, 0x20 + rng.uintLessThan(u8, 0x5F));
            try out.append(arena, 0x80 | rng.int(u8));
        },
        2 => try appendUnits(u8, arena, &out, randomScalar(rng, known)),
        3 => {
            const u: u16 = switch (rng.uintLessThan(u8, 4)) {
                0 => 0xD800 + rng.uintLessThan(u16, 0x800),
                1 => rng.uintLessThan(u16, 0x80),
                else => rng.int(u16),
            };
            var pair: [2]u8 = undefined;
            std.mem.writeInt(u16, &pair, u, if (rng.boolean()) .little else .big);
            try out.appendSlice(arena, &pair);
        },
        4 => {
            const alphabet = "\x00\x0E\x1B\x1B$$(()BJI@0A~\x7F\x80\x81\x8E\x8F\xA0\xA1" ++
                "\xBF\xC2\xDF\xE0\xED\xEF\xF0\xF4\xFC\xFD\xFE\xFF";
            try out.append(arena, alphabet[rng.uintLessThan(usize, alphabet.len)]);
        },
        else => {
            const text = try randomText(arena, rng, known, max / 2);
            if (enc == .utf_16be or enc == .utf_16le) {
                var units: std.ArrayList(u16) = .empty;
                for (text) |cp| try appendUnits(u16, arena, &units, cp);
                for (units.items) |*u| u.* = std.mem.nativeTo(u16, u.*, if (enc == .utf_16be) .big else .little);
                try out.appendSlice(arena, std.mem.sliceAsBytes(units.items));
            } else {
                var unmappable: std.ArrayList(reference.Unmappable) = .empty;
                try ref.encode(arena, enc, text, .html, &out, &unmappable);
            }
            break;
        },
    };
    if (rng.boolean() and out.items.len != 0) for (0..rng.uintLessThan(usize, 4)) |_| {
        const at = rng.uintLessThan(usize, out.items.len);
        if (rng.boolean() and out.items.len > 1) _ = out.orderedRemove(at) else out.items[at] = rng.int(u8);
    };
    return out.items;
}

/// Text for `enc`'s encoder as UTF-8 or UTF-16, some of it ill-formed.
pub fn encoderInput(
    comptime Unit: type,
    arena: Allocator,
    rng: std.Random,
    ref: *const Reference,
    enc: Encoding,
    max: usize,
) ![]Unit {
    var out: std.ArrayList(Unit) = .empty;
    const broken = rng.boolean();
    for (try randomText(arena, rng, ref.repertoire(enc), max)) |cp| {
        try appendUnits(Unit, arena, &out, cp);
        if (!broken or rng.uintLessThan(u8, 12) != 0) continue;
        if (Unit == u16) {
            try out.append(arena, 0xD800 + rng.uintLessThan(u16, 0x800));
        } else if (rng.boolean()) {
            try out.append(arena, 0x80 | rng.int(u8));
        } else _ = out.pop();
    }
    return out.items;
}

/// Runs `checkInput` on `src`; if it fails, prints the shortest input
/// found that still does, by leaving out runs of it.
fn shrinking(
    comptime Unit: type,
    src: []const Unit,
    context: anytype,
    comptime checkInput: fn (@TypeOf(context), []const Unit) Error!void,
) Error!void {
    const err = if (checkInput(context, src)) return else |e| e;
    quiet = true;
    defer quiet = false;
    const best = try testing.allocator.dupe(Unit, src);
    defer testing.allocator.free(best);
    const smaller = try testing.allocator.alloc(Unit, src.len);
    defer testing.allocator.free(smaller);
    var len = best.len;
    var run = len;
    while (run > 0) : (run /= 2) {
        var at: usize = 0;
        while (at + run <= len) {
            @memcpy(smaller[0..at], best[0..at]);
            @memcpy(smaller[at .. len - run], best[at + run .. len]);
            if (checkInput(context, smaller[0 .. len - run])) {
                at += run;
            } else |_| {
                len -= run;
                @memcpy(best[0..len], smaller[0..len]);
            }
        }
    }
    quiet = false;
    std.debug.print("shrunk from {d} to {d} units: {x}\n", .{ src.len, len, bytesOf(best[0..len]) });
    return if (checkInput(context, best[0..len])) err else |e| e;
}

/// The reference, whose indexes the first test to need them parses for all.
var shared_reference: ?Reference = null;

/// What each generated test has: the reference, memory for one case at a
/// time, and random numbers from the test seed.
pub const Fixture = struct {
    ref: *const Reference,
    arena: std.heap.ArenaAllocator,
    prng: std.Random.DefaultPrng,

    pub fn init() !Fixture {
        if (shared_reference == null) shared_reference = try .init(std.heap.page_allocator);
        return .{
            .ref = &shared_reference.?,
            .arena = .init(std.heap.page_allocator),
            .prng = .init(testing.random_seed),
        };
    }

    pub fn deinit(f: *Fixture) void {
        f.arena.deinit();
        f.* = undefined;
    }

    /// The next case's memory; the last case's is gone.
    pub fn next(f: *Fixture) Allocator {
        _ = f.arena.reset(.retain_capacity);
        return f.arena.allocator();
    }
};

/// Big-endian runs are under qemu, hundreds of times slower. They look for
/// mistakes in byte order, which a few inputs through every loop show; what
/// goes through every character or sequence is left to the others.
const big_endian = builtin.target.cpu.arch.endian() == .big;

/// How many inputs a generated test has for `enc`.
pub fn rounds(enc: Encoding, multi_byte: usize, single_byte: usize) usize {
    const n = if (multiByte(enc)) multi_byte else single_byte;
    return if (big_endian) @max(1, n / 10) else n;
}

/// An encoding whose sequences are longer than one byte.
pub fn multiByte(enc: Encoding) bool {
    return switch (enc) {
        .utf_8, .utf_16be, .utf_16le, .gbk, .gb18030, .big5, .euc_jp, .iso_2022_jp, .shift_jis, .euc_kr => true,
        else => false,
    };
}

test "decoders on generated input" {
    var f: Fixture = try .init();
    defer f.deinit();
    const rng = f.prng.random();
    const DecoderCase = struct {
        ref: *const Reference,
        enc: Encoding,
        seed: u64,

        const Self = @This();
        fn run(c: Self, src: []const u8) Error!void {
            var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
            defer arena.deinit();
            return checkDecoder(arena.allocator(), c.ref, c.enc, src, c.seed);
        }
    };
    for (encoding.implemented) |enc| for (0..rounds(enc, 60, 12)) |_| {
        const src = try decoderInput(f.next(), rng, f.ref, enc, 700);
        try shrinking(u8, src, DecoderCase{ .ref = f.ref, .enc = enc, .seed = rng.int(u64) }, DecoderCase.run);
    };
}

test "encoders on generated input" {
    var f: Fixture = try .init();
    defer f.deinit();
    const rng = f.prng.random();
    for (encoding.implemented) |enc| if (enc.outputEncoding() == enc) inline for (.{ u8, u16 }) |Unit| {
        const EncoderCase = struct {
            ref: *const Reference,
            enc: Encoding,
            seed: u64,

            const Self = @This();
            fn run(c: Self, src: []const Unit) Error!void {
                var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
                defer arena.deinit();
                return checkEncoder(Unit, arena.allocator(), c.ref, c.enc, src, c.seed);
            }
        };
        for (0..rounds(enc, 60, 12)) |_| {
            const src = try encoderInput(Unit, f.next(), rng, f.ref, enc, 400);
            const case: EncoderCase = .{ .ref = f.ref, .enc = enc, .seed = rng.int(u64) };
            try shrinking(Unit, src, case, EncoderCase.run);
        }
    };
}

/// `D`, a decoder for a set with `enc`, on generated input.
fn checkDecoderOf(comptime D: type, f: *Fixture, enc: Encoding) !void {
    const rng = f.prng.random();
    for (std.enums.values(D.Bom)) |bom| for (std.enums.values(D.Mode)) |mode| {
        if (bom == .sniff and D.Options != Decoder.Options) continue;
        const arena = f.next();
        const src = try decoderInput(arena, rng, f.ref, enc, 200);
        const options: Decoder.Options = .{ .mode = mode, .bom = bom };
        const init: D = .init(enc, if (D.Options == Decoder.Options) options else .{
            .mode = mode,
            .bom = if (bom == .remove) .remove else .keep,
        });
        inline for (.{ u8, u16 }) |Unit| {
            const want = try wantDecoded(Unit, arena, f.ref, enc, options, src);
            try check(u8, Unit, arena, init, src, .{}, want);
            for (0..3) |_| try check(u8, Unit, arena, init, src, try .random(arena, rng, src.len), want);
        }
    };
}

/// `E`, an encoder for a set with `enc`, on generated input.
fn checkEncoderOf(comptime E: type, f: *Fixture, enc: Encoding) !void {
    const rng = f.prng.random();
    inline for (.{ u8, u16 }) |Unit| for (std.enums.values(E.Mode)) |mode| {
        const arena = f.next();
        const src = try encoderInput(Unit, arena, rng, f.ref, enc, 200);
        const want = try wantEncoded(Unit, arena, f.ref, enc, mode, src);
        const init: E = .init(enc, .{ .mode = mode });
        try check(Unit, u8, arena, init, src, .{}, want);
        for (0..3) |_| try check(Unit, u8, arena, init, src, try .random(arena, rng, src.len), want);
    };
}

test "DecoderFor and EncoderFor one encoding, one that sniffs, and a few" {
    var f: Fixture = try .init();
    defer f.deinit();
    inline for (encoding.implemented) |enc| {
        try checkDecoderOf(encoding.DecoderFor(&.{enc}), &f, enc);
        try checkDecoderOf(encoding.DecoderFor(&(.{enc} ++ encoding.bom_encodings)), &f, enc);
        if (enc.outputEncoding() == enc) try checkEncoderOf(encoding.EncoderFor(&.{enc}), &f, enc);
    }
    const few = [_]Encoding{ .windows_1252, .iso_8859_15, .shift_jis };
    for (few) |enc| {
        try checkDecoderOf(encoding.DecoderFor(&few), &f, enc);
        try checkEncoderOf(encoding.EncoderFor(&few), &f, enc);
    }
}

/// Every byte from 0x80 before every byte, then every run of four of the
/// bytes that build longer sequences.
pub fn sequences(arena: Allocator) ![]u8 {
    var src: std.ArrayList(u8) = .empty;
    for (0x80..0x100) |a| for (0..0x100) |b| try src.appendSlice(arena, &.{ @intCast(a), @intCast(b), '\n' });
    const alphabet = "\n\x1B$(0B\x81\x8F\xA1\xA2\xE0\xED\xF4\xFF";
    for (alphabet) |a| for (alphabet) |b| for (alphabet) |c| for (alphabet) |d| {
        try src.appendSlice(arena, &.{ a, b, c, d });
    };
    return src.items;
}

test "decoders on every byte pair and the short runs that build sequences" {
    if (big_endian) return error.SkipZigTest;
    var f: Fixture = try .init();
    defer f.deinit();
    const arena = f.next();
    const src = try sequences(arena);
    for (encoding.implemented) |enc| if (multiByte(enc)) try checkOneCall(arena, f.ref, enc, src);
}

/// One call of `enc`'s decoder to each output, in one mode each.
fn checkOneCall(gpa: Allocator, ref: *const Reference, enc: Encoding, src: []const u8) Error!void {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    inline for (.{ u8, u16 }, .{ .replacement, .fatal }) |Unit, mode| {
        const options: Decoder.Options = .{ .mode = mode, .bom = .keep };
        const want = try wantDecoded(Unit, arena, ref, enc, options, src);
        try check(u8, Unit, arena, Decoder.init(enc, options), src, .{}, want);
    }
}

test "one byte among ASCII, and one ASCII byte among others, at every offset of the SIMD blocks" {
    var f: Fixture = try .init();
    defer f.deinit();
    // The controls are errors in ISO-2022-JP alone.
    const fills = [_][2]u8{
        .{ 'a', 0x00 }, .{ 'a', 0x0E }, .{ 'a', 0x0F }, .{ 'a', 0x1B },
        .{ 'a', 0x80 }, .{ 'a', 0xE9 }, .{ 0xE9, 'a' }, .{ 0xE9, 0xFF },
    };
    for (encoding.implemented) |enc| for (fills) |fill| {
        if (fill[1] < 0x20 and enc != .iso_2022_jp) continue;
        // One single-byte table stands for all: they share the loops.
        if (!multiByte(enc) and enc != .windows_1252 and enc != .x_user_defined) continue;
        var buf: [67]u8 = undefined;
        for ([_]usize{ 17, 67 }) |len| for (0..len) |at| {
            @memset(&buf, fill[0]);
            buf[at] = fill[1];
            try checkOneCall(f.next(), f.ref, enc, buf[0..len]);
            if (enc.outputEncoding() != enc or len != 67) continue;
            try checkEncoder(u8, f.next(), f.ref, enc, buf[0..len], null);
            var wide: [67]u16 = undefined;
            for (buf, &wide) |b, *u| u.* = b;
            try checkEncoder(u16, f.next(), f.ref, enc, wide[0..len], null);
        };
    };
}

test "every character of an encoding, and those a bit away" {
    if (big_endian) return error.SkipZigTest;
    var f: Fixture = try .init();
    defer f.deinit();
    for (encoding.implemented) |enc| if (enc.outputEncoding() == enc) {
        const arena = f.next();
        // A single-byte encoder compares or subtracts, so a mistake that
        // confuses two code points shows on two that differ in one bit.
        const known = f.ref.repertoire(enc);
        const flips: u5 = if (multiByte(enc)) 1 else 21;
        inline for (.{ u8, u16 }) |Unit| {
            var text: std.ArrayList(Unit) = .empty;
            for (known) |cp| {
                try appendUnits(Unit, arena, &text, cp);
                for (0..flips) |bit| {
                    const near = cp ^ @as(u21, 1) << @intCast(bit);
                    if (near > 0x10FFFF or near & 0x1FF800 == 0xD800) continue;
                    try appendUnits(Unit, arena, &text, near);
                }
            }
            try checkEncoder(Unit, arena, f.ref, enc, text.items, null);
        }
    };
}

test "a max length past usize is null, and no other is far past what an input needs" {
    const most = std.math.maxInt(usize);
    var units: [8]u16 = undefined;
    var bytes: [8]u8 = undefined;
    for (encoding.implemented) |enc| {
        var d: Decoder = .init(enc, .{});
        try testing.expectEqual(null, d.maxUtf8Len(most));
        // One more byte, held as it may start a mark.
        _ = d.decodeToUtf16("\xEF", &units, false);
        try testing.expectEqual(null, d.maxUtf16Len(most));
        if (enc.outputEncoding() != enc) continue;
        var e: Encoder = .init(enc, .{});
        try testing.expectEqual(null, e.maxLenFromUtf8(most));
        try testing.expectEqual(null, e.maxLenFromUtf16(most));
        e = .init(enc, .{ .mode = .fatal });
        _ = e.encodeFromUtf8("\xE3", &bytes, false);
        try testing.expectEqual(null, e.maxLenFromUtf8(most));
        // The longest a byte and a unit can take: U+FFFD, and U+E5E5,
        // which gb18030 lacks too. ISO-2022-JP may owe three more, to
        // return to ASCII.
        e = .init(enc, .{});
        const bad: [64]u8 = @splat(0xFF);
        const private: [64]u16 = @splat(0xE5E5);
        var out: [64 * 10]u8 = undefined;
        const from8 = e.maxLenFromUtf8(bad.len).?;
        try testing.expect(from8 - e.encodeFromUtf8(&bad, &out, true).written <= 3);
        e = .init(enc, .{});
        const from16 = e.maxLenFromUtf16(private.len).?;
        try testing.expect(from16 - e.encodeFromUtf16(&private, &out, true).written <= 3);
    }
    // An error for a leading surrogate, each unit, and half a unit.
    var d: Decoder = .init(.utf_16le, .{ .bom = .keep });
    _ = d.decodeToUtf16("\x00\xD8", &units, false);
    try testing.expectEqual(4, d.maxUtf16Len(5).?);
    try testing.expectEqual(4, d.decodeToUtf16("\x00\xDC\x00\xDC\x00", &units, true).written);
}

test "one-call conversions end the stream, and name the encoding a mark does" {
    var units: [4]u16 = undefined;
    const cut = try encoding.decodeToUtf16(Decoder, .shift_jis, "a\x81", &units, .{});
    try testing.expectEqualSlices(u16, &.{ 'a', 0xFFFD }, cut.text);
    var bytes: [4]u8 = undefined;
    const marked = try encoding.decodeToUtf8(Decoder, .shift_jis, "\xEF\xBB\xBF\xFF", &bytes, .{ .mode = .fatal });
    try testing.expectEqual(4, marked.malformed.?);
    try testing.expectEqual(.utf_8, marked.encoding);
}

test "a mark after a mark or the start of one" {
    var f: Fixture = try .init();
    defer f.deinit();
    const marks = [_][]const u8{ "\xEF\xBB\xBF", "\xFE\xFF", "\xFF\xFE", "\xEF", "\xEF\xBB", "\xFE", "\xFF" };
    // ISO-8859-7 has no 0xFF, so one held as a mark's start is an error
    // that a mark can follow.
    for ([_]Encoding{ .utf_8, .iso_8859_7 }) |enc| for (marks) |a| for (marks[0..3]) |b| {
        const arena = f.next();
        try checkDecoder(arena, f.ref, enc, try std.mem.concat(arena, u8, &.{ a, b }), 0);
    };
}
