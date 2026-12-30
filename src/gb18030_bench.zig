//! GBK and gb18030 codec benches over a Simplified Chinese paragraph.

const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

pub fn benchmarkGb18030DecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.gb18030, bench_input.simplified_chinese, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .gb18030, src, &out);
}

pub fn benchmarkGb18030DecodeUtf16(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.gb18030, bench_input.simplified_chinese, &encoded_buf);
    var out: [bench_input.max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .gb18030, src, &out);
}

pub fn benchmarkGb18030EncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .gb18030, bench_input.simplified_chinese, &out);
}

pub fn benchmarkGb18030EncodeUtf16(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, bench_input.simplified_chinese);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf16(b, .gb18030, text, &out);
}

pub fn benchmarkGbkDecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.gbk, bench_input.simplified_chinese, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .gbk, src, &out);
}

pub fn benchmarkGbkEncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .gbk, bench_input.simplified_chinese, &out);
}
