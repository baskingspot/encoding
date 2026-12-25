//! The stream adapters, `DecodingReader` and `EncodingWriter`, against one
//! call of `Decoder` and `Encoder` over the whole input: the same output
//! however the input arrives and the output is taken, in random pieces
//! through every way `std.Io.Reader` and `std.Io.Writer` read and write,
//! with random buffer sizes on every side, and in fatal mode the same
//! output before the error and the same error.

const std = @import("std");
const Reader = std.Io.Reader;
const Writer = std.Io.Writer;

const encoding = @import("encoding");
const Decoder = encoding.Decoder;
const Encoder = encoding.Encoder;
const Encoding = encoding.Encoding;

const props = @import("props.zig");
const Error = props.Error;
const fail = props.fail;

/// A reader of `data` that hands it out a random number of bytes at a
/// time, into a buffer of random size, and fails now and then if `fussy`.
const Trickle = struct {
    data: []const u8,
    at: usize = 0,
    rng: std.Random,
    max: usize,
    fussy: bool,
    /// Whether the last call failed.
    refused: bool = false,
    interface: Reader,

    fn init(data: []const u8, rng: std.Random, buffer: []u8, fussy: bool) Trickle {
        return .{
            .data = data,
            .rng = rng,
            .max = 1 + rng.uintLessThan(usize, 40),
            .fussy = fussy,
            .interface = .{ .vtable = &.{ .stream = stream }, .buffer = buffer, .seek = 0, .end = 0 },
        };
    }

    fn stream(r: *Reader, w: *Writer, limit: std.Io.Limit) Reader.StreamError!usize {
        const t: *Trickle = @fieldParentPtr("interface", r);
        t.refused = t.fussy and t.rng.uintLessThan(u8, 4) == 0;
        if (t.refused) return error.ReadFailed;
        if (t.at == t.data.len) return error.EndOfStream;
        const n = limit.minInt(@min(t.data.len - t.at, t.rng.uintAtMost(usize, t.max)));
        const written = try w.write(t.data[t.at..][0..n]);
        t.at += written;
        return written;
    }
};

/// A writer with a buffer of random size that passes everything on to
/// `out`.
const Relay = struct {
    out: *Writer,
    interface: Writer,

    fn init(out: *Writer, buffer: []u8) Relay {
        return .{ .out = out, .interface = .{ .vtable = &.{ .drain = drain }, .buffer = buffer } };
    }

    fn drain(w: *Writer, data: []const []const u8, splat: usize) Writer.Error!usize {
        const relay: *Relay = @fieldParentPtr("interface", w);
        try relay.out.writeAll(w.buffered());
        w.end = 0;
        var n: usize = 0;
        for (data[0 .. data.len - 1]) |d| {
            try relay.out.writeAll(d);
            n += d.len;
        }
        try relay.out.splatBytesAll(data[data.len - 1], splat);
        return n + data[data.len - 1].len * splat;
    }
};

/// A writer with no buffer that takes a random part of what it is given,
/// and refuses it now and then.
const Fussy = struct {
    out: *Writer,
    rng: std.Random,
    interface: Writer = .{ .vtable = &.{ .drain = drain }, .buffer = &.{} },

    fn drain(w: *Writer, data: []const []const u8, splat: usize) Writer.Error!usize {
        const f: *Fussy = @fieldParentPtr("interface", w);
        if (f.rng.uintLessThan(u8, 4) == 0) return error.WriteFailed;
        for (data, 0..) |d, i| if (d.len != 0 and (i + 1 < data.len or splat != 0)) {
            const n = f.rng.uintAtMost(usize, d.len);
            try f.out.writeAll(d[0..n]);
            return n;
        };
        return 0;
    }
};

fn randomBuffer(gpa: std.mem.Allocator, rng: std.Random) ![]u8 {
    const sizes = [_]usize{ 0, 1, 2, 3, 4, 5, 7, 9, 10, 11, 16, 64, 300, 4096 };
    return gpa.alloc(u8, sizes[rng.uintLessThan(usize, sizes.len)]);
}

