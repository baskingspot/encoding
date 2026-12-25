# The README's speeds against encoding_rs, 2026-12-25

`57c2c32` against encoding_rs 0.8.44 on every row both have, to replace the
README's tables of 2026-11-03 (readme-numbers-20261103.md), which predate the
Zig 0.17 port.

## Headline

- **3.60x encoding_rs**, geometric mean over 6,688 rows: 3.17x decoding, 4.12x
  encoding (3.55, 3.03, and 4.19 before). 102 rows are slower beyond their 95%
  interval (123), 44 of them UTF-8 to UTF-8.
- A call on 16 bytes takes 9.4 ns, median over every row of this package.
- **Encode ratios fell for Japanese and Chinese because encoding_rs got
  faster**: it encodes them 1.4 to 1.5 times as fast as in November, at the same
  version. The dev shell's newer Rust compiler is the likely cause; it was not
  isolated. This package's speeds there are within about 6% of before.
- **Single-byte decode to UTF-16 fell** from 7.66 to 6.57 GB/s on realistic
  text of 4 KiB and up, while encoding_rs's rose from 1.47 to 1.64: 4.00x, from
  5.19x. Not looked into. The two runs are weeks and a compiler apart, on a
  shared host.

## Method

`BENCHTIME_MS=20 just arms="rust zig" bench-compare 10`: every row, ten rounds
after a sizing round, both arms as servers pinned to core 3, each row timed back
to back in alternating order. The counted rounds took 58 minutes. Zig 0.17.1,
ReleaseFast for the host CPU; Rust 1.99.1, encoding_rs for its default x86-64
target (SSE2). Intel(R) Xeon(R) Processor @ 2.60GHz (Ice Lake server, 4 vCPUs,
AVX-512) in an orb, a shared host with nothing else running in it.

The statistics are `bench/summary.awk`'s: a row's ratio is the median over the
rounds of the paired ratio, with its 95% interval, and a group's the geometric
mean of its rows'. "Realistic" is web, mail, subtitles, and csv; "synthetic" is
ascii, nonascii, mixed, and invalid.

ICU, glibc iconv, GNU libiconv, Go, and the builds for x86-64-v3 and the
baseline were not run again: the README dates their tables to November.

## By family

