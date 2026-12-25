//! Big5: the standard's Big5 decoder and encoder (two_byte.zig), over index
//! Big5 (src/tables/big5.zig), which is Big5 with the Hong Kong
//! Supplementary Character Set and other common extensions.
//!
//! Four pointers decode to two code points each; the rest to one, some
//! above U+FFFF. The encoder skips the HKSCS pointers below
//! (0xA1 - 0x81) * 157 and takes the last pointer for six code points,
//! which the generated table's `encode` already does.

const std = @import("std");

const codec = @import("codec.zig");
const table = @import("tables/big5.zig");
const two_byte = @import("two_byte.zig");

pub const encodings = [_]codec.Encoding{.big5};

const Rules = struct {
    pub const index = table;
    pub const astral = true;

    pub inline fn isTrail(trail: u8) bool {
        return (trail >= 0x40 and trail <= 0x7E) or (trail >= 0xA1 and trail <= 0xFE);
    }

    pub inline fn pointer(lead: u8, trail: u8) u32 {
        const offset: u32 = if (trail < 0x7F) 0x40 else 0x62;
        return (@as(u32, lead) - 0x81) * 157 + (trail - offset);
    }

    /// Pointers 1133, 1135, 1164, and 1166, which have no index entry.
    pub fn decodeTwo(lead: u8, trail: u8) ?[2]u21 {
        if (lead != 0x88) return null;
        return switch (trail) {
            0x62 => .{ 0xCA, 0x304 },
            0x64 => .{ 0xCA, 0x30C },
            0xA3 => .{ 0xEA, 0x304 },
            0xA5 => .{ 0xEA, 0x30C },
            else => null,
        };
    }

    pub inline fn bytes(p: u16) [2]u8 {
        const trail: u8 = @intCast(p % 157);
        const offset: u8 = if (trail < 0x3F) 0x40 else 0x62;
        return .{ @intCast(p / 157 + 0x81), trail + offset };
    }
};

const Shared = two_byte.Codec(Rules);
pub const Decoder = Shared.Decoder;
pub const Encoder = Shared.Encoder;

const testing = std.testing;

fn decodeAll(src: []const u8, mode: codec.DecoderMode, out: []u8) codec.DecodeResult {
    var d: Decoder = .init(.big5);
    return d.decode(u8, src, out, true, mode);
}

fn expectDecode(src: []const u8, want: []const u8) !void {
    var out: [64]u8 = undefined;
    const r = decodeAll(src, .replacement, &out);
    try testing.expectEqual(codec.DecodeStatus.input_empty, r.status);
    try testing.expectEqualStrings(want, out[0..r.written]);
}

test "decoder: two-code-point pointers, astral code points, and errors" {
    try expectDecode("\x88\x62\x88\x64\x88\xA3\x88\xA5", "\u{CA}\u{304}\u{CA}\u{30C}\u{EA}\u{304}\u{EA}\u{30C}");
    try expectDecode("\x87\x40", "\u{43F0}");
    try expectDecode("\x89\x40", "\u{2A3A9}");
    try expectDecode("\xA4\x40", "\u{4E00}");
    // An ASCII trail byte is restored; another is taken with the lead.
    try expectDecode("\x81\x40", "\u{FFFD}@");
    try expectDecode("\xA4\x20", "\u{FFFD} ");
    try expectDecode("\xA4\x80", "\u{FFFD}");
    try expectDecode("\x80\xFFa", "\u{FFFD}\u{FFFD}a");
    try expectDecode("a\xA4", "a\u{FFFD}");
    var out: [16]u8 = undefined;
    try testing.expectEqual(
        codec.DecodeResult{ .status = .malformed, .read = 2, .written = 1 },
        decodeAll("a\x81\x40", .fatal, &out),
    );
    // The pair does not fit in three bytes.
    var d: Decoder = .init(.big5);
    try testing.expectEqual(
        codec.DecodeResult{ .status = .output_full, .read = 0, .written = 0 },
        d.decode(u8, "\x88\x62", out[0..3], true, .replacement),
    );
}

test "decoder: a lead byte held across calls" {
    var d: Decoder = .init(.big5);
    var out: [16]u8 = undefined;
    try testing.expectEqual(
        codec.DecodeResult{ .status = .input_empty, .read = 2, .written = 1 },
        d.decode(u8, "a\xA4", &out, false, .replacement),
    );
    try testing.expectEqual(
        codec.DecodeResult{ .status = .input_empty, .read = 2, .written = 4 },
        d.decode(u8, "\x40b", &out, false, .replacement),
    );
    try testing.expectEqualStrings("\u{4E00}b", out[0..4]);
    _ = d.decode(u8, "\xA4", &out, false, .fatal);
    // The error is the held lead; the ASCII byte is this call's.
    try testing.expectEqual(
        codec.DecodeResult{ .status = .malformed, .read = 0, .written = 0 },
        d.decode(u8, " ", &out, true, .fatal),
    );
}

fn encodeAll(src: []const u8, mode: codec.EncoderMode, out: []u8) codec.EncodeResult {
    var e: Encoder = .init(.big5);
    return e.encode(u8, src, out, true, mode);
}

test "encoder: first pointers outside HKSCS, last for six code points" {
    var out: [64]u8 = undefined;
    const r = encodeAll("a\u{4E00}\u{2550}\u{5341}\u{43F0}\u{2A3A9}\u{CA}", .html, &out);
    try testing.expectEqualStrings("a\xA4\x40\xF9\xF9\xA4\x51&#17392;&#172969;&#202;", out[0..r.written]);
    try testing.expectEqual(
        codec.EncodeResult{ .status = .unmappable, .read = 4, .written = 1, .unmappable = 0x43F0 },
        encodeAll("a\u{43F0}", .fatal, &out),
    );
}
