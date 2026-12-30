//! The bench suite: registers each area's contextual bench file. `addMod`
//! discovers the top-level `pub fn benchmark*` declarations, and the printed
//! rows carry the area through their names (`BenchmarkWindows1252DecodeUtf8`,
//! `BenchmarkShiftJisDecodeUtf8`).

const testingx = @import("testingx");

const big5 = @import("big5_bench.zig");
const convert = @import("convert_bench.zig");
const detect = @import("detect_bench.zig");
const encoding = @import("encoding_bench.zig");
const euc_kr = @import("euc_kr_bench.zig");
const gb18030 = @import("gb18030_bench.zig");
const io = @import("io_bench.zig");
const japanese = @import("japanese_bench.zig");
const single_byte = @import("single_byte_bench.zig");
const utf8 = @import("utf8_bench.zig");
const utf16 = @import("utf16_bench.zig");

pub fn benchmarkMain(b: *testingx.B) !void {
    try b.addMod(single_byte);
    try b.addMod(utf8);
    try b.addMod(utf16);
    try b.addMod(japanese);
    try b.addMod(gb18030);
    try b.addMod(big5);
    try b.addMod(euc_kr);
    try b.addMod(convert);
    try b.addMod(io);
    try b.addMod(detect);
    try b.addMod(encoding);
}
