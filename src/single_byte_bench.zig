//! Single-byte codec benches: Latin, Central European, and Cyrillic text
//! over the block loops, both directions and both output widths.

const encoding = @import("encoding");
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

// Resume at the first unread byte, with the same input for every buffer size.
fn decodeWindows1251(b: *testingx.B, room: u16) !void {
    const text = bench_input.repeat(bench_input.cyrillic_1251, 5);
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1251, text, &encoded_buf);
    var out: [4096]u8 = undefined;
    b.setBytes(@intCast(src.len));
    var sink: u64 = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var decoder: encoding.Decoder = .init(.windows_1251, .{ .bom = .keep });
        var rest = b.blackBox(src);
        while (rest.len != 0) {
            const r = decoder.decodeToUtf8(rest, out[0..room], true);
            if (r.read == 0) return error.NoProgress;
            rest = rest[r.read..];
            sink +%= r.written;
        }
    }
}

pub fn benchmarkWindows1251DecodeUtf8Dst16(b: *testingx.B) !void {
    try decodeWindows1251(b, 16);
}

pub fn benchmarkWindows1251DecodeUtf8Dst64(b: *testingx.B) !void {
    try decodeWindows1251(b, 64);
}

pub fn benchmarkWindows1251DecodeUtf8Dst128(b: *testingx.B) !void {
    try decodeWindows1251(b, 128);
}

pub fn benchmarkWindows1251DecodeUtf8Dst4096(b: *testingx.B) !void {
    try decodeWindows1251(b, 4096);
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
