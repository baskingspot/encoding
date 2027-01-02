//! Japanese codec benches: a kana and kanji paragraph for all three codecs,
//! extension characters for Shift_JIS, and ISO-2022-JP mail and runs.

const std = @import("std");
const Io = std.Io;

const encoding = @import("encoding");
const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

pub fn benchmarkShiftJisDecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.shift_jis, bench_input.japanese, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .shift_jis, src, &out);
}

pub fn benchmarkShiftJisDecodeUtf16(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.shift_jis, bench_input.japanese, &encoded_buf);
    var out: [bench_input.max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .shift_jis, src, &out);
}

pub fn benchmarkShiftJisEncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .shift_jis, bench_input.japanese, &out);
}

pub fn benchmarkShiftJisEncodeUtf16(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, bench_input.japanese);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf16(b, .shift_jis, text, &out);
}

// The two lists differ only at the three extension kanji.
pub fn benchmarkShiftJisEncodeUtf8CommonNames(b: *testingx.B) !void {
    const text = bench_input.repeat(
        "高橋太郎、山崎美咲、浜田健一、佐藤花子、鈴木一郎、田中直子。",
        48,
    );
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .shift_jis, text, &out);
}

pub fn benchmarkShiftJisEncodeUtf8ExtensionNames(b: *testingx.B) !void {
    const text = bench_input.repeat(
        "髙橋太郎、山﨑美咲、濵田健一、佐藤花子、鈴木一郎、田中直子。",
        48,
    );
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .shift_jis, text, &out);
}

const extension_kanji = bench_input.repeat("髙﨑濵", 480);

pub fn benchmarkShiftJisEncodeUtf8ExtensionKanji(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .shift_jis, extension_kanji, &out);
}

pub fn benchmarkShiftJisEncodeUtf16ExtensionKanji(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, extension_kanji);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf16(b, .shift_jis, text, &out);
}

pub fn benchmarkShiftJisEncodeUtf8ExtensionSymbols(b: *testingx.B) !void {
    const text = bench_input.repeat("ⅰⅱⅲⅳⅴⅵⅶⅷⅸⅹ￤＇＂", 110);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .shift_jis, text, &out);
}

pub fn benchmarkEucJpDecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.euc_jp, bench_input.japanese, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .euc_jp, src, &out);
}

pub fn benchmarkEucJpEncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .euc_jp, bench_input.japanese, &out);
}

pub fn benchmarkIso2022JpDecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.iso_2022_jp, bench_input.japanese, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .iso_2022_jp, src, &out);
}

const IsoSample = enum(u8) { mail, ascii = 'B', roman = 'J', katakana = 'I' };

// The encoder maps half-width katakana to JIS X 0208, so the single-byte
// runs use the escape sequences directly. Only the designation differs.
fn decodeIsoPage(b: *testingx.B, comptime Unit: type, sample: IsoSample) !void {
    var src: [64 * 1024]u8 = undefined;
    switch (sample) {
        .mail => {
            const text = "いつもお世話になっております。\r\n" ++
                "次回の会議は 1/15 15:00 からです。\r\n" ++
                "本社の第一会議室にお越しください。\r\n";
            var buf: [128]u8 = undefined;
            const bytes = bench_input.encoded(.iso_2022_jp, text, &buf);
            var w: Io.Writer = .fixed(&src);
            try w.splatBytesAll(bytes, src.len / bytes.len);
            if (w.end != src.len) return error.ShortInput;
        },
        .ascii, .roman, .katakana => {
            @memset(&src, 'A');
            src[0..3].* = .{ 0x1B, '(', @backingInt(sample) };
        },
    }
    var out: [if (Unit == u8) 3 * src.len else src.len]Unit = undefined;
    b.setBytes(src.len);
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var decoder: encoding.Decoder = .init(.iso_2022_jp, .{ .bom = .keep });
        const bytes = b.blackBox(@as([]const u8, &src));
        const r = if (Unit == u8)
            decoder.decodeToUtf8(bytes, &out, true)
        else
            decoder.decodeToUtf16(bytes, &out, true);
        if (r.status != .input_empty) return error.ShortOutput;
        sink +%= r.written;
    }
}

pub fn benchmarkIso2022JpDecodeUtf8Ascii(b: *testingx.B) !void {
    try decodeIsoPage(b, u8, .ascii);
}

pub fn benchmarkIso2022JpDecodeUtf16Ascii(b: *testingx.B) !void {
    try decodeIsoPage(b, u16, .ascii);
}

pub fn benchmarkIso2022JpDecodeUtf8Roman(b: *testingx.B) !void {
    try decodeIsoPage(b, u8, .roman);
}

pub fn benchmarkIso2022JpDecodeUtf16Roman(b: *testingx.B) !void {
    try decodeIsoPage(b, u16, .roman);
}

pub fn benchmarkIso2022JpDecodeUtf8Katakana(b: *testingx.B) !void {
    try decodeIsoPage(b, u8, .katakana);
}

pub fn benchmarkIso2022JpDecodeUtf16Katakana(b: *testingx.B) !void {
    try decodeIsoPage(b, u16, .katakana);
}

pub fn benchmarkIso2022JpDecodeUtf8Mail(b: *testingx.B) !void {
    try decodeIsoPage(b, u8, .mail);
}

pub fn benchmarkIso2022JpDecodeUtf16Mail(b: *testingx.B) !void {
    try decodeIsoPage(b, u16, .mail);
}

pub fn benchmarkIso2022JpDecodeUtf8Short(b: *testingx.B) !void {
    var buf: [32]u8 = undefined;
    const src = bench_input.encoded(.iso_2022_jp, "よろしくお願いいたします。", &buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .iso_2022_jp, src, &out);
}

pub fn benchmarkIso2022JpEncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .iso_2022_jp, bench_input.japanese, &out);
}
