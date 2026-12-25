//! Reference decoders and encoders for every encoding in the WHATWG Encoding
//! Standard (https://encoding.spec.whatwg.org/), transcribed from its text of
//! 21 December 2026, to compare the codecs in `src/` with. They share nothing
//! with `src/` but the `Encoding` enum. ibm437 and ibm850, which the standard
//! lacks, are single-byte encodings over Unicode's tables.
//!
//! The steps are in the standard's order. Where its handler stores a byte,
//! returns continue, and runs again on the next item, these functions read the
//! next item in place; only ISO-2022-JP has state that outlives a sequence.

const std = @import("std");
const Allocator = std.mem.Allocator;

const Encoding = @import("encoding").Encoding;
const vendor = @import("vendor");

/// A code point the decoder returned, or null for an error, and the input
/// offset after it. Restored bytes do not count as read.
pub const Event = struct { cp: ?u21, read: usize };

/// A code point the encoder reported, the scalars read by then, that one
/// included, and the output's length at the time.
pub const Unmappable = struct { cp: u21, read: usize, written: usize };

pub const Mode = enum { html, fatal };

pub const Reference = struct {
    arena: std.heap.ArenaAllocator,
    single_byte: std.EnumMap(Encoding, Index),
    /// Its pointers are "index Big5 pointer".
    big5: Index,
    euc_kr: Index,
    gb18030: Index,
    gb18030_ranges: []const Entry,
    jis0208: Index,
    jis0212: Index,
    iso_2022_jp_katakana: Index,
    /// "Index Shift_JIS pointer".
    shift_jis_pointers: Pointers,
    repertoires: std.EnumArray(Encoding, []const u21),

    pub fn init(gpa: Allocator) !Reference {
        var arena: std.heap.ArenaAllocator = .init(gpa);
        errdefer arena.deinit();
        const a = arena.allocator();

        var single_byte: std.EnumMap(Encoding, Index) = .{};
        inline for (single_byte_encodings) |enc| {
            single_byte.put(enc, try .init(a, try parse(a, vendor.embed(comptime indexFile(enc)), 0)));
        }
        single_byte.put(.ibm437, try .init(a, try parse(a, vendor.embed("unicode/CP437.TXT"), 0x80)));
        single_byte.put(.ibm850, try .init(a, try parse(a, vendor.embed("unicode/CP850.TXT"), 0x80)));

        const big5_entries = try parse(a, vendor.embed("whatwg-encoding/index-big5.txt"), 0);
        var big5: Index = try .init(a, big5_entries);
        big5.pointers = try firstPointers(a, big5_entries, 0, (0xA1 - 0x81) * 157);
        for (big5_entries) |entry| switch (entry.code_point) {
            // Their last pointers.
            0x2550, 0x255E, 0x2561, 0x256A, 0x5341, 0x5345 => try big5.pointers.put(a, entry.code_point, entry.pointer),
            else => {},
        };
        const jis0208_entries = try parse(a, vendor.embed("whatwg-encoding/index-jis0208.txt"), 0);
        const katakana = vendor.embed("whatwg-encoding/index-iso-2022-jp-katakana.txt");
        var r: Reference = .{
            .arena = undefined,
            .single_byte = single_byte,
            .big5 = big5,
            .euc_kr = try .init(a, try parse(a, vendor.embed("whatwg-encoding/index-euc-kr.txt"), 0)),
            .gb18030 = try .init(a, try parse(a, vendor.embed("whatwg-encoding/index-gb18030.txt"), 0)),
            .gb18030_ranges = try parse(a, vendor.embed("whatwg-encoding/index-gb18030-ranges.txt"), 0),
            .jis0208 = try .init(a, jis0208_entries),
            .jis0212 = try .init(a, try parse(a, vendor.embed("whatwg-encoding/index-jis0212.txt"), 0)),
            .iso_2022_jp_katakana = try .init(a, try parse(a, katakana, 0)),
            .shift_jis_pointers = try firstPointers(a, jis0208_entries, 8272, 8836),
            .repertoires = .initFill(&.{}),
        };
        var single_bytes = r.single_byte.iterator();
        while (single_bytes.next()) |kv| r.repertoires.set(kv.key, try sortedCodePoints(a, &.{kv.value}));
        r.repertoires.set(.big5, try sortedCodePoints(a, &.{&r.big5}));
        r.repertoires.set(.euc_kr, try sortedCodePoints(a, &.{&r.euc_kr}));
        r.repertoires.set(.gb18030, try sortedCodePoints(a, &.{&r.gb18030}));
        r.repertoires.set(.gbk, r.repertoires.get(.gb18030));
        r.repertoires.set(.euc_jp, try sortedCodePoints(a, &.{ &r.jis0208, &r.jis0212 }));
        r.repertoires.set(.iso_2022_jp, try sortedCodePoints(a, &.{ &r.jis0208, &r.iso_2022_jp_katakana }));
        r.repertoires.set(.shift_jis, try sortedCodePoints(a, &.{&r.jis0208}));
        const private = try a.alloc(u21, 0x80);
        for (private, 0xF780..) |*cp, value| cp.* = @intCast(value);
        r.repertoires.set(.x_user_defined, private);
        r.arena = arena;
        return r;
    }

    pub fn deinit(r: *Reference) void {
        r.arena.deinit();
        r.* = undefined;
    }

    /// The non-ASCII code points `enc` decodes to, ascending, for generating
    /// text: empty for UTF-8 and UTF-16, and without index gb18030 ranges, over a
    /// million code points. The encoder cannot write some of them, such as
    /// those only in index jis0212.
    pub fn repertoire(r: *const Reference, enc: Encoding) []const u21 {
        return r.repertoires.get(enc);
    }

    /// Appends what the standard's decoder for `enc` returns over the whole of
    /// `src`, with no BOM handling, going on after each error. The replacement
    /// decoder finishes after its one error, with the rest of `src` unread.
    pub fn decode(
        r: *const Reference,
        gpa: Allocator,
        enc: Encoding,
        src: []const u8,
        events: *std.ArrayList(Event),
    ) !void {
        var queue: Bytes = .{ .items = src };
        if (enc == .iso_2022_jp) return r.decodeIso2022Jp(gpa, &queue, events);
        while (queue.read()) |byte| {
            const cp: ?u21 = switch (enc) {
                .utf_8 => decodeUtf8(&queue, byte),
                .gbk, .gb18030 => r.decodeGb18030(&queue, byte),
                .big5 => try r.decodeBig5(gpa, &queue, byte, events),
                .euc_jp => r.decodeEucJp(&queue, byte),
                .iso_2022_jp => unreachable,
                .shift_jis => r.decodeShiftJis(&queue, byte),
                .euc_kr => r.decodeEucKr(&queue, byte),
                .replacement => null,
                .utf_16be => decodeUtf16(&queue, byte, .big),
                .utf_16le => decodeUtf16(&queue, byte, .little),
                .x_user_defined => if (isAscii(byte)) byte else 0xF780 + @as(u21, byte) - 0x80,
                else => if (isAscii(byte)) byte else r.single_byte.getPtrConst(enc).?.codePoint(byte - 0x80),
            };
            try events.append(gpa, .{ .cp = cp, .read = queue.position });
            if (enc == .replacement) return;
        }
    }

    /// Appends what the standard's encoder for `enc`'s output encoding returns
    /// over `scalars`, through end-of-queue. An error writes a numeric
    /// character reference in html mode; in fatal mode it goes to `errors`, and
    /// the encoder goes on.
    pub fn encode(
        r: *const Reference,
        gpa: Allocator,
        enc: Encoding,
        scalars: []const u21,
        mode: Mode,
        bytes: *std.ArrayList(u8),
        errors: *std.ArrayList(Unmappable),
    ) !void {
        var state: Iso2022JpState = .ascii;
        var queue: Queue(u21) = .{ .items = scalars };
        while (queue.read()) |cp| {
            std.debug.assert(cp <= 0x10FFFF);
            std.debug.assert(!inRange(cp, 0xD800, 0xDFFF));
            const result: Encoded = if (enc == .iso_2022_jp)
                r.encodeIso2022Jp(&state, &queue, cp)
            else if (isAscii(cp)) .init(&.{cp}) else switch (enc) {
                .utf_8, .replacement, .utf_16be, .utf_16le => encodeUtf8(cp),
                .gbk => r.encodeGb18030(cp, true),
                .gb18030 => r.encodeGb18030(cp, false),
                .big5 => r.encodeBig5(cp),
                .euc_jp => r.encodeEucJp(cp),
                .iso_2022_jp => unreachable,
                .shift_jis => r.encodeShiftJis(cp),
                .euc_kr => r.encodeEucKr(cp),
                .x_user_defined => if (inRange(cp, 0xF780, 0xF7FF)) .init(&.{cp - 0xF780 + 0x80}) else .{ .err = cp },
                else => encodeSingleByte(r.single_byte.getPtrConst(enc).?, cp),
            };
            switch (result) {
                .bytes => |b| try bytes.appendSlice(gpa, b.buffer[0..b.len]),
                .err => |code_point| switch (mode) {
                    .html => try bytes.print(gpa, "&#{d};", .{code_point}),
                    .fatal => {
                        const written = bytes.items.len;
                        try errors.append(gpa, .{ .cp = code_point, .read = queue.position, .written = written });
                    },
                },
            }
        }
        if (state != .ascii) try bytes.appendSlice(gpa, &.{ 0x1B, 0x28, 0x42 });
    }

    // Decoders. Each takes the first byte of a sequence, and returns null for
    // an error.

    fn decodeGb18030(r: *const Reference, queue: *Bytes, first: u8) ?u21 {
        if (isAscii(first)) return first;
        if (first == 0x80) return 0x20AC;
        if (!inRange(first, 0x81, 0xFE)) return null;
        const second = queue.read() orelse return null;
        if (inRange(second, 0x30, 0x39)) {
            const third = queue.read() orelse return null;
            if (!inRange(third, 0x81, 0xFE)) return queue.restore(2);
            const fourth = queue.read() orelse return null;
            if (!inRange(fourth, 0x30, 0x39)) return queue.restore(3);
            return rangesCodePoint(r.gb18030_ranges, (@as(u32, first) - 0x81) * (10 * 126 * 10) +
                (@as(u32, second) - 0x30) * (10 * 126) + (@as(u32, third) - 0x81) * 10 + fourth - 0x30);
        }
        const offset: u32 = if (second < 0x7F) 0x40 else 0x41;
        const pointer = if (inRange(second, 0x40, 0x7E) or inRange(second, 0x80, 0xFE))
            (@as(u32, first) - 0x81) * 190 + (second - offset)
        else
            null;
        return r.gb18030.codePoint(pointer) orelse queue.restoreAscii(second);
    }

    fn decodeBig5(
        r: *const Reference,
        gpa: Allocator,
        queue: *Bytes,
        leading: u8,
        events: *std.ArrayList(Event),
    ) !?u21 {
        if (isAscii(leading)) return leading;
        if (!inRange(leading, 0x81, 0xFE)) return null;
        const byte = queue.read() orelse return null;
        const offset: u32 = if (byte < 0x7F) 0x40 else 0x62;
        const pointer = if (inRange(byte, 0x40, 0x7E) or inRange(byte, 0xA1, 0xFE))
            (@as(u32, leading) - 0x81) * 157 + (byte - offset)
        else
            null;
        const two: [2]u21 = switch (pointer orelse 0) {
            1133 => .{ 0x00CA, 0x0304 },
            1135 => .{ 0x00CA, 0x030C },
            1164 => .{ 0x00EA, 0x0304 },
            1166 => .{ 0x00EA, 0x030C },
            else => return r.big5.codePoint(pointer) orelse queue.restoreAscii(byte),
        };
        try events.append(gpa, .{ .cp = two[0], .read = queue.position });
        return two[1];
    }

    fn decodeEucJp(r: *const Reference, queue: *Bytes, first: u8) ?u21 {
        if (isAscii(first)) return first;
        if (first != 0x8E and first != 0x8F and !inRange(first, 0xA1, 0xFE)) return null;
        var leading = first;
        var byte = queue.read() orelse return null;
        if (leading == 0x8E and inRange(byte, 0xA1, 0xDF)) return 0xFF61 - 0xA1 + @as(u21, byte);
        const jis0212 = leading == 0x8F and inRange(byte, 0xA1, 0xFE);
        if (jis0212) {
            leading = byte;
            byte = queue.read() orelse return null;
        }
        const index = if (jis0212) &r.jis0212 else &r.jis0208;
        const pointer = if (inRange(leading, 0xA1, 0xFE) and inRange(byte, 0xA1, 0xFE))
            (@as(u32, leading) - 0xA1) * 94 + byte - 0xA1
        else
            null;
        return index.codePoint(pointer) orelse queue.restoreAscii(byte);
    }

    fn decodeShiftJis(r: *const Reference, queue: *Bytes, leading: u8) ?u21 {
        if (isAscii(leading) or leading == 0x80) return leading;
        if (inRange(leading, 0xA1, 0xDF)) return 0xFF61 - 0xA1 + @as(u21, leading);
        if (!inRange(leading, 0x81, 0x9F) and !inRange(leading, 0xE0, 0xFC)) return null;
        const byte = queue.read() orelse return null;
        const offset: u32 = if (byte < 0x7F) 0x40 else 0x41;
        const leading_offset: u32 = if (leading < 0xA0) 0x81 else 0xC1;
        const pointer = if (inRange(byte, 0x40, 0x7E) or inRange(byte, 0x80, 0xFC))
            (leading - leading_offset) * 188 + byte - offset
        else
            null;
        if (pointer) |p| if (inRange(p, 8836, 10715)) return @intCast(0xE000 - 8836 + p);
        return r.jis0208.codePoint(pointer) orelse queue.restoreAscii(byte);
    }

    fn decodeEucKr(r: *const Reference, queue: *Bytes, leading: u8) ?u21 {
        if (isAscii(leading)) return leading;
        if (!inRange(leading, 0x81, 0xFE)) return null;
        const byte = queue.read() orelse return null;
        const pointer = if (inRange(byte, 0x41, 0xFE)) (@as(u32, leading) - 0x81) * 190 + (byte - 0x41) else null;
        return r.euc_kr.codePoint(pointer) orelse queue.restoreAscii(byte);
    }

    fn decodeIso2022Jp(r: *const Reference, gpa: Allocator, queue: *Bytes, events: *std.ArrayList(Event)) !void {
        const State = enum { ascii, roman, katakana, leading_byte, trailing_byte, escape_start, escape };
        var state: State = .ascii;
        var output_state: State = .ascii;
        var leading: u8 = 0;
        var output = false;
        while (true) {
            const item = queue.read();
            const result: ?u21 = result: switch (state) {
                .ascii, .roman, .katakana, .leading_byte => {
                    const byte = item orelse return;
                    if (byte == 0x1B) {
                        state = .escape_start;
                        continue;
                    }
                    output = false;
                    if (state == .roman and byte == 0x5C) break :result 0x00A5;
                    if (state == .roman and byte == 0x7E) break :result 0x203E;
                    if (state == .ascii or state == .roman)
                        break :result if (isAscii(byte) and byte != 0x0E and byte != 0x0F) byte else null;
                    if (state == .katakana)
                        break :result if (inRange(byte, 0x21, 0x5F)) 0xFF61 - 0x21 + @as(u21, byte) else null;
                    if (!inRange(byte, 0x21, 0x7E)) break :result null;
                    leading = byte;
                    state = .trailing_byte;
                    continue;
                },
                .trailing_byte => {
                    state = if (item == 0x1B) .escape_start else .leading_byte;
                    const byte = item orelse break :result null;
                    if (!inRange(byte, 0x21, 0x7E)) break :result null;
                    break :result r.jis0208.codePoint((@as(u32, leading) - 0x21) * 94 + byte - 0x21);
                },
                .escape_start => {
                    if (item == 0x24 or item == 0x28) {
                        leading = item.?;
                        state = .escape;
                        continue;
                    }
                    if (item != null) _ = queue.restore(1);
                    output = false;
                    state = output_state;
                    break :result null;
                },
                .escape => {
                    var new: ?State = null;
                    if (leading == 0x28 and item == 0x42) new = .ascii;
                    if (leading == 0x28 and item == 0x4A) new = .roman;
                    if (leading == 0x28 and item == 0x49) new = .katakana;
                    if (leading == 0x24 and (item == 0x40 or item == 0x42)) new = .leading_byte;
                    if (new) |s| {
                        state = s;
                        output_state = s;
                        defer output = true;
                        if (output) break :result null else continue;
                    }
                    _ = queue.restore(if (item == null) 1 else 2);
                    output = false;
                    state = output_state;
                    break :result null;
                },
            };
            try events.append(gpa, .{ .cp = result, .read = queue.position });
        }
    }

    // Encoders. All but ISO-2022-JP's take a code point that is not ASCII.

    fn encodeGb18030(r: *const Reference, cp: u21, is_gbk: bool) Encoded {
        if (cp == 0xE5E5) return .{ .err = cp };
        if (is_gbk and cp == 0x20AC) return .init(&.{0x80});
        for (gb18030_encoder_table) |row| if (row[0] == cp) return .init(&.{ row[1] >> 8, row[1] & 0xFF });
        if (r.gb18030.pointers.get(cp)) |pointer| {
            const trailing = pointer % 190;
            const offset: u32 = if (trailing < 0x3F) 0x40 else 0x41;
            return .init(&.{ pointer / 190 + 0x81, trailing + offset });
        }
        if (is_gbk) return .{ .err = cp };
        var pointer = rangesPointer(r.gb18030_ranges, cp);
        const byte1 = pointer / (10 * 126 * 10);
        pointer %= 10 * 126 * 10;
        const byte2 = pointer / (10 * 126);
        pointer %= 10 * 126;
        return .init(&.{ byte1 + 0x81, byte2 + 0x30, pointer / 10 + 0x81, pointer % 10 + 0x30 });
    }

    fn encodeBig5(r: *const Reference, cp: u21) Encoded {
        const pointer = r.big5.pointers.get(cp) orelse return .{ .err = cp };
        const trailing = pointer % 157;
        const offset: u32 = if (trailing < 0x3F) 0x40 else 0x62;
        return .init(&.{ pointer / 157 + 0x81, trailing + offset });
    }

    fn encodeEucJp(r: *const Reference, item: u21) Encoded {
        if (item == 0x00A5) return .init(&.{0x5C});
        if (item == 0x203E) return .init(&.{0x7E});
        if (inRange(item, 0xFF61, 0xFF9F)) return .init(&.{ 0x8E, item - 0xFF61 + 0xA1 });
        const cp = if (item == 0x2212) 0xFF0D else item;
        const pointer = r.jis0208.pointers.get(cp) orelse return .{ .err = cp };
        return .init(&.{ pointer / 94 + 0xA1, pointer % 94 + 0xA1 });
    }

    const Iso2022JpState = enum { ascii, roman, jis0208 };

    fn encodeIso2022Jp(r: *const Reference, state: *Iso2022JpState, queue: *Queue(u21), item: u21) Encoded {
        if (state.* != .jis0208 and (item == 0x0E or item == 0x0F or item == 0x1B)) return .{ .err = 0xFFFD };
        if (state.* == .ascii and isAscii(item)) return .init(&.{item});
        if (state.* == .roman) {
            if (isAscii(item) and item != 0x5C and item != 0x7E) return .init(&.{item});
            if (item == 0x00A5) return .init(&.{0x5C});
            if (item == 0x203E) return .init(&.{0x7E});
        }
        // Each of these three restores the item and changes the state.
        const to_ascii: Encoded = .init(&.{ 0x1B, 0x28, 0x42 });
        const to_roman: Encoded = .init(&.{ 0x1B, 0x28, 0x4A });
        const to_jis0208: Encoded = .init(&.{ 0x1B, 0x24, 0x42 });
        if (isAscii(item)) {
            _ = queue.restore(1);
            state.* = .ascii;
            return to_ascii;
        }
        if (item == 0x00A5 or item == 0x203E) {
            _ = queue.restore(1);
            state.* = .roman;
            return to_roman;
        }
        // The standard restores the code point these two steps set; restoring
        // the original instead only runs them again.
        var cp = if (item == 0x2212) 0xFF0D else item;
        if (inRange(cp, 0xFF61, 0xFF9F)) cp = r.iso_2022_jp_katakana.codePoint(cp - 0xFF61).?;
        const pointer = r.jis0208.pointers.get(cp) orelse {
            if (state.* != .jis0208) return .{ .err = cp };
            _ = queue.restore(1);
            state.* = .ascii;
            return to_ascii;
        };
        if (state.* != .jis0208) {
            _ = queue.restore(1);
            state.* = .jis0208;
            return to_jis0208;
        }
        return .init(&.{ pointer / 94 + 0x21, pointer % 94 + 0x21 });
    }

    fn encodeShiftJis(r: *const Reference, item: u21) Encoded {
        if (item == 0x80) return .init(&.{item});
        if (item == 0x00A5) return .init(&.{0x5C});
        if (item == 0x203E) return .init(&.{0x7E});
        if (inRange(item, 0xFF61, 0xFF9F)) return .init(&.{item - 0xFF61 + 0xA1});
        const cp = if (item == 0x2212) 0xFF0D else item;
        const pointer = r.shift_jis_pointers.get(cp) orelse return .{ .err = cp };
        const leading = pointer / 188;
        const leading_offset: u32 = if (leading < 0x1F) 0x81 else 0xC1;
        const trailing = pointer % 188;
        const offset: u32 = if (trailing < 0x3F) 0x40 else 0x41;
        return .init(&.{ leading + leading_offset, trailing + offset });
    }

    fn encodeEucKr(r: *const Reference, cp: u21) Encoded {
        const pointer = r.euc_kr.pointers.get(cp) orelse return .{ .err = cp };
        return .init(&.{ pointer / 190 + 0x81, pointer % 190 + 0x41 });
    }
};

