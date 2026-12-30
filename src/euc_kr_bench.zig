//! EUC-KR codec benches over a Korean paragraph.

const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

pub fn benchmarkEucKrDecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.euc_kr, bench_input.korean, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .euc_kr, src, &out);
}

pub fn benchmarkEucKrDecodeUtf16(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.euc_kr, bench_input.korean, &encoded_buf);
    var out: [bench_input.max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .euc_kr, src, &out);
}

pub fn benchmarkEucKrEncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .euc_kr, bench_input.korean, &out);
}

pub fn benchmarkEucKrEncodeUtf16(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, bench_input.korean);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf16(b, .euc_kr, text, &out);
}
