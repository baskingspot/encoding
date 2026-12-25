//! EUC-KR: the standard's EUC-KR decoder and encoder (two_byte.zig), over
//! index EUC-KR (src/tables/euc_kr.zig), which is KS X 1001 with the
//! Unified Hangul Code extension (windows-949).

const std = @import("std");

const codec = @import("codec.zig");
const table = @import("tables/euc_kr.zig");
const two_byte = @import("two_byte.zig");

pub const encodings = [_]codec.Encoding{.euc_kr};

const Rules = struct {
    pub const index = table;
    pub const astral = false;

    pub inline fn isTrail(trail: u8) bool {
        return trail >= 0x41 and trail != 0xFF;
    }

    pub inline fn pointer(lead: u8, trail: u8) u32 {
        return (@as(u32, lead) - 0x81) * 190 + (trail - 0x41);
    }

    pub fn decodeTwo(_: u8, _: u8) ?[2]u21 {
        return null;
    }

    pub inline fn bytes(p: u16) [2]u8 {
        return .{ @intCast(p / 190 + 0x81), @intCast(p % 190 + 0x41) };
    }
};

const Shared = two_byte.Codec(Rules);
pub const Decoder = Shared.Decoder;
pub const Encoder = Shared.Encoder;

const testing = std.testing;

fn decodeAll(src: []const u8, mode: codec.DecoderMode, out: []u8) codec.DecodeResult {
    var d: Decoder = .init(.euc_kr);
    return d.decode(u8, src, out, true, mode);
}

fn expectDecode(src: []const u8, want: []const u8) !void {
    var out: [64]u8 = undefined;
    const r = decodeAll(src, .replacement, &out);
    try testing.expectEqual(codec.DecodeStatus.input_empty, r.status);
    try testing.expectEqualStrings(want, out[0..r.written]);
}

test "decoder: KS X 1001, the UHC extension, and errors" {
    try expectDecode("a\xB0\xA1b", "a\u{AC00}b");
    try expectDecode("\x81\x41\xFD\xFE", "\u{AC02}\u{8A70}");
    // A trail byte below 0x41, or 0x7F in range with no index entry, is
    // ASCII and restored; a non-ASCII one is taken with the lead.
    try expectDecode("\x81\x40", "\u{FFFD}@");
    try expectDecode("\xB0\x7F", "\u{FFFD}\x7F");
    try expectDecode("\xB0\x5B", "\u{FFFD}[");
    try expectDecode("\xC9\xA1", "\u{FFFD}");
    try expectDecode("\xFE\xA1", "\u{FFFD}");
    try expectDecode("\xB0\xFF", "\u{FFFD}");
    try expectDecode("\xB0\x80", "\u{FFFD}");
    try expectDecode("\x80\xFFa", "\u{FFFD}\u{FFFD}a");
    // A non-ASCII trail byte is taken even where it could lead the next
    // sequence: 0xB0 0xA1 alone is U+AC00.
    try expectDecode("\xC9\xB0\xA1", "\u{FFFD}\u{FFFD}");
    try expectDecode("a\xB0", "a\u{FFFD}");
    var out: [16]u8 = undefined;
    try testing.expectEqual(
        codec.DecodeResult{ .status = .malformed, .read = 2, .written = 1 },
        decodeAll("a\x81\x40", .fatal, &out),
    );
    try testing.expectEqual(
        codec.DecodeResult{ .status = .malformed, .read = 3, .written = 1 },
        decodeAll("a\xC9\xA1", .fatal, &out),
    );
    try testing.expectEqual(
        codec.DecodeResult{ .status = .malformed, .read = 2, .written = 1 },
        decodeAll("a\xB0", .fatal, &out),
    );
    // The character does not fit in two bytes.
    var d: Decoder = .init(.euc_kr);
    try testing.expectEqual(
        codec.DecodeResult{ .status = .output_full, .read = 1, .written = 1 },
        d.decode(u8, "a\xB0\xA1", out[0..2], true, .replacement),
    );
}

test "decoder: a lead byte held across calls" {
    var d: Decoder = .init(.euc_kr);
    var out: [16]u8 = undefined;
    try testing.expectEqual(
        codec.DecodeResult{ .status = .input_empty, .read = 2, .written = 1 },
        d.decode(u8, "a\xB0", &out, false, .replacement),
    );
    try testing.expectEqual(
        codec.DecodeResult{ .status = .input_empty, .read = 2, .written = 4 },
        d.decode(u8, "\xA1b", &out, false, .replacement),
    );
    try testing.expectEqualStrings("\u{AC00}b", out[0..4]);
    // An ASCII byte after the held lead is restored.
    _ = d.decode(u8, "\xB0", &out, false, .replacement);
    const r = d.decode(u8, "@", &out, true, .replacement);
    try testing.expectEqualStrings("\u{FFFD}@", out[0..r.written]);
    // In fatal mode the error is the held lead; the ASCII byte is this call's.
    _ = d.decode(u8, "\xB0", &out, false, .fatal);
    try testing.expectEqual(
        codec.DecodeResult{ .status = .malformed, .read = 0, .written = 0 },
        d.decode(u8, " ", &out, true, .fatal),
    );
    try testing.expectEqual(
        codec.DecodeResult{ .status = .input_empty, .read = 1, .written = 1 },
        d.decode(u8, " ", &out, true, .fatal),
    );
    // A held lead the stream ends on.
    _ = d.decode(u8, "\xB0", &out, false, .replacement);
    try testing.expectEqual(
        codec.DecodeResult{ .status = .input_empty, .read = 0, .written = 3 },
        d.decode(u8, "", &out, true, .replacement),
    );
}

fn encodeAll(src: []const u8, mode: codec.EncoderMode, out: []u8) codec.EncodeResult {
    var e: Encoder = .init(.euc_kr);
    return e.encode(u8, src, out, true, mode);
}

test "encoder: index pointers and errors" {
    var out: [64]u8 = undefined;
    const r = encodeAll("a\u{AC00}\u{AC02}\u{8A70}\u{80}\u{1F600}", .html, &out);
    try testing.expectEqualStrings("a\xB0\xA1\x81\x41\xFD\xFE&#128;&#128512;", out[0..r.written]);
    try testing.expectEqual(
        codec.EncodeResult{ .status = .unmappable, .read = 3, .written = 1, .unmappable = 0x80 },
        encodeAll("a\u{80}b", .fatal, &out),
    );
    try testing.expectEqual(
        codec.EncodeResult.init(.output_full, 1, 1),
        encodeAll("a\u{AC00}", .html, out[0..2]),
    );
}
