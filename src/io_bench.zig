//! Stream adapter benches: DecodingReader over encoded bytes and
//! EncodingWriter over UTF-8 text.

const std = @import("std");
const Io = std.Io;

const encoding = @import("encoding");
const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

pub fn benchmarkDecodingReader(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1252, bench_input.latin_1252, &encoded_buf);
    var out: [bench_input.max_utf8]u8 = undefined;
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var input: Io.Reader = .fixed(b.blackBox(src));
        var writer: Io.Writer = .fixed(&out);
        var buffer: [64]u8 = undefined;
        var reader: encoding.DecodingReader(encoding.Decoder) = .init(
            &input,
            .init(.windows_1252, .{ .bom = .keep }),
            &buffer,
        );
        const n = try reader.interface.streamRemaining(&writer);
        sink +%= n;
    }
}

pub fn benchmarkEncodingWriter(b: *testingx.B) !void {
    const text = bench_input.latin_1252;
    var out: [bench_input.max_utf8]u8 = undefined;
    b.setBytes(@intCast(text.len));
    var sink: u64 = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var writer: Io.Writer = .fixed(&out);
        var buffer: [64]u8 = undefined;
        var ew: encoding.EncodingWriter(encoding.Encoder) = .init(
            &writer,
            .init(.windows_1252, .{}),
            &buffer,
        );
        try ew.interface.writeAll(b.blackBox(text));
        try ew.end();
        sink +%= ew.written;
    }
}
