//! Single-byte codec benches: Latin, Central European, and Cyrillic text
//! over the block loops, both directions and both output widths.

const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

pub fn benchmarkWindows1252DecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1252, bench_input.latin_1252, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .windows_1252, src, &out);
}

pub fn benchmarkWindows1252DecodeUtf16(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1252, bench_input.latin_1252, &encoded_buf);
    var out: [bench_input.max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .windows_1252, src, &out);
}

pub fn benchmarkWindows1252EncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .windows_1252, bench_input.latin_1252, &out);
}

pub fn benchmarkWindows1252EncodeUtf16(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, bench_input.latin_1252);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf16(b, .windows_1252, text, &out);
}

pub fn benchmarkWindows1252DecodeUtf8Short(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1252, bench_input.latin_1252, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .windows_1252, src[0..64], &out);
}

pub fn benchmarkWindows1252EncodeUtf8Short(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .windows_1252, bench_input.latin_1252[0..64], &out);
}

pub fn benchmarkWindows1251DecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1251, bench_input.cyrillic_1251, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .windows_1251, src, &out);
}

pub fn benchmarkWindows1251EncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .windows_1251, bench_input.cyrillic_1251, &out);
}

pub fn benchmarkIso88592DecodeUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.iso_8859_2, bench_input.central_european_8859_2, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .iso_8859_2, src, &out);
}

pub fn benchmarkIso88592EncodeUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.encodeUtf8(b, .iso_8859_2, bench_input.central_european_8859_2, &out);
}
