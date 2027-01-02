+++
title = "encoding"
+++

Legacy text encodings in Zig with no C: the WHATWG Encoding Standard's Shift_JIS, GBK, Big5, EUC-KR, windows-125x, and the rest.

encoding decodes legacy text to UTF-8 or UTF-16 and encodes it back, for every encoding in the [Encoding Standard](https://encoding.spec.whatwg.org/), the one browsers implement. It does the job Rust's [encoding_rs](https://github.com/hsivonen/encoding_rs) and Go's [golang.org/x/text/encoding](https://pkg.go.dev/golang.org/x/text/encoding) do, as a Zig package, plus IBM437 and IBM850 for ZIP names and DOS text and a detector for bytes with no label.

Decoders and encoders stream: they take input in as many pieces as it comes, write into buffers you own, and never allocate. `DecoderFor` and `EncoderFor` specialize at compile time to the encodings you name, so a program links only their code and tables. `Detector` guesses the encoding of bytes that carry no label, in the manner of Firefox's chardetng.

- [Encodings and labels](#encodings-and-labels): every encoding in the standard plus IBM437 and IBM850, the label table in `Encoding.forLabel`, canonical names, `outputEncoding`, and byte order mark lookup with `Encoding.forBom`.
- [Decoding](#decoding): `Decoder` and `DecoderFor` stream bytes into UTF-8 or UTF-16 with `.replacement` or `.fatal` errors, byte order mark handling, and `maxUtf8Len` and `maxUtf16Len`.
- [Encoding](#encoding): `Encoder` and `EncoderFor` stream UTF-8 or UTF-16 into the encoding's bytes, with `.html` numeric character references or `.fatal` stops, and `maxLenFromUtf8` and `maxLenFromUtf16`.
- [Whole-buffer conversions](#whole-buffer-conversions): `decodeToUtf8`, `decodeToUtf16`, `encodeFromUtf8`, and `encodeFromUtf16` convert one buffer with a size from the type's max-length call, or return `error.NoSpaceLeft`.
- [Streams](#streams): `DecodingReader` and `EncodingWriter` adapt `std.Io.Reader` and `std.Io.Writer`, with fatal positions in `malformed` or `unmappable`.
- [Detection](#detection): `Detector` scores unlabeled bytes as they arrive and returns a confidence-ranked `guess` or `guesses`, with `Hints` for top-level domain, language, and UTF-8.
- [Correctness](#correctness): web-platform-tests, the encoding_rs differential, reference codecs, x86-64 dispatch, and the qemu targets that test big-endian and aarch64 paths.
- [Performance](#performance): 3.60x encoding_rs geometric mean over 6,688 rows, the slower rows, other libraries, other CPUs, table size, and detection scores.
- [Limits](#limits): the encodings, features, and detector cases that are not implemented.

The [API reference](api/) documents every public symbol.

# Getting started

## Install

Add the package to `build.zig.zon`:

```sh
zig fetch --save https://baskingspot.dev/encoding/v0.1.0.tar.gz
```

Then wire the module in `build.zig`:

```zig
const encoding = b.dependency("encoding", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("encoding", encoding.module("encoding"));
```

`std` has no top-level `encoding` namespace, so the import name does not collide. encoding builds with Zig 0.17 and depends on `baskingspot/utf` for UTF-8 and UTF-16.

## Import it

```zig
const encoding = @import("encoding");
```

## Read the examples

`docs/examples/root.zig` exercises every example in this guide. `just doc-examples` compiles and runs it as a separate consumer of the package, with its own `build.zig` and a path dependency on the repository.

# Encodings and labels

`Encoding` is one value per encoding, in the standard's order, followed by the IBM code pages outside it.

| Family               | Encodings                                                                                                                                              |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Unicode              | UTF-8, UTF-16LE, UTF-16BE                                                                                                                              |
| Japanese             | Shift_JIS, EUC-JP, ISO-2022-JP                                                                                                                         |
| Chinese              | GBK, gb18030 (with its four-byte ranges), Big5 (with the HKSCS extensions the standard includes)                                                       |
| Korean               | EUC-KR                                                                                                                                                 |
| Single-byte          | IBM866, ISO-8859-2 to -8, ISO-8859-8-I, ISO-8859-10, -13, -14, -15, -16, KOI8-R, KOI8-U, macintosh, windows-874, windows-1250 to -1258, x-mac-cyrillic |
| Special              | replacement, x-user-defined                                                                                                                            |
| Outside the standard | IBM437 and IBM850, from Unicode's mappings of the IBM code pages, for ZIP file names and DOS text                                                      |

Every one decodes. The standard defines no encoder for UTF-16LE, UTF-16BE, or replacement: `Encoding.outputEncoding` returns `.utf_8` for them, and an `Encoder` initialized with one writes UTF-8. IBM437 and IBM850 have no labels; name them as `.ibm437` and `.ibm850`.

## Look up a label

`Encoding.forLabel` removes leading and trailing ASCII whitespace (`\t`, `\n`, `\f`, `\r`, and space) and matches the rest against the standard's label table, ASCII case-insensitively. It returns null when no label matches. Labels the standard maps to replacement, such as `"iso-2022-kr"`, return `.replacement`.

```zig
const enc = encoding.Encoding.forLabel(" latin1 ") orelse return error.UnknownLabel;
// enc is .windows_1252; enc.name() is "windows-1252".
```

`Encoding.name` returns the standard's name for an encoding, such as `"UTF-8"`, `"Shift_JIS"`, or `"windows-1252"`, and `"IBM437"` or `"IBM850"` outside it.

`Encoding.outputEncoding` returns the encoding `Encoder` writes: UTF-8 for replacement, UTF-16BE, and UTF-16LE, and the encoding itself for everything else.

## Sniff a byte order mark

`Encoding.forBom` is the standard's "BOM sniff": it returns the `Bom` named by the byte order mark at the start of the bytes, or null. The marks are UTF-8 (`EF BB BF`), UTF-16BE (`FE FF`), and UTF-16LE (`FF FE`); `Bom.len` is 3 or 2.

```zig
const bom = encoding.Encoding.forBom("\xEF\xBB\xBFrest").?;
// bom.encoding is .utf_8; bom.len is 3.
```

`bytes` needs at least three bytes to see a UTF-8 mark. A two-byte UTF-8 prefix such as `EF BB` returns null.

# Decoding

`Decoder` decodes bytes in any implemented encoding to UTF-8 or UTF-16. It holds the streaming state, and a decoder typed as `Decoder` links every encoding's tables.

## Stream bytes into UTF-8

`Decoder.init` takes the encoding and `Decoder.Options`. `decodeToUtf8` and `decodeToUtf16` take the input, the output buffer, and `last`, and return `DecodeResult` with `status`, `read`, and `written`. Each call reads what it can, writes whole characters, and says why it stopped. The contents of `dst` past `written` are unspecified.

- `.input_empty`: every byte of `src` was read. With `last` set, the stream is finished too.
- `.output_full`: the next character does not fit in `dst`. Call again with the unread input and more room.
- `.malformed`: fatal mode only. `read` ends just past the malformed sequence, and the decoder can go on from the rest of the input. With split input the sequence can end in bytes an earlier call read, up to three bytes back; `read` is then 0.

For input that arrives in pieces, pass each piece with `last` false and the final one with `last` true. A character cut between two pieces comes out whole, and any split gives the same output as one call.

```zig
const input = "a\x82\xA0b";
const enc = encoding.Encoding.forLabel("shift_jis") orelse return error.UnknownLabel;
var decoder: encoding.Decoder = .init(enc, .{});
var out: [4096]u8 = undefined;
var sink: [4096]u8 = undefined;
var writer: std.Io.Writer = .fixed(&sink);
var rest: []const u8 = input;
while (true) {
    const r = decoder.decodeToUtf8(rest, &out, true);
    try writer.writeAll(out[0..r.written]);
    rest = rest[r.read..];
    switch (r.status) {
        .input_empty => break,
        .output_full => {},
        .malformed => break,
    }
}
// writer.buffered() is the decoded UTF-8.
```

`decoder.maxUtf8Len(n)` and `decoder.maxUtf16Len(n)` return the most output units decoding `n` more input bytes can write, or null on overflow. A buffer of that size always takes the input in one call, and a destination of four bytes (two UTF-16 units) always makes progress.

## Choose the error mode and BOM handling

`Decoder.Options` has two fields:

- `mode`: `.replacement`, the default, writes U+FFFD for each malformed sequence, one for each maximal subpart. `.fatal` stops with status `.malformed`.
- `bom`: `.sniff`, the default, is the standard's "decode": a UTF-8 or UTF-16 byte order mark overrides the label and is removed. `.remove` strips only the encoding's own mark, as `TextDecoder` does. `.keep` decodes the mark like any other bytes.

`decoder.encoding` reports the encoding decoded, including a change from a byte order mark.

```zig
var decoder: encoding.Decoder = .init(.utf_8, .{ .mode = .fatal, .bom = .keep });
var out: [8]u8 = undefined;
const r = decoder.decodeToUtf8("ok\xFFno", &out, true);
// r.status is .malformed; r.written is 2; r.read is 3.
```

## Decode a chosen set

`DecoderFor` returns a decoder specialized at compile time to a set of encodings. `Decoder` is `DecoderFor(&encoding.implemented)`. The same encodings in any order or repeated give the same type, and a program links only the families in the set.

```zig
const Windows1252 = encoding.DecoderFor(&.{.windows_1252});
var decoder: Windows1252 = .init(.windows_1252, .{ .bom = .remove });
```

A set with all of `encoding.bom_encodings` (UTF-8, UTF-16BE, and UTF-16LE) takes `Decoder.Options`. A set without all three cannot sniff a byte order mark, so its options are `OptionsWithoutSniff`: `bom` is `.remove` or `.keep` with no default, and `mode` still defaults to `.replacement`. An empty set is a compile error, and an encoding outside the set panics in `init`.

# Encoding

`Encoder` encodes UTF-8 or UTF-16 into an encoding's output encoding. Ill-formed UTF-8 reads as U+FFFD, one for each maximal subpart, and an unpaired UTF-16 surrogate reads as U+FFFD, as the standard's decoders do.

## Encode to an encoding

`Encoder.init` takes an encoding and `Encoder.Options`. `encodeFromUtf8` and `encodeFromUtf16` take the input, the output buffer, and `last`, and return `EncodeResult` with `status`, `read`, `written`, and `unmappable`. A character that a call cuts off waits for the next call. The contents of `dst` past `written` are unspecified.

`Encoder.Options.mode` is `.html` by default: a character the encoding lacks becomes a numeric character reference, `&#` and its decimal value and `;`. `.mode = .fatal` stops at that character.

```zig
var encoder: encoding.Encoder = .init(.iso_8859_2, .{});
var buf: [16]u8 = undefined;
const r = encoder.encodeFromUtf8("a\u{20AC}b", &buf, true);
// buf[0..r.written] is "a&#8364;b".
```

`maxLenFromUtf8(n)` and `maxLenFromUtf16(n)` return the most bytes encoding `n` more input units can write, or null on overflow. `max_ncr_len` is 10, the longest numeric character reference: an output buffer of 10 bytes always makes progress. ISO-2022-JP can fill one with an escape first and read nothing until the next call.

For an encoding that has a direct mapping, the encoder writes its bytes:

```zig
const text = "\u{65E5}\u{672C}\u{8A9E}";
var encoder: encoding.Encoder = .init(.shift_jis, .{});
var buf: [64]u8 = undefined;
const r = encoder.encodeFromUtf8(text, &buf, true);
// buf[0..r.written] is the Shift_JIS bytes 93 FA 96 7B 8C EA.
```

UTF-16LE, UTF-16BE, and replacement have no encoder in the standard. `Encoding.outputEncoding` returns `.utf_8` for them, so an `Encoder` initialized with one writes UTF-8.

## Pick a smaller encoder

`EncoderFor` returns an encoder specialized at compile time to the output encodings of a set.

```zig
const Sjis = encoding.EncoderFor(&.{.shift_jis});
var encoder: Sjis = .init(.shift_jis, .{});
```

An `Encoder` is `EncoderFor(&encoding.implemented)`. An empty set is a compile error, and an encoding whose output encoding is not in the set panics in `init`.

## Stop on an unmappable character

With `.mode = .fatal`, the encoder stops at the first character the encoding lacks with status `.unmappable`. `r.unmappable` is the character, and `r.read` ends just past it. The encoder can go on from the rest of the input.

```zig
var encoder: encoding.Encoder = .init(.iso_8859_2, .{ .mode = .fatal });
var out: [16]u8 = undefined;
const r = encoder.encodeFromUtf16(&.{ 'a', 0x20AC, 'b' }, &out, true);
// r.status is .unmappable; out[0..r.written] is "a"; r.unmappable is 0x20AC; r.read is 2.
```

# Whole-buffer conversions

`decodeToUtf8`, `decodeToUtf16`, `encodeFromUtf8`, and `encodeFromUtf16` convert one whole buffer. The first argument is the decoder or encoder type: `Decoder` for an encoding chosen at run time, or a `DecoderFor` over a chosen set, so the conversion links what that type links and takes its options.

```zig
var buf: [32]u8 = undefined;
const r = try encoding.decodeToUtf8(encoding.Decoder, .windows_1252, "\x80", &buf, .{});
// r.text is "\u{20AC}"; r.encoding is .windows_1252.
```

```zig
var buf: [32]u8 = undefined;
const r = try encoding.encodeFromUtf8(encoding.Encoder, .iso_8859_2, "a\u{20AC}b", &buf, .{});
// r.bytes is "a&#8364;b"; r.unmappable is null.
```

A decode returns `Decoded(u8)` or `Decoded(u16)` with `text`, `encoding`, and, in fatal mode, `malformed`. An encode returns `Encoded` with `bytes` and, in fatal mode, `unmappable` with `code_point` and `end`. A call converts all of `src` or returns `error.NoSpaceLeft`; a destination of the type's max length for `src` always fits. Sizing a destination can happen at compile time:

```zig
const src = "\xA4\xA2\xA4\xA4";
const D = encoding.DecoderFor(&.{.euc_jp});
const max = comptime D.init(.euc_jp, .{ .bom = .keep }).maxUtf8Len(src.len).?;
var buf: [max]u8 = undefined;
const r = try encoding.decodeToUtf8(D, .euc_jp, src, &buf, .{ .bom = .keep });
```

The options select the standard's entry points. A decoder's default, `.bom = .sniff` in replacement mode, is its "decode". Pass `.utf_8` with `.bom = .remove` for "UTF-8 decode", `.bom = .keep` for "decode without BOM", and `.mode = .fatal` with `.bom = .keep` for "UTF-8 decode without BOM or fail". An encoder's default, `.mode = .html`, is "encode"; `.mode = .fatal` is "encode or fail".

In fatal mode, `malformed` is the offset in `src` just past the first malformed sequence, and `end` is the offset in `src` just past the unmappable character. The output before the error is in `text` or `bytes`. The conversions cost the same as calling a decoder or encoder yourself.

```zig
var utf16: [8]u16 = undefined;
const r = try encoding.decodeToUtf16(encoding.Decoder, .shift_jis, "ab\x81 c", &utf16, .{ .mode = .fatal });
// r.text is "ab" in UTF-16; r.malformed is 3.
```

# Streams

`DecodingReader` and `EncodingWriter` adapt `std.Io.Reader` and `std.Io.Writer`. Neither allocates; the caller gives each its buffer.

## Decode a reader

`DecodingReader(D).init` takes an input `std.Io.Reader`, a decoder, and a buffer. Any buffer works, even an empty one; the input needs a buffer of at least one byte. The reader's `interface` is a `std.Io.Reader` of UTF-8.

```zig
var input: std.Io.Reader = .fixed("\x82\xA0");
var buf: [16]u8 = undefined;
var out: std.Io.Writer = .fixed(&buf);
var dr: encoding.DecodingReader(encoding.Decoder) = .init(&input, .init(.shift_jis, .{}), &.{});
_ = try dr.interface.streamRemaining(&out);
// out.buffered() is "\u{3042}".
```

A `stream` call decodes straight into a buffered writer. It requests four free bytes or fewer if the limit or writer capacity is smaller. A `Writer.fixed` with less space left fails with `error.WriteFailed`. Reads into a slice accept any length.

For an unbuffered writer, `DecodingReader` uses the larger of its 255-byte internal buffer and the buffer you supply. A 4 KiB reader buffer can cut the number of writes. `dr.read` counts the bytes of `input` decoded so far, even if the writer accepts only part of the output.

In fatal mode, a read fails with `error.ReadFailed` after the output before the first malformed sequence, and `dr.malformed` holds the offset in the input, up to three bytes later when a read ended inside the sequence and the decoder held bytes it reads again. A read that fails because the input failed leaves `malformed` null. `readSliceShort`, `readVec`, and `discard` lose the bytes they had copied when a read fails. Use `stream` to keep the output before the error.

## Encode a writer

`EncodingWriter(E).init` takes an output `std.Io.Writer`, an encoder, and a buffer. Any buffer works; a larger one makes fewer, longer encode calls. The output is fastest with a buffer of at least `max_ncr_len` bytes, because the encoder then writes into it directly. The writer's `interface` is a `std.Io.Writer` whose input is UTF-8.

```zig
var out_buf: [32]u8 = undefined;
var out: std.Io.Writer = .fixed(&out_buf);
var ew: encoding.EncodingWriter(encoding.Encoder) = .init(&out, .init(.windows_1252, .{}), &.{});
try ew.interface.writeAll("a\u{20AC}");
try ew.end();
// out.buffered() is "a\x80".
```

`flush` encodes what is buffered and writes it to the output, holding back a character the writes so far cut off. `end` finishes the stream: a cut-off character becomes U+FFFD's encoding, or a numeric character reference where the encoding lacks it, and ISO-2022-JP returns to ASCII. `end` does not flush the writer under it. The writer fails every call after `end`.

In fatal mode, a write fails with `error.WriteFailed` and sets `unmappable` after writing the output before the character; the writer then fails every call. `ew.written` counts the bytes of UTF-8 encoded so far.

# Detection

`Detector` guesses the encoding of bytes that carry no label. It scores candidates as the bytes arrive, keeps no input, and gives the same answer however the input is split. `guess` and `guesses` can be called at any point, and feeding can go on after them. The detector keeps 864 bytes of state.

## Guess an encoding

```zig
var detector: encoding.Detector = .init();
detector.feed("plain ASCII");
const best = detector.guess(.{ .tld = "jp" });
// best.encoding is .shift_jis; best.confidence is between 0 and 1.
```

The candidates are the encodings legacy web content used without a label: UTF-8, Shift_JIS, EUC-JP, ISO-2022-JP, EUC-KR, Big5, GBK, windows-874, windows-1250 through windows-1258, ISO-8859-2, -4, -5, -6, -7, -8 (visual Hebrew), and -13, KOI8-U, and IBM866. KOI8-R, ISO-8859-8-I, and gb18030 come out as KOI8-U, windows-1255, and GBK, which decode them the same but for a few symbols. ISO-8859-1 and ISO-8859-15 come out as windows-1252. UTF-16 is found by its byte order mark with `Encoding.forBom`, before detection.

UTF-8 is the guess when the bytes are valid UTF-8 with a character outside ASCII, unless the hints forbid it. ISO-2022-JP is the guess when the bytes are valid ISO-2022-JP with an escape to a Japanese character set. One escape sequence and one character after it are enough to make ASCII input ISO-2022-JP. For untrusted pages, take the first of `guesses` that is not `.iso_2022_jp`. Otherwise each candidate decodes the bytes and a model of its languages prices the text: a Chinese, Japanese, or Korean candidate is out at its first malformed sequence, and the cheapest candidate wins. A guess's confidence is its share of the probability the costs give, so it is high when one candidate is far cheaper than the next.

`Hints` has three optional fields: `tld` takes a top-level domain or host name (the last label is used, ASCII case-insensitively) and makes the encodings of its languages more likely; `language` takes a BCP 47 tag such as `"ru"`, `"zh-TW"`, or `"sr-Latn"` as `<html lang>` or `Content-Language` gives it; and `allow_utf8 = false` keeps UTF-8 out of the guesses.

## Rank the guesses

```zig
var out: [encoding.Detector.candidates.len]encoding.detect.Guess = undefined;
const ranked = detector.guesses(.{ .allow_utf8 = false }, &out);
// ranked is most likely first; confidences add up to 1.
```

`guesses` fills `out` with as many candidates as fit, most likely first. Encodings that cannot be the answer, such as a CJK encoding that met a malformed sequence, are left out. The returned slice is never empty. `Detector.candidates` is the full candidate list, and `DetectorWith(tables)` is public for the scoring harness that measures other models.

# Correctness

The Encoding Standard is the specification, word for word: its decoder and encoder algorithms, its error handling, its label table, and its byte order mark rules. The tables are generated from the standard's own index files, vendored unmodified, and the tests check every entry of every index in both directions, and every code point no index has.

## Web-platform-tests

The browsers' encoding tests run against the package built as WebAssembly, behind a small `TextDecoder` and `TextEncoder` shim that calls `decodeToUtf16` and `encodeFromUtf16`; `TextEncoderStream` joins split surrogates in JavaScript, so the run does not exercise split-character encoding. 1,139,868 subtests pass and none fail. Twelve files are skipped: four reftests, two crash tests, a data page another test loads, and five tests that need a server, real frames, or WebIDL interface objects.

## encoding_rs

Every decoder in the standard is compared with encoding_rs on generated input, on every two-byte sequence whose first byte is 0x80 or above, and on the four-byte sequences of the bytes that start, continue, and end multi-byte characters, in both error modes and with every byte order mark option. Every encoder in the standard is compared on generated input in both error modes, and on every code point of planes 0 to 2, from UTF-8 in html mode and from UTF-16 in fatal mode. The output, the decoders' error positions, the characters the encoders report, and every label agree. One position differs: where an ESC cuts an ISO-2022-JP character short, this package reports the fatal error after the ESC, which the decoder has read, and encoding_rs before it.

## Reference codecs

The tests hold a second set of codecs, written from the standard's text without the package's source, as plain and slow as the standard. Every codec is compared with them on generated input: any split into calls and any size of output buffer must give the same output and the same errors. An error's position must match, or be the start of the call that reports it when earlier calls read past it. `just fuzz` runs the same tests with new seeds for as long as you give it. Decoders read untrusted bytes, so they keep Zig's safety checks on in safe builds.

## x86-64 dispatch

On x86-64, the tests run for each CPU level the machine runs with run-time dispatch off, and for baseline with the default run-time dispatch, so both the fixed-level kernels and the dispatched set are tested.

## Big-endian and aarch64

The tests run on s390x and aarch64 under qemu, so the byte-order paths and the NEON code are tested; their speed is not measured. On s390x, two exhaustive tests are left out and the generated tests run a tenth of the inputs.

# Performance

Measured on one machine: an Intel Xeon (Ice Lake server) at 2.60 GHz, a 4-vCPU cloud VM with AVX-512, Linux 6.1. The comparison with encoding_rs is from December 2026, with Zig 0.17.1; the tables under "Against ICU, iconv, and Go" and "Other CPUs" are from November 2026, with Zig 0.16. The host is shared, so read the ratios rather than the absolute speeds. Each arm runs as a server pinned to one core, every arm times a row back to back in an order that rotates, and a row's ratio is the median of ten paired rounds; `bench/README.md` has the method. Above 1x, this package is faster.

## Against encoding_rs

encoding_rs 0.8.44, built by Rust 1.99.1 for the default x86-64 target, with its own SSE2 code; this package built for the host CPU. Inputs of 4 KiB to 1 MiB: the geometric mean of each family's encodings and inputs, in GB/s of input and as a multiple of encoding_rs's speed. Single-byte is the standard's 28 single-byte encodings.

Realistic text, web pages, mail, subtitles, and CSV, written from Wikipedia articles in each encoding's language:

| Family                | Decode to UTF-8 | Decode to UTF-16 | Encode from UTF-8 | Encode from UTF-16 |
| --------------------- | --------------: | ---------------: | ----------------: | -----------------: |
| UTF-8                 |    13.89, 1.32x |      4.56, 4.37x |      13.63, 0.23x |       9.74, 10.22x |
| UTF-16LE and UTF-16BE |     7.29, 6.32x |    39.08, 18.56x |                   |                    |
| Single-byte (the 28)  |     4.00, 4.01x |      6.57, 4.00x |       2.15, 4.31x |        6.94, 5.62x |
| Japanese              |     0.65, 1.65x |      1.12, 2.36x |       0.50, 8.25x |       0.61, 11.80x |
| Chinese               |     0.70, 1.84x |      0.87, 1.66x |      0.54, 22.91x |       0.77, 37.26x |
| Korean                |     0.67, 1.12x |      0.81, 1.34x |       0.55, 5.16x |        0.90, 7.67x |

Synthetic text: English ASCII only, the language's non-ASCII characters only, the two alternating, and random bytes:

| Family                | Decode to UTF-8 | Decode to UTF-16 | Encode from UTF-8 | Encode from UTF-16 |
| --------------------- | --------------: | ---------------: | ----------------: | -----------------: |
| UTF-8                 |     6.34, 1.23x |      3.65, 3.23x |      15.47, 0.32x |      13.82, 10.48x |
| UTF-16LE and UTF-16BE |     7.75, 5.78x |     19.10, 9.57x |                   |                    |
| Single-byte (the 28)  |     5.82, 7.27x |      7.10, 5.64x |       2.27, 5.56x |        4.44, 6.29x |
| Japanese              |     1.27, 2.33x |      1.56, 2.76x |       0.95, 5.04x |        1.20, 6.28x |
| Chinese               |     1.26, 1.98x |      1.32, 1.85x |      1.11, 10.73x |       1.29, 12.54x |
| Korean                |     1.31, 1.46x |      1.40, 1.62x |       1.14, 3.50x |        1.51, 4.63x |

UTF-16 has no encoder in the standard. Encoding UTF-8 to UTF-8 is a copy for encoding_rs, whose input is a Rust `&str` and already valid; this package validates it.

Calls on 16 bytes, which measure the cost of starting a call, median nanoseconds over the family's encodings and shapes, this package / encoding_rs:

| Family                | Decode to UTF-8 | Decode to UTF-16 | Encode from UTF-8 | Encode from UTF-16 |
| --------------------- | --------------: | ---------------: | ----------------: | -----------------: |
| UTF-8                 |     15.3 / 16.1 |      16.7 / 17.3 |        11.7 / 9.2 |        13.0 / 16.0 |
| UTF-16LE and UTF-16BE |     12.4 / 19.8 |      10.5 / 20.5 |                   |                    |
| Single-byte (the 28)  |      8.1 / 14.1 |       8.1 / 13.8 |        8.5 / 14.7 |         9.7 / 15.8 |
| Japanese              |     29.2 / 30.8 |      24.0 / 32.9 |       23.2 / 27.1 |        20.9 / 28.8 |
| Chinese               |      7.8 / 15.0 |       8.6 / 15.5 |        8.1 / 13.1 |         8.8 / 14.6 |
| Korean                |      7.2 / 13.9 |       8.2 / 15.1 |        8.0 / 12.5 |         9.0 / 14.2 |

Over every row encoding_rs has, 6,688 of them (each encoding, operation, shape, and size from 16 bytes to 1 MiB), this package is 3.60x encoding_rs's speed, geometric mean: 3.17x decoding and 4.12x encoding. 102 rows are slower beyond their 95% interval, 44 of them UTF-8 to UTF-8.

Where encoding_rs is faster:

- Encoding UTF-8 as UTF-8, 0.11 to 0.81x, for the reason above.
- Shift_JIS decode to UTF-8, and Big5 decode, of Japanese and Chinese text from 64 bytes to 4 KiB: 0.76 to 0.96x on 30 rows. From 64 KiB up they are 1.1 to 2.9x, but for Big5 CSV to UTF-16 (0.88x).
- Single-byte decode to UTF-8 of Latin text with few accented letters at 256 bytes to 4 KiB, and of macintosh at 4 to 64 KiB: 0.81 to 0.94x on 14 rows.
- x-user-defined at 16 bytes (0.77 to 0.87x on 4 rows) and UTF-16 decode of 64 random bytes (0.67 to 0.88x on 3).
- Six more rows at 0.90 to 0.97x: UTF-8 decode of ASCII from 64 KiB up, EUC-KR mail decode at 4 KiB, and encoding a few UTF-8 inputs of 256 bytes to ISO-8859-15 and windows-1254.
- Size: see below.

## Against ICU, iconv, and Go

Measured in November 2026, with Zig 0.16. ICU 78, glibc's iconv, GNU libiconv, and Go's golang.org/x/text, each on the rows where its output matches the standard's (their tables and error handling differ in places, so 3 to 8% of each one's rows are left out):

| Direction |                        ICU |               glibc iconv |              GNU libiconv |                 Go x/text |
| --------- | -------------------------: | ------------------------: | ------------------------: | ------------------------: |
| Decode    |  5.38x (20 of 3,302 below) | 11.89x (6 of 3,214 below) | 17.36x (1 of 3,124 below) |  6.62x (5 of 1,680 below) |
| Encode    | 5.01x (272 of 3,160 below) | 8.89x (14 of 3,186 below) |  9.46x (7 of 3,092 below) | 6.47x (12 of 1,576 below) |

Each cell is the geometric mean of this package's speed over the other's across every row both have, with the rows where the other is faster beyond the interval. ICU is the one that wins rows: it encodes non-ASCII-heavy text into the single-byte encodings whose letters lie scattered through the table (ISO-8859-2, windows-1250, KOI8-R, and the like) up to 1.7 times as fast, with a reverse table this package does without, and it is up to 1.6 times as fast on some GBK, Shift_JIS, and EUC-KR rows of non-ASCII-heavy text. Go's x/text has no UTF-16 operations. A call on 16 bytes costs about 10 ns here, median over every row, against 36 to 97 ns in ICU, 85 to 122 ns in either iconv, and 36 ns in x/text.

## Other CPUs

Everything above is this package built for the host CPU, which has AVX-512, against encoding_rs built for SSE2. Built for x86-64-v3 (AVX2) or baseline x86-64 (SSE2) and run on the same machine, on every row of 64 KiB and of 16 bytes, the geometric mean of the ratio to encoding_rs:

| Family and direction | Host, 64 KiB | x86-64-v3 | Baseline | Host, 16 bytes | x86-64-v3 | Baseline |
| -------------------- | -----------: | --------: | -------: | -------------: | --------: | -------: |
| UTF-8 decode         |        2.33x |     2.38x |    2.35x |          1.35x |     1.28x |    1.19x |
| UTF-16 decode        |        6.82x |     7.14x |    5.76x |          1.45x |     1.48x |    1.41x |
| Single-byte decode   |        7.60x |     5.51x |    3.24x |          1.90x |     1.55x |    1.40x |
| Single-byte encode   |        7.11x |     5.49x |    3.99x |          2.27x |     1.98x |    1.80x |
| Japanese decode      |        2.71x |     2.86x |    2.85x |          1.31x |     1.32x |    1.34x |
| Japanese encode      |       10.03x |     9.87x |    7.87x |          2.86x |     2.82x |    2.63x |
| Chinese decode       |        2.20x |     2.21x |    2.08x |          1.41x |     1.39x |    1.26x |
| Chinese encode       |       24.25x |    23.54x |   19.25x |          4.55x |     4.50x |    4.12x |
| Korean decode        |        1.52x |     1.49x |    1.52x |          1.45x |     1.40x |    1.31x |
| Korean encode        |        4.87x |     4.69x |    3.98x |          2.56x |     2.48x |    2.34x |
| Every row            |        6.69x |     5.39x |    3.81x |          2.05x |     1.80x |    1.65x |

(UTF-8 to UTF-8 is left out. The three builds were timed in one run of their own, in November, so the host columns differ from the tables above.) Every conversion between UTF-8 and UTF-16, the single-byte encodings' included, goes through baskingspot/utf, which on a generic build picks its AVX-512 kernels at run time, so those keep their speed. The single-byte loops lose the most, in their own table lookups: at baseline, without SSSE3's byte shuffle, Latin text with the odd accented letter decodes to UTF-8 at 0.72 to 1.00x encoding_rs's speed at 64 KiB in macintosh, windows-1252, and ISO-8859-3, -14, and -15. Built for x86-64-v3, no single-byte decode row of 64 KiB is below encoding_rs.

## Size

Every encoding's tables take 307,099 bytes in a program that links them all, against encoding_rs's 124,497: 2.5 times as much. Nearly all of it is the Chinese, Japanese, and Korean indexes. Their decode tables are flat or paged arrays, faster to read than encoding_rs's compressed ranges, and their encode tables are a ranked bitmap per block of code points, where encoding_rs searches its decode tables; that is where encoding 3.5 to 37 times as fast comes from. A program that never encodes links no encode table.

What a small program that converts stdin links, in ReleaseSmall, net of one that only copies stdin to stdout, in bytes of `.rodata` + `.text`:

| Program                          | x86-64 with AVX-512 |        x86-64-v3 | x86-64-v3, no dispatch |  x86-64 baseline | baseline, no dispatch |          aarch64 |
| -------------------------------- | ------------------: | ---------------: | ---------------------: | ---------------: | --------------------: | ---------------: |
| `Decoder`, any encoding by label |    185,691 + 32,143 | 228,342 + 52,809 |       221,501 + 38,469 | 242,408 + 78,577 |      184,416 + 30,934 | 220,752 + 33,724 |
| `Encoder`, any encoding by label |    167,053 + 18,497 | 175,754 + 28,844 |       170,057 + 21,741 | 176,672 + 46,521 |      166,032 + 22,468 | 169,776 + 23,048 |
| `DecoderFor(&.{.windows_1252})`  |         276 + 1,534 |   13,157 + 8,786 |          9,296 + 5,122 |  13,549 + 13,151 |           480 + 6,357 |    9,168 + 3,436 |
| `EncoderFor(&.{.windows_1252})`  |         952 + 5,093 |   8,961 + 11,767 |          4,480 + 6,858 |   9,648 + 20,456 |           512 + 8,588 |    4,416 + 6,988 |
| `DecoderFor(&.{.shift_jis})`     |      16,626 + 2,559 |   16,618 + 2,564 |         16,618 + 2,564 |   16,592 + 2,484 |        16,592 + 2,484 |   16,592 + 2,580 |
| `DecoderFor(&.{.gb18030})`       |      48,850 + 3,550 |   48,842 + 3,554 |         48,842 + 3,554 |   48,832 + 3,477 |        48,832 + 3,477 |   48,800 + 3,460 |
| `DecoderFor(&.{.euc_kr})`        |      47,636 + 2,471 |   47,634 + 2,479 |         47,634 + 2,479 |   47,616 + 2,415 |        47,616 + 2,415 |   47,616 + 2,476 |

Every conversion between UTF-8 and UTF-16, the single-byte encodings' included, is baskingspot/utf's. Built for a generic x86-64 CPU, an x86-64 level or the baseline, utf picks its SIMD kernels at run time and links them for every level above the target's: that is most of what the x86-64-v3 and baseline columns add over the native one. Build with `.dispatch = false` (`b.dependency("encoding", .{ .dispatch = false })`, or `-Ddispatch=false`) to link only the target's own kernels: a one-encoding windows-1252 decoder is then 7 to 14 KB instead of 22 to 27 KB, but a baseline binary runs SSE2 code on every CPU. A native or named CPU never dispatches. encoding_rs has no build for fewer encodings: a program that uses it links all of its tables.

## Detection

Against chardetng 0.1.17, Firefox's detector, and uchardet 0.0.8, on 60,810 windows of 16 to 4096 bytes and 1,870 whole articles in 25 encodings and 56 languages, from Wikipedia articles held out from training. Every arm guesses each sample with a fresh detector and no hints. Accuracy is the share of samples whose guess decodes them to the right text, averaged over the encodings; speed is pinned to one core, the median of five runs.

| Detector     | 16 bytes | 32 bytes | 64 bytes | 128 bytes | whole articles |  Tables | Speed, whole articles | A 32-byte call |
| ------------ | -------: | -------: | -------: | --------: | -------------: | ------: | --------------------: | -------------: |
| this package |    92.3% |    95.4% |    97.5% |     98.7% |          99.7% | 32.3 KB |             70.4 MB/s |         4.8 µs |
| chardetng    |    88.9% |    93.0% |    94.2% |     95.9% |          98.6% | 29.3 KB |              9.6 MB/s |         7.0 µs |
| uchardet     |    81.0% |    91.4% |    93.6% |     94.2% |          92.5% |  136 KB |              4.8 MB/s |        11.4 µs |

Half of each encoding's articles are guessed right, and stay right, from the first 16 bytes. chardetng is still ahead on short windows-1252 (96% to 94% at 16 bytes), on short Central European text (windows-1250 and ISO-8859-2: about 90% to 76% at 16 bytes, level from 256), on ISO-8859-4 at 16 bytes (67% to 59%), and on long Greek in ISO-8859-7, which this package reads as windows-1253 (100% to 95% on whole articles; the two differ in a few letters such as Ά). Elsewhere it is ahead or level, but for a point in a few cells, and furthest ahead on the Baltic encodings, Turkish, Hebrew, and Arabic. The test text is encyclopedic prose; real pages add markup, which reads as ASCII to every candidate alike.

## Not measured

- Speed on aarch64. The NEON paths are tested under qemu, not timed; on aarch64 only the sizes above are measured.
- Other x86-64 machines, AMD's included, other operating systems, and dedicated hardware: every number here is from one shared VM.
- Big-endian speed (s390x is tested under qemu only).
- Peak memory: a program converting the benchmark corpus peaks at 32 MiB with this package and 29 to 38 MiB with the others, nearly all of it the inputs, so it tells little apart.

# Limits

encoding leaves out the following:

- UTF-7, ISO-2022-KR, ISO-2022-CN, HZ, and the other encodings the standard maps to replacement or leaves out. `Encoding.forLabel` returns `.replacement` for labels the standard maps there, such as `"iso-2022-kr"`, and null for labels outside its table. EBCDIC and the rest of the IBM and Mac code pages are not included; IBM437 and IBM850 are the only code pages outside the standard.
- An encoder for UTF-16LE, UTF-16BE, or replacement. The standard defines none, so `Encoding.outputEncoding` returns `.utf_8` and `Encoder` writes UTF-8.
- Normalization, case mapping, and collation. The library only decodes and encodes bytes.
- An allocating API. Every output buffer belongs to the caller. A whole-buffer call returns `error.NoSpaceLeft` when the output does not fit the destination, and a streaming call stops with `.output_full` until the caller supplies room.
- UTF-16 stream adapters. `DecodingReader` and `EncodingWriter` wrap `std.Io.Reader` and `std.Io.Writer` over UTF-8; use `Decoder.decodeToUtf16` or `Encoder.encodeFromUtf16` directly for UTF-16.
- Detection outside the candidate set. `Detector` chooses among UTF-8, Shift_JIS, EUC-JP, ISO-2022-JP, EUC-KR, Big5, GBK, windows-874, windows-1250 through windows-1258, ISO-8859-2, -4, -5, -6, -7, -8 (visual Hebrew), and -13, KOI8-U, and IBM866. KOI8-R, ISO-8859-8-I, and gb18030 come out as KOI8-U, windows-1255, and GBK; ISO-8859-1 and ISO-8859-15 come out as windows-1252. UTF-16 is found by its byte order mark with `Encoding.forBom`, not by `Detector`. The detector keeps 864 bytes of state and no input; its per-byte counters wrap after 4 GiB of one byte.
- Detection models outside the trained languages. The corpus is Wikipedia prose in 56 languages; real pages add markup, which reads as ASCII to every candidate alike. `DetectorWith` takes another model for the scoring harness.
