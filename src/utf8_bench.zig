//! UTF-8 decoder and encoder benches over multilingual text, both directions
//! to and from UTF-8 and UTF-16.

const std = @import("std");
const Io = std.Io;

const encoding = @import("encoding");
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

pub fn benchmarkUtf8DecodeUtf8Short(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .utf_8, sample[0..32], &out);
}

pub fn benchmarkUtf8DecodeUtf16Short(b: *testingx.B) !void {
    var out: [bench_input.max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .utf_8, sample[0..32], &out);
}

const Damage = enum { all_invalid, random, french, sparse };

// One 64 KiB call in replacement mode. The sparse row replaces one ASCII
// space per 256 bytes, so it never damages a second character.
fn decodeDamaged(b: *testingx.B, comptime Unit: type, damage: Damage) !void {
    var src: [64 * 1024]u8 = undefined;
    switch (damage) {
        .all_invalid => @memset(&src, 0xFF),
        .random => {
            var prng: std.Random.DefaultPrng = .init(0x5eed);
            prng.random().bytes(&src);
        },
        .french => {
            var line: [64]u8 = undefined;
            const text = "À côté du café, la façade de la maison a changé depuis cet été.\n";
            const bytes = bench_input.encoded(.windows_1252, text, &line);
            var w: Io.Writer = .fixed(&src);
            try w.splatBytesAll(bytes, src.len / bytes.len);
            if (w.end != src.len) return error.ShortInput;
        },
        .sparse => {
            const line = "За окном тихо падал снег, " ++
                "и город постепенно засыпал под его покровом. ";
            var w: Io.Writer = .fixed(&src);
            try w.splatBytesAll(line, src.len / line.len);
            if (w.end != src.len) return error.ShortInput;
            for (0..src.len / 256) |i| src[i * 256 + 255] = 0xFF;
        },
    }
    var out: [if (Unit == u8) 3 * src.len else src.len]Unit = undefined;
    b.setBytes(src.len);
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var decoder: encoding.Decoder = .init(.utf_8, .{ .bom = .keep });
        const bytes = b.blackBox(@as([]const u8, &src));
        const r = if (Unit == u8)
            decoder.decodeToUtf8(bytes, &out, true)
        else
            decoder.decodeToUtf16(bytes, &out, true);
        if (r.status != .input_empty) return error.ShortOutput;
        sink +%= r.written;
    }
}

pub fn benchmarkUtf8DecodeUtf8Invalid(b: *testingx.B) !void {
    try decodeDamaged(b, u8, .all_invalid);
}

pub fn benchmarkUtf8DecodeUtf16Invalid(b: *testingx.B) !void {
    try decodeDamaged(b, u16, .all_invalid);
}

pub fn benchmarkUtf8DecodeUtf8Random(b: *testingx.B) !void {
    try decodeDamaged(b, u8, .random);
}

pub fn benchmarkUtf8DecodeUtf16Random(b: *testingx.B) !void {
    try decodeDamaged(b, u16, .random);
}

pub fn benchmarkUtf8DecodeUtf8French(b: *testingx.B) !void {
    try decodeDamaged(b, u8, .french);
}

pub fn benchmarkUtf8DecodeUtf16French(b: *testingx.B) !void {
    try decodeDamaged(b, u16, .french);
}

pub fn benchmarkUtf8DecodeUtf8Sparse(b: *testingx.B) !void {
    try decodeDamaged(b, u8, .sparse);
}

pub fn benchmarkUtf8DecodeUtf16Sparse(b: *testingx.B) !void {
    try decodeDamaged(b, u16, .sparse);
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