/// Random decoder options, as `Decoder` takes them.
fn decoderOptions(rng: std.Random) Decoder.Options {
    return .{
        .mode = if (rng.boolean()) .replacement else .fatal,
        .bom = switch (rng.uintLessThan(u8, 3)) {
            0 => .sniff,
            1 => .remove,
            else => .keep,
        },
    };
}

/// Decodes `src` through a `DecodingReader` read in random ways, and checks
/// the output against one call of `Decoder`; in fatal mode, the output
/// before the first error, then `error.ReadFailed` with `malformed` within
/// three bytes of where one call reports it (a byte the decoder reads again
/// may have come in an earlier read). A read the input fails is made again.
fn checkReader(
    gpa: std.mem.Allocator,
    rng: std.Random,
    enc: Encoding,
    src: []const u8,
    options: Decoder.Options,
) Error!void {
    var whole: Decoder = .init(enc, options);
    const want = try gpa.alloc(u8, whole.maxUtf8Len(src.len).?);
    defer gpa.free(want);
    const one = whole.decodeToUtf8(src, want, true);
    if (one.status == .output_full) return fail("{s}: maxUtf8Len too small", .{enc.name()});
    const expected = want[0..one.written];

    const in_buf = try gpa.alloc(u8, 1 + rng.uintLessThan(usize, 64));
    defer gpa.free(in_buf);
    const fussy_input = rng.boolean();
    var trickle: Trickle = .init(src, rng, in_buf, fussy_input);
    const buf = try randomBuffer(gpa, rng);
    defer gpa.free(buf);
    var dr: encoding.DecodingReader(Decoder) = .init(&trickle.interface, .init(enc, options), buf);
    const r = &dr.interface;

    var got: std.ArrayList(u8) = .empty;
    defer got.deinit(gpa);
    var scratch: [128]u8 = undefined;
    // readSliceShort, readVec, and discard drop what they took from the
    // buffer when the next read fails, so where reads fail they are not
    // called.
    const ops: u8 = if (options.mode == .fatal or fussy_input) 5 else 8;
    const end: Reader.Error = while (true) {
        const step: Reader.Error!void = switch (rng.uintLessThan(u8, ops)) {
            0 => if (buf.len == 0) {} else if (r.takeByte()) |b| try got.append(gpa, b) else |e| e,
            1 => blk: {
                // A fixed writer fails a write it cannot take whole.
                const room = 1 + rng.uintLessThan(usize, scratch.len);
                var fw: Writer = .fixed(scratch[0..room]);
                const limit: std.Io.Limit = .limited(1 + rng.uintLessThan(usize, room));
                _ = r.stream(&fw, limit) catch |e| break :blk switch (e) {
                    error.WriteFailed => return fail("stream into a fixed writer failed", .{}),
                    error.ReadFailed, error.EndOfStream => |x| x,
                };
                try got.appendSlice(gpa, fw.buffered());
            },
            2 => blk: {
                var sink: Writer.Allocating = .init(gpa);
                defer sink.deinit();
                const relay_buf = try randomBuffer(gpa, rng);
                defer gpa.free(relay_buf);
                var relay: Relay = .init(&sink.writer, relay_buf);
                const limit: std.Io.Limit = .limited(1 + rng.uintLessThan(usize, 300));
                const n = r.stream(&relay.interface, limit) catch |e| break :blk switch (e) {
                    error.WriteFailed => return fail("stream into a relay failed", .{}),
                    error.ReadFailed, error.EndOfStream => |x| x,
                };
                relay.interface.flush() catch return fail("relay flush failed", .{});
                if (sink.written().len != n) return fail("stream returned {d}, wrote {d}", .{ n, sink.written().len });
                try got.appendSlice(gpa, sink.written());
            },
            3 => if (buf.len == 0) {} else blk: {
                const n = 1 + rng.uintLessThan(usize, buf.len);
                const peeked = r.peekGreedy(n) catch |e| switch (e) {
                    // Fewer than n bytes are left: take one.
                    error.EndOfStream => break :blk if (r.takeByte()) |b| try got.append(gpa, b) else |x| x,
                    error.ReadFailed => break :blk e,
                };
                const k = rng.uintAtMost(usize, peeked.len);
                try got.appendSlice(gpa, peeked[0..k]);
                r.toss(k);
            },
            4 => blk: {
                // What the writer does not take is still to be read.
                var sink: Writer.Allocating = .init(gpa);
                defer sink.deinit();
                var fussy: Fussy = .{ .out = &sink.writer, .rng = rng };
                const result = r.stream(&fussy.interface, .limited(1 + rng.uintLessThan(usize, 300)));
                try got.appendSlice(gpa, sink.written());
                _ = result catch |e| switch (e) {
                    error.WriteFailed => {},
                    error.ReadFailed, error.EndOfStream => |x| break :blk x,
                };
            },
            5 => blk: {
                const want_n = 1 + rng.uintLessThan(usize, scratch.len);
                const n = r.readSliceShort(scratch[0..want_n]) catch |e| break :blk e;
                try got.appendSlice(gpa, scratch[0..n]);
                if (n < want_n) break :blk error.EndOfStream;
            },
            6 => blk: {
                var vec: [2][]u8 = .{
                    scratch[0..rng.uintAtMost(usize, 20)],
                    scratch[20..][0 .. 1 + rng.uintLessThan(usize, 44)],
                };
                const first = vec[0].len;
                const n = r.readVec(&vec) catch |e| break :blk e;
                try got.appendSlice(gpa, scratch[0..@min(n, first)]);
                if (n > first) try got.appendSlice(gpa, scratch[20..][0 .. n - first]);
            },
            else => blk: {
                // What `discard` skips is copied from `expected`, to keep
                // `got` in step; at the end of the stream it has skipped
                // what was buffered.
                const buffered = r.bufferedLen();
                const n = r.discard(.limited(1 + rng.uintLessThan(usize, 20))) catch |e| {
                    if (got.items.len + buffered > expected.len) return fail("discarded past the end", .{});
                    try got.appendSlice(gpa, expected[got.items.len..][0..buffered]);
                    break :blk e;
                };
                if (got.items.len + n > expected.len) return fail("discarded past the end", .{});
                try got.appendSlice(gpa, expected[got.items.len..][0..n]);
            },
        };
        step catch |e| if (e != error.ReadFailed or !trickle.refused) break e;
        trickle.refused = false;
    };
    // After an error, what the reader holds is still to be read.
    try got.appendSlice(gpa, r.buffered());

    if (!std.mem.eql(u8, got.items, expected)) {
        return fail("{s} {any}: reader gave {d} bytes, one call {d}\n  reader: {x}\n  one call: {x}", .{
            enc.name(), options, got.items.len, expected.len, got.items, expected,
        });
    }
    switch (one.status) {
        .malformed => {
            if (end != error.ReadFailed)
                return fail("{s}: ended with {t}, not ReadFailed at an error", .{ enc.name(), end });
            const at = dr.malformed orelse return fail("{s}: ReadFailed without malformed", .{enc.name()});
            if (@max(at, one.read) - @min(at, one.read) > 3)
                return fail("{s}: malformed at {d}, one call at {d}", .{ enc.name(), at, one.read });
        },
        else => {
            if (end != error.EndOfStream or dr.malformed != null)
                return fail("{s}: ended with {t}, malformed {any}", .{ enc.name(), end, dr.malformed });
            if (dr.read != src.len) return fail("{s}: {d} bytes read of {d}", .{ enc.name(), dr.read, src.len });
        },
    }
}

