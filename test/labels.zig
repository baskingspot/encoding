//! `Encoding.forLabel` and `name` against the standard's label table,
//! encodings.json.

const std = @import("std");
const testing = std.testing;

const Encoding = @import("encoding").Encoding;
const vendor = @import("vendor");

test "every name and label, and what differs from one" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const Groups = []const struct {
        encodings: []const struct { name: []const u8, labels: []const []const u8 },
    };
    const groups = try std.json.parseFromSliceLeaky(Groups, arena, vendor.embed("whatwg-encoding/encodings.json"), .{
        .ignore_unknown_fields = true,
    });
    var names: std.array_hash_map.String([]const u8) = .empty;
    for (groups) |g| for (g.encodings) |e| for (e.labels) |l| try names.putNoClobber(arena, l, e.name);
    try testing.expectEqual(228, names.count());

    for (names.keys(), names.values()) |label, name| {
        const enc = Encoding.forLabel(label).?;
        try testing.expectEqualStrings(name, enc.name());
        try testing.expectEqual(enc, Encoding.forLabel(name).?);
        const padded = try std.mem.concat(arena, u8, &.{ " \t\n\x0c\r", label, "\r\n " });
        try testing.expectEqual(enc, Encoding.forLabel(try std.ascii.allocUpperString(arena, padded)).?);
        // A vertical tab and a no-break space are not ASCII whitespace.
        for ([_][]const u8{
            try std.mem.concat(arena, u8, &.{ "\x0b", label }),
            try std.mem.concat(arena, u8, &.{ label, "\u{A0}" }),
            try std.mem.concat(arena, u8, &.{ label, "x" }),
            label[0 .. label.len - 1],
            label[1..],
        }) |near| {
            const got: ?[]const u8 = if (Encoding.forLabel(near)) |e| e.name() else null;
            try testing.expectEqualDeep(names.get(near), got);
        }
    }
}
