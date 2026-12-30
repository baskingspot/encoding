//! One-call conversion benches: the Decoded and Encoded conveniences over a
//! whole buffer, against the streaming API they wrap.

const encoding = @import("encoding");
const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

pub fn benchmarkConvertDecodeToUtf8(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1252, bench_input.latin_1252, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        const r = try encoding.decodeToUtf8(
            encoding.Decoder,
            .windows_1252,
            b.blackBox(src),
            &out,
            .{ .bom = .keep },
        );
        sink +%= r.text.len;
    }
}

pub fn benchmarkConvertDecodeToUtf16(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.shift_jis, bench_input.japanese, &encoded_buf);
    var out: [bench_input.max_units]u16 = undefined;
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        const r = try encoding.decodeToUtf16(
            encoding.Decoder,
            .shift_jis,
            b.blackBox(src),
            &out,
            .{ .bom = .keep },
        );
        sink +%= r.text.len;
    }
}

pub fn benchmarkConvertEncodeFromUtf8(b: *testingx.B) !void {
    var out: [bench_input.max_utf8]u8 = undefined;
    b.setBytes(@intCast(bench_input.latin_1252.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        const r = try encoding.encodeFromUtf8(
            encoding.Encoder,
            .windows_1252,
            b.blackBox(bench_input.latin_1252),
            &out,
            .{},
        );
        sink +%= r.bytes.len;
    }
}

pub fn benchmarkConvertEncodeFromUtf16(b: *testingx.B) !void {
    var units: [bench_input.max_units]u16 = undefined;
    const text = try bench_input.utf16(&units, bench_input.latin_1252);
    var out: [bench_input.max_utf8]u8 = undefined;
    b.setBytes(@intCast(text.len * 2));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        const r = try encoding.encodeFromUtf16(
            encoding.Encoder,
            .windows_1252,
            b.blackBox(text),
            &out,
            .{},
        );
        sink +%= r.bytes.len;
    }
}