```text
zig: ReleaseFast, native, 57c2c32
rust: encoding_rs 0.8.44; icu 78.3; go: x/text v0.43.0
buffers: input 0 bytes past a page, output 2048; 20 ms a sample, 10 rounds
CPU(s):                                  4
Model name:                              Intel(R) Xeon(R) Processor @ 2.60GHz
rust       6688 rows match the reference,    0 differ (zig-out/bench-compare/check-diff-rust.txt), 12 skipped
zig        7040 rows match the reference,    0 differ (zig-out/bench-compare/check-diff-zig.txt), 4 skipped

rounds: {10} rows: 7040 6688
single-byte encodings: 28

4 KiB to 1 MiB: zig GB/s, rust GB/s, ratio, its 95% over the rounds, rows below
family       op           shapes     rows   zig    rust   ratio
UTF-8        DecodeUtf8   realistic     9  13.89  10.55   1.32  [1.27, 1.33]   0
UTF-8        DecodeUtf8   synthetic    11   6.34   5.17   1.23  [1.21, 1.26]   2
UTF-8        DecodeUtf16  realistic     9   4.56   1.04   4.37  [4.33, 4.42]   0
UTF-8        DecodeUtf16  synthetic    11   3.65   1.13   3.23  [3.17, 3.29]   0
UTF-8        EncodeUtf8   realistic     9  13.63  59.37   0.23  [0.22, 0.23]   9
UTF-8        EncodeUtf8   synthetic    11  15.47  47.51   0.32  [0.31, 0.33]  11
UTF-8        EncodeUtf16  realistic     9   9.74   0.96  10.22  [9.93, 10.36]   0
UTF-8        EncodeUtf16  synthetic    11  13.82   1.32  10.48  [10.35, 11.07]   0
UTF-16       DecodeUtf8   realistic    18   7.29   1.16   6.32  [6.28, 6.42]   0
UTF-16       DecodeUtf8   synthetic    22   7.75   1.35   5.78  [5.78, 5.95]   0
UTF-16       DecodeUtf16  realistic    18  39.08   2.11  18.56  [17.83, 19.80]   0
UTF-16       DecodeUtf16  synthetic    22  19.10   1.99   9.57  [9.41, 10.31]   0
single-byte  DecodeUtf8   realistic   252   4.00   1.00   4.01  [3.99, 4.06]   8
single-byte  DecodeUtf8   synthetic   308   5.82   0.80   7.27  [7.30, 7.42]   0
single-byte  DecodeUtf16  realistic   252   6.57   1.64   4.00  [3.99, 4.03]   0
single-byte  DecodeUtf16  synthetic   308   7.10   1.26   5.64  [5.64, 5.73]   0
single-byte  EncodeUtf8   realistic   252   2.15   0.50   4.31  [4.25, 4.34]   0
single-byte  EncodeUtf8   synthetic   308   2.27   0.41   5.56  [5.50, 5.59]   0
single-byte  EncodeUtf16  realistic   252   6.94   1.23   5.62  [5.58, 5.64]   0
single-byte  EncodeUtf16  synthetic   308   4.44   0.71   6.29  [6.29, 6.33]   0
Japanese     DecodeUtf8   realistic    27   0.65   0.39   1.65  [1.64, 1.67]   4
Japanese     DecodeUtf8   synthetic    33   1.27   0.55   2.33  [2.28, 2.37]   1
Japanese     DecodeUtf16  realistic    27   1.12   0.47   2.36  [2.30, 2.39]   0
Japanese     DecodeUtf16  synthetic    33   1.56   0.57   2.76  [2.67, 2.82]   0
Japanese     EncodeUtf8   realistic    27   0.50   0.06   8.25  [8.02, 8.40]   0
Japanese     EncodeUtf8   synthetic    33   0.95   0.19   5.04  [4.93, 5.12]   0
Japanese     EncodeUtf16  realistic    27   0.61   0.05  11.80  [11.39, 11.92]   0
Japanese     EncodeUtf16  synthetic    33   1.20   0.19   6.28  [6.21, 6.44]   0
Chinese      DecodeUtf8   realistic    27   0.70   0.38   1.84  [1.79, 1.87]   4
Chinese      DecodeUtf8   synthetic    33   1.26   0.64   1.98  [1.95, 2.01]   0
Chinese      DecodeUtf16  realistic    27   0.87   0.53   1.66  [1.61, 1.67]   5
Chinese      DecodeUtf16  synthetic    33   1.32   0.71   1.85  [1.86, 1.90]   1
Chinese      EncodeUtf8   realistic    27   0.54   0.02  22.91  [22.47, 23.12]   0
Chinese      EncodeUtf8   synthetic    33   1.11   0.10  10.73  [10.70, 10.96]   0
Chinese      EncodeUtf16  realistic    27   0.77   0.02  37.26  [36.63, 37.33]   0
Chinese      EncodeUtf16  synthetic    33   1.29   0.10  12.54  [12.29, 12.79]   0
Korean       DecodeUtf8   realistic     9   0.67   0.60   1.12  [1.08, 1.16]   1
Korean       DecodeUtf8   synthetic    11   1.31   0.89   1.46  [1.44, 1.51]   0
Korean       DecodeUtf16  realistic     9   0.81   0.61   1.34  [1.32, 1.42]   0
Korean       DecodeUtf16  synthetic    11   1.40   0.86   1.62  [1.61, 1.66]   0
Korean       EncodeUtf8   realistic     9   0.55   0.11   5.16  [5.05, 5.17]   0
Korean       EncodeUtf8   synthetic    11   1.14   0.33   3.50  [3.32, 3.56]   0
Korean       EncodeUtf16  realistic     9   0.90   0.12   7.67  [7.35, 7.75]   0
Korean       EncodeUtf16  synthetic    11   1.51   0.33   4.63  [4.54, 4.66]   0

16 bytes: median ns, zig / rust, and the median row's ratio
UTF-8        DecodeUtf8      8   15.3 / 16.1  1.07
UTF-8        DecodeUtf16     8   16.7 / 17.3  1.04
UTF-8        EncodeUtf8      8   11.7 / 9.2  0.78
UTF-8        EncodeUtf16     8   13.0 / 16.0  1.24
UTF-16       DecodeUtf8     16   12.4 / 19.8  1.52
UTF-16       DecodeUtf16    16   10.5 / 20.5  1.99
single-byte  DecodeUtf8    224    8.1 / 14.1  1.77
single-byte  DecodeUtf16   224    8.1 / 13.8  1.74
single-byte  EncodeUtf8    224    8.5 / 14.7  1.75
single-byte  EncodeUtf16   224    9.7 / 15.8  1.64
Japanese     DecodeUtf8     24   29.2 / 30.8  1.51
Japanese     DecodeUtf16    24   24.0 / 32.9  1.45
Japanese     EncodeUtf8     24   23.2 / 27.1  1.35
Japanese     EncodeUtf16    24   20.9 / 28.8  1.42
Chinese      DecodeUtf8     24    7.8 / 15.0  1.92
Chinese      DecodeUtf16    24    8.6 / 15.5  1.81
Chinese      EncodeUtf8     24    8.1 / 13.1  1.69
Chinese      EncodeUtf16    24    8.8 / 14.6  1.74
Korean       DecodeUtf8      8    7.2 / 13.9  1.92
Korean       DecodeUtf16     8    8.2 / 15.1  1.84
Korean       EncodeUtf8      8    8.0 / 12.5  1.61
Korean       EncodeUtf16     8    9.0 / 14.2  1.62

decode: 3.17x over 3432 rows, 53 below
encode: 4.12x over 3256 rows, 49 below
all: 3.60x over 6688 rows, 102 below
16 bytes, median ns over every zig row: 9.4

rows below, grouped: family, op, encoding, shape: size=ratio
Chinese      DecodeUtf16  Big5           csv        256=0.96 4096=0.88 65536=0.88
Chinese      DecodeUtf16  Big5           mail       4096=0.87
Chinese      DecodeUtf16  Big5           nonascii   256=0.87 4096=0.86
Chinese      DecodeUtf16  Big5           subtitles  256=0.93 4096=0.86
Chinese      DecodeUtf16  Big5           web        256=0.96 4096=0.84
Chinese      DecodeUtf8   Big5           csv        256=0.92 4096=0.85
Chinese      DecodeUtf8   Big5           mail       256=0.91 4096=0.83
Chinese      DecodeUtf8   Big5           nonascii   256=0.82
Chinese      DecodeUtf8   Big5           subtitles  64=0.95 256=0.87 4096=0.84
Chinese      DecodeUtf8   Big5           web        256=0.79 4096=0.85
Japanese     DecodeUtf8   Shift_JIS      csv        256=0.88 4096=0.86
Japanese     DecodeUtf8   Shift_JIS      mail       256=0.89 4096=0.81
Japanese     DecodeUtf8   Shift_JIS      nonascii   64=0.84 256=0.89 4096=0.76
Japanese     DecodeUtf8   Shift_JIS      subtitles  64=0.86 4096=0.81
Japanese     DecodeUtf8   Shift_JIS      web        256=0.92 4096=0.80
Korean       DecodeUtf8   EUC-KR         mail       4096=0.94
UTF-16       DecodeUtf16  UTF-16LE       invalid    64=0.67
UTF-16       DecodeUtf8   UTF-16BE       invalid    64=0.88
UTF-16       DecodeUtf8   UTF-16LE       invalid    64=0.84
UTF-8        DecodeUtf8   UTF-8          ascii      65536=0.94 1048576=0.94
UTF-8        EncodeUtf8   UTF-8          ascii      16=0.79 64=0.70 256=0.68 4096=0.48 65536=0.64 1048576=0.77
UTF-8        EncodeUtf8   UTF-8          csv        16=0.81 64=0.60 256=0.44 4096=0.15 65536=0.28
UTF-8        EncodeUtf8   UTF-8          invalid    16=0.62 64=0.53 256=0.38 4096=0.11 65536=0.27
UTF-8        EncodeUtf8   UTF-8          mail       16=0.80 64=0.72 256=0.49 4096=0.15 65536=0.29
UTF-8        EncodeUtf8   UTF-8          mixed      16=0.65 64=0.60 256=0.44 4096=0.15 65536=0.29 1048576=0.56
UTF-8        EncodeUtf8   UTF-8          nonascii   16=0.66 64=0.66 256=0.46 4096=0.15 65536=0.29 1048576=0.54
UTF-8        EncodeUtf8   UTF-8          subtitles  16=0.81 64=0.67 256=0.45 4096=0.15 65536=0.29
UTF-8        EncodeUtf8   UTF-8          web        16=0.79 64=0.71 256=0.54 4096=0.15 65536=0.29 1048576=0.54
single-byte  DecodeUtf8   ISO-8859-13    web        256=0.82
single-byte  DecodeUtf8   ISO-8859-14    mail       4096=0.90
single-byte  DecodeUtf8   ISO-8859-16    mail       256=0.93
single-byte  DecodeUtf8   ISO-8859-16    web        256=0.86
single-byte  DecodeUtf8   ISO-8859-2     web        256=0.89
single-byte  DecodeUtf8   macintosh      csv        4096=0.94 65536=0.90
single-byte  DecodeUtf8   macintosh      mail       4096=0.89 65536=0.94
single-byte  DecodeUtf8   macintosh      subtitles  4096=0.81 65536=0.89
single-byte  DecodeUtf8   macintosh      web        65536=0.91
single-byte  DecodeUtf8   windows-1252   web        256=0.82
single-byte  DecodeUtf8   windows-1257   mail       256=0.87
single-byte  EncodeUtf8   ISO-8859-15    csv        256=0.90
single-byte  EncodeUtf8   windows-1254   mail       256=0.97
single-byte  EncodeUtf8   windows-1254   web        256=0.94
x-user-defined DecodeUtf8   x-user-defined invalid    16=0.78
x-user-defined DecodeUtf8   x-user-defined mixed      16=0.77
x-user-defined EncodeUtf8   x-user-defined invalid    16=0.87
x-user-defined EncodeUtf8   x-user-defined mixed      16=0.77

Chinese      DecodeUtf16   10 rows, 0.84 to 0.96
Chinese      DecodeUtf8    10 rows, 0.79 to 0.95
Japanese     DecodeUtf8    11 rows, 0.76 to 0.92
Korean       DecodeUtf8     1 rows, 0.94 to 0.94
UTF-16       DecodeUtf16    1 rows, 0.67 to 0.67
UTF-16       DecodeUtf8     2 rows, 0.84 to 0.88
UTF-8        DecodeUtf8     2 rows, 0.94 to 0.94
UTF-8        EncodeUtf8    44 rows, 0.11 to 0.81
single-byte  DecodeUtf8    14 rows, 0.81 to 0.94
single-byte  EncodeUtf8     3 rows, 0.90 to 0.97
x-user-defined DecodeUtf8     2 rows, 0.77 to 0.78
x-user-defined EncodeUtf8     2 rows, 0.77 to 0.87
```

