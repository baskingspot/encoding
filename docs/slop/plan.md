# Plan

encoding is the WHATWG Encoding Standard as a Zig package: decode legacy
text to UTF-8 or UTF-16 and encode it back, with no C, no allocation,
streaming, and encoding_rs's speed or better. Plus the IBM code pages ZIP
filenames need, and charset detection for text with no label. This file is
the scope, the API, the decisions with their reasons and numbers, and what
is open. Update it when a decision lands.

`codecs.md` is what a codec family must do and how to add one; `comptime.md`
is how `DecoderFor` and `EncoderFor` are built. The numbers below are from
the results file each names, as measured on its date; README.md has the
current ones.

## Scope: phase 1

All of it is implemented.

- **Every encoding in the standard**, both directions where the standard
  defines an encoder:
  - Multi-byte: Shift_JIS, EUC-JP, ISO-2022-JP, GBK, gb18030 (with its
    four-byte ranges), Big5 (HKSCS as the standard defines it), EUC-KR.
  - Single-byte: IBM866, ISO-8859-2 through -16 as listed (including
    ISO-8859-8-I), KOI8-R, KOI8-U, macintosh, x-mac-cyrillic, windows-874,
    windows-1250 through -1258.
  - UTF-8, UTF-16LE, UTF-16BE, replacement, x-user-defined.
- **Labels**: the standard's label table (`"sjis"`, `"latin1"`,
  `"cp1252"`, ...) to an encoding, case- and whitespace-insensitive, and
  each encoding's canonical name.
- **BOM sniffing** and the standard's decode, UTF-8 decode, and "decode
  without BOM" entry points.
- **Error modes**: replacement (U+FFFD on decode, numeric character
  references on encode, as the standard's HTML mode does) and fatal (stop and
  report the position).
- **Outside the standard**, because real data needs them:
  - IBM code page 437, for ZIP filenames without the UTF-8 flag, and 850.
  - **Detection**: guess the encoding of unlabeled bytes, as Firefox's
    chardetng does: a confidence-ranked guess with an optional top-level
    domain and declared-language hint.

## Not in phase 1

- EBCDIC and the rest of Go's IBM and Mac code pages: add one when a user
  asks, from its published table.
- UTF-7, ISO-2022-KR and -CN, HZ, and other encodings the standard maps to
  replacement or omits: they are attack surface the web removed.
- Unicode normalization, case mapping, and collation: separate libraries.

## API

Modeled on encoding_rs's, in Zig's terms. Nothing allocates: callers own
every buffer.

- `Encoding`: one value per encoding, with `forLabel(label) ?Encoding`,
  `name()`, `outputEncoding()`, and `forBom(bytes)`. IBM437 and IBM850 have
  no labels.
