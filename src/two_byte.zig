//! The decoder and encoder of Big5 and EUC-KR, whose algorithms in the
//! standard differ only in how two bytes make a pointer, and in the four
//! Big5 pointers that decode to two code points.
//!
//! A byte below 0x80 is ASCII and a lead byte from 0x81 to 0xFE starts a
//! two-byte sequence. An error restores an ASCII trail byte to the stream,
//! so within one call it is read again; a lead byte that a call's input
//! cuts off is held in the decoder and finished on the next call.

const std = @import("std");

const codec = @import("codec.zig");
const DecodeResult = codec.DecodeResult;
const EncodeResult = codec.EncodeResult;
const Encoding = codec.Encoding;

/// The codec of the encoding with these rules:
///
///     /// Its generated table.
///     pub const index = @import("tables/...");
///     /// Whether the index has code points above U+FFFF.
///     pub const astral: bool;
///     /// Whether `trail` can follow a lead byte.
///     pub inline fn isTrail(trail: u8) bool;
///     /// The index pointer of `lead`, from 0x81 to 0xFE, and a trail byte.
///     pub inline fn pointer(lead: u8, trail: u8) u32;
///     /// The two code points, U+0080 to U+07FF, of a sequence that the
///     /// index has none for but the standard has two.
///     pub fn decodeTwo(lead: u8, trail: u8) ?[2]u21;
///     /// The two bytes of an index pointer.
///     pub inline fn bytes(p: u16) [2]u8;
pub fn Codec(comptime Rules: type) type {
    return struct {
        pub const Decoder = struct {
            /// The standard's leading byte, 0 for none.
            lead: u8,

            pub fn init(e: Encoding) Decoder {
                _ = e;
                return .{ .lead = 0 };
            }

            pub fn decode(
                d: *Decoder,
                comptime Unit: type,
                src: []const u8,
                dst: []Unit,
                last: bool,
                mode: codec.DecoderMode,
            ) DecodeResult {
                if (d.lead != 0) return d.decodeHeld(Unit, src, dst, last, mode);
                var i: usize = 0;
                var o: usize = 0;
                while (i < src.len) {
                    const b = src[i];
                    if (b < 0x80) {
                        if (src.len - i >= codec.ascii_block and dst.len - o >= codec.ascii_block) {
                            const n = codec.asciiRun(Unit, src[i..], dst[o..]);
                            i += n;
                            o += n;
                            continue;
                        }
                        if (o == dst.len) return .{ .status = .output_full, .read = i, .written = o };
                        dst[o] = b;
                        i += 1;
                        o += 1;
                        continue;
                    }
                    // A two-byte sequence with one code point, the common case.
                    if (b != 0x80 and b != 0xFF and src.len - i >= 2) {
                        const trail = src[i + 1];
                        if (Rules.isTrail(trail)) {
                            const cp = Rules.index.decode(Rules.pointer(b, trail));
                            if (cp != 0) {
                                const n = putIndex(Unit, dst, o, cp);
                                if (n == 0) return .{ .status = .output_full, .read = i, .written = o };
                                // In the other order LLVM ends this path with
                                // the ASCII path's code, a jump more.
                                o += n;
                                i += 2;
                                continue;
                            }
                        }
                    }
                    var read = i;
                    var written = o;
                    if (d.slowStep(Unit, src, dst, last, mode, &read, &written)) |r| return r;
                    i = read;
                    o = written;
                }
                return .{ .status = .input_empty, .read = src.len, .written = o };
            }

            /// `decode` with a held lead byte, out of line: with a second call
            /// of `slowStep` in `decode`, LLVM keeps its arguments in registers
            /// the loop needs.
            noinline fn decodeHeld(
                d: *Decoder,
                comptime Unit: type,
                src: []const u8,
                dst: []Unit,
                last: bool,
                mode: codec.DecoderMode,
            ) DecodeResult {
                var read: usize = 0;
                var written: usize = 0;
                if (d.slowStep(Unit, src, dst, last, mode, &read, &written)) |r| return r;
                var r = d.decode(Unit, src[read..], dst[written..], last, mode);
                r.read += read;
                r.written += written;
                return r;
            }

            /// The standard's steps on the held lead byte and what follows it,
            /// or on the bytes at `src[read.*]`, which is from 0x80 up:
            /// everything the two-byte path does not take, out of line. Moves
            /// `read` and `written` past them, or returns the call's result.
            /// Two pointers, not one to a pair, which LLVM would keep in one
            /// vector through the loop's scalar additions.
            noinline fn slowStep(
                d: *Decoder,
                comptime Unit: type,
                src: []const u8,
                dst: []Unit,
                last: bool,
                mode: codec.DecoderMode,
                read: *usize,
                written: *usize,
            ) ?DecodeResult {
                const held = d.lead != 0;
                const b = if (held) d.lead else src[read.*];
                // Past `b`, and past the trail byte unless it is restored.
                var end = if (held) read.* else read.* + 1;
                var cps: [2]u21 = undefined;
                var n: usize = 0;
                if (b != 0x80 and b != 0xFF) {
                    if (end < src.len) {
                        const trail = src[end];
                        const cp = if (Rules.isTrail(trail)) Rules.index.decode(Rules.pointer(b, trail)) else 0;
                        if (cp != 0) {
                            cps[0] = @intCast(cp);
                            n = 1;
                        } else if (Rules.decodeTwo(b, trail)) |two| {
                            cps = two;
                            n = 2;
                        }
                        if (n != 0 or trail >= 0x80) end += 1;
                    } else if (!last) {
                        d.lead = b;
                        return .{ .status = .input_empty, .read = src.len, .written = written.* };
                    }
                }
                if (n == 0) {
                    if (mode == .fatal) {
                        d.lead = 0;
                        return .{ .status = .malformed, .read = end, .written = written.* };
                    }
                    cps[0] = codec.replacement_character;
                    n = 1;
                }
                var need: usize = 0;
                for (cps[0..n]) |cp| need += codec.unitsOf(Unit, cp);
                if (dst.len - written.* < need)
                    return .{ .status = .output_full, .read = read.*, .written = written.* };
                for (cps[0..n]) |cp| written.* += codec.put(Unit, dst, written.*, cp);
                read.* = end;
                d.lead = 0;
                return null;
            }

            pub fn maxLen(d: *const Decoder, comptime Unit: type, n: usize) ?usize {
                // Each byte, held or new, ends at most one character, a UTF-16
                // unit, or three UTF-8 bytes for one (U+FFFD); two bytes are at
                // most four UTF-8 bytes (two code points, or one above U+FFFF)
                // and two units.
                const total = std.math.add(usize, n, @intFromBool(d.lead != 0)) catch return null;
                return if (Unit == u16) total else codec.mulAdd(total, 3, 0);
            }
        };

        /// Writes `cp`, an index code point, at `dst[o..]` and returns the
        /// units written, or 0 when it does not fit. Not an optional: LLVM
        /// merges the two paths of one through memory.
        inline fn putIndex(comptime Unit: type, dst: []Unit, o: usize, cp: u32) usize {
            if (Rules.astral and cp > 0xFFFF) {
                if (dst.len - o < 4 / @sizeOf(Unit)) return 0;
                return codec.put(Unit, dst, o, @intCast(cp));
            }
            return codec.putBmp(Unit, dst, o, cp);
        }

        pub const Encoder = struct {
            pub fn init(e: Encoding) Encoder {
                _ = e;
                return .{};
            }

            pub fn encode(
                e: *Encoder,
                comptime Unit: type,
                src: []const Unit,
                dst: []u8,
                last: bool,
                mode: codec.EncoderMode,
            ) EncodeResult {
                _ = e;
                _ = last;
                var i: usize = 0;
                var o: usize = 0;
                while (i < src.len) {
                    const c = src[i];
                    if (c < 0x80) {
                        if (src.len - i >= codec.ascii_block and dst.len - o >= codec.ascii_block) {
                            const n = codec.asciiRunOut(Unit, src[i..], dst[o..]);
                            i += n;
                            o += n;
                            continue;
                        }
                        if (o == dst.len) return .init(.output_full, i, o);
                        dst[o] = @intCast(c);
                        i += 1;
                        o += 1;
                        continue;
                    }
                    const s = codec.read(Unit, src, i, 3);
                    const cp: u21 = @intCast(s.cp);
                    if (Rules.index.encode(cp)) |pointer| {
                        if (dst.len - o < 2) return .init(.output_full, i, o);
                        dst[o..][0..2].* = Rules.bytes(pointer);
                        i += s.len;
                        o += 2;
                        continue;
                    }
                    if (mode == .fatal) return .{
                        .status = .unmappable,
                        .read = i + s.len,
                        .written = o,
                        .unmappable = cp,
                    };
                    o += putNcr(dst, o, cp) orelse return EncodeResult.init(.output_full, i, o);
                    i += s.len;
                }
                return .init(.input_empty, i, o);
            }

            pub fn maxLen(e: *const Encoder, comptime Unit: type, n: usize, mode: codec.EncoderMode) ?usize {
                _ = e;
                // In html mode `&#65533;` for one ill-formed unit; in fatal mode two
                // bytes for a UTF-16 unit, or for a UTF-8 character of two or more.
                if (mode == .html) return codec.mulAdd(n, 8, 0);
                return codec.mulAdd(n, if (Unit == u16) 2 else 1, 0);
            }
        };
    };
}

/// `codec.putNcr`, out of line.
noinline fn putNcr(dst: []u8, o: usize, cp: u21) ?usize {
    return codec.putNcr(dst, o, cp);
}
