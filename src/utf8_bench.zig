//! UTF-8 decoder and encoder benches over multilingual text, both directions
//! to and from UTF-8 and UTF-16.

const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");
const sample = bench_input.multilingual;

pub fn benchmarkUtf8DecodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .utf_8, sample, &out);
}

pub fn benchmarkUtf8DecodeUtf16(b: *testingx.B) !void {
    var out: [bench_input.max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .utf_8, sample, &out);
}

pub fn benchmarkUtf8EncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .utf_8, sample, &out);
}

pub fn benchmarkUtf8EncodeUtf16(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, sample);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf16(b, .utf_8, text, &out);
}
