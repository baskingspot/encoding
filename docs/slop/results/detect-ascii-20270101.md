# ASCII runs in the CJK detector models, 2027-01-01

On 64 KiB of ASCII HTML, `Detector.feed` plus `guess` went from 0.148 to
0.767 GB/s. With four GBK or Shift_JIS characters in each 128-byte HTML
fragment, throughput rose by 97% or 85%. The largest loss was 1.33% on the
Japanese paragraph.

## Scores at the boundaries

`src/detect/classes.zig` defines the free pairs. `gen/detect/train.zig`
uses the same rule for the model tables. After an ASCII letter or space,
every ASCII pair is free. Only the final class affects the next score.
The CJK models now scan 16 UTF-16 units at a time with the same function
that scans bytes for the single-byte models.

After a non-ASCII character, punctuation starts a gap. More punctuation
keeps that gap, but the next letter still costs. The scan starts only on a
free pair outside a gap. Each decoder still sees every byte.

The 256-unit test on `9541b01` exceeded Zig's default budget of 1,000
backwards branches in `scoreCjk`. The new loop fits. A second test moves a
Han character through every vector lane and the tail after a gap.

A local differential test against `9541b01` used seed 3574452045. Each of
20,000 random inputs up to 768 bytes had one random split. The test compared
all costs, counts, live candidates and previous classes after each feed.
It checked all 445,921 ranked guesses and the exact bits of each confidence.
All matched. The inputs included:

- Arbitrary bytes and ASCII, with and without CJK text.
- Runs of punctuation before letters and incomplete sequences at splits.
- GB18030 supplementary characters, Big5 pairs and ISO-2022-JP escapes.

## Measurements

Arm Neoverse-V3, aarch64 Linux, Zig 0.17.1, native `fast`, `taskset -c 7`.
The baseline was `9541b01` with the same tests and benchmark rows. Each
row uses a fresh detector, one `feed` and `guess`, except `DetectorGuess`,
which times only the guess.

```sh
zig build bench -j1 -- --filter=Detector --benchtime=40ms --count=5 --no-env
```

The separate A/B alternated the first binary over eight rounds with
`--benchtime=50ms --count=1`. The table gives median input GB/s and the
`benchstat` comparison. The first six rows use 64 KiB except the short row.
The 32-byte call took 933.5 ns instead of 1,104.5 ns. `DetectorGuess` took
1,306.5 ns instead of 1,301.5 ns (+0.38%).

| Input                |     Old |     New |   Change |
| -------------------- | ------: | ------: | -------: |
| ASCII HTML           | 0.14796 | 0.76694 | +418.36% |
| ASCII prose          | 0.14815 | 0.76760 | +418.12% |
| ASCII HTML, 32 bytes | 0.02896 | 0.03426 |  +18.28% |
| HTML with GBK        | 0.13186 | 0.25947 |  +96.78% |
| HTML with Shift_JIS  | 0.16493 | 0.30518 |  +85.03% |
| Dense GBK            | 0.03706 | 0.03691 |   -0.42% |
| Latin paragraph      | 0.16323 | 0.16272 |  p=0.130 |
| Japanese paragraph   | 0.03767 | 0.03717 |   -1.33% |
| Chinese paragraph    | 0.03002 | 0.02982 |   -0.65% |

The detector stayed at 864 bytes. `size -A` reported 638,288 bytes of
`.rodata` for both benchmark binaries. The `.text` section grew from
664,460 to 665,484 bytes.

A separate ASCII test before classification cost 1.74% on dense GBK and
added 2,144 bytes of code. The scan under `classes.free` cost less on both
counts. `noinline` on the scan cut code growth to 768 bytes but cost 1.90%
on dense GBK. A branch hint on the free path cost 0.87% on that row.

## Raw samples

Each row omits the `Benchmark` prefix. The five samples before `|` are the
standalone runs. The eight after it are the interleaved A/B. Units are MB/s
except for `DetectorGuess`, in ns per call.

```text
DetectorAsciiHtml       old 146.58 147.91 148.02 148.03 148.11 | 147.82 148.04 148.08 147.96 147.95 148.04 147.83 147.92
DetectorAsciiHtml       new 759.16 767.24 767.21 766.94 767.11 | 771.01 771.18 764.30 769.02 767.48 764.51 766.40 763.08
DetectorAsciiProse      old 148.06 148.06 148.02 124.26 131.67 | 147.95 148.20 148.25 148.12 148.22 148.18 148.02 148.01
DetectorAsciiProse      new 766.41 766.59 767.29 767.43 766.33 | 771.62 771.53 765.60 771.63 767.81 762.31 767.38 763.04
DetectorAsciiShort      old 26.16 28.92 28.98 28.98 29.00 | 28.93 28.94 28.97 28.99 29.00 28.94 29.00 28.95
DetectorAsciiShort      new 34.23 34.24 34.27 34.28 34.30 | 34.17 34.05 34.28 34.11 34.30 34.23 34.31 34.29
DetectorGbkHtml         old 131.88 132.00 131.56 132.08 132.16 | 132.01 131.70 131.75 131.81 131.97 131.91 131.71 131.90
DetectorGbkHtml         new 259.38 259.42 259.52 259.46 259.50 | 259.69 259.28 259.39 259.55 258.86 259.38 259.83 259.87
DetectorShiftJisHtml    old 164.88 164.74 164.37 165.05 165.07 | 165.10 164.72 164.95 164.94 164.91 164.72 164.92 165.02
DetectorShiftJisHtml    new 306.05 305.98 306.20 306.22 306.30 | 305.83 305.22 305.02 304.94 305.06 305.46 305.13 305.54
DetectorGbkDense        old 37.08 37.13 37.22 37.26 37.26 | 36.99 37.07 37.12 37.09 37.01 37.09 37.01 37.05
DetectorGbkDense        new 36.97 37.02 37.05 37.08 37.07 | 36.89 36.93 36.90 36.92 36.88 36.90 36.96 36.91
DetectorLatin           old 163.59 163.63 163.56 163.50 163.59 | 163.73 163.12 162.35 163.72 162.46 163.56 162.50 163.34
DetectorLatin           new 162.57 162.54 162.46 161.58 162.45 | 162.96 162.34 162.77 162.93 159.22 162.67 161.95 163.45
DetectorJapanese        old 37.61 37.67 37.65 37.70 37.73 | 37.67 37.66 37.70 37.82 37.64 37.73 37.60 37.57
DetectorJapanese        new 37.27 37.28 37.27 37.28 37.25 | 37.20 37.18 37.19 37.20 36.90 37.10 36.63 37.15
DetectorChinese         old 30.05 30.07 30.18 30.23 30.24 | 30.07 30.02 30.12 30.04 29.75 30.00 30.01 29.88
DetectorChinese         new 29.87 29.90 29.89 29.90 29.93 | 29.84 29.78 29.82 29.85 29.82 29.79 29.81 29.83
DetectorGuess           old 1303 1304 1302 1306 1302 | 1302 1302 1303 1301 1302 1301 1301 1301
DetectorGuess           new 1317 1318 1317 1317 1317 | 1320 1302 1308 1304 1317 1305 1318 1304
```
