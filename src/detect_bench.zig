//! Charset detector benches: feeding and guessing over Latin, Japanese, and
//! Chinese pages, and the guess call alone.

const std = @import("std");
const Io = std.Io;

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

// One feed of 64 KiB. Each HTML row changes only the eight-byte heading.
fn feedPage(b: *testingx.B, comptime e: encoding.Encoding, text: []const u8) !void {
    var line: [128]u8 = undefined;
    const bytes = bench_input.encoded(e, text, &line);
    var page: [64 * 1024]u8 = undefined;
    var w: Io.Writer = .fixed(&page);
    try w.splatBytesAll(bytes, page.len / bytes.len);
    if (w.end != page.len) return error.ShortPage;
    try feedAndGuess(b, &page);
}

fn article(comptime title: []const u8) []const u8 {
    return "<article id=\"news\"><h2>" ++ title ++ "</h2><p>Read more about today's upcoming events.</p>" ++
        "</article><script>showNews('news');</script>\n";
}

pub fn benchmarkDetectorAsciiHtml(b: *testingx.B) !void {
    try feedPage(b, .utf_8, article("Top news"));
}

pub fn benchmarkDetectorAsciiProse(b: *testingx.B) !void {
    try feedPage(b, .utf_8, "Every line in this report lists a place, a date, and the observations " ++
        "that the team recorded there on their most recent visit.\r\n");
}

pub fn benchmarkDetectorAsciiShort(b: *testingx.B) !void {
    try feedAndGuess(b, article("Top news")[0..32]);
}

pub fn benchmarkDetectorGbkHtml(b: *testingx.B) !void {
    try feedPage(b, .gbk, article("最新消息"));
}

pub fn benchmarkDetectorShiftJisHtml(b: *testingx.B) !void {
    try feedPage(b, .shift_jis, article("新着情報"));
}

pub fn benchmarkDetectorGbkDense(b: *testingx.B) !void {
    try feedPage(b, .gbk, "我能吞下玻璃而不伤身体，这是简体中文的句子。" ++
        "今天是星期五，天晴。");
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
