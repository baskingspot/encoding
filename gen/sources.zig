//! The multi-byte tables the generator builds, and from which vendored
//! file: the registry `just gen` reads. An encoding with a multi-byte index
//! adds one line here (docs/slop/codecs.md); the single-byte
//! tables come from the standard's own list of encodings.

const Layout = @import("layouts.zig").Layout;

/// A multi-byte index, generated into src/tables/<name>.zig with
/// `decode(pointer) u32` and, unless `encode` is false, `encode(cp) ?u16`,
/// the standard's index pointer (gen/layouts.zig).
pub const MultiByte = struct {
    /// The generated file's name under src/tables/.
    name: []const u8,
    /// Under vendor/.
    file: []const u8,
    layout: Layout,
    /// Whether to generate `encode`.
    encode: bool = true,
    /// The first pointer `encode` returns: the standard's Big5 encoder
    /// leaves out those below (0xA1 - 0x81) * 157.
    encode_from: u32 = 0,
    /// Code points whose `encode` is the last pointer for them, not the
    /// first: Big5's U+2550, U+255E, U+2561, U+256A, U+5341, and U+5345.
    last: []const u21 = &.{},
};

/// The multi-byte tables committed under src/tables/.
pub const multi_byte = [_]MultiByte{
    .{ .name = "jis0208", .file = "whatwg-encoding/index-jis0208.txt", .layout = .paged },
    .{ .name = "jis0212", .file = "whatwg-encoding/index-jis0212.txt", .layout = .paged, .encode = false },
    .{
        .name = "iso_2022_jp_katakana",
        .file = "whatwg-encoding/index-iso-2022-jp-katakana.txt",
        .layout = .paged,
        .encode = false,
    },
    .{ .name = "gb18030", .file = "whatwg-encoding/index-gb18030.txt", .layout = .flat },
    .{
        .name = "big5",
        .file = "whatwg-encoding/index-big5.txt",
        .layout = .flat,
        .encode_from = (0xA1 - 0x81) * 157,
        .last = &.{ 0x2550, 0x255E, 0x2561, 0x256A, 0x5341, 0x5345 },
    },
    .{ .name = "euc_kr", .file = "whatwg-encoding/index-euc-kr.txt", .layout = .flat },
};
