//! Text samples and the common decode and encode loops the codec benchmarks
//! share. Each sample is a realistic paragraph repeated to a few kilobytes so
//! the block paths and table lookups run, and every character is in the
//! encodings that read it.

const std = @import("std");

const encoding = @import("encoding");
const testingx = @import("testingx");

pub const max_bytes = 8192;
pub const max_utf8 = 16384;
pub const max_units = 8192;

pub fn repeat(comptime unit: []const u8, comptime times: u32) []const u8 {
    const filled = comptime blk: {
        @setEvalBranchQuota(100_000 + times * 8);
        var buffer: [unit.len * times]u8 = undefined;
        for (0..times) |i| buffer[i * unit.len ..][0..unit.len].* = unit[0..unit.len].*;
        break :blk buffer;
    };
    return &filled;
}

pub const latin_1252 = repeat(
    "The quick brown fox jumps over the lazy dog. " ++
        "Le café est déjà ouvert; naïve façade, résumé, piñata, Straße, " ++
        "cœur, œuvre, “quotes”, and €12.50. ",
    24,
);

pub const cyrillic_1251 = repeat(
    "Съешь же ещё этих мягких булок, да выпей чаю. ",
    32,
);

pub const central_european_8859_2 = repeat(
    "Zażółć gęślą jaźń, ale przede wszystkim śpiewać trzeba głośno. ",
    32,
);

pub const japanese = repeat(
    "いろはにほへと　ちりぬるを、日本語の文章です。 ",
    48,
);

pub const simplified_chinese = repeat(
    "我能吞下玻璃而不伤身体，这是简体中文的句子。",
    48,
);

pub const traditional_chinese = repeat(
    "我能吞下玻璃而不傷身體，這是繁體中文的句子。",
    48,
);

pub const korean = repeat(
    "다람쥐 헌 쳇바퀴에 타고파. 한국어 문장입니다. ",
    48,
);

pub const multilingual = repeat(
    "The quick brown fox jumps over the lazy dog. " ++
        "Le café est déjà ouvert. Привет, мир! 日本語のテキスト。" ++
        "中文编码测试。안녕하세요. 🚀 ",
    16,
);

/// `text` encoded in `e`, with a buffer sized for these samples.
pub fn encoded(
    comptime e: encoding.Encoding,
    text: []const u8,
    out: []u8,
) []const u8 {
    var encoder: encoding.Encoder = .init(e, .{});
    const r = encoder.encodeFromUtf8(text, out, true);
    if (r.status != .input_empty) unreachable;
    return out[0..r.written];
}

/// `text` as native UTF-16 units, for the UTF-16 encoder rows.
pub fn utf16(units: []u16, text: []const u8) ![]const u16 {
    const n = try std.unicode.utf8ToUtf16Le(units, text);
    for (units[0..n]) |*u| u.* = std.mem.littleToNative(u16, u.*);
    return units[0..n];
}

pub fn decodeUtf8(
    b: *testingx.B,
    comptime e: encoding.Encoding,
    src: []const u8,
    out: *[max_utf8]u8,
) !void {
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var decoder: encoding.Decoder = .init(e, .{ .bom = .keep });
        const r = decoder.decodeToUtf8(b.blackBox(src), out, true);
        sink +%= r.written;
    }
}

pub fn decodeUtf16(
    b: *testingx.B,
    comptime e: encoding.Encoding,
    src: []const u8,
    out: *[max_units]u16,
) !void {
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var decoder: encoding.Decoder = .init(e, .{ .bom = .keep });
        const r = decoder.decodeToUtf16(b.blackBox(src), out, true);
        sink +%= r.written;
    }
}

pub fn encodeUtf8(
    b: *testingx.B,
    comptime e: encoding.Encoding,
    src: []const u8,
    out: *[max_utf8]u8,
) !void {
    b.setBytes(@intCast(src.len));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var encoder: encoding.Encoder = .init(e, .{});
        const r = encoder.encodeFromUtf8(b.blackBox(src), out, true);
        sink +%= r.written;
    }
}

pub fn encodeUtf16(
    b: *testingx.B,
    comptime e: encoding.Encoding,
    src: []const u16,
    out: *[max_utf8]u8,
) !void {
    b.setBytes(@intCast(src.len * 2));
    var sink: usize = 0;
    defer b.keepAlive(sink);
    while (try b.loop()) {
        var encoder: encoding.Encoder = .init(e, .{});
        const r = encoder.encodeFromUtf16(b.blackBox(src), out, true);
        sink +%= r.written;
    }
}