## By encoding

```text
zig/arm, geomean              rows  zig GB/s     rust     ±   <1    ~   slowest vs rust
DecodeUtf8/UTF-8                44      4.19     1.25    1%    2    6   0.94 [0.93, 0.96] ascii-65536
DecodeUtf16/UTF-8               44      2.49     2.46    2%    0    4   0.99 [0.90, 1.06] invalid-65536
EncodeUtf8/UTF-8                44      7.27     0.43    4%   44    0   0.11 [0.11, 0.13] invalid-4096
EncodeUtf16/UTF-8               44      6.42     4.72    2%    0    1   1.21 [0.98, 1.25] nonascii-16
DecodeUtf8/IBM866               44      3.60     4.63    2%    0    0   1.49 [1.45, 1.62] ascii-1048576
DecodeUtf16/IBM866              44      4.80     3.67    1%    0    0   1.24 [1.21, 1.28] ascii-1048576
EncodeUtf8/IBM866               44      2.24     7.88    2%    0    0   1.72 [1.68, 1.77] csv-16
EncodeUtf16/IBM866              44      6.60    17.52    2%    0    0   1.62 [1.59, 1.68] subtitles-16
DecodeUtf8/ISO-8859-2           44      4.06     3.21    3%    1    1   0.89 [0.86, 0.94] web-256
DecodeUtf16/ISO-8859-2          44      5.47     3.29    3%    0    0   1.20 [1.13, 1.46] ascii-1048576
EncodeUtf8/ISO-8859-2           44      1.85     3.42    1%    0    0   1.44 [1.41, 1.53] web-256
EncodeUtf16/ISO-8859-2          44      3.48     4.40    3%    0    0   1.62 [1.35, 1.65] subtitles-16
DecodeUtf8/ISO-8859-3           44      3.68     2.72    4%    0    2   1.00 [0.97, 1.09] web-256
DecodeUtf16/ISO-8859-3          44      5.52     3.14    3%    0    0   1.19 [1.17, 1.27] ascii-1048576
EncodeUtf8/ISO-8859-3           44      1.90     3.36    1%    0    0   1.72 [1.41, 1.76] mail-16
EncodeUtf16/ISO-8859-3          44      3.42     4.18    1%    0    0   1.61 [1.40, 1.68] ascii-16
DecodeUtf8/ISO-8859-4           44      4.16     3.36    2%    0    0   1.15 [1.05, 1.35] mail-256
DecodeUtf16/ISO-8859-4          44      5.47     3.38    3%    0    0   1.18 [1.15, 1.37] ascii-1048576
EncodeUtf8/ISO-8859-4           44      1.89     3.15    2%    0    0   1.48 [1.47, 1.52] mail-256
EncodeUtf16/ISO-8859-4          44      3.49     3.91    2%    0    0   1.56 [1.50, 1.83] ascii-1048576
DecodeUtf8/ISO-8859-5           44      3.68     4.70    3%    0    0   1.44 [1.38, 1.63] ascii-1048576
DecodeUtf16/ISO-8859-5          44      4.71     3.65    4%    0    0   1.22 [1.16, 1.26] ascii-1048576
EncodeUtf8/ISO-8859-5           44      2.36     4.18    1%    0    0   1.28 [1.25, 1.33] invalid-16
EncodeUtf16/ISO-8859-5          44      8.29     4.39    2%    0    0   1.60 [1.48, 2.13] ascii-1048576
DecodeUtf8/ISO-8859-6           44      3.63     4.81    3%    0    0   1.49 [1.38, 2.28] ascii-1048576
DecodeUtf16/ISO-8859-6          44      4.62     3.86    6%    0    0   1.20 [1.15, 1.24] ascii-1048576
EncodeUtf8/ISO-8859-6           44      1.99     5.01    1%    0    0   1.73 [1.70, 1.79] ascii-16
EncodeUtf16/ISO-8859-6          44      5.26     7.01    2%    0    0   1.63 [1.43, 1.79] mail-16
DecodeUtf8/ISO-8859-7           44      3.61     4.63    2%    0    0   1.54 [1.46, 2.29] ascii-1048576
DecodeUtf16/ISO-8859-7          44      4.76     3.71    2%    0    0   1.18 [1.13, 1.22] ascii-1048576
EncodeUtf8/ISO-8859-7           44      2.25     4.18    1%    0    0   1.52 [1.48, 1.66] mixed-16
EncodeUtf16/ISO-8859-7          44      7.30     4.52    2%    0    0   1.59 [1.52, 2.15] ascii-1048576
DecodeUtf8/ISO-8859-8           44      3.61     4.75    2%    0    0   1.52 [1.44, 1.57] ascii-1048576
DecodeUtf16/ISO-8859-8          44      4.78     3.95    1%    0    0   1.18 [1.13, 1.22] ascii-1048576
EncodeUtf8/ISO-8859-8           44      2.18     4.12    1%    0    0   1.49 [1.45, 1.63] mixed-16
EncodeUtf16/ISO-8859-8          44      7.27     4.37    2%    0    0   1.58 [1.52, 1.67] ascii-1048576
DecodeUtf8/ISO-8859-8-I         44      3.64     4.69    3%    0    0   1.47 [1.37, 1.55] ascii-1048576
DecodeUtf16/ISO-8859-8-I        44      4.77     3.87    2%    0    0   1.21 [1.17, 1.41] ascii-1048576
EncodeUtf8/ISO-8859-8-I         44      2.19     4.12    1%    0    0   1.47 [1.21, 1.49] mixed-16
EncodeUtf16/ISO-8859-8-I        44      7.37     4.39    1%    0    0   1.61 [1.57, 1.62] subtitles-16
DecodeUtf8/ISO-8859-10          44      3.71     3.54    3%    0    0   1.22 [1.18, 1.52] web-256
DecodeUtf16/ISO-8859-10         44      4.99     3.49    5%    0    0   1.21 [1.13, 1.24] ascii-1048576
EncodeUtf8/ISO-8859-10          44      1.46     2.58    1%    0    0   1.03 [1.02, 1.05] web-256
EncodeUtf16/ISO-8859-10         44      2.85     3.14    3%    0    0   1.58 [1.54, 1.71] ascii-1048576
DecodeUtf8/ISO-8859-13          44      3.73     3.12    2%    1    1   0.82 [0.78, 0.99] web-256
DecodeUtf16/ISO-8859-13         44      5.31     3.30    1%    0    0   1.17 [1.13, 1.23] ascii-1048576
EncodeUtf8/ISO-8859-13          44      1.74     2.38    1%    0    1   1.04 [0.98, 1.09] subtitles-64
EncodeUtf16/ISO-8859-13         44      3.29     2.67    1%    0    0   1.45 [1.44, 1.47] nonascii-256
DecodeUtf8/ISO-8859-14          44      4.87     2.90    2%    1    2   0.90 [0.67, 0.93] mail-4096
DecodeUtf16/ISO-8859-14         44      6.81     3.28    2%    0    0   1.21 [1.14, 1.24] ascii-1048576
EncodeUtf8/ISO-8859-14          44      3.11     2.51    3%    0    0   1.41 [1.16, 1.75] csv-256
EncodeUtf16/ISO-8859-14         44      5.63     2.67    2%    0    0   1.23 [1.20, 1.28] nonascii-64
DecodeUtf8/ISO-8859-15          44      4.51     3.05    3%    0    1   1.11 [0.98, 1.14] csv-65536
DecodeUtf16/ISO-8859-15         44      6.02     3.21    2%    0    0   1.22 [1.16, 1.27] ascii-1048576
EncodeUtf8/ISO-8859-15          44      3.29     2.66    2%    1    0   0.90 [0.85, 0.93] csv-256
EncodeUtf16/ISO-8859-15         44      9.85     3.71    2%    0    0   1.61 [1.39, 1.69] csv-16
DecodeUtf8/ISO-8859-16          44      3.49     2.91    2%    2    0   0.86 [0.82, 0.89] web-256
DecodeUtf16/ISO-8859-16         44      5.31     3.32    3%    0    0   1.23 [1.15, 1.30] ascii-1048576
EncodeUtf8/ISO-8859-16          44      1.80     2.69    1%    0    0   1.28 [1.25, 1.54] subtitles-64
EncodeUtf16/ISO-8859-16         44      3.56     3.34    3%    0    0   1.54 [1.47, 1.69] csv-64
DecodeUtf8/KOI8-R               44      3.44     4.54    3%    0    0   1.58 [1.44, 1.68] ascii-1048576
DecodeUtf16/KOI8-R              44      4.58     3.56    2%    0    0   1.23 [1.16, 1.36] ascii-1048576
EncodeUtf8/KOI8-R               44      1.04     3.01    3%    0    0   1.53 [1.32, 1.62] subtitles-64
EncodeUtf16/KOI8-R              44      1.69     3.01    2%    0    0   1.55 [1.44, 1.75] subtitles-64
DecodeUtf8/KOI8-U               44      3.64     4.66    2%    0    0   1.56 [1.45, 1.62] ascii-1048576
DecodeUtf16/KOI8-U              44      4.63     3.64    1%    0    0   1.22 [1.19, 1.28] ascii-1048576
EncodeUtf8/KOI8-U               44      1.27     3.83    1%    0    0   1.72 [1.64, 1.78] ascii-16
EncodeUtf16/KOI8-U              44      2.16     4.05    2%    0    0   1.62 [1.59, 1.65] subtitles-16
DecodeUtf8/macintosh            44      4.07     2.65    1%    7    0   0.81 [0.79, 0.84] subtitles-4096
DecodeUtf16/macintosh           44      6.21     3.14    1%    0    0   1.20 [1.17, 1.25] ascii-1048576
EncodeUtf8/macintosh            44      2.43     3.87    1%    0    0   1.72 [1.67, 1.81] subtitles-16
EncodeUtf16/macintosh           44      4.21     5.02    3%    0    0   1.61 [1.59, 1.64] csv-16
DecodeUtf8/windows-874          44      2.88     3.89    3%    0    0   1.50 [1.37, 1.67] ascii-1048576
DecodeUtf16/windows-874         44      4.78     3.44    2%    0    0   1.22 [1.18, 1.35] ascii-1048576
EncodeUtf8/windows-874          44      2.57     4.35    2%    0    0   1.35 [1.32, 1.40] mixed-16
EncodeUtf16/windows-874         44      6.69     4.96    2%    0    0   1.60 [1.39, 1.69] csv-16
DecodeUtf8/windows-1250         44      3.51     3.57    3%    0    0   1.16 [1.13, 1.22] web-256
DecodeUtf16/windows-1250        44      4.95     3.70    1%    0    0   1.18 [1.13, 1.22] ascii-1048576
EncodeUtf8/windows-1250         44      1.40     2.83    3%    0    0   1.15 [1.10, 1.18] web-256
EncodeUtf16/windows-1250        44      2.76     3.50    1%    0    0   1.63 [1.54, 1.64] csv-16
DecodeUtf8/windows-1251         44      3.41     4.47    2%    0    0   1.58 [1.44, 1.89] ascii-1048576
DecodeUtf16/windows-1251        44      4.70     3.62    5%    0    0   1.21 [1.13, 1.26] ascii-1048576
EncodeUtf8/windows-1251         44      2.28     4.09    5%    0    0   1.47 [1.43, 1.59] mixed-16
EncodeUtf16/windows-1251        44      7.57     4.03    3%    0    0   1.61 [1.52, 1.67] ascii-16
DecodeUtf8/windows-1252         44      3.81     2.74    1%    1    2   0.82 [0.77, 0.87] web-256
DecodeUtf16/windows-1252        44      5.61     3.10    3%    0    0   1.20 [1.14, 1.24] ascii-1048576
EncodeUtf8/windows-1252         44      3.36     2.66    1%    0    0   1.26 [1.16, 1.59] invalid-16
EncodeUtf16/windows-1252        44      9.65     3.37    3%    0    0   1.59 [1.30, 1.68] web-16
DecodeUtf8/windows-1253         44      3.56     4.60    3%    0    0   1.52 [1.45, 1.57] ascii-1048576
DecodeUtf16/windows-1253        44      4.80     3.70    3%    0    0   1.19 [1.15, 1.26] ascii-1048576
EncodeUtf8/windows-1253         44      2.26     4.17    2%    0    0   1.52 [1.35, 1.59] mixed-16
EncodeUtf16/windows-1253        44      7.17     4.46    1%    0    0   1.60 [1.34, 1.73] csv-16
DecodeUtf8/windows-1254         44      3.57     3.41    5%    0    0   1.09 [1.06, 1.12] web-256
DecodeUtf16/windows-1254        44      4.83     3.40    5%    0    0   1.21 [1.19, 1.27] ascii-1048576
EncodeUtf8/windows-1254         44      1.51     2.39    2%    2    0   0.94 [0.81, 0.99] web-256
EncodeUtf16/windows-1254        44      3.04     2.86    2%    0    0   1.54 [1.34, 1.62] csv-16
DecodeUtf8/windows-1255         44      3.62     4.69    1%    0    0   1.51 [1.48, 1.63] ascii-1048576
DecodeUtf16/windows-1255        44      4.79     3.79    1%    0    0   1.20 [1.15, 1.24] ascii-1048576
EncodeUtf8/windows-1255         44      2.26     4.29    1%    0    0   1.71 [1.68, 1.73] web-16
EncodeUtf16/windows-1255        44      7.50     5.11    1%    0    0   1.61 [1.44, 1.69] subtitles-16
DecodeUtf8/windows-1256         44      3.64     4.65    2%    0    0   1.54 [1.43, 1.59] ascii-1048576
DecodeUtf16/windows-1256        44      4.83     3.72    1%    0    0   1.19 [1.15, 1.29] ascii-1048576
EncodeUtf8/windows-1256         44      1.35     3.48    0%    0    0   1.72 [1.68, 1.82] ascii-16
EncodeUtf16/windows-1256        44      2.38     3.29    2%    0    0   1.56 [1.53, 1.76] ascii-1048576
DecodeUtf8/windows-1257         44      3.72     3.13    4%    1    0   0.87 [0.82, 0.94] mail-256
DecodeUtf16/windows-1257        44      5.39     3.43    4%    0    0   1.21 [1.14, 1.26] ascii-1048576
EncodeUtf8/windows-1257         44      1.87     2.91    1%    0    0   1.58 [1.55, 1.73] mail-4096
EncodeUtf16/windows-1257        44      3.45     3.51    2%    0    0   1.58 [1.54, 1.68] web-16
DecodeUtf8/windows-1258         44      3.61     4.19    1%    0    0   1.52 [1.43, 1.53] csv-64
DecodeUtf16/windows-1258        44      4.80     4.01    1%    0    0   1.20 [1.16, 1.22] ascii-1048576
EncodeUtf8/windows-1258         44      1.29     2.91    1%    0    0   1.55 [1.52, 2.44] csv-64
EncodeUtf16/windows-1258        44      2.38     3.43    1%    0    0   1.59 [1.45, 1.66] csv-16
DecodeUtf8/x-mac-cyrillic       44      3.50     4.52    2%    0    0   1.56 [1.48, 1.60] ascii-1048576
DecodeUtf16/x-mac-cyrillic      44      4.80     3.65    2%    0    0   1.19 [1.17, 1.25] ascii-1048576
EncodeUtf8/x-mac-cyrillic       44      2.05     4.26    2%    0    0   1.71 [1.67, 1.75] web-16
EncodeUtf16/x-mac-cyrillic      44      5.32     5.31    2%    0    0   1.59 [1.43, 1.67] ascii-16
DecodeUtf8/GBK                  44      1.21     2.12    1%    0    0   1.44 [1.37, 1.49] subtitles-64
DecodeUtf16/GBK                 44      1.31     1.84    2%    0    0   1.15 [1.12, 1.18] subtitles-64
EncodeUtf8/GBK                  44      0.97    10.73    1%    0    0   1.66 [1.64, 2.03] subtitles-16
EncodeUtf16/GBK                 44      1.35    13.77    2%    0    0   1.61 [1.52, 1.92] ascii-1048576
DecodeUtf8/gb18030              44      1.20     2.12    1%    0    0   1.43 [1.36, 1.49] subtitles-64
DecodeUtf16/gb18030             44      1.29     1.86    2%    0    0   1.13 [1.06, 1.20] subtitles-64
EncodeUtf8/gb18030              44      0.95    10.72    2%    0    0   1.67 [1.63, 1.70] web-16
EncodeUtf16/gb18030             44      1.35    13.96    2%    0    0   1.63 [1.54, 1.76] ascii-1048576
DecodeUtf8/Big5                 44      1.03     1.33    2%   10    4   0.79 [0.60, 0.88] web-256
DecodeUtf16/Big5                44      1.14     1.31    2%   10    4   0.84 [0.83, 0.87] web-4096
EncodeUtf8/Big5                 44      1.04     9.64    2%    0    0   1.50 [1.46, 1.69] web-16
EncodeUtf16/Big5                44      1.51    12.93    2%    0    0   1.54 [1.38, 1.63] ascii-16
DecodeUtf8/EUC-JP               44      1.23     1.92    2%    0    0   1.51 [1.49, 1.55] invalid-65536
DecodeUtf16/EUC-JP              44      1.51     1.76    2%    0    0   1.03 [1.01, 1.08] nonascii-4096
EncodeUtf8/EUC-JP               44      0.95     4.61    1%    0    1   1.32 [1.03, 1.34] mail-16
EncodeUtf16/EUC-JP              44      1.28     5.98    2%    0    0   1.36 [1.30, 1.40] mail-16
DecodeUtf8/ISO-2022-JP          44      0.76     1.93    1%    0    5   1.03 [0.99, 1.07] mixed-16
DecodeUtf16/ISO-2022-JP         44      1.12     3.05    1%    0    0   1.25 [1.24, 1.26] invalid-65536
EncodeUtf8/ISO-2022-JP          44      0.58     4.52    2%    0    1   1.08 [1.03, 1.11] subtitles-16
EncodeUtf16/ISO-2022-JP         44      0.87     5.85    1%    0    0   1.19 [1.17, 1.21] invalid-65536
DecodeUtf8/Shift_JIS            44      1.01     1.42    1%   11    1   0.76 [0.72, 0.77] nonascii-4096
DecodeUtf16/Shift_JIS           44      1.28     1.80    1%    0    1   1.14 [1.09, 1.15] nonascii-4096
EncodeUtf8/Shift_JIS            44      0.86     4.12    2%    0    0   1.33 [1.30, 1.38] csv-16
EncodeUtf16/Shift_JIS           44      1.18     5.20    2%    0    0   1.41 [1.33, 1.45] csv-16
DecodeUtf8/EUC-KR               44      1.19     1.41    2%    1    8   0.94 [0.91, 0.98] mail-4096
DecodeUtf16/EUC-KR              44      1.30     1.55    2%    0    1   1.11 [0.89, 1.14] mail-256
EncodeUtf8/EUC-KR               44      1.02     3.69    2%    0    0   1.54 [1.46, 1.58] csv-16
EncodeUtf16/EUC-KR              44      1.58     4.95    1%    0    0   1.59 [1.48, 1.69] mail-16
DecodeUtf8/UTF-16BE             44      4.43     3.70    1%    1    0   0.88 [0.87, 0.90] invalid-64
DecodeUtf16/UTF-16BE            44     10.36     6.64    7%    0    1   0.94 [0.91, 1.05] invalid-64
DecodeUtf8/UTF-16LE             44      3.90     3.41    2%    1    0   0.84 [0.76, 0.88] invalid-64
DecodeUtf16/UTF-16LE            44     10.50     6.63    3%    1    0   0.67 [0.62, 0.69] invalid-64
DecodeUtf8/x-user-defined       44      3.23     3.45    1%    2    2   0.77 [0.71, 0.79] mixed-16
DecodeUtf16/x-user-defined      44     11.15     2.09    2%    0    0   1.09 [1.05, 1.15] mixed-1048576
EncodeUtf8/x-user-defined       44      2.65     2.28    2%    2    0   0.77 [0.74, 0.79] mixed-16
EncodeUtf16/x-user-defined      44      4.92     3.25    2%    0    0   2.55 [2.48, 3.17] nonascii-4096
DecodeUtf8/IBM437               44      4.38        -     -    0    0   -
DecodeUtf16/IBM437              44      6.27        -     -    0    0   -
EncodeUtf8/IBM437               44      2.36        -     -    0    0   -
EncodeUtf16/IBM437              44      4.32        -     -    0    0   -
DecodeUtf8/IBM850               44      3.74        -     -    0    0   -
DecodeUtf16/IBM850              44      5.54        -     -    0    0   -
EncodeUtf8/IBM850               44      1.89        -     -    0    0   -
EncodeUtf16/IBM850              44      3.68        -     -    0    0   -
all                           7040      3.03     3.60        102   50

ns/call, median      bytes       zig      rust  zig/rust
DecodeUtf8              16       8.3      14.5      1.77
DecodeUtf8              64      24.6      54.4      1.99
DecodeUtf8             256      68.5     308.3      2.55
DecodeUtf16             16       8.3      14.7      1.74
DecodeUtf16             64      15.5      35.5      1.92
DecodeUtf16            256      49.1     155.0      2.79
EncodeUtf8              16       8.6      14.7      1.74
EncodeUtf8              64      56.8     121.7      2.04
EncodeUtf8             256     194.2    1137.9      3.54
EncodeUtf16             16       9.7      15.9      1.65
EncodeUtf16             64      17.6      73.3      2.44
EncodeUtf16            256      74.5     323.4      3.81
```
