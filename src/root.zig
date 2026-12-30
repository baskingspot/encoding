//! Legacy text encodings in Zig with no C: the WHATWG Encoding Standard's
//! Shift_JIS, GBK, Big5, EUC-KR, windows-125x, and the rest.
//!
//!     const enc = encoding.Encoding.forLabel("latin1") orelse return error.UnknownLabel;
//!     var decoder: encoding.Decoder = .init(enc, .{});
//!     const r = decoder.decodeToUtf8(bytes, out, true);
//!
//! `Encoding` names an encoding and maps labels to it. `Decoder` turns its
//! bytes into UTF-8 or UTF-16, and `Encoder` turns UTF-8 or UTF-16 into its
//! bytes, both over buffers the caller owns, in as many calls as the input
//! takes.

const std = @import("std");
const testing = std.testing;

const codec = @import("codec.zig");
const coder = @import("coder.zig");
const convert = @import("convert.zig");
const io = @import("io.zig");

/// Every encoding this version implements, for tests and harnesses that
/// cover each one.
pub const implemented = @import("codecs.zig").implemented;
pub const bom_encodings = coder.bom_encodings;
pub const DecoderFor = coder.DecoderFor;
pub const EncoderFor = coder.EncoderFor;
pub const OptionsWithoutSniff = coder.OptionsWithoutSniff;
/// Charset detection: a guess at the encoding of bytes with no label.
pub const detect = @import("detect.zig");
pub const Encoding = @import("encoding.zig").Encoding;

/// A decoder for every implemented encoding, chosen at run time.
pub const Decoder = DecoderFor(&implemented);
/// An encoder for every implemented encoding, chosen at run time.
pub const Encoder = EncoderFor(&implemented);
pub const DecodeResult = codec.DecodeResult;
pub const DecodeStatus = codec.DecodeStatus;
pub const EncodeResult = codec.EncodeResult;
pub const EncodeStatus = codec.EncodeStatus;

/// The longest numeric character reference an encoder in html mode writes
/// for one character, `&#1114111;`: an output buffer this long always
/// makes progress. (ISO-2022-JP can fill one with an escape first, and
/// read nothing until the next call.)
pub const max_ncr_len = codec.max_ncr_len;
/// The charset detector: feed it bytes, then ask for its guess.
pub const Detector = detect.Detector;
pub const decodeToUtf8 = convert.decodeToUtf8;
pub const decodeToUtf16 = convert.decodeToUtf16;
pub const encodeFromUtf8 = convert.encodeFromUtf8;
pub const encodeFromUtf16 = convert.encodeFromUtf16;
pub const Decoded = convert.Decoded;
pub const Encoded = convert.Encoded;
pub const DecodingReader = io.DecodingReader;
pub const EncodingWriter = io.EncodingWriter;

test {
    testing.refAllDecls(@This());
    _ = codec;
    // The families' tests come in through `codecs.families`.
    _ = @import("codecs.zig");
    _ = coder;
    _ = @import("specialized_test.zig");
    _ = detect;
    _ = convert;
    _ = io;
}