fn decodeUtf8(queue: *Bytes, first: u8) ?u21 {
    var lower_boundary: u8 = 0x80;
    var upper_boundary: u8 = 0xBF;
    const bytes_needed: u8, var cp: u21 = switch (first) {
        0x00...0x7F => return first,
        0xC2...0xDF => .{ 1, first & 0x1F },
        0xE0...0xEF => .{ 2, first & 0xF },
        0xF0...0xF4 => .{ 3, first & 0x7 },
        else => return null,
    };
    if (first == 0xE0) lower_boundary = 0xA0;
    if (first == 0xED) upper_boundary = 0x9F;
    if (first == 0xF0) lower_boundary = 0x90;
    if (first == 0xF4) upper_boundary = 0x8F;
    for (0..bytes_needed) |_| {
        const byte = queue.read() orelse return null;
        if (!inRange(byte, lower_boundary, upper_boundary)) return queue.restore(1);
        lower_boundary = 0x80;
        upper_boundary = 0xBF;
        cp = (cp << 6) | (byte & 0x3F);
    }
    return cp;
}

fn encodeSingleByte(index: *const Index, cp: u21) Encoded {
    const pointer = index.pointers.get(cp) orelse return .{ .err = cp };
    return .init(&.{pointer + 0x80});
}

fn encodeUtf8(cp: u21) Encoded {
    return switch (cp) {
        0...0x7FF => .init(&.{ (cp >> 6) + 0xC0, 0x80 | (cp & 0x3F) }),
        0x800...0xFFFF => .init(&.{ (cp >> 12) + 0xE0, 0x80 | (cp >> 6 & 0x3F), 0x80 | (cp & 0x3F) }),
        else => .init(&.{
            (cp >> 18) + 0xF0,
            0x80 | (cp >> 12 & 0x3F),
            0x80 | (cp >> 6 & 0x3F),
            0x80 | (cp & 0x3F),
        }),
    };
}