/// Writes `utf8` to an `EncodingWriter` in random pieces through random
/// `std.Io.Writer` calls, flushing now and then, ends it, and checks the
/// bytes against one call of `Encoder` over what was written (with splats
/// repeated); in fatal mode, the bytes before the first unmappable
/// character, then `error.WriteFailed` with `unmappable` as one call
/// reports it.
fn checkWriter(
    gpa: std.mem.Allocator,
    rng: std.Random,
    enc: Encoding,
    utf8: []const u8,
    options: Encoder.Options,
) Error!void {
    var sink: Writer.Allocating = .init(gpa);
    defer sink.deinit();
    const relay_buf = try randomBuffer(gpa, rng);
    defer gpa.free(relay_buf);
    var relay: Relay = .init(&sink.writer, relay_buf);
    const buf = try randomBuffer(gpa, rng);
    defer gpa.free(buf);
    var ew: encoding.EncodingWriter(Encoder) = .init(&relay.interface, .init(enc, options), buf);
    const w = &ew.interface;

    // Everything written, in order.
    var stream: std.ArrayList(u8) = .empty;
    defer stream.deinit(gpa);
    var at: usize = 0;
    const result: Writer.Error!void = while (at < utf8.len) {
        const piece = utf8[at..][0..@min(utf8.len - at, rng.uintAtMost(usize, 50))];
        at += piece.len;
        const op = rng.uintLessThan(u8, 6);
        const splat = if (op == 3) rng.uintAtMost(usize, 3) else 1;
        for (0..splat) |_| try stream.appendSlice(gpa, piece);
        const step: Writer.Error!void = switch (op) {
            0 => w.writeAll(piece),
            1 => for (piece) |b| w.writeByte(b) catch |e| break e,
            2 => w.print("{s}", .{piece}),
            3 => w.splatBytesAll(piece, splat),
            4 => blk: {
                const cut = rng.uintAtMost(usize, piece.len);
                var vec: [2][]const u8 = .{ piece[0..cut], piece[cut..] };
                break :blk w.writeVecAll(&vec);
            },
            else => blk: {
                w.writeAll(piece) catch |e| break :blk e;
                break :blk w.flush();
            },
        };
        step catch |e| break e;
    } else ew.end();
    relay.interface.flush() catch return fail("relay flush failed", .{});
    // Ended or failed, it takes nothing more.
    if (w.flush() != error.WriteFailed or ew.end() != error.WriteFailed or w.writeAll("x") != error.WriteFailed)
        return fail("{s}: a call after the end or an error succeeded", .{enc.name()});

    var whole: Encoder = .init(enc, options);
    const want = try gpa.alloc(u8, whole.maxLenFromUtf8(stream.items.len).?);
    defer gpa.free(want);
    const one = whole.encodeFromUtf8(stream.items, want, true);
    if (one.status == .output_full) return fail("{s}: maxLenFromUtf8 too small", .{enc.name()});
    const expected = want[0..one.written];
    if (!std.mem.eql(u8, sink.written(), expected)) {
        return fail("{s} {any}: writer gave {d} bytes, one call {d}\n  writer: {x}\n  one call: {x}", .{
            enc.name(), options, sink.written().len, expected.len, sink.written(), expected,
        });
    }
    switch (one.status) {
        .unmappable => {
            if (result != error.WriteFailed)
                return fail("{s}: no WriteFailed at an unmappable character", .{enc.name()});
            const u = ew.unmappable orelse return fail("{s}: WriteFailed without unmappable", .{enc.name()});
            if (u.code_point != one.unmappable or u.end != one.read)
                return fail("{s}: unmappable {any}, one call U+{X} ending at {d}", .{
                    enc.name(), u, one.unmappable, one.read,
                });
        },
        else => {
            result catch |e| return fail("{s}: {t}, unmappable {any}", .{ enc.name(), e, ew.unmappable });
        },
    }
}

