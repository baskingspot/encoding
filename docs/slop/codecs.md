# Codec families

What a codec family is, what it must do, and what adding one takes. Every
encoding in the plan's phase 1 has its codec.

A family is `src/<family>.zig`: one or more encodings with shared code, as
`single_byte.zig` is for 30. `src/codecs.zig` lists the families, and
`implemented`, which the tests, the oracle, and the benchmark arm go through,
comes from that list. Its interface:

```zig
pub const encodings = [_]Encoding{ ... };   // the ones it decodes
pub const Decoder = struct {
    pub fn init(e: Encoding) Decoder;
    pub fn decode(d: *Decoder, comptime Unit: type, src: []const u8,
        dst: []Unit, last: bool, mode: DecoderMode) DecodeResult;
    pub fn maxLen(d: *const Decoder, comptime Unit: type, n: usize) ?usize;
};
pub const Encoder = struct {                // unless it has none
    pub fn init(e: Encoding) Encoder;
    pub fn encode(e: *Encoder, comptime Unit: type, src: []const Unit,
        dst: []u8, last: bool, mode: EncoderMode) EncodeResult;
    pub fn maxLen(e: *const Encoder, comptime Unit: type, n: usize,
        mode: EncoderMode) ?usize;
};
```

A family that implements several encodings and tells them apart at run
time may also declare `decodeAs` and `encodeAs`: `decode` and `encode`
with the encoding a `comptime` parameter, so that a `DecoderFor` or
`EncoderFor` over one of its encodings links only that encoding's code
and tables (`src/coder.zig`, docs/slop/comptime.md). Its `decode` then
switches on its state with `inline else` into `decodeAs`.

`Unit` is `u8` (UTF-8) or `u16` (UTF-16 in the machine's byte order).
`src/codec.zig` has the shared pieces: the result types; `tryPut` and
`putNcr` for output; `read` for encoder input, a plain `u32` code point
and length (ill-formed input reads as U+FFFD; `first` is 2 or 3, the
UTF-8 length tested first), and `readScalar`, its `Scalar` form for
cold paths; and `asciiRun`, `asciiRunOut`, `asciiPrefixBlocks`,
`copyAscii`, `narrowAscii`, and `highBits` (big-endian safe) for ASCII
runs. In a hot loop, never merge two paths into an optional or a struct
holding a `u21`: LLVM passes it through memory on every character.
Return early, or use a `u32` with 0 for none.

## The decoder contract

The generated tests and the oracle check all of this on every encoding in
`codecs.implemented`:

- **The standard's algorithm, word for word.** The decoder is the
  standard's decoder; an error in replacement mode writes U+FFFD and goes
  on, and in fatal mode returns `malformed` with `read` just past the
  malformed sequence (bytes the standard prepends back to the stream are
  not read) and `written` the output before it. The oracle compares both
  offsets with encoding_rs.
- **Streaming.** `last = false` means more input may follow: a family keeps
  a partial sequence in its `Decoder` and finishes it on the next call. Any
  split of the input into calls, and any output buffer size from one
  character up, gives the same output as one call (`test/props.zig`).
- **Output space.** A call stops with `output_full` only when the next
  character does not fit, and never writes part of a character. `read` is
  then at the character's first byte, or, in ISO-2022-JP, after the bytes the
  decoder holds. `maxLen(n)` bounds the output of `n` more bytes in
  any split, including what the family holds from earlier calls; with that
  much room a call takes all its input.
- **Untrusted input.** Any bytes: no crash, no out-of-bounds access, no
  infinite loop, well-formed UTF-8 or UTF-16 out. No
  `@setRuntimeSafety(false)`.

The encoder contract mirrors it: `unmappable` in fatal mode with
`unmappable` the code point and `read` past it; a numeric character
reference in html mode; ISO-2022-JP's closing escape on the call with
`last`. `Encoder` holds a character split across calls (UTF-8 bytes or a
lead surrogate) before the family sees it, so a family's encoder receives
whole characters only, except at the very end with `last`.

## Tables

`src/tables/<index>.zig` is generated from `vendor/` by `just gen` and
committed, so a consumer's build runs no generator; `just check` fails when a
table differs from what the generator writes. `gen/sources.zig` names each
index and its layout. Every layout has the same functions (`decode(pointer)
u32`, 0 for none, and `encode`), so a codec does not change with its table's
layout. A single-byte encoding is a table and a tag in `single_byte.zig`'s
`encodings`.

## Adding one

- A reference codec in `test/reference.zig`, written from the standard and
  not from the codec, or a source the tests can check its table against.
- Unit tests in the family's file for the cases worth naming.
- `just ci`, then `just fuzz` and `just oracle 20000` for longer.
- `just bench-compare` with a filter for its rows and `just bench-rodata`,
  written up in `docs/slop/results/`.
- A line in `CHANGELOG.md`.
