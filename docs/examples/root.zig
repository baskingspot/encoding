//! Tests for the guide's examples.

const std = @import("std");
const testing = std.testing;

const encoding = @import("encoding");

test "decode with a label" {
    const input = "\x82\xA0"; // U+3042 in Shift_JIS.
    const enc = encoding.Encoding.forLabel("shift_jis") orelse return error.UnknownLabel;
    var decoder: encoding.Decoder = .init(enc, .{});
    var out: [4096]u8 = undefined;
    const r = decoder.decodeToUtf8(input, &out, true);
    try testing.expectEqual(encoding.DecodeStatus.input_empty, r.status);
    try testing.expectEqualStrings("\u{3042}", out[0..r.written]);
}

test "labels, names, output encodings, and byte order marks" {
    const enc = encoding.Encoding.forLabel(" latin1 ") orelse return error.UnknownLabel;
    try testing.expectEqual(encoding.Encoding.windows_1252, enc);
    try testing.expectEqualStrings("windows-1252", enc.name());
    try testing.expectEqual(encoding.Encoding.utf_8, encoding.Encoding.utf_16le.outputEncoding());
    try testing.expectEqual(encoding.Encoding.replacement, encoding.Encoding.forLabel("iso-2022-kr").?);
    try testing.expectEqual(@as(?encoding.Encoding, null), encoding.Encoding.forLabel("ibm437"));
    try testing.expectEqualStrings("IBM437", encoding.Encoding.ibm437.name());

    const bom = encoding.Encoding.forBom("\xEF\xBB\xBFrest").?;
    try testing.expectEqual(encoding.Encoding.utf_8, bom.encoding);
    try testing.expectEqual(@as(u2, 3), bom.len);
    try testing.expectEqual(@as(?encoding.Encoding.Bom, null), encoding.Encoding.forBom("\xEF\xBB"));
}

test "decode a stream" {
    const input = "a\x82\xA0b";
    const enc = encoding.Encoding.forLabel("shift_jis") orelse return error.UnknownLabel;
    var decoder: encoding.Decoder = .init(enc, .{});
    var out: [4096]u8 = undefined;
    var sink: [4096]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&sink);
    var rest: []const u8 = input;
    while (true) {
        const r = decoder.decodeToUtf8(rest, &out, true);
        try writer.writeAll(out[0..r.written]);
        rest = rest[r.read..];
        switch (r.status) {
            .input_empty => break,
            .output_full => {},
            .malformed => break,
        }
    }
    try testing.expectEqualStrings("a\u{3042}b", writer.buffered());
}

test "a character split across calls decodes whole" {
    const enc = encoding.Encoding.shift_jis;
    var decoder: encoding.Decoder = .init(enc, .{});
    var out: [8]u8 = undefined;
    const a = decoder.decodeToUtf8("a\x82", &out, false);
    try testing.expectEqual(encoding.DecodeStatus.input_empty, a.status);
    const b = decoder.decodeToUtf8("\xA0b", &out[a.written..], true);
    try testing.expectEqualStrings("a\u{3042}b", out[0 .. a.written + b.written]);
}

test "any split gives the same decode" {
    const input = "\xEF\xBB\xBF\xE2\x82\xAC";
    var whole: encoding.Decoder = .init(.windows_1252, .{});
    var whole_out: [16]u8 = undefined;
    const want = whole.decodeToUtf8(input, &whole_out, true);
    for (0..input.len + 1) |cut| {
        var decoder: encoding.Decoder = .init(.windows_1252, .{});
        var out: [16]u8 = undefined;
        const first = decoder.decodeToUtf8(input[0..cut], &out, false);
        const second = decoder.decodeToUtf8(input[cut..], &out[first.written..], true);
        try testing.expectEqualStrings(whole_out[0..want.written], out[0 .. first.written + second.written]);
        try testing.expectEqual(encoding.Encoding.utf_8, decoder.encoding);
    }
}

test "decode one encoding with DecoderFor" {
    const Windows1252 = encoding.DecoderFor(&.{.windows_1252});
    var decoder: Windows1252 = .init(.windows_1252, .{ .bom = .remove });
    var out: [8]u8 = undefined;
    const r = decoder.decodeToUtf8("\x80", &out, true);
    try testing.expectEqual(encoding.DecodeStatus.input_empty, r.status);
    try testing.expectEqualStrings("\u{20AC}", out[0..r.written]);
    const max = comptime Windows1252.init(.windows_1252, .{ .bom = .keep }).maxUtf8Len(1).?;
    try testing.expect(max >= 3);
}

