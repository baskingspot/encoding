//! Japanese codec benches: Shift_JIS, EUC-JP, and ISO-2022-JP over a kana and
//! kanji paragraph.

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
