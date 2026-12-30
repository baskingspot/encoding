//! Label and byte order mark lookup benches over a spread of the standard's
//! labels and a few marks.

const encoding = @import("encoding");
const testingx = @import("testingx");

const labels = [_][]const u8{
    "utf-8",  "latin1",      "windows-1252", "shift_jis", "sjis",
    "gbk",    "gb18030",     "big5",         "euc-kr",    "iso-8859-2",
    "koi8-r", "iso-2022-jp", "UTF-16LE",     "macintosh", "x-user-defined",
};

const marks = [_][]const u8{
    "\xEF\xBB\xBFx",
    "\xFE\xFFx",
    "\xFF\xFEx",
    "\xEF\xBBx",
    "plain",
};

pub fn benchmarkForLabel(b: *testingx.B) !void {
    var sink: usize = 0;
    defer b.keepAlive(sink);
    var i: usize = 0;
    while (try b.loop()) : (i +%= 1) {
        const label = b.blackBox(labels[i % labels.len]);
        const enc = encoding.Encoding.forLabel(label) orelse unreachable;
        sink +%= enc.name().len;
    }
    b.setBytes(@intCast(labels[0].len));
}

pub fn benchmarkForBom(b: *testingx.B) !void {
    var sink: usize = 0;
    defer b.keepAlive(sink);
    var i: usize = 0;
    while (try b.loop()) : (i +%= 1) {
        const bytes = b.blackBox(marks[i % marks.len]);
        if (encoding.Encoding.forBom(bytes)) |bom| sink +%= @as(usize, bom.len);
    }
    b.setBytes(@intCast(marks[0].len));
}
