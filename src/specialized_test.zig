//! Tests of what src/coder.zig works out about a set of encodings at
//! compile time. The generated tests (test/props.zig) run its types.

const std = @import("std");
const testing = std.testing;

const codecs = @import("codecs.zig");
const specialized = @import("coder.zig");

const Decoder = specialized.DecoderFor(&codecs.implemented);
const Encoding = specialized.Encoding;

test "the same encodings in any order are the same type" {
    try testing.expect(specialized.DecoderFor(&.{ .windows_1252, .utf_8 }) ==
        specialized.DecoderFor(&.{ .utf_8, .windows_1252, .utf_8 }));
    try testing.expect(specialized.EncoderFor(&.{ .utf_16le, .shift_jis }) ==
        specialized.EncoderFor(&.{ .shift_jis, .utf_8 }));
}

test "one family's state is the family's own, with no tag" {
    const D = specialized.DecoderFor(&.{.windows_1252});
    const single_byte = @import("single_byte.zig");
    try testing.expect(@FieldType(D, "state") == single_byte.Decoder);
    try testing.expect(@sizeOf(D) < @sizeOf(Decoder));
    try testing.expect(D.Options == specialized.OptionsWithoutSniff);
    // The CJK families are not in it, so nothing reaches their tables.
    const N = specialized.DecoderFor(&specialized.no_cjk);
    try testing.expect(@typeInfo(@FieldType(N, "state")).@"union".field_names.len == 5);
    try testing.expect(N.Options == Decoder.Options);
}

test "a fresh decoder's buffer size is known at compile time" {
    const D = specialized.DecoderFor(&.{.windows_1252});
    const n = comptime D.init(.windows_1252, .{ .bom = .keep }).maxUtf8Len(16).?;
    var buf: [n]u8 = undefined;
    var d: D = .init(.windows_1252, .{ .bom = .keep });
    const r = d.decodeToUtf8(&@as([16]u8, @splat(0x80)), &buf, true);
    try testing.expectEqual(Decoder.Result{ .status = .input_empty, .read = 16, .written = 48 }, r);
    // With sniffing, room for what UTF-8 or UTF-16 can write as well.
    const S = specialized.DecoderFor(&(.{.windows_1252} ++ specialized.bom_encodings));
    try testing.expectEqual(48, comptime S.init(.windows_1252, .{}).maxUtf8Len(16).?);
    try testing.expectEqual(16, comptime S.init(.windows_1252, .{}).maxUtf16Len(16).?);
}
