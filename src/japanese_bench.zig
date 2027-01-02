//! Japanese codec benches: a kana and kanji paragraph for all three codecs,
//! plus names and extension characters for the Shift_JIS encoder.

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

pub fn benchmarkIso2022JpEncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .iso_2022_jp, bench_input.japanese, &out);
}