fn decodeUtf16(queue: *Bytes, first: u8, endian: std.lang.Endian) ?u21 {
    const code_unit = std.mem.readInt(u16, &.{ first, queue.read() orelse return null }, endian);
    if (inRange(code_unit, 0xD800, 0xDBFF)) {
        const byte1 = queue.read() orelse return null;
        const byte2 = queue.read() orelse return null;
        const trailing = std.mem.readInt(u16, &.{ byte1, byte2 }, endian);
        if (!inRange(trailing, 0xDC00, 0xDFFF)) return queue.restore(2);
        return 0x10000 + (@as(u21, code_unit - 0xD800) << 10) + (trailing - 0xDC00);
    }
    return if (inRange(code_unit, 0xDC00, 0xDFFF)) null else code_unit;
}

const gb18030_encoder_table = [_][2]u32{
    .{ 0xE78D, 0xA6D9 }, .{ 0xE78E, 0xA6DA }, .{ 0xE78F, 0xA6DB }, .{ 0xE790, 0xA6DC },
    .{ 0xE791, 0xA6DD }, .{ 0xE792, 0xA6DE }, .{ 0xE793, 0xA6DF }, .{ 0xE794, 0xA6EC },
    .{ 0xE795, 0xA6ED }, .{ 0xE796, 0xA6F3 }, .{ 0xE81E, 0xFE59 }, .{ 0xE826, 0xFE61 },
    .{ 0xE82B, 0xFE66 }, .{ 0xE82C, 0xFE67 }, .{ 0xE832, 0xFE6D }, .{ 0xE843, 0xFE7E },
    .{ 0xE854, 0xFE90 }, .{ 0xE864, 0xFEA0 },
};

