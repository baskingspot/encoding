//! Big5 codec benches over a Traditional Chinese paragraph.

const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

pub fn benchmarkBig5DecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.big5, bench_input.traditional_chinese, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .big5, src, &out);
}

pub fn benchmarkBig5DecodeUtf16(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.big5, bench_input.traditional_chinese, &encoded_buf);
    var out: [bench_input.max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .big5, src, &out);
}

pub fn benchmarkBig5EncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .big5, bench_input.traditional_chinese, &out);
}

pub fn benchmarkBig5EncodeUtf16(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, bench_input.traditional_chinese);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf16(b, .big5, text, &out);
}
