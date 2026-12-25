//! The generated multi-byte tables (src/tables/) against the standard's
//! indexes, with no codec between them: every pointer decodes to its code
//! point and every other pointer to nothing, and every code point encodes
//! to the standard's index pointer.

const std = @import("std");
const testing = std.testing;

const big5 = @import("big5");
const euc_kr = @import("euc_kr");
const gb18030 = @import("gb18030");
const iso_2022_jp_katakana = @import("iso_2022_jp_katakana");
const jis0208 = @import("jis0208");
const jis0212 = @import("jis0212");
const vendor = @import("vendor");

/// The highest pointer any codec computes is below this: gb18030's
/// 126 leads times 190 trails.
const pointer_end = 126 * 190;

/// The code point of each pointer in an index file, 0 for none.
fn parse(comptime name: []const u8) ![pointer_end]u21 {
    var table: [pointer_end]u21 = @splat(0);
    var lines = std.mem.tokenizeScalar(u8, vendor.embed("whatwg-encoding/" ++ name), '\n');
    while (lines.next()) |line| {
        if (line[0] == '#') continue;
        var fields = std.mem.tokenizeAny(u8, line, " \t");
        table[try std.fmt.parseInt(usize, fields.next().?, 10)] = try std.fmt.parseInt(u21, fields.next().?, 0);
    }
    return table;
}

fn checkDecode(table: type, index: *const [pointer_end]u21) !void {
    for (index, 0..) |cp, pointer| try testing.expectEqual(cp, table.decode(@intCast(pointer)));
}

/// The standard's index pointer: the first for each code point from
/// `start`, or the last for those in `last`.
fn checkEncode(table: type, index: *const [pointer_end]u21, start: usize, last: []const u21) !void {
    const none = std.math.maxInt(u16);
    const want = try testing.allocator.alloc(u16, 0x110000);
    defer testing.allocator.free(want);
    @memset(want, none);
    for (index[start..], start..) |cp, pointer| {
        if (cp == 0) continue;
        if (want[cp] == none or std.mem.findScalar(u21, last, cp) != null) want[cp] = @intCast(pointer);
    }
    for (want, 0..) |pointer, cp| {
        if ((table.encode(@intCast(cp)) orelse none) == pointer) continue;
        std.debug.print("U+{X}\n", .{cp});
        try testing.expectEqual(if (pointer == none) null else pointer, table.encode(@intCast(cp)));
    }
}

test "jis0208" {
    const index = try parse("index-jis0208.txt");
    try checkDecode(jis0208, &index);
    try checkEncode(jis0208, &index, 0, &.{});
}

test "jis0212" {
    try checkDecode(jis0212, &try parse("index-jis0212.txt"));
}

test "iso_2022_jp_katakana" {
    try checkDecode(iso_2022_jp_katakana, &try parse("index-iso-2022-jp-katakana.txt"));
}

test "gb18030" {
    const index = try parse("index-gb18030.txt");
    try checkDecode(gb18030, &index);
    try checkEncode(gb18030, &index, 0, &.{});
}

test "big5" {
    const index = try parse("index-big5.txt");
    try checkDecode(big5, &index);
    // "Let index be index Big5 excluding all entries whose pointer is less
    // than (0xA1 - 0x81) x 157", and six code points take their last.
    const last = [_]u21{ 0x2550, 0x255E, 0x2561, 0x256A, 0x5341, 0x5345 };
    try checkEncode(big5, &index, (0xA1 - 0x81) * 157, &last);
}

test "euc_kr" {
    const index = try parse("index-euc-kr.txt");
    try checkDecode(euc_kr, &index);
    try checkEncode(euc_kr, &index, 0, &.{});
}
