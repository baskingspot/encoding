<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/static/logo-dark.svg">
    <img src="docs/static/logo.svg" alt="encoding" height="48">
  </picture>
</h1>

Legacy text encodings in Zig with no C: the WHATWG Encoding Standard's Shift_JIS, GBK, Big5, EUC-KR, windows-125x, and the rest.

encoding decodes legacy text to UTF-8 or UTF-16 and encodes it back, for every encoding in the [Encoding Standard](https://encoding.spec.whatwg.org/), the one browsers implement. It does the job Rust's [encoding_rs](https://github.com/hsivonen/encoding_rs) and Go's [golang.org/x/text/encoding](https://pkg.go.dev/golang.org/x/text/encoding) do, as a Zig package, plus IBM437 and IBM850 for ZIP names and DOS text and a detector for bytes with no label.

Decoders and encoders stream: they take input in as many pieces as it comes, write into buffers you own, and never allocate. `DecoderFor` and `EncoderFor` specialize at compile time to the encodings you name, so a program links only their code and tables. `Detector` guesses the encoding of bytes that carry no label, in the manner of Firefox's chardetng.

```zig
const encoding = @import("encoding");

const enc = encoding.Encoding.forLabel("shift_jis") orelse return error.UnknownLabel;
var decoder: encoding.Decoder = .init(enc, .{});
var out: [4096]u8 = undefined;
const r = decoder.decodeToUtf8(input, &out, true);
// out[0..r.written] is UTF-8; r.status says input_empty, output_full, or malformed.
```

Releases are tagged, from v0.1.0. Before 1.0 a minor release can change the API; [`CHANGELOG.md`](CHANGELOG.md) says what to change.

## What is in it

- [Encodings and labels](https://baskingspot.dev/encoding/#encodings-and-labels): every encoding in the standard plus IBM437 and IBM850, the label table in `Encoding.forLabel`, canonical names, `outputEncoding`, and byte order mark lookup with `Encoding.forBom`.
- [Decoding](https://baskingspot.dev/encoding/#decoding): `Decoder` and `DecoderFor` stream bytes into UTF-8 or UTF-16 with `.replacement` or `.fatal` errors, byte order mark handling, and `maxUtf8Len` and `maxUtf16Len`.
- [Encoding](https://baskingspot.dev/encoding/#encoding): `Encoder` and `EncoderFor` stream UTF-8 or UTF-16 into the encoding's bytes, with `.html` numeric character references or `.fatal` stops, and `maxLenFromUtf8` and `maxLenFromUtf16`.
- [Whole-buffer conversions](https://baskingspot.dev/encoding/#whole-buffer-conversions): `decodeToUtf8`, `decodeToUtf16`, `encodeFromUtf8`, and `encodeFromUtf16` convert one buffer with a size from the type's max-length call, or return `error.NoSpaceLeft`.
- [Streams](https://baskingspot.dev/encoding/#streams): `DecodingReader` and `EncodingWriter` adapt `std.Io.Reader` and `std.Io.Writer`, with fatal positions in `malformed` or `unmappable`.
- [Detection](https://baskingspot.dev/encoding/#detection): `Detector` scores unlabeled bytes as they arrive and returns a confidence-ranked `guess` or `guesses`, with `Hints` for top-level domain, language, and UTF-8.
- [Correctness](https://baskingspot.dev/encoding/#correctness): web-platform-tests, the encoding_rs differential, reference codecs, x86-64 dispatch, and the qemu targets that test big-endian and aarch64 paths.
- [Performance](https://baskingspot.dev/encoding/#performance): 3.60x encoding_rs geometric mean over 6,688 rows, the slower rows, other libraries, other CPUs, table size, and detection scores.

Not implemented:

- UTF-7, ISO-2022-KR, ISO-2022-CN, HZ, and other encodings the standard maps to replacement or leaves out; EBCDIC and the rest of the IBM and Mac code pages. `Encoding.forLabel` returns `.replacement` for the labels the standard maps there and null for labels outside its table.
- An encoder for replacement, UTF-16LE, or UTF-16BE; `Encoding.outputEncoding` returns `.utf_8` for them.
- Normalization, case mapping, and collation.
- An allocating API. Callers supply every output buffer; a short destination returns `error.NoSpaceLeft` or stops with `.output_full`.
- UTF-16 stream adapters; `DecodingReader` and `EncodingWriter` are UTF-8 over byte streams.
- `Detector` guesses outside its fixed candidate set, and finds UTF-16 only through `Encoding.forBom`. It keeps 864 bytes of state and no input.

## Install

```sh
zig fetch --save https://baskingspot.dev/encoding/v0.1.0.tar.gz
```

Add the module to your build:

```zig
const encoding = b.dependency("encoding", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("encoding", encoding.module("encoding"));
```

`std` has no top-level `encoding` namespace, so the import name does not collide. encoding builds with Zig 0.17 and depends on `baskingspot/utf` for UTF-8 and UTF-16.

## Documentation

- The [guide](https://baskingspot.dev/encoding/) covers encodings and labels, decoding, encoding, whole-buffer conversions, streams, detection, correctness, performance, and the limits.
- The [API reference](https://baskingspot.dev/encoding/api/) documents every public symbol.
- [`docs/examples/`](docs/examples/) is a separate consumer of the package. `just doc-examples` compiles and runs the guide's examples.
- [`CHANGELOG.md`](CHANGELOG.md) records the changes since the last tag.
- [`THIRD_PARTY.md`](THIRD_PARTY.md) lists the vendored indexes, tests, mappings, and detection corpus.
- [`bench/README.md`](bench/README.md) describes the benchmark harness and its arms.
- [`test/detect/README.md`](test/detect/README.md) describes the detection corpus and trainer.

## Work on it

```sh
just ci
```

Direnv loads the dev shell from `.envrc`, which provides the toolchain, Rust, Go, Node, qemu, and the site tools. `just` lists the recipes, and `just ci` runs what CI runs: the tests built by `bs`, the same tests built by Zig for each x86-64 level the machine runs with run-time dispatch off, the baseline x86-64 build with the default run-time dispatch, and the tests for big-endian s390x and aarch64 under qemu, lint, the table check, the differential against encoding_rs, web-platform-tests, the benchmark smoke run, the guide's examples, and the docs build. Tests build in Debug.

`just bench-compare` benchmarks against encoding_rs, ICU, glibc iconv, GNU libiconv, and Go's x/text; `just detect-score` scores the detector against chardetng and uchardet. `just fuzz` runs the generated tests with new seeds. `just doc-examples` runs the guide examples as a separate consumer, `just guide` serves the guide with live reload, and `just doc` builds the site into `zig-out/site/encoding/`.

## License

MIT. See [`LICENSE`](LICENSE). [`THIRD_PARTY.md`](THIRD_PARTY.md) lists the vendored WHATWG indexes and web-platform-tests, Unicode's IBM code page mappings, and the Wikipedia detection corpus, with their terms. The logo files in `docs/static/` are baskingspot marks and are not covered by it. See [`docs/static/LICENSE`](docs/static/LICENSE).

## How it's made

Built with LLM assistance. [How, in detail](https://github.com/baskingspot/.github/blob/main/docs/AI.md).

<a href="https://github.com/baskingspot"><img src="https://raw.githubusercontent.com/baskingspot/.github/main/brand/assets/badge.svg" alt="baskingspot" height="24"></a>
