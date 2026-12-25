//! The registry of codec families. A family is a file that implements the
//! standard's decoder (and, where the standard has one, encoder) for one
//! or more encodings: utf8.zig for UTF-8, single_byte.zig for the 30
//! single-byte encodings, and so on. `Decoder` and `Encoder`
//! (src/coder.zig) hold the state of the families their set of encodings
//! needs, built from this list, and dispatch over them, so adding a family
//! is one line in `families`.
//!
//! A family file declares:
//!
//!     pub const encodings = [_]Encoding{ ... };   // the ones it decodes
//!     pub const Decoder = struct {
//!         pub fn init(e: Encoding) Decoder;
//!         pub fn decode(d: *Decoder, comptime Unit: type, src: []const u8,
//!             dst: []Unit, last: bool, mode: DecoderMode) DecodeResult;
//!         pub fn maxLen(d: *const Decoder, comptime Unit: type, n: usize) ?usize;
//!     };
//!     pub const Encoder = struct {                // unless it has none
//!         pub fn init(e: Encoding) Encoder;
//!         pub fn encode(e: *Encoder, comptime Unit: type, src: []const Unit,
//!             dst: []u8, last: bool, mode: EncoderMode) EncodeResult;
//!         pub fn maxLen(e: *const Encoder, comptime Unit: type, n: usize,
//!             mode: EncoderMode) ?usize;
//!     };
//!
//! docs/slop/codecs.md has the rest of the contract.

const std = @import("std");

const codec = @import("codec.zig");
const Encoding = codec.Encoding;

/// Every family, one line each. The imports stay inline, against
/// ziglint's Z028, so that a family is one line.
pub const families = .{
    .utf_8 = @import("utf8.zig"), // ziglint-ignore: Z028
    .utf_16 = @import("utf16.zig"), // ziglint-ignore: Z028
    .single_byte = @import("single_byte.zig"), // ziglint-ignore: Z028
    .replacement = @import("replacement.zig"), // ziglint-ignore: Z028
    .x_user_defined = @import("x_user_defined.zig"), // ziglint-ignore: Z028
    .japanese = @import("japanese.zig"), // ziglint-ignore: Z028
    .gb18030 = @import("gb18030.zig"), // ziglint-ignore: Z028
    .big5 = @import("big5.zig"), // ziglint-ignore: Z028
    .euc_kr = @import("euc_kr.zig"), // ziglint-ignore: Z028
};

const family_names = @typeInfo(@TypeOf(families)).@"struct".field_names;

/// One tag per family.
pub const Family = std.meta.FieldEnum(@TypeOf(families));

const encoding_count = @typeInfo(Encoding).@"enum".field_names.len;

/// The family that decodes each encoding.
pub const family_of: [encoding_count]Family = blk: {
    var t: [encoding_count]?Family = @splat(null);
    for (family_names) |name| {
        for (@field(families, name).encodings) |e| {
            if (t[@backingInt(e)] != null) @compileError("two families decode " ++ @tagName(e));
            t[@backingInt(e)] = @field(Family, name);
        }
    }
    var all: [encoding_count]Family = undefined;
    for (&all, t, 0..) |*family, f, i| {
        const e: Encoding = @fromBackingInt(@intCast(i));
        family.* = f orelse @compileError("no family decodes " ++ @tagName(e));
    }
    break :blk all;
};

/// Every encoding, in `Encoding` order.
pub const implemented: [encoding_count]Encoding = std.enums.values(Encoding)[0..encoding_count].*;
