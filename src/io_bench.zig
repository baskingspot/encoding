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

// Only the reader buffer changes. The writer accepts a whole batch per drain.
fn streamUnbuffered(b: *testingx.B, size: usize) !void {
    const ascii: [64 * 1024]u8 = @splat('a');
    var buffer: [4096]u8 = undefined;
    var out: Io.Writer.Discarding = .init(&.{});
    b.setBytes(ascii.len);
    defer b.keepAlive(out.fullCount());
    while (try b.loop()) {
        var input: Io.Reader = .fixed(b.blackBox(&ascii));
        var reader: encoding.DecodingReader(encoding.Decoder) = .init(
            &input,
            .init(.utf_8, .{ .bom = .keep }),
            buffer[0..size],
        );
        _ = try reader.interface.streamRemaining(&out.writer);
    }
}

pub fn benchmarkDecodingReaderUnbuffered0(b: *testingx.B) !void {
    try streamUnbuffered(b, 0);
}

pub fn benchmarkDecodingReaderUnbuffered4096(b: *testingx.B) !void {
    try streamUnbuffered(b, 4096);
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