/// Random encoder options.
fn encoderOptions(rng: std.Random) Encoder.Options {
    return .{ .mode = if (rng.boolean()) .html else .fatal };
}

test "DecodingReader: random reads give one call's output" {
    var f: props.Fixture = try .init();
    defer f.deinit();
    const rng = f.prng.random();
    for (encoding.implemented) |enc| for (0..props.rounds(enc, 30, 30)) |_| {
        const arena = f.next();
        const src = try props.decoderInput(arena, rng, f.ref, enc, 400);
        checkReader(arena, rng, enc, src, decoderOptions(rng)) catch |err| {
            std.debug.print("input ({d} bytes): {x}\n", .{ src.len, src });
            return err;
        };
    };
}

test "EncodingWriter: random writes give one call's output" {
    var f: props.Fixture = try .init();
    defer f.deinit();
    const rng = f.prng.random();
    for (encoding.implemented) |enc| if (enc.outputEncoding() == enc) for (0..props.rounds(enc, 30, 30)) |_| {
        const arena = f.next();
        const text = try props.encoderInput(u8, arena, rng, f.ref, enc, 150);
        checkWriter(arena, rng, enc, text, encoderOptions(rng)) catch |err| {
            std.debug.print("input: {x}\n", .{text});
            return err;
        };
    };
}