- `Decoder` and `Encoder`: small structs holding the streaming state (a
  pending lead byte, ISO-2022-JP's mode). `decodeToUtf8(src, dst, last)` and
  `decodeToUtf16(src, dst, last)` return how much they read and wrote and
  whether they stopped for output space, input, or (in fatal mode) an error,
  whose `read` ends just past the malformed sequence. Encoders mirror them
  from UTF-8 and UTF-16, and read ill-formed input as U+FFFD, as the
  standard's UTF-8 decoder and its "convert to a scalar value" do.
- `Decoder.Options` has `mode` (`.replacement` or `.fatal`) and `bom`:
  `.sniff` is the standard's decode (a byte order mark picks UTF-8 or UTF-16
  and is removed), `.remove` its "UTF-8 decode" and TextDecoder's default
  (only the encoding's own mark is removed), `.keep` "decode without BOM".
  `Encoder.Options` has `mode`: `.html` (numeric character references) or
  `.fatal`.
- `DecoderFor(encodings)` and `EncoderFor(encodings)`: `Decoder` and
  `Encoder` specialized at compile time to a set of encodings, so a program
  links only those families' code and tables. `Decoder` is
  `DecoderFor(&implemented)` and `Encoder` is `EncoderFor(&implemented)`,
  with the same calls, results, and streaming contract. Any order and
  repeats give the same type. An empty set is a compile error, and an
  encoding outside the set panics in `init`. A set that holds
  `bom_encodings` takes `Decoder.Options`; any other takes
  `OptionsWithoutSniff`, whose `bom` is `.remove` or `.keep` with no default.
- `maxUtf8Len(n)`, `maxUtf16Len(n)`, and the encoders' `maxLenFromUtf8(n)`
  and `maxLenFromUtf16(n)` say how big an output buffer a call needs.
- One-call conversions (`src/convert.zig`): `decodeToUtf8(D, enc, src,
  dst, options)`, `decodeToUtf16`, `encodeFromUtf8(E, ...)`, and
  `encodeFromUtf16`. They return `Decoded(Unit)` (`text`, `encoding`, and in
  fatal mode `malformed`) or `Encoded` (`bytes`, `unmappable`), or
  `error.NoSpaceLeft`.
- Stream adapters (`src/io.zig`): `DecodingReader(D)`, a `std.Io.Reader` of
  UTF-8 over another reader, and `EncodingWriter(E)`, a `std.Io.Writer` of
  UTF-8 onto another writer with `end` to finish; both over caller buffers,
  with fatal errors as `ReadFailed`/`WriteFailed` and their position in
  `malformed`/`unmappable`.
- `Detector`: fed chunks with `feed`, then asked for `guess` or a ranked
  `guesses`, with `Hints` (top-level domain, declared language, whether
  UTF-8 may be guessed). Candidates are chardetng's set; UTF-16 is left to
  `Encoding.forBom`.

The owner decided:

- The conversions take the decoder or encoder type first, so a `DecoderFor`
  caller links only its set and passes its options.
- The standard's entry points are option values, not functions: decode is
  `.{}`, UTF-8 decode is `.utf_8` with `.bom = .remove`, decode without BOM
  is `.bom = .keep`, and encode or fail is `.mode = .fatal`.
- Fatal mode returns the position on the result, since a Zig error cannot
  carry one.
- `DecodingReader` asks the destination writer for room for any character,
  four bytes, or the limit if that is fewer: asking for one cost 13-21% on
  UTF-8 (io-20261103.md). A fixed writer with less left fails `stream`.
  For an unbuffered writer, `DecodingReader` uses the caller's empty buffer
  if it exceeds 255 bytes. The 255-byte spill still handles smaller buffers
  and delimiter probes with unread data (reader-buffer-20270101.md).
- `EncodingWriter.end` does not flush the writer under it.
- No UTF-16 adapters until someone asks: std.Io is bytes.
- `DetectorWith(tables)` is public, for the scoring harness, while the API
  incubates.

## Dependencies

- `baskingspot/utf`: UTF-8 and UTF-16 validation, conversion, and length,
  the converters between UTF-8 and the single-byte encodings' UTF-16, and
  the run-time choice of x86-64 kernels are utf's, through its module, pinned
  to a release in `build.zig.zon` (decision 3).
- `testingx` for tests and the benchmark arm's loop, lazy, so a consumer
  never fetches it.

## Testing

Tests, generators, and checkers build in Debug, where a build takes a second
and the safety checks are on; only benchmarks and size measurements use a
release mode. `just test` builds with bs. CI also builds the tests with zig,
so that a bs bug cannot hide one of ours.

- **Tables** (`test/tables.zig`): each multi-byte table by itself against its
  vendored index, every pointer and every code point both ways. A full pass
  through each codec would find nothing more.
- **Reference codecs** (`test/reference.zig`): the standard's algorithms as
  the standard writes them, by someone who had not read `src/`. They must
  stay independent: fix them from the standard's text, never from the codec.
- **Generated tests** (`test/props.zig`, `test/adapters.zig`,
  `test/detector.zig`): each codec against its reference, for output, error
  offsets, any split of the input, and any output room; bounded, with a fixed
  seed, and shrinking what fails. `just fuzz` runs them on new seeds.
- **Unit tests** in `src/`: cases worth naming, such as which bytes an error
  takes. The compiler reads the CPU's vectors at compile time, so
  `just test-zig` builds the tests for each x86-64 level with LLVM;
  `block_lookup` in `single_byte.zig` is off with zig's own backend and bs.
- **Big-endian and aarch64**: the same tests under qemu.
- **encoding_rs** (`just oracle`) and **web-platform-tests** (`just wpt`)
  start a process, so they are not in `just test`. They are the only checks
  on our reading of the standard, which the reference codecs share.
- **Detection** is scored against chardetng and uchardet on held-out
  Wikipedia prose in each encoding, by accuracy and by bytes needed
  (`just detect-score`). `.github/workflows/detect.yml` runs `just
  detect-check` when detection changes. The corpus is ours, in
  `vendor/wikipedia/`, because Wikipedia deletes revisions.

## Benchmarks

Throughput in GB/s and per-call nanoseconds, decode and encode, per
encoding, on ASCII-heavy and script-heavy text at sizes from 16 bytes to
megabytes, against encoding_rs, ICU, glibc iconv, GNU libiconv, and Go's
x/text (`just bench-compare`, `bench/README.md`). Table size in `.rodata`
(`just bench-rodata`) and link size (`bench/sizes.sh comptime`) are measured
beside them.

## Decisions

### 1. Decode tables: paged for Japanese, flat for the rest

encoding_rs compresses its CJK tables into ranges and deltas and pays lookup
speed for it. We measured flat, ranged, and paged arrays (pages of 32 to 128
entries behind a page index, with empty pages shared). The generator calls
them `flat` and `paged` (`gen/layouts.zig`); older results files say
`chinese_rank` and `japanese_paged`.

| Index            | Layout | Why                                                                                                                                             |
| ---------------- | ------ | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| jis0208, jis0212 | paged  | 0.95 ns a lookup against 0.80 flat, and jis0208 is 29% smaller; ranged is 2x slower for little saving (japanese-tables-20261102.md)             |
| gb18030, Big5    | flat   | dense, so pages share nothing and are larger and 2-7% slower; flat has a bit per pointer for plane-2 code points (chinese-layouts-20261102.md)  |
| euc_kr           | flat   | pages save 6,334 bytes but decode Korean text 7-11% slower (korean-20261102.md); rows cut to their columns 4-9% slower (cjk-tables-20261102.md) |

Tables took 307,099 bytes against encoding_rs's 124,497
(readme-numbers-20261103.md).

### 2. Encode tables: a ranked bitmap, with runs where they pay

A bitmap per block of 64 code points, with a popcount rank into packed
pointers: 1.38 ns a lookup against 41 for bisection and 6 for a perfect
hash, and 31% smaller than a flat table (japanese-tables-20261102.md).
Chinese encode is 12-19x encoding_rs's speed with it, against 7-9x for a
perfect hash and 1-2x for a scan of the decode table, which would save
95,808 bytes (chinese-layouts-20261102.md).

Where a block's run of consecutive pointers covers at least half of it but
not all, the table keeps the run's first pointer and ranks the rest. That
takes gb18030 from 54,316 to 33,590 bytes at 0.87-0.90x the speed, still
13-15.7x encoding_rs, and euc_kr from 41,594 to 36,346 at 0.99x
(cjk-tables-20261102.md). The owner kept it for gb18030. Reading the run word
on every lookup cost 12-15%, so only code points outside the run read it.

Shift_JIS excludes jis0208 pointers 8272 to 8835. Three constant offsets
map the 373 affected characters to IBM pointers without a scan or a second
table. This raises throughput on a list of names with extension kanji from
0.243 to 0.577 GB/s on Neoverse-V3 (shift-jis-20270101.md).

The owner decided against a reverse table for the single-byte encodings
whose letters lie scattered (ISO-8859-2 and the like): up to 64 KiB each.

### 3. utf has every UTF-8 and UTF-16 kernel

encoding depends on utf's module instead of vendoring its kernels. The owner
chose to keep the two packages separate, with every UTF-8 and UTF-16 kernel
and the run-time dispatch in utf, so a binary has one dispatcher
(utf-repin-20261104.md). encoding keeps only the ASCII runs and its table
lookups. `-Ddispatch` forwards utf's option, unset by default so that utf
decides: on for a generic x86-64 CPU. Dispatch lets a baseline build decode
single-byte text at 1.49x its own speed without it on an AVX-512 CPU, and
costs a one-encoding program the kernels of every level above its target's.

After an error, `decodeBody` restarts `utf` if the last run had at least
four valid bytes. Otherwise `utf8Step` handles the cluster until four
consecutive valid bytes pass. On Neoverse-V3, random bytes decoded to
UTF-8 at 0.217 GB/s instead of 0.107 GB/s. A 32-byte ASCII call cost 2 ns
more (utf8-errors-20270101.md).

### 4. UTF-16 output is direct

Each family decodes straight to its caller's unit, `u8` or `u16`, from one
generic function, and never goes through UTF-8. Single-byte decode to UTF-16
looks blocks up with SIMD (decision 6); the CJK families go a character at a
time but for ASCII runs.

ISO-2022-JP handles Roman and half-width katakana runs outside its main
loop for ASCII and JIS X 0208. Calls inside that loop cost 7.48% on mail
to UTF-16. On Neoverse-V3, the separate loops raised Roman throughput to
UTF-8 from 0.102 to 1.381 GB/s (iso-2022-jp-20270101.md).

### 5. Detection's model: byte-pair scores

A Markov chain over character classes per language group, plus each
language's class frequencies, with the languages mixed as probabilities. It
beats a frequency-only model by 9 points at 16 bytes and chardetng's
most-favorable-language merge by 2.4 (detect-20261103.md). 512 listed CJK
characters and 48 classes per group make the tables 32.3 KB; twice as many
characters and 64 classes gained 0.2 points at 16 bytes for 11.9 KB.

The CJK models skip free ASCII runs in blocks of 16 UTF-16 units. The
first letter after a gap still counts. On Neoverse-V3, ASCII HTML rose
from 0.148 to 0.767 GB/s. The Japanese paragraph lost 1.33% (detect-ascii-20270101.md).

The owner decided: windows-1252 keeps the lowest prior, since it is the
commonest unlabeled encoding; the trained tables are statistics, not a
derivative of the CC BY-SA corpus, which THIRD_PARTY.md attributes. The
detector's counters are u32, and its input limit is documented.

### 6. Single-byte loops go a block at a time

Every loop converts 16 bytes at a time, which also ended the 14.5% spread
between code placements (single-byte-20261102.md). Decode looks a block up
with AVX-512BW `vpermi2w`, or with `pshufb` (SSSE3, AVX2) or NEON `tbl` over
the table split into low and high bytes, or else a lane at a time. The
encoder maps ASCII and the table's two longest runs by arithmetic and
searches the rest.

For UTF-8 output, each character needs at least one byte. The single-byte
decoder limits its UTF-16 stage to the space left in the output buffer.
With 16 bytes of output space, windows-1251 rose from 0.0995 to 0.302 GB/s
on Neoverse-V3 (single-byte-dst-20270101.md).

The owner accepted, to avoid a scalar path that depends on placement:

- slower encoding of text that is mostly numeric character references, at
  worst 0.52x of the scalar loop and still above encoding_rs;
- 16 rows of sparse Latin decode to UTF-8 at 64-256 bytes, 0.78-1.00x
  encoding_rs;
- 2-3 ns on short all-ASCII calls to UTF-16 with `pshufb`
  (simd-portable-20261103.md).

The split tables stay XORed, each 16 bytes with the 16 before: a split that
adds no bytes decoded at 0.93x on x86-64-v3. One threshold, more than two
bytes from 0x80 up, picks the block lookup over patching lanes until NEON is
measured.

### 7. A type parameter picks what a program links

`DecoderFor` and not an inline `init` that stores a function pointer: that
trick loses its saving, silently, as soon as one call takes a run-time
encoding (`comptime.md`). `no_cjk` and other named sets are not exported.

## What LLVM does to hot loops

Measured, and easy to undo by accident:

- Never merge two branches into an optional or a struct holding a `u21`, and
  never build a tagged union one branch per variant and then copy it: each
  goes through memory, a store-forwarding stall per character. Return early,
  use a `u32` with 0 for none, unwrap at once (`orelse 0`), or copy a value
  built at compile time.
- CJK loops are bound by instructions, about six cycles a character: two more
  per lookup cost 5-10% whatever they save in loads. Put a layout's extra
  work on the path of the characters that need it.
- `@min(x, N)` with a comptime `N` has the smallest type that holds `N`
  (`@min(len, 256)` is a u9), and `@popCount` of a u16 is a u5: give the
  result a type.
- `a = .{ x, a[0] }` writes `a[0]` before it reads it: go through a
  temporary. `&`, `^`, and `|` share one precedence: parenthesize
  `a << 6 | (b & 0x3F)`.
- LLVM merges overlapping stores of constant shuffles into `pextrb`/`pinsrb`
  chains, builds `@Vector(bool)` lane masks a lane at a time on SSE, and
  splits a stack buffer read through a choice of pointers into bytes. Keep
  table indexes as bytes of one `pmovmskb`, and lengths in their own table
  (single-byte-size-20261103.md).
- Zig 0.17 compiles `@bitCast` between an array and an array of vectors one
  element at a time: a table loaded that way made AVX-512 decode 87x slower
  (permute-block-20261225.md). Load it through `@ptrCast`. No test sees it, so
  run `just arms="rust zig" bench-compare` after a Zig upgrade.
- `bench-zig` depends on LLVM inlining `decodeToUtf8` into its one caller:
  with 41 call sites the same decoder was 1.34x slower
  (comptime-20261102.md).

## Open

- **NEON's speed**, and its patch threshold: tested under qemu, never timed.
- **Baseline x86-64 on Latin text with the odd accented letter**: the block
  lookup without `pshufb` runs at 0.69x of the one before it, the 47 decode
  rows below encoding_rs in a dispatched baseline build
  (utf-repin-20261104.md).
- **Narrow u8 pages** for the decode tables: counted at 10.7 KB off gb18030
  and 17.3 KB off euc_kr, not built.
- **Detection against chardetng**: behind on short windows-1252 and Central
  European text, ISO-8859-4 at 16 bytes, and ISO-8859-7 against
  windows-1253. `guess` takes most of a short call.
- **README's speeds** against ICU, iconv, and Go, and for x86-64-v3 and
  baseline builds, are from before the Zig 0.17 port (readme-numbers-20261103.md,
  utf-repin-20261104.md). Those against encoding_rs are current
  (readme-speed-20261225.md). `BENCHTIME_MS=20 just bench-compare` over every
  arm takes about three hours, `arms="rust zig"` one.
- **Single-byte decode to UTF-16** measured 14% slower than in November
  (readme-speed-20261225.md). Not looked into.
