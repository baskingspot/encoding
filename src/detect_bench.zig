//! Charset detector benches: feeding and guessing over Latin, Japanese, and
//! Chinese pages, and the guess call alone.

const encoding = @import("encoding");
const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");

fn feedAndGuess(b: *testingx.B, src: []const u8) !void {
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var detector: encoding.Detector = .init();
        detector.feed(b.blackBox(src));
        const guess = detector.guess(.{});
        sink +%= guess.encoding.name().len;
    }
}

pub fn benchmarkDetectorLatin(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1252, bench_input.latin_1252, &encoded_buf);
    try feedAndGuess(b, src);
}

pub fn benchmarkDetectorJapanese(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.shift_jis, bench_input.japanese, &encoded_buf);
    try feedAndGuess(b, src);
}

pub fn benchmarkDetectorChinese(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.gbk, bench_input.simplified_chinese, &encoded_buf);
    try feedAndGuess(b, src);
}

pub fn benchmarkDetectorGuess(b: *testingx.B) !void {
    var encoded_buf: [bench_input.max_bytes]u8 = undefined;
    const src = bench_input.encoded(.windows_1252, bench_input.latin_1252, &encoded_buf);
    var detector: encoding.Detector = .init();
    detector.feed(src);
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        const guess = b.blackBox(&detector).guess(.{ .tld = "example.com" });
        sink +%= guess.encoding.name().len;
    }
}
