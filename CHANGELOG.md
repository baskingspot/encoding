# Changelog

All notable changes to encoding are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed

- `decodeToUtf8` and `decodeToUtf16` now decode runs of Roman text and half-width katakana faster in ISO-2022-JP.
- `decodeToUtf8` and `decodeToUtf16` now replace clusters of invalid UTF-8 sequences faster. A 32-byte ASCII call to `decodeToUtf8` cost 2 ns more on Neoverse-V3.
- `Detector.feed` now scores long runs of ASCII faster. The guesses and confidence values stay the same.
- `DecodingReader` can make fewer writes to an unbuffered writer when you supply a reader buffer larger than 255 bytes.
- `Decoder.decodeToUtf8` now decodes single-byte text faster with small output buffers.
- `encodeFromUtf8` and `encodeFromUtf16` now encode Shift_JIS extension characters such as 髙 and 﨑 faster. The output bytes stay the same.

## [0.1.0] - 2026-12-30

### Added

- `Encoding`: every encoding in the Encoding Standard, plus `ibm437` and `ibm850`, with `forLabel` (the standard's label table), `name`, `outputEncoding`, and `forBom`.
- `Decoder`: streaming `decodeToUtf8` and `decodeToUtf16` into caller buffers, `.replacement` or `.fatal` errors, byte order mark handling (`.sniff`, `.remove`, `.keep`), and `maxUtf8Len` and `maxUtf16Len`.
- `Encoder`: streaming `encodeFromUtf8` and `encodeFromUtf16` into caller buffers, `.html` (numeric character references) or `.fatal` errors, and `maxLenFromUtf8` and `maxLenFromUtf16`.
- Decoders and encoders for UTF-8, UTF-16LE, UTF-16BE, replacement, x-user-defined, and the 28 single-byte encodings (IBM866, ISO-8859-2 to -16, KOI8-R, KOI8-U, macintosh, windows-874, windows-1250 to -1258, x-mac-cyrillic).
- Shift_JIS, EUC-JP, and ISO-2022-JP decoders and encoders.
- GBK, gb18030, and Big5 decoders and encoders.
- EUC-KR decoder and encoder.
- IBM437 and IBM850 decoders and encoders, from Unicode's mappings of the IBM code pages. They have no labels, so `Encoding.forLabel` never returns them; name them as `.ibm437` and `.ibm850`.
- `DecoderFor(encodings)` and `EncoderFor(encodings)`: a decoder or encoder for a set of encodings fixed at compile time, which links only those encodings' code and tables (a windows-1252 decoder adds about 2 KB of code and tables for a native AVX-512 build, 7 to 14 KB for aarch64 or an x86-64 build with `.dispatch = false`, and 22 to 27 KB for a generic x86-64 build that picks its SIMD kernels at run time, instead of 215 to 321 KB). `Decoder` is `DecoderFor(&implemented)` and `Encoder` is `EncoderFor(&implemented)`. A set without `bom_encodings` takes `OptionsWithoutSniff`, which has no `.sniff`.
- `Detector` (`encoding.detect`): charset detection for unlabeled bytes, as Firefox's chardetng does. Feed it chunks, then call `guess` or `guesses` for a confidence-ranked answer among UTF-8, the CJK encodings, and the single-byte encodings legacy web pages used. It takes optional `Hints`: `tld`, `language`, and `allow_utf8`. It allocates nothing and keeps 864 bytes of state.
- `decodeToUtf8`, `decodeToUtf16`, `encodeFromUtf8`, and `encodeFromUtf16`: convert a whole buffer into one you own in a single call. Pass the decoder or encoder type first (`Decoder`, or a `DecoderFor` to link only its encodings). You get back `Decoded` or `Encoded`, which in fatal mode also carry the first error and its position, or `error.NoSpaceLeft`. A buffer of the type's `maxUtf8Len` (or `maxUtf16Len`, `maxLenFromUtf8`, `maxLenFromUtf16`) always fits.
- `DecodingReader(D)` and `EncodingWriter(E)`: a `std.Io.Reader` that decodes another reader's bytes to UTF-8, and a `std.Io.Writer` that encodes the UTF-8 written to it onto another writer, over buffers you give them. Call `end` to finish an `EncodingWriter`'s stream; it does not flush the underlying writer.
- The `dispatch` build option (`-Ddispatch`, or `.dispatch` in `b.dependency("encoding", ...)`), passed to baskingspot/utf: whether a build for a generic x86-64 CPU picks its SIMD kernels at run time. Unset, utf decides: on for an x86-64 level or the baseline, off for a native or named CPU. `false` makes such a build smaller (a windows-1252 decoder for x86-64-v3 14 KB instead of 22 KB) but runs only that level's kernels on every CPU.
- `EncodeResult.init(status, src_read, dst_written)`: the result of a call that is not `.unmappable`, its `unmappable` field 0. Every field of `EncodeResult`, `Decoder`, `Encoder`, `DecodingReader`, `EncodingWriter`, and `Detector` is required; use `init`.
- Requires Zig 0.17.0 or later and baskingspot/utf v0.2.6.