/// Bytes the encoder returned, or an error with a code point.
const Encoded = union(enum) {
    bytes: struct { buffer: [4]u8, len: usize },
    err: u21,

    fn init(values: []const u32) Encoded {
        var buffer: [4]u8 = undefined;
        for (values, buffer[0..values.len]) |value, *byte| byte.* = @intCast(value);
        return .{ .bytes = .{ .buffer = buffer, .len = values.len } };
    }
};

/// An I/O queue in immediate mode; null is end-of-queue.
fn Queue(comptime Item: type) type {
    return struct {
        const Self = @This();

        items: []const Item,
        position: usize = 0,

        fn read(queue: *Self) ?Item {
            if (queue.position == queue.items.len) return null;
            defer queue.position += 1;
            return queue.items[queue.position];
        }

        /// Restores the last `count` items read. Returns the error (null) that
        /// follows a restore in every decoder.
        fn restore(queue: *Self, count: usize) ?u21 {
            queue.position -= count;
            return null;
        }

        /// "If byte is an ASCII byte, then restore byte to ioQueue. Return
        /// error."
        fn restoreAscii(queue: *Self, byte: u8) ?u21 {
            return if (isAscii(byte)) queue.restore(1) else null;
        }
    };
}

const Bytes = Queue(u8);

const Entry = struct { pointer: u32, code_point: u21 };
const Pointers = std.AutoHashMapUnmanaged(u21, u32);