/// A writer that takes `len` bytes, some to its buffer, and then fails.
fn checkFailingOutput(arena: std.mem.Allocator, rng: std.Random, enc: Encoding, utf8: []const u8) Error!void {
    var whole: Encoder = .init(enc, .{});
    const want = try arena.alloc(u8, whole.maxLenFromUtf8(utf8.len).?);
    const all = want[0..whole.encodeFromUtf8(utf8, want, true).written];
    // Exactly enough room must do, and less must fail.
    const len = if (rng.boolean()) all.len else rng.uintAtMost(usize, all.len);
    var fixed: Writer = .fixed(try arena.alloc(u8, len));
    var ew: encoding.EncodingWriter(Encoder) = .init(&fixed, .init(enc, .{}), try randomBuffer(arena, rng));
    const w = &ew.interface;
    var at: usize = 0;
    const result: Writer.Error!void = while (at < utf8.len) {
        const piece = utf8[at..][0..@min(utf8.len - at, rng.uintAtMost(usize, 50))];
        at += piece.len;
        if (rng.boolean() and w.buffer.len != 0) {
            const keep = rng.uintLessThan(usize, w.buffer.len);
            const room = 1 + rng.uintLessThan(usize, w.buffer.len - keep);
            const kept = try arena.dupe(u8, w.buffered()[w.end -| keep..]);
            _ = w.writableSliceGreedyPreserve(keep, room) catch |e| break e;
            if (!std.mem.endsWith(u8, w.buffered(), kept))
                return fail("{s}: rebase did not preserve {d} bytes", .{ enc.name(), kept.len });
        }
        w.writeAll(piece) catch |e| break e;
    } else ew.end();
    if (!std.mem.startsWith(u8, all, fixed.buffered()))
        return fail("{s}: the output is not the start of it", .{enc.name()});
    if (len == all.len) {
        result catch return fail("{s}: failed with room for all {d} bytes", .{ enc.name(), len });
    } else if (result != error.WriteFailed) return fail("{s}: {d} bytes fit in {d}", .{ enc.name(), all.len, len });
    if (w.writableSliceGreedy(1)) |_| return fail("{s}: room after the end or an error", .{enc.name()}) else |_| {}
    if (ew.end() != error.WriteFailed) return fail("{s}: end after the end or an error succeeded", .{enc.name()});
}

test "EncodingWriter: an output with just enough room, and one with too little" {
    var f: props.Fixture = try .init();
    defer f.deinit();
    const rng = f.prng.random();
    for (encoding.implemented) |enc| if (enc.outputEncoding() == enc) for (0..props.rounds(enc, 20, 20)) |_| {
        const arena = f.next();
        const text = try props.encoderInput(u8, arena, rng, f.ref, enc, 100);
        checkFailingOutput(arena, rng, enc, text) catch |err| {
            std.debug.print("input: {x}\n", .{text});
            return err;
        };
    };
}

test "DecodingReader: std's delimiter and exact reads" {
    const D = encoding.DecoderFor(&.{.windows_1252});
    // A line longer than the buffer leaves the stream as it was.
    var in: Reader = .fixed("abcdefgh\nij");
    var buf: [4]u8 = undefined;
    var dr: encoding.DecodingReader(D) = .init(&in, .init(.windows_1252, .{ .bom = .keep }), &buf);
    try std.testing.expectError(error.StreamTooLong, dr.interface.takeDelimiterExclusive('\n'));
    var out: [16]u8 = undefined;
    var fw: Writer = .fixed(&out);
    _ = try dr.interface.streamRemaining(&fw);
    try std.testing.expectEqualStrings("abcdefgh\nij", fw.buffered());
    // A fixed writer with room for just what was asked, which arrives in
    // two parts.
    in = .fixed("\xE9bcd");
    dr = .init(&in, .init(.windows_1252, .{ .bom = .keep }), &.{});
    fw = .fixed(out[0..5]);
    try dr.interface.streamExact(&fw, 4);
    try dr.interface.streamExact(&fw, 1);
    try std.testing.expectEqualStrings("\u{E9}bcd", fw.buffered());
}
