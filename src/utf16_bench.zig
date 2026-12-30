//! UTF-16LE and UTF-16BE decoder benches, to UTF-8 and UTF-16.

const std = @import("std");

const testingx = @import("testingx");

const bench_input = @import("bench_input.zig");
const max_units = bench_input.max_units;
const sample = bench_input.multilingual;

fn littleEndian(units: *[max_units]u16, text: []const u16) []const u8 {
    for (text, units[0..text.len]) |u, *d| d.* = std.mem.nativeTo(u16, u, .little);
    return std.mem.sliceAsBytes(units[0..text.len]);
}

fn bigEndian(units: *[max_units]u16, text: []const u16) []const u8 {
    for (text, units[0..text.len]) |u, *d| d.* = std.mem.nativeTo(u16, u, .big);
    return std.mem.sliceAsBytes(units[0..text.len]);
}

pub fn benchmarkUtf16LeDecodeUtf8(b: *testingx.B) !void {
    var units: [max_units]u16 = undefined;
    const native = try bench_input.utf16(&units, sample);
    var bytes: [max_units]u16 = undefined;
    const src = littleEndian(&bytes, native);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .utf_16le, src, &out);
}

pub fn benchmarkUtf16LeDecodeUtf16(b: *testingx.B) !void {
    var units: [max_units]u16 = undefined;
    const native = try bench_input.utf16(&units, sample);
    var bytes: [max_units]u16 = undefined;
    const src = littleEndian(&bytes, native);
    var out: [max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .utf_16le, src, &out);
}

pub fn benchmarkUtf16BeDecodeUtf8(b: *testingx.B) !void {
    var units: [max_units]u16 = undefined;
    const native = try bench_input.utf16(&units, sample);
    var bytes: [max_units]u16 = undefined;
    const src = bigEndian(&bytes, native);
    var out: [bench_input.max_utf8]u8 = undefined;
    try bench_input.decodeUtf8(b, .utf_16be, src, &out);
}

pub fn benchmarkUtf16BeDecodeUtf16(b: *testingx.B) !void {
    var units: [max_units]u16 = undefined;
    const native = try bench_input.utf16(&units, sample);
    var bytes: [max_units]u16 = undefined;
    const src = bigEndian(&bytes, native);
    var out: [max_units]u16 = undefined;
    try bench_input.decodeUtf16(b, .utf_16be, src, &out);
}
