# encoding

Legacy text encodings in Zig with no C: the WHATWG Encoding Standard's Shift_JIS, GBK, Big5, EUC-KR, windows-125x, and the rest.

This project is incubating. It is unstable, its API will change, and it is not ready to depend on.

encoding decodes legacy text to UTF-8 or UTF-16 and encodes it back, for every encoding in the [Encoding Standard](https://encoding.spec.whatwg.org/), the one browsers implement. It does the job Rust's [encoding_rs](https://github.com/hsivonen/encoding_rs) and Go's [golang.org/x/text/encoding](https://pkg.go.dev/golang.org/x/text/encoding) do, as a Zig package:

- Decoders and encoders that stream: they take input in as many pieces as it comes, write into buffers you own, and never allocate.
- `DecoderFor` and `EncoderFor`, specialized at compile time to the encodings you name, so a program links only their code and tables.
- `Detector`, a charset detector for bytes with no label, in the manner of Firefox's chardetng.
- The standard's label table (`"sjis"`, `"latin1"`, `"cp1252"`, ...), byte order mark sniffing, and its two error modes: replace (U+FFFD when decoding, `&#NNNN;` when encoding) or stop and report.

## Encodings

| Family               | Encodings                                                                                                                                              |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Unicode              | UTF-8, UTF-16LE, UTF-16BE                                                                                                                              |
| Japanese             | Shift_JIS, EUC-JP, ISO-2022-JP                                                                                                                         |
| Chinese              | GBK, gb18030 (with its four-byte ranges), Big5 (with the HKSCS extensions the standard includes)                                                       |
| Korean               | EUC-KR                                                                                                                                                 |
| Single-byte          | IBM866, ISO-8859-2 to -8, ISO-8859-8-I, ISO-8859-10, -13, -14, -15, -16, KOI8-R, KOI8-U, macintosh, windows-874, windows-1250 to -1258, x-mac-cyrillic |
| Special              | replacement, x-user-defined                                                                                                                            |
| Outside the standard | IBM437 and IBM850, from Unicode's mappings of the IBM code pages, for ZIP file names and DOS text                                                      |

Every one decodes. The standard defines no encoder for UTF-16LE, UTF-16BE, or replacement: an `Encoder` for them writes UTF-8, as the standard says. IBM437 and IBM850 have no labels; name them as `.ibm437` and `.ibm850`.

Not here: UTF-7, ISO-2022-KR, ISO-2022-CN, HZ, and the other encodings the standard maps to replacement or leaves out; EBCDIC and the rest of the IBM and Mac code pages; normalization, case mapping, and collation.

## Install

There are no releases yet. Fetch the main branch:

```sh
zig fetch --save git+https://github.com/baskingspot/encoding
```

Add the module in `build.zig`:

```zig
const encoding = b.dependency("encoding", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("encoding", encoding.module("encoding"));
```

It builds with Zig 0.17 and depends on [baskingspot/utf](https://github.com/baskingspot/utf) for UTF-8 and UTF-16.

## Use

### Decode

```zig
const encoding = @import("encoding");

const enc = encoding.Encoding.forLabel("shift_jis") orelse return error.UnknownLabel;
var decoder: encoding.Decoder = .init(enc, .{});
var out: [4096]u8 = undefined;
var rest: []const u8 = input;
while (true) {
    const r = decoder.decodeToUtf8(rest, &out, true);
    try writer.writeAll(out[0..r.written]);
    rest = rest[r.read..];
    if (r.status == .input_empty) break; // else .output_full: go round again
}
```

Each call reads what it can of the input, writes what fits, and says why it stopped. For input that arrives in pieces, pass each piece with `last` false and the final one with `last` true; a character cut between two pieces comes out whole, and any split gives the same output as one call. `decodeToUtf16` writes UTF-16 instead. `decoder.maxUtf8Len(n)` and `maxUtf16Len(n)` give a buffer size that always takes `n` bytes in one call.

`Decoder.Options` picks the error mode, `.replacement` (U+FFFD for each malformed sequence) or `.fatal` (stop with `.malformed` and its position), and what to do with a byte order mark: `.sniff`, the default, is the standard's "decode", where a UTF-8 or UTF-16 mark overrides the label; `.remove` strips only the encoding's own mark, as `TextDecoder` does; `.keep` decodes it like any other bytes.

### Decode one encoding

`Decoder` can decode any encoding, chosen at run time, so it links every encoding's tables. When the encodings are known at compile time, `DecoderFor` links only theirs:

```zig
const Windows1252 = encoding.DecoderFor(&.{.windows_1252});
var decoder: Windows1252 = .init(.windows_1252, .{ .bom = .remove });
```

It has the same calls and results as `Decoder`, which is `DecoderFor(&encoding.implemented)`. A set without UTF-8, UTF-16BE, and UTF-16LE (`encoding.bom_encodings`) cannot sniff, so its options name `.remove` or `.keep`. `EncoderFor` does the same for encoders.

### Encode

```zig
var encoder: encoding.Encoder = .init(.shift_jis, .{});
const buf = try gpa.alloc(u8, encoder.maxLenFromUtf8(text.len).?);
defer gpa.free(buf);
const r = encoder.encodeFromUtf8(text, buf, true);
// buf[0..r.written] is Shift_JIS, with &#NNNN; for each character it lacks.
```

`encodeFromUtf16` reads UTF-16. Ill-formed input reads as U+FFFD, as the standard's decoders do. With `.mode = .fatal` the encoder stops at a character the encoding lacks, with status `.unmappable` and the character in `r.unmappable`, and can go on from there.

### Detect

```zig
var detector: encoding.Detector = .init();
detector.feed(bytes); // as many times as the input takes
const guess = detector.guess(.{ .tld = "jp" });
var decoder: encoding.Decoder = .init(guess.encoding, .{});
```

The guess is one of the encodings unlabeled web content used: UTF-8, Shift_JIS, EUC-JP, ISO-2022-JP, EUC-KR, Big5, GBK, windows-874, windows-1250 to -1258, ISO-8859-2, -4, -5, -6, -7, -8, and -13, KOI8-U, and IBM866, with a confidence from 0 to 1; `guesses` ranks them all. The hints, a top-level domain or a declared language (`.language = "ru"`), settle short or ambiguous input, and `.allow_utf8 = false` keeps UTF-8 out. UTF-16 is found by its byte order mark, with `Encoding.forBom`, before detection. The detector keeps 864 bytes of state and none of the input.

### Convert a whole buffer, or a stream

```zig
// A whole buffer in one call. The first argument is the decoder type:
// `Decoder` takes any encoding, `DecoderFor(&.{.shift_jis})` links only Shift_JIS.
const r = try encoding.decodeToUtf8(encoding.Decoder, enc, bytes, &out, .{});
// r.text is the UTF-8; r.encoding the encoding decoded, which a byte order mark can change.

// Streams: decode what a reader reads...
var dr: encoding.DecodingReader(encoding.Decoder) = .init(in, .init(enc, .{}), &.{});
_ = try dr.interface.streamRemaining(out_writer);

// ...or encode what you write.
var ew: encoding.EncodingWriter(encoding.Encoder) = .init(out_writer, .init(.shift_jis, .{}), &buf);
try ew.interface.print("{s}\n", .{text});
try ew.end();
try out_writer.flush();
```

`decodeToUtf8`, `decodeToUtf16`, `encodeFromUtf8`, and `encodeFromUtf16` convert all of their input or fail with `error.NoSpaceLeft`; a buffer of the type's `maxUtf8Len` (or `maxUtf16Len`, `maxLenFromUtf8`, `maxLenFromUtf16`) always fits. In fatal mode the result also carries the first error and where it is in the input, in `malformed` or `unmappable`. They cost the same as calling a decoder or encoder yourself.

`DecodingReader` is a `std.Io.Reader` of UTF-8 over another reader's bytes, and `EncodingWriter` a `std.Io.Writer` that encodes the UTF-8 written to it onto another writer. Both work over buffers you give them, of any size. A fatal error ends a read or write with `ReadFailed` or `WriteFailed`, and its position from the start of the stream is in `malformed` or `unmappable`. `end` finishes an `EncodingWriter`'s stream (a cut-off character, ISO-2022-JP's return to ASCII) but does not flush the writer under it.

## Correctness

The Encoding Standard is the specification, word for word: its decoder and encoder algorithms, its error handling, its label table, and its byte order mark rules. The tables are generated from the standard's own index files, vendored unmodified, and the tests check every entry of every index in both directions, and every code point no index has.

- **web-platform-tests.** The browsers' encoding tests run against the package built as WebAssembly, behind a small `TextDecoder` and `TextEncoder` shim. 1,139,861 subtests pass. One fails, where the test expects a fatal streaming error to drop the unread input and the standard keeps it. Twelve files are skipped: five need a browser or a server, and seven are reftests or manual pages.
- **encoding_rs, differentially.** Every decoder and encoder is compared with encoding_rs on generated input and on every two-byte sequence, the four-byte sequences of the bytes that start, continue, and end multi-byte characters, and every code point of planes 0 to 2, in both error modes and with every byte order mark option. They agree on all of it and on every label. One count differs: where an ESC cuts an ISO-2022-JP character short, this package reports the fatal error after the ESC, which the decoder has read, and encoding_rs before it.
- **Reference codecs.** The tests hold a second set of codecs, written from the standard's text without the package's source, as plain and slow as the standard. Every codec is compared with them on generated input: any split into calls and any size of output buffer must give the same output and the same errors at the same positions. `just fuzz` runs the same tests with new seeds for as long as you give it. Decoders read untrusted bytes, so they keep Zig's safety checks on in safe builds.
- **Big-endian and aarch64.** The tests run on s390x and aarch64 under qemu, so the byte-order paths and the NEON code are tested; their speed is not measured.

## Performance

Measured on one machine: an Intel Xeon (Ice Lake server) at 2.60 GHz, a 4-vCPU cloud VM with AVX-512, Linux 6.1. The comparison with encoding_rs is from December 2026, with Zig 0.17.1; the tables under "Against ICU, iconv, and Go" and "Other CPUs" are from November 2026, with Zig 0.16. The host is shared, so read the ratios rather than the absolute speeds. Each arm runs as a server pinned to one core, every arm times a row back to back in an order that rotates, and a row's ratio is the median of ten paired rounds; `bench/README.md` has the method. Above 1x, this package is faster.

### Against encoding_rs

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

### Against ICU, iconv, and Go

Measured in November 2026, with Zig 0.16. ICU 78, glibc's iconv, GNU libiconv, and Go's golang.org/x/text, each on the rows where its output matches the standard's (their tables and error handling differ in places, so 3 to 8% of each one's rows are left out):

| Direction |                        ICU |               glibc iconv |              GNU libiconv |                 Go x/text |
| --------- | -------------------------: | ------------------------: | ------------------------: | ------------------------: |
| Decode    |  5.38x (20 of 3,302 below) | 11.89x (6 of 3,214 below) | 17.36x (1 of 3,124 below) |  6.62x (5 of 1,680 below) |
| Encode    | 5.01x (272 of 3,160 below) | 8.89x (14 of 3,186 below) |  9.46x (7 of 3,092 below) | 6.47x (12 of 1,576 below) |

Each cell is the geometric mean of this package's speed over the other's across every row both have, with the rows where the other is faster beyond the interval. ICU is the one that wins rows: it encodes non-ASCII-heavy text into the single-byte encodings whose letters lie scattered through the table (ISO-8859-2, windows-1250, KOI8-R, and the like) up to 1.7 times as fast, with a reverse table this package does without, and it is up to 1.6 times as fast on some GBK, Shift_JIS, and EUC-KR rows of non-ASCII-heavy text. Go's x/text has no UTF-16 operations. A call on 16 bytes costs about 10 ns here, median over every row, against 36 to 97 ns in ICU, 85 to 122 ns in either iconv, and 36 ns in x/text.

### Other CPUs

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

### Size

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

### Detection

Against chardetng 0.1.17, Firefox's detector, and uchardet 0.0.8, on 60,810 windows of 16 to 4096 bytes and 1,870 whole articles in 25 encodings and 56 languages, from Wikipedia articles held out from training. Every arm guesses each sample with a fresh detector and no hints. Accuracy is the share of samples whose guess decodes them to the right text, averaged over the encodings; speed is pinned to one core, the median of five runs.

| Detector     | 16 bytes | 32 bytes | 64 bytes | 128 bytes | whole articles |  Tables | Speed, whole articles | A 32-byte call |
| ------------ | -------: | -------: | -------: | --------: | -------------: | ------: | --------------------: | -------------: |
| this package |    92.3% |    95.4% |    97.5% |     98.7% |          99.7% | 32.3 KB |             70.4 MB/s |         4.8 µs |
| chardetng    |    88.9% |    93.0% |    94.2% |     95.9% |          98.6% | 29.3 KB |              9.6 MB/s |         7.0 µs |
| uchardet     |    81.0% |    91.4% |    93.6% |     94.2% |          92.5% |  136 KB |              4.8 MB/s |        11.4 µs |

Half of each encoding's articles are guessed right, and stay right, from the first 16 bytes. chardetng is still ahead on short windows-1252 (96% to 94% at 16 bytes), on short Central European text (windows-1250 and ISO-8859-2: about 90% to 76% at 16 bytes, level from 256), on ISO-8859-4 at 16 bytes (67% to 59%), and on long Greek in ISO-8859-7, which this package reads as windows-1253 (100% to 95% on whole articles; the two differ in a few letters such as Ά). Elsewhere it is ahead or level, but for a point in a few cells, and furthest ahead on the Baltic encodings, Turkish, Hebrew, and Arabic. The test text is encyclopedic prose; real pages add markup, which reads as ASCII to every candidate alike.

### Not measured

- Speed on aarch64. The NEON paths are tested under qemu, not timed; on aarch64 only the sizes above are measured.
- Other x86-64 machines, AMD's included, other operating systems, and dedicated hardware: every number here is from one shared VM.
- Big-endian speed (s390x is tested under qemu only).
- Peak memory: a program converting the benchmark corpus peaks at 32 MiB with this package and 29 to 38 MiB with the others, nearly all of it the inputs, so it tells little apart.

## Work on it

Direnv loads the dev shell, and `just` lists the recipes. `just ci` runs what CI runs: `just test`, which builds the tests with bs, our Zig compiler, and takes a few seconds; the same tests built by Zig, for each x86-64 level and for big-endian s390x and aarch64 under qemu; lint; a check that the generated tables are current; a differential against encoding_rs; and the web-platform-tests encoding tests. Tests build in Debug only.

`just bench-compare` benchmarks against encoding_rs, ICU, glibc iconv, GNU libiconv, and Go's x/text; [`bench/README.md`](bench/README.md) describes the arms, the corpus, and the method. `just detect-score` scores the detector against chardetng and uchardet; [`test/detect/README.md`](test/detect/README.md) describes its corpus and trainer. Third-party material and its licenses are in [`THIRD_PARTY.md`](THIRD_PARTY.md), and changes in [`CHANGELOG.md`](CHANGELOG.md).

## License

MIT. See [`LICENSE`](LICENSE).