test "byte order mark options" {
    const input = "\xEF\xBB\xBF\xE2\x82\xAC";
    var buf: [16]u8 = undefined;

    var sniff: encoding.Decoder = .init(.windows_1252, .{});
    const a = sniff.decodeToUtf8(input, &buf, true);
    try testing.expectEqual(encoding.Encoding.utf_8, sniff.encoding);
    try testing.expectEqualStrings("\u{20AC}", buf[0..a.written]);

    var remove: encoding.Decoder = .init(.utf_8, .{ .bom = .remove });
    const b = remove.decodeToUtf8("\xEF\xBB\xBFx", &buf, true);
    try testing.expectEqualStrings("x", buf[0..b.written]);

    var keep: encoding.Decoder = .init(.utf_8, .{ .bom = .keep });
    const c = keep.decodeToUtf8("\xEF\xBB\xBFx", &buf, true);
    try testing.expectEqualStrings("\u{FEFF}x", buf[0..c.written]);
}

test "fatal decode reports malformed position" {
    var decoder: encoding.Decoder = .init(.utf_8, .{ .mode = .fatal, .bom = .keep });
    var out: [8]u8 = undefined;
    const r = decoder.decodeToUtf8("ok\xFFno", &out, true);
    try testing.expectEqual(encoding.DecodeStatus.malformed, r.status);
    try testing.expectEqual(@as(usize, 2), r.written);
    try testing.expectEqual(@as(usize, 3), r.read);
    try testing.expectEqualStrings("ok", out[0..r.written]);
}

test "encode to Shift_JIS" {
    const text = "\u{65E5}\u{672C}\u{8A9E}";
    var encoder: encoding.Encoder = .init(.shift_jis, .{});
    var buf: [64]u8 = undefined;
    const r = encoder.encodeFromUtf8(text, &buf, true);
    try testing.expectEqual(encoding.EncodeStatus.input_empty, r.status);
    try testing.expectEqualSlices(u8, &.{ 0x93, 0xFA, 0x96, 0x7B, 0x8C, 0xEA }, buf[0..r.written]);
}

test "encode with numeric character references" {
    var encoder: encoding.Encoder = .init(.iso_8859_2, .{});
    var buf: [16]u8 = undefined;
    const r = encoder.encodeFromUtf8("a\u{20AC}b", &buf, true);
    try testing.expectEqual(encoding.EncodeStatus.input_empty, r.status);
    try testing.expectEqualStrings("a&#8364;b", buf[0..r.written]);
}

test "encode one encoding with EncoderFor" {
    const Sjis = encoding.EncoderFor(&.{.shift_jis});
    var encoder: Sjis = .init(.shift_jis, .{});
    var buf: [16]u8 = undefined;
    const r = encoder.encodeFromUtf8("\u{3042}", &buf, true);
    try testing.expectEqual(encoding.EncodeStatus.input_empty, r.status);
    try testing.expectEqualStrings("\x82\xA0", buf[0..r.written]);
}

test "fatal encode reports the unmappable character" {
    var encoder: encoding.Encoder = .init(.iso_8859_2, .{ .mode = .fatal });
    var out: [16]u8 = undefined;
    const r = encoder.encodeFromUtf16(&.{ 'a', 0x20AC, 'b' }, &out, true);
    try testing.expectEqual(encoding.EncodeStatus.unmappable, r.status);
    try testing.expectEqualStrings("a", out[0..r.written]);
    try testing.expectEqual(@as(u21, 0x20AC), r.unmappable);
    try testing.expectEqual(@as(usize, 2), r.read);
}

test "convert whole buffers" {
    var buf: [32]u8 = undefined;

    const decoded = try encoding.decodeToUtf8(encoding.Decoder, .windows_1252, "\x80", &buf, .{});
    try testing.expectEqualStrings("\u{20AC}", decoded.text);
    try testing.expectEqual(encoding.Encoding.windows_1252, decoded.encoding);
    try testing.expectEqual(@as(?usize, null), decoded.malformed);

    const encoded = try encoding.encodeFromUtf8(encoding.Encoder, .iso_8859_2, "a\u{20AC}b", &buf, .{});
    try testing.expectEqualStrings("a&#8364;b", encoded.bytes);
    try testing.expectEqual(@as(?encoding.Encoded.Unmappable, null), encoded.unmappable);

    var utf16: [8]u16 = undefined;
    const fatal = try encoding.decodeToUtf16(encoding.Decoder, .shift_jis, "ab\x81 c", &utf16, .{ .mode = .fatal });
    try testing.expectEqualSlices(u16, &.{ 'a', 'b' }, fatal.text);
    try testing.expectEqual(@as(?usize, 3), fatal.malformed);

    const unmappable = try encoding.encodeFromUtf16(
        encoding.Encoder,
        .iso_8859_2,
        &.{ 'a', 0x20AC, 'b' },
        &buf,
        .{ .mode = .fatal },
    );
    try testing.expectEqualStrings("a", unmappable.bytes);
    try testing.expectEqual(encoding.Encoded.Unmappable{ .code_point = 0x20AC, .end = 2 }, unmappable.unmappable.?);

    try testing.expectError(
        error.NoSpaceLeft,
        encoding.decodeToUtf8(encoding.Decoder, .euc_jp, "\xA4\xA2\xA4\xA4", buf[0..5], .{ .bom = .keep }),
    );
}

