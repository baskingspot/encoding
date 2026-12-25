//! The vendored files, for the tests to embed: they check the package
//! against them with nothing to read at run time.

/// The file at `path` under vendor/.
pub fn embed(comptime path: []const u8) []const u8 {
    return @embedFile(path);
}