const Index = struct {
    code_points: []const ?u21,
    /// "Index pointer".
    pointers: Pointers,

    fn init(arena: Allocator, entries: []const Entry) !Index {
        const code_points = try arena.alloc(?u21, entries[entries.len - 1].pointer + 1);
        @memset(code_points, null);
        for (entries) |entry| code_points[entry.pointer] = entry.code_point;
        return .{ .code_points = code_points, .pointers = try firstPointers(arena, entries, 0, 0) };
    }

    /// "Index code point"; a null pointer has a null code point.
    fn codePoint(index: *const Index, pointer: ?u32) ?u21 {
        const p = pointer orelse return null;
        return if (p < index.code_points.len) index.code_points[p] else null;
    }
};

fn sortedCodePoints(arena: Allocator, indexes: []const *const Index) ![]const u21 {
    var all: std.ArrayList(u21) = .empty;
    for (indexes) |index| for (index.code_points) |code_point| {
        if (code_point) |cp| if (!isAscii(cp)) try all.append(arena, cp);
    };
    std.mem.sort(u21, all.items, {}, std.sort.asc(u21));
    var len: usize = 0;
    for (all.items) |cp| {
        if (len > 0 and all.items[len - 1] == cp) continue;
        all.items[len] = cp;
        len += 1;
    }
    return all.items[0..len];
}