test "max length functions size a call" {
    const src = "\xA4\xA2\xA4\xA4";
    const D = encoding.DecoderFor(&.{.euc_jp});
    const max = comptime D.init(.euc_jp, .{ .bom = .keep }).maxUtf8Len(src.len).?;
    var buf: [max]u8 = undefined;
    const r = try encoding.decodeToUtf8(D, .euc_jp, src, &buf, .{ .bom = .keep });
    try testing.expectEqualStrings("\u{3042}\u{3044}", r.text);

    const E = encoding.EncoderFor(&.{.iso_2022_jp});
    const jis_max = comptime E.init(.iso_2022_jp, .{}).maxLenFromUtf8(3).?;
    var jis: [jis_max]u8 = undefined;
    const e = try encoding.encodeFromUtf8(E, .iso_2022_jp, "\u{3042}", &jis, .{});
    try testing.expectEqualStrings("\x1B$B$\"\x1B(B", e.bytes);
}

test "decode a reader" {
    var input: std.Io.Reader = .fixed("\x82\xA0");
    var buf: [16]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buf);
    var dr: encoding.DecodingReader(encoding.Decoder) = .init(&input, .init(.shift_jis, .{}), &.{});
    const n = try dr.interface.streamRemaining(&out);
    try testing.expectEqual(@as(usize, 3), n);
    try testing.expectEqualStrings("\u{3042}", out.buffered());
}

test "encode a writer" {
    var buf: [32]u8 = undefined;
    var out: std.Io.Writer = .fixed(&buf);
    var ew: encoding.EncodingWriter(encoding.Encoder) = .init(&out, .init(.windows_1252, .{}), &.{});
    try ew.interface.writeAll("a\u{20AC}");
    try ew.end();
    try testing.expectEqualStrings("a\x80", out.buffered());
}

test "fatal stream errors report the position" {
    var input: std.Io.Reader = .fixed("ok\xFFno");
    var buf: [8]u8 = undefined;
    var dr: encoding.DecodingReader(encoding.Decoder) = .init(&input, .init(.utf_8, .{ .mode = .fatal }), &buf);
    var out: [8]u8 = undefined;
    try testing.expectEqual(@as(usize, 2), try dr.interface.readSliceShort(out[0..2]));
    try testing.expectEqualStrings("ok", out[0..2]);
    try testing.expectError(error.ReadFailed, dr.interface.readSliceShort(&out));
    try testing.expectEqual(@as(?u64, 3), dr.malformed);

    var out_buf: [64]u8 = undefined;
    var out_writer: std.Io.Writer = .fixed(&out_buf);
    var writer_buf: [16]u8 = undefined;
    var ew: encoding.EncodingWriter(encoding.Encoder) = .init(
        &out_writer,
        .init(.windows_1252, .{ .mode = .fatal }),
        &writer_buf,
    );
    try ew.interface.writeAll("ab\u{0100}c");
    try testing.expectError(error.WriteFailed, ew.interface.flush());
    try testing.expectEqualStrings("ab", out_writer.buffered());
    try testing.expectEqual(
        encoding.EncodingWriter(encoding.Encoder).Unmappable{ .code_point = 0x100, .end = 4 },
        ew.unmappable.?,
    );
}

test "detect an encoding" {
    var detector: encoding.Detector = .init();
    detector.feed("plain ASCII");
    const best = detector.guess(.{ .tld = "jp" });
    try testing.expectEqual(encoding.Encoding.shift_jis, best.encoding);
    try testing.expect(best.confidence > 0 and best.confidence <= 1);

    var utf8_detector: encoding.Detector = .init();
    utf8_detector.feed("Съешь же ещё этих мягких французских булок");
    try testing.expectEqual(encoding.Encoding.utf_8, utf8_detector.guess(.{}).encoding);
}

test "rank guesses and exclude UTF-8" {
    var detector: encoding.Detector = .init();
    detector.feed("Съешь же ещё этих мягких французских булок");
    var out: [encoding.Detector.candidates.len]encoding.detect.Guess = undefined;
    const ranked = detector.guesses(.{ .allow_utf8 = false }, &out);
    try testing.expect(ranked.len > 0);
    for (ranked) |g| {
        try testing.expect(g.encoding != .utf_8);
        try testing.expect(g.confidence >= 0 and g.confidence <= 1);
    }

    var hinted: encoding.Detector = .init();
    hinted.feed("a");
    try testing.expectEqual(encoding.Encoding.gbk, hinted.guess(.{ .language = "zh" }).encoding);
    try testing.expectEqual(encoding.Encoding.big5, hinted.guess(.{ .language = "zh-TW" }).encoding);
}