/// Each code point's first pointer, leaving out those from `excluded` to before
/// `excluded_end`.
fn firstPointers(arena: Allocator, entries: []const Entry, excluded: u32, excluded_end: u32) !Pointers {
    var pointers: Pointers = .empty;
    for (entries) |entry| {
        if (entry.pointer >= excluded and entry.pointer < excluded_end) continue;
        const slot = try pointers.getOrPut(arena, entry.code_point);
        if (!slot.found_existing) slot.value_ptr.* = entry.pointer;
    }
    return pointers;
}

/// The entries of an index, or of a Unicode code page, whose first column is a
/// byte in hexadecimal. Those before `first` are left out, and the pointers
/// count from it.
fn parse(arena: Allocator, text: []const u8, first: u32) ![]const Entry {
    var entries: std.ArrayList(Entry) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        // The code pages end in a line of U+001A.
        if (line.len == 0 or line[0] == '#' or line[0] == 0x1A) continue;
        var items = std.mem.splitScalar(u8, line, '\t');
        const pointer = try std.fmt.parseInt(u32, std.mem.trim(u8, items.first(), " "), 0);
        const code_point = try std.fmt.parseInt(u21, items.next().?, 0);
        if (pointer >= first) try entries.append(arena, .{ .pointer = pointer - first, .code_point = code_point });
    }
    return entries.items;
}

/// "Index gb18030 ranges code point".
fn rangesCodePoint(ranges: []const Entry, pointer: u32) ?u21 {
    if ((pointer > 39419 and pointer < 189000) or pointer > 1237575) return null;
    if (pointer == 7457) return 0xE7C7;
    const last = lastRange(ranges, .pointer, pointer);
    return @intCast(last.code_point + pointer - last.pointer);
}

/// "Index gb18030 ranges pointer".
fn rangesPointer(ranges: []const Entry, code_point: u21) u32 {
    if (code_point == 0xE7C7) return 7457;
    const last = lastRange(ranges, .code_point, code_point);
    return last.pointer + code_point - last.code_point;
}

/// The last entry whose `column` is at most `value`; both columns ascend.
fn lastRange(ranges: []const Entry, comptime column: std.meta.FieldEnum(Entry), value: u32) Entry {
    var low: usize = 0;
    var high = ranges.len;
    while (high - low > 1) {
        const middle = low + (high - low) / 2;
        if (@field(ranges[middle], @tagName(column)) <= value) low = middle else high = middle;
    }
    return ranges[low];
}

const single_byte_encodings = [_]Encoding{
    .ibm866,       .iso_8859_2,   .iso_8859_3,   .iso_8859_4,   .iso_8859_5,   .iso_8859_6,   .iso_8859_7,
    .iso_8859_8,   .iso_8859_8_i, .iso_8859_10,  .iso_8859_13,  .iso_8859_14,  .iso_8859_15,  .iso_8859_16,
    .koi8_r,       .koi8_u,       .macintosh,    .windows_874,  .windows_1250, .windows_1251, .windows_1252,
    .windows_1253, .windows_1254, .windows_1255, .windows_1256, .windows_1257, .windows_1258, .x_mac_cyrillic,
};

fn indexFile(comptime enc: Encoding) []const u8 {
    // ISO-8859-8-I shares ISO-8859-8's index.
    var name = @tagName(if (enc == .iso_8859_8_i) .iso_8859_8 else enc)[0..].*;
    std.mem.replaceScalar(u8, &name, '_', '-');
    return "whatwg-encoding/index-" ++ name ++ ".txt";
}

fn inRange(value: u32, first: u32, last: u32) bool {
    return first <= value and value <= last;
}

fn isAscii(value: u32) bool {
    return value <= 0x7F;
}
