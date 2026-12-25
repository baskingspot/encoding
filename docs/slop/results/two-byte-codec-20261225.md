# One codec for Big5 and EUC-KR, 2026-12-25

`src/two_byte.zig` replaces the Big5 and EUC-KR decoders and encoders, which
were two copies of one algorithm. Speed is level, malformed EUC-KR decodes
about 1.65x as fast up to 4 KiB, and the generated tables are unchanged.

Intel(R) Xeon(R) Processor @ 2.60GHz (Ice Lake-SP, family 6 model 106,
4 vCPUs on two cores, AVX-512), in an orb. ReleaseFast for the host CPU;
encoding_rs 0.8.44. Every A/B is `BENCHTIME_MS=20 just arms=... bench-compare
10 FILTER`: one core, all arms back to back on each row, 10 rounds. Every
arm's output matched encoding_rs on every row it checked. The rows are 16,
256, 4,096, and 65,536 bytes of each corpus shape.

The arms:

- `base`: `8d727e9`, before both changes. `base2` is a copy of the same
  binary, so `base2/base` is the noise.
- `dead`: `encoding: remove dead helpers, and write EUC-KR's code points with
  codec.putBmp`.
- `shared`: `two_byte: decode and encode Big5 and EUC-KR with one codec`.
- `base64` and `shared64`: the same with the decode and encode functions, and
  the decoders' slow step, aligned to 64 bytes, to separate the code from
  where the linker puts it.

A cell is the geomean over rows of each row's median ratio, with the
second-lowest and second-highest round in parentheses. Above 1 the first arm
is faster.

## The shared codec is level with the two it replaces

Without the `invalid` rows, whose gain would hide a loss elsewhere:

| operation          | rows |          base2/base |           dead/base |         shared/base |          zig/shared |
| ------------------ | ---: | ------------------: | ------------------: | ------------------: | ------------------: |
| DecodeUtf8/Big5    |   28 | 1.002 (0.990-1.021) | 0.980 (0.968-0.998) | 0.985 (0.969-1.008) | 1.002 (0.995-1.044) |
| DecodeUtf16/Big5   |   28 | 1.004 (0.992-1.007) | 1.004 (0.993-1.029) | 1.000 (0.980-1.036) | 0.997 (0.970-1.014) |
| EncodeUtf8/Big5    |   28 | 1.003 (0.978-1.023) | 1.008 (0.996-1.034) | 0.994 (0.978-1.011) | 0.998 (0.967-1.019) |
| EncodeUtf16/Big5   |   28 | 1.002 (0.992-1.016) | 1.002 (0.992-1.018) | 1.005 (0.987-1.027) | 1.000 (0.963-1.014) |
| DecodeUtf8/EUC-KR  |   28 | 1.004 (0.988-1.014) | 1.006 (0.993-1.030) | 0.980 (0.971-0.991) | 1.002 (0.988-1.016) |
| DecodeUtf16/EUC-KR |   28 | 1.003 (0.989-1.008) | 0.981 (0.972-0.988) | 1.015 (1.007-1.027) | 1.000 (0.971-1.012) |
| EncodeUtf8/EUC-KR  |   28 | 1.002 (0.981-1.009) | 0.997 (0.971-1.008) | 0.993 (0.967-1.005) | 1.003 (0.995-1.025) |
| EncodeUtf16/EUC-KR |   28 | 1.005 (0.986-1.027) | 1.003 (0.987-1.016) | 0.971 (0.949-0.980) | 1.002 (1.003-1.021) |

| encoding, size | rows |          base2/base |           dead/base |         shared/base |          zig/shared |
| -------------- | ---: | ------------------: | ------------------: | ------------------: | ------------------: |
| Big5 16        |   28 | 1.005 (0.989-1.035) | 0.996 (0.986-1.021) | 0.980 (0.943-0.994) | 0.999 (0.987-1.023) |
| Big5 256       |   28 | 1.003 (0.988-1.024) | 0.998 (0.985-1.042) | 1.007 (1.000-1.055) | 0.999 (0.977-1.010) |
| Big5 4096      |   28 | 1.000 (0.983-1.031) | 1.001 (0.978-1.015) | 1.000 (0.987-1.019) | 1.001 (0.962-1.013) |
| Big5 65536     |   28 | 1.002 (0.977-1.016) | 1.000 (0.985-1.018) | 0.997 (0.979-1.018) | 0.997 (0.973-1.027) |
| EUC-KR 16      |   28 | 0.998 (0.955-1.013) | 1.005 (0.961-1.023) | 0.975 (0.955-0.990) | 0.999 (0.988-1.018) |
| EUC-KR 256     |   28 | 1.003 (0.992-1.009) | 0.988 (0.970-0.998) | 0.999 (0.987-1.016) | 1.000 (0.984-1.018) |
| EUC-KR 4096    |   28 | 1.006 (1.004-1.015) | 1.002 (0.987-1.027) | 0.990 (0.973-1.007) | 1.005 (0.995-1.017) |
| EUC-KR 65536   |   28 | 1.006 (0.995-1.016) | 0.993 (0.981-1.003) | 0.996 (0.973-1.005) | 1.003 (0.998-1.031) |

| all       | rows |          base2/base |           dead/base |         shared/base |          zig/shared |
| --------- | ---: | ------------------: | ------------------: | ------------------: | ------------------: |
| every row |  224 | 1.003 (0.999-1.005) | 0.998 (0.992-1.009) | 0.993 (0.988-0.999) | 1.000 (0.994-1.008) |

Every row, with encoding_rs:

| operation          | rows |          base2/base |           dead/base |         shared/base |          zig/shared |            shared/rust |
| ------------------ | ---: | ------------------: | ------------------: | ------------------: | ------------------: | ---------------------: |
| DecodeUtf8/Big5    |   32 | 1.002 (0.986-1.015) | 0.983 (0.961-1.006) | 1.018 (0.999-1.045) | 1.001 (0.992-1.030) |    1.313 (1.293-1.347) |
| DecodeUtf16/Big5   |   32 | 1.004 (0.993-1.014) | 1.005 (0.996-1.019) | 1.039 (1.022-1.064) | 0.998 (0.974-1.014) |    1.274 (1.253-1.309) |
| EncodeUtf8/Big5    |   32 | 1.004 (0.982-1.016) | 1.011 (0.997-1.031) | 0.995 (0.986-1.008) | 1.000 (0.971-1.018) | 11.314 (11.251-11.492) |
| EncodeUtf16/Big5   |   32 | 1.003 (0.988-1.018) | 1.003 (0.993-1.023) | 1.005 (0.990-1.021) | 1.001 (0.963-1.014) | 15.389 (15.174-15.647) |
| DecodeUtf8/EUC-KR  |   32 | 1.004 (0.991-1.020) | 1.007 (0.996-1.031) | 1.024 (1.014-1.034) | 1.000 (0.987-1.013) |    1.437 (1.413-1.443) |
| DecodeUtf16/EUC-KR |   32 | 1.004 (0.992-1.011) | 0.984 (0.975-0.993) | 1.059 (1.052-1.070) | 1.000 (0.977-1.005) |    1.560 (1.545-1.571) |
| EncodeUtf8/EUC-KR  |   32 | 1.003 (0.984-1.010) | 0.996 (0.980-1.004) | 0.993 (0.974-1.003) | 1.004 (0.994-1.025) |    4.101 (4.058-4.150) |
| EncodeUtf16/EUC-KR |   32 | 1.007 (0.992-1.036) | 1.003 (0.992-1.012) | 0.973 (0.951-0.979) | 1.002 (0.998-1.026) |    5.267 (5.180-5.285) |

| all       | rows |          base2/base |           dead/base |         shared/base |          zig/shared |         shared/rust |
| --------- | ---: | ------------------: | ------------------: | ------------------: | ------------------: | ------------------: |
| every row |  256 | 1.004 (1.000-1.007) | 0.999 (0.991-1.008) | 1.013 (1.008-1.020) | 1.001 (0.996-1.005) | 3.301 (3.290-3.317) |

Of the 224 rows without `invalid`, 7 are below 0.95 of `base` and 5 above
1.05; for `dead`, 7 and 3. The slowest are `EncodeUtf16/EUC-KR/nonascii-16`
(0.70), `EncodeUtf16/EUC-KR/ascii-256` (0.86), and
`DecodeUtf16/Big5/mixed-16` (0.87).

Encoding EUC-KR from UTF-16 is 0.97 of `base`, and that is placement: the
encoder's machine code is `base`'s but for the order of a few instructions, at
another address. With both aligned it is level, `nonascii-16` included
(`shared64` here is a build with an earlier decoder and the same encoder):

| operation          | rows |     shared64/base64 |         shared/base |
| ------------------ | ---: | ------------------: | ------------------: |
| EncodeUtf8/EUC-KR  |   28 | 0.996 (0.978-1.014) | 0.999 (0.987-1.021) |
| EncodeUtf16/EUC-KR |   28 | 0.997 (0.967-1.017) | 0.964 (0.940-0.983) |

The decoders aligned, on the 112 decode rows without `invalid`:

| operation          | rows |     shared64/base64 |         base64/base |
| ------------------ | ---: | ------------------: | ------------------: |
| DecodeUtf8/Big5    |   28 | 1.023 (1.000-1.050) | 0.988 (0.975-1.011) |
| DecodeUtf16/Big5   |   28 | 1.003 (0.978-1.029) | 0.992 (0.978-1.014) |
| DecodeUtf8/EUC-KR  |   28 | 0.979 (0.961-0.984) | 1.014 (0.990-1.048) |
| DecodeUtf16/EUC-KR |   28 | 1.029 (1.003-1.046) | 0.985 (0.963-1.022) |

| all       | rows |     shared64/base64 |         base64/base |
| --------- | ---: | ------------------: | ------------------: |
| every row |  112 | 1.008 (0.993-1.019) | 0.995 (0.983-1.009) |

EUC-KR to UTF-8 is 2% behind `base` in both, the one loss that placement
does not explain. Rows of 16 bytes move most with placement: aligning `base` alone takes the
Big5 ones to 0.94 of `base`, and `dead` moves gb18030's 16-byte decode rows
between 0.85 and 1.26 without a change to gb18030's decoder.

## What the decode loop needs

The first shared decoder was 0.94 of `base` on EUC-KR to UTF-16, `invalid`
rows included. With points 1 and 2 below it was still 0.95 of `base` on
EUC-KR to UTF-8 without them. Its machine code differed from `base`'s loop in
four ways, and the source avoids each. Only points 1 and 3 were timed alone:

1. The trail byte's range test encloses the table lookup. As one function
   that returned 0 for a bad trail byte, EUC-KR to UTF-16 was 8% slower.
2. `o` advances before `i`. In the other order LLVM ends the two-byte path
   in the ASCII path's code, one jump more for each character.
3. A held lead byte is decoded out of line (`decodeHeld`). With two calls of
   `slowStep` in `decode`, LLVM keeps the arguments live through the loop,
   spills them, and reloads them after every ASCII run: 0.86 of `base` on
   16-byte ASCII to UTF-8, and 0.88 with both aligned.
4. `slowStep` moves two pointers and not a pair, which LLVM kept in a vector
   register and unpacked after every ASCII run.

## Removing the dead helpers changes nothing

`dead` against `base` on GBK and gb18030, whose decoders it does not touch
and whose encoder loses a branch the caller had already taken; Big5 and
EUC-KR are in the tables above:

| operation           | rows |          base2/base |           dead/base |
| ------------------- | ---: | ------------------: | ------------------: |
| DecodeUtf8/GBK      |   32 | 1.000 (0.985-1.014) | 1.009 (0.988-1.022) |
| DecodeUtf16/GBK     |   32 | 1.000 (0.981-1.014) | 1.013 (0.990-1.037) |
| EncodeUtf8/GBK      |   32 | 1.004 (0.985-1.023) | 1.022 (0.995-1.035) |
| EncodeUtf16/GBK     |   32 | 1.004 (0.977-1.031) | 1.006 (0.983-1.020) |
| DecodeUtf8/gb18030  |   32 | 1.003 (0.994-1.023) | 1.001 (0.990-1.024) |
| DecodeUtf16/gb18030 |   32 | 0.997 (0.981-1.005) | 1.012 (0.984-1.022) |
| EncodeUtf8/gb18030  |   32 | 1.005 (0.996-1.016) | 1.004 (0.989-1.022) |
| EncodeUtf16/gb18030 |   32 | 1.007 (0.988-1.028) | 1.004 (0.974-1.016) |

| all       | rows |          base2/base |           dead/base |
| --------- | ---: | ------------------: | ------------------: |
| every row |  256 | 1.002 (0.997-1.005) | 1.009 (1.002-1.009) |

## Sizes

The whole arm binary, `size -A`:

| arm      | .rodata |   .text |
| -------- | ------: | ------: |
| `base`   | 420,041 | 565,273 |
| `dead`   | 420,041 | 564,937 |
| `shared` | 418,881 | 564,201 |

## Raw output

`base`, `base2`, `dead`, `shared` on Big5 and EUC-KR:

```
                                   │     base      │                base2                 │                 dead                  │                shared                 │
                                   │     GB/s      │     GB/s       vs base               │     GB/s       vs base                │     GB/s       vs base                │
DecodeUtf8/Big5/ascii-16               3.142 ± 22%     2.990 ± 28%       ~ (p=0.353 n=10)     2.931 ± 25%   -6.73% (p=0.011 n=10)     2.985 ± 24%        ~ (p=0.075 n=10)
DecodeUtf8/Big5/csv-16                 3.010 ±  8%     2.989 ±  6%       ~ (p=0.684 n=10)     2.928 ±  6%        ~ (p=0.105 n=10)     2.923 ± 15%        ~ (p=0.256 n=10)
DecodeUtf8/Big5/invalid-16            226.6m ±  4%    228.3m ±  5%       ~ (p=0.971 n=10)    232.8m ±  3%        ~ (p=0.289 n=10)    287.6m ±  4%  +26.92% (p=0.000 n=10)
DecodeUtf8/Big5/mail-16                3.042 ±  3%     3.009 ±  7%       ~ (p=0.481 n=10)     2.902 ± 16%   -4.59% (p=0.015 n=10)     2.914 ± 31%   -4.19% (p=0.043 n=10)
DecodeUtf8/Big5/mixed-16              490.8m ± 22%    501.6m ±  7%       ~ (p=0.197 n=10)    454.6m ±  8%        ~ (p=0.218 n=10)    476.8m ±  9%        ~ (p=0.684 n=10)
DecodeUtf8/Big5/nonascii-16           447.8m ±  6%    457.6m ±  6%       ~ (p=0.165 n=10)    425.2m ±  4%   -5.06% (p=0.029 n=10)    432.8m ±  5%        ~ (p=0.190 n=10)
DecodeUtf8/Big5/subtitles-16           2.992 ±  9%     3.022 ± 26%       ~ (p=0.481 n=10)     3.022 ±  8%        ~ (p=0.796 n=10)     3.000 ± 14%        ~ (p=0.579 n=10)
DecodeUtf8/Big5/web-16                 3.123 ± 23%     3.447 ± 13%       ~ (p=0.529 n=10)     3.085 ± 21%        ~ (p=0.353 n=10)     2.993 ± 20%        ~ (p=0.143 n=10)
DecodeUtf8/Big5/subtitles-256         901.6m ± 18%    868.0m ± 24%       ~ (p=0.684 n=10)    874.3m ± 22%        ~ (p=0.579 n=10)    890.2m ± 22%        ~ (p=0.838 n=10)
DecodeUtf8/Big5/ascii-256              18.23 ± 23%     18.54 ± 11%       ~ (p=0.739 n=10)     17.21 ± 22%        ~ (p=0.075 n=10)     18.86 ± 20%        ~ (p=0.971 n=10)
DecodeUtf8/Big5/csv-256               818.2m ± 25%    824.6m ± 18%       ~ (p=0.869 n=10)    819.5m ± 19%        ~ (p=0.853 n=10)    808.9m ±  9%        ~ (p=0.393 n=10)
DecodeUtf8/Big5/invalid-256           315.7m ± 12%    280.4m ± 28%       ~ (p=0.353 n=10)    270.9m ± 26%  -14.19% (p=0.043 n=10)    423.5m ± 24%  +34.16% (p=0.000 n=10)
DecodeUtf8/Big5/mail-256               1.623 ± 20%     1.605 ± 30%       ~ (p=0.971 n=10)     1.644 ± 20%        ~ (p=0.853 n=10)     1.651 ± 24%        ~ (p=0.853 n=10)
DecodeUtf8/Big5/mixed-256             498.8m ± 22%    495.5m ± 23%       ~ (p=0.927 n=10)    475.8m ± 26%        ~ (p=0.210 n=10)    490.2m ± 24%        ~ (p=0.971 n=10)
DecodeUtf8/Big5/nonascii-256          719.4m ± 22%    714.0m ± 19%       ~ (p=0.838 n=10)    759.8m ± 13%        ~ (p=0.305 n=10)    694.5m ± 20%        ~ (p=0.469 n=10)
DecodeUtf8/Big5/web-256                1.837 ± 16%     1.851 ± 14%       ~ (p=0.796 n=10)     1.658 ± 27%        ~ (p=0.579 n=10)     1.771 ± 21%        ~ (p=0.853 n=10)
DecodeUtf8/Big5/csv-4096              823.1m ± 18%    750.3m ± 25%       ~ (p=0.315 n=10)    738.4m ± 27%        ~ (p=0.143 n=10)    846.4m ± 12%        ~ (p=0.796 n=10)
DecodeUtf8/Big5/ascii-4096             23.40 ± 22%     23.68 ± 20%       ~ (p=0.853 n=10)     22.92 ± 18%        ~ (p=0.579 n=10)     22.84 ± 24%        ~ (p=0.631 n=10)
DecodeUtf8/Big5/invalid-4096          328.1m ±  8%    327.4m ±  9%       ~ (p=0.853 n=10)    325.9m ± 24%        ~ (p=0.796 n=10)    475.6m ± 21%  +44.96% (p=0.000 n=10)
DecodeUtf8/Big5/mail-4096            1057.4m ± 18%   1023.6m ± 18%       ~ (p=0.781 n=10)   1046.5m ± 14%        ~ (p=0.896 n=10)    992.5m ± 19%        ~ (p=0.424 n=10)
DecodeUtf8/Big5/mixed-4096            510.4m ± 19%    522.2m ± 16%       ~ (p=0.796 n=10)    493.4m ± 21%        ~ (p=0.631 n=10)    482.1m ± 25%        ~ (p=0.529 n=10)
DecodeUtf8/Big5/nonascii-4096         753.2m ± 21%    749.4m ± 19%       ~ (p=0.971 n=10)    719.2m ± 19%        ~ (p=0.529 n=10)    725.1m ± 13%        ~ (p=0.393 n=10)
DecodeUtf8/Big5/subtitles-4096        810.5m ± 10%    812.2m ±  8%       ~ (p=0.853 n=10)    806.5m ±  5%        ~ (p=0.393 n=10)    790.5m ±  5%        ~ (p=0.105 n=10)
DecodeUtf8/Big5/web-4096              759.2m ±  7%    777.0m ±  5%       ~ (p=0.165 n=10)    776.5m ± 19%        ~ (p=0.353 n=10)    784.2m ± 17%        ~ (p=0.247 n=10)
DecodeUtf8/Big5/csv-65536             750.6m ± 12%    761.6m ±  8%       ~ (p=0.971 n=10)    751.2m ± 23%        ~ (p=1.000 n=10)    756.2m ± 21%        ~ (p=0.739 n=10)
DecodeUtf8/Big5/subtitles-65536       832.2m ± 21%    805.7m ± 25%       ~ (p=0.579 n=10)    866.5m ± 15%        ~ (p=0.971 n=10)    834.0m ± 19%        ~ (p=0.529 n=10)
DecodeUtf8/Big5/web-65536             734.9m ± 21%    742.8m ± 20%       ~ (p=0.912 n=10)    760.2m ± 18%        ~ (p=0.436 n=10)    761.7m ± 15%        ~ (p=0.912 n=10)
DecodeUtf8/Big5/ascii-65536            25.36 ± 16%     26.12 ± 12%       ~ (p=0.353 n=10)     26.56 ± 13%        ~ (p=0.579 n=10)     26.61 ± 20%        ~ (p=0.393 n=10)
DecodeUtf8/Big5/invalid-65536         196.8m ± 18%    199.1m ± 24%       ~ (p=0.393 n=10)    196.7m ± 24%        ~ (p=0.796 n=10)    205.4m ±  5%   +4.37% (p=0.030 n=10)
DecodeUtf8/Big5/mail-65536            914.6m ±  7%    939.0m ± 18%       ~ (p=0.853 n=10)    953.1m ± 22%        ~ (p=0.315 n=10)    898.9m ± 12%        ~ (p=0.436 n=10)
DecodeUtf8/Big5/mixed-65536           479.7m ±  6%    479.8m ±  4%       ~ (p=0.853 n=10)    481.4m ±  3%        ~ (p=1.000 n=10)    467.8m ±  4%        ~ (p=0.190 n=10)
DecodeUtf8/Big5/nonascii-65536        730.6m ±  6%    735.1m ±  7%       ~ (p=1.000 n=10)    709.6m ±  5%        ~ (p=0.280 n=10)    716.8m ±  5%        ~ (p=0.353 n=10)
DecodeUtf16/Big5/ascii-16              2.549 ±  6%     2.563 ±  6%       ~ (p=0.912 n=10)     2.572 ±  5%        ~ (p=0.853 n=10)     2.547 ±  4%        ~ (p=0.912 n=10)
DecodeUtf16/Big5/csv-16                2.563 ± 28%     2.568 ± 28%       ~ (p=0.529 n=10)     2.528 ± 28%        ~ (p=0.684 n=10)     2.625 ± 24%        ~ (p=0.912 n=10)
DecodeUtf16/Big5/invalid-16           229.1m ± 27%    230.0m ± 27%       ~ (p=0.781 n=10)    229.6m ± 27%        ~ (p=0.724 n=10)    313.8m ± 29%  +36.97% (p=0.000 n=10)
DecodeUtf16/Big5/mail-16               2.551 ± 28%     2.569 ± 27%       ~ (p=0.353 n=10)     2.545 ±  5%        ~ (p=0.912 n=10)     2.572 ± 26%        ~ (p=0.481 n=10)
DecodeUtf16/Big5/mixed-16             772.0m ± 24%    749.3m ± 28%       ~ (p=0.481 n=10)    770.7m ± 22%        ~ (p=0.529 n=10)    694.8m ± 19%        ~ (p=0.105 n=10)
DecodeUtf16/Big5/nonascii-16          736.0m ± 23%    743.7m ± 21%       ~ (p=0.529 n=10)    728.6m ± 25%        ~ (p=0.684 n=10)    737.0m ± 21%        ~ (p=0.529 n=10)
DecodeUtf16/Big5/subtitles-16          2.668 ± 17%     2.634 ± 23%       ~ (p=0.631 n=10)     2.667 ± 21%        ~ (p=0.853 n=10)     2.624 ± 24%        ~ (p=1.000 n=10)
DecodeUtf16/Big5/web-16                2.611 ± 15%     2.577 ± 12%       ~ (p=0.912 n=10)     2.605 ± 20%        ~ (p=0.971 n=10)     2.550 ± 21%        ~ (p=0.670 n=10)
DecodeUtf16/Big5/subtitles-256         1.112 ± 16%     1.096 ± 21%       ~ (p=0.754 n=10)     1.110 ± 21%        ~ (p=0.698 n=10)     1.110 ± 19%        ~ (p=0.796 n=10)
DecodeUtf16/Big5/ascii-256             16.96 ± 21%     17.10 ± 21%       ~ (p=0.684 n=10)     17.77 ± 22%        ~ (p=0.315 n=10)     18.49 ± 17%        ~ (p=0.165 n=10)
DecodeUtf16/Big5/csv-256               1.048 ± 21%     1.063 ± 21%       ~ (p=0.529 n=10)     1.090 ± 22%        ~ (p=0.089 n=10)     1.090 ± 17%        ~ (p=0.631 n=10)
DecodeUtf16/Big5/invalid-256          338.5m ± 18%    343.8m ± 19%       ~ (p=0.671 n=10)    329.1m ± 14%        ~ (p=0.436 n=10)    444.8m ± 24%  +31.44% (p=0.000 n=10)
DecodeUtf16/Big5/mail-256              2.217 ± 15%     2.504 ± 21%       ~ (p=0.684 n=10)     2.557 ± 23%        ~ (p=0.280 n=10)     2.457 ± 19%        ~ (p=0.739 n=10)
DecodeUtf16/Big5/mixed-256            585.9m ± 15%    523.9m ± 25%       ~ (p=0.796 n=10)    579.8m ± 13%        ~ (p=0.912 n=10)    543.8m ± 20%        ~ (p=0.912 n=10)
DecodeUtf16/Big5/nonascii-256         862.5m ± 27%    872.6m ± 26%       ~ (p=0.971 n=10)    872.6m ± 24%        ~ (p=0.912 n=10)    885.7m ± 24%        ~ (p=1.000 n=10)
DecodeUtf16/Big5/web-256               2.090 ± 27%     2.185 ± 22%       ~ (p=0.631 n=10)     2.197 ± 22%        ~ (p=0.393 n=10)     2.146 ± 23%        ~ (p=0.971 n=10)
DecodeUtf16/Big5/csv-4096             941.1m ± 26%    950.4m ± 25%       ~ (p=0.986 n=10)    981.4m ± 19%        ~ (p=0.218 n=10)   1014.8m ± 17%        ~ (p=0.218 n=10)
DecodeUtf16/Big5/ascii-4096            23.17 ± 24%     22.58 ± 29%       ~ (p=0.853 n=10)     22.62 ± 29%        ~ (p=0.912 n=10)     22.65 ± 29%        ~ (p=0.971 n=10)
DecodeUtf16/Big5/invalid-4096         326.1m ± 28%    329.1m ± 26%       ~ (p=0.954 n=10)    340.8m ± 23%        ~ (p=0.643 n=10)    507.2m ± 23%  +55.54% (p=0.000 n=10)
DecodeUtf16/Big5/mail-4096             1.224 ± 28%     1.254 ± 24%       ~ (p=0.796 n=10)     1.218 ± 29%        ~ (p=0.896 n=10)     1.220 ± 29%        ~ (p=0.971 n=10)
DecodeUtf16/Big5/mixed-4096           534.2m ± 21%    515.8m ± 25%       ~ (p=0.684 n=10)    507.1m ± 25%        ~ (p=0.393 n=10)    536.2m ± 17%        ~ (p=0.987 n=10)
DecodeUtf16/Big5/nonascii-4096        990.1m ± 13%    942.7m ± 17%       ~ (p=0.796 n=10)    923.2m ± 19%        ~ (p=0.143 n=10)    939.4m ± 22%        ~ (p=0.739 n=10)
DecodeUtf16/Big5/subtitles-4096        1.004 ± 25%     1.032 ± 21%       ~ (p=0.529 n=10)     1.042 ± 21%        ~ (p=0.436 n=10)     1.030 ± 20%        ~ (p=0.811 n=10)
DecodeUtf16/Big5/web-4096              1.015 ± 21%     1.004 ± 22%       ~ (p=0.796 n=10)     1.077 ± 15%        ~ (p=0.353 n=10)     1.019 ± 21%        ~ (p=0.565 n=10)
DecodeUtf16/Big5/csv-65536            960.5m ± 22%    975.8m ± 20%       ~ (p=0.631 n=10)    973.9m ± 20%        ~ (p=0.853 n=10)    969.2m ± 19%        ~ (p=0.853 n=10)
DecodeUtf16/Big5/subtitles-65536     1015.6m ± 22%   1013.3m ± 22%       ~ (p=0.853 n=10)    983.6m ± 22%        ~ (p=0.529 n=10)   1018.1m ± 19%        ~ (p=0.796 n=10)
DecodeUtf16/Big5/web-65536            917.6m ± 22%    930.0m ± 14%       ~ (p=0.912 n=10)    921.0m ± 14%        ~ (p=0.912 n=10)    947.5m ± 15%        ~ (p=0.684 n=10)
DecodeUtf16/Big5/ascii-65536           25.68 ± 14%     24.02 ± 15%       ~ (p=0.579 n=10)     24.02 ± 22%        ~ (p=0.739 n=10)     23.15 ± 26%        ~ (p=0.739 n=10)
DecodeUtf16/Big5/invalid-65536        190.2m ±  9%    193.3m ± 22%       ~ (p=0.159 n=10)    193.2m ±  4%        ~ (p=0.183 n=10)    211.1m ± 12%  +10.93% (p=0.001 n=10)
DecodeUtf16/Big5/mail-65536            1.151 ± 15%     1.141 ±  5%       ~ (p=0.755 n=10)     1.158 ± 11%        ~ (p=0.796 n=10)     1.156 ± 13%        ~ (p=0.529 n=10)
DecodeUtf16/Big5/mixed-65536          518.4m ±  5%    511.1m ±  8%       ~ (p=0.853 n=10)    514.6m ± 24%        ~ (p=0.971 n=10)    522.5m ± 23%        ~ (p=0.424 n=10)
DecodeUtf16/Big5/nonascii-65536       911.7m ±  6%    911.5m ±  6%       ~ (p=0.971 n=10)    921.3m ±  5%        ~ (p=0.631 n=10)    922.5m ±  6%        ~ (p=0.912 n=10)
EncodeUtf8/Big5/ascii-16               2.583 ± 25%     2.578 ±  9%       ~ (p=0.971 n=10)     2.763 ± 20%        ~ (p=0.143 n=10)     2.553 ± 20%        ~ (p=0.631 n=10)
EncodeUtf8/Big5/csv-16                 2.750 ± 18%     2.615 ± 25%       ~ (p=0.971 n=10)     2.717 ± 23%        ~ (p=0.436 n=10)     2.808 ± 12%        ~ (p=0.631 n=10)
EncodeUtf8/Big5/invalid-16            470.8m ± 18%    404.8m ± 22%       ~ (p=0.684 n=10)    399.5m ± 23%        ~ (p=0.353 n=10)    437.6m ± 15%        ~ (p=0.617 n=10)
EncodeUtf8/Big5/mail-16                2.884 ± 12%     3.089 ± 18%       ~ (p=0.631 n=10)     3.104 ± 16%        ~ (p=0.315 n=10)     2.800 ± 18%        ~ (p=0.280 n=10)
EncodeUtf8/Big5/mixed-16              627.5m ± 26%    626.7m ± 26%       ~ (p=0.796 n=10)    622.1m ± 20%        ~ (p=0.971 n=10)    628.0m ± 23%        ~ (p=0.971 n=10)
EncodeUtf8/Big5/nonascii-16           618.6m ± 21%    609.0m ± 22%       ~ (p=0.853 n=10)    617.8m ± 23%        ~ (p=0.912 n=10)    608.7m ± 15%        ~ (p=0.853 n=10)
EncodeUtf8/Big5/subtitles-16           2.567 ± 19%     2.602 ± 17%       ~ (p=0.912 n=10)     2.668 ±  5%        ~ (p=0.247 n=10)     2.560 ±  7%        ~ (p=0.529 n=10)
EncodeUtf8/Big5/web-16                 2.571 ± 24%     2.608 ± 23%       ~ (p=0.912 n=10)     2.699 ± 21%        ~ (p=0.315 n=10)     2.531 ± 19%        ~ (p=0.393 n=10)
EncodeUtf8/Big5/subtitles-256         870.5m ± 13%    857.6m ± 16%       ~ (p=0.481 n=10)    862.9m ± 14%        ~ (p=0.579 n=10)    867.1m ± 20%        ~ (p=0.912 n=10)
EncodeUtf8/Big5/ascii-256              17.93 ±  6%     17.71 ±  9%       ~ (p=0.796 n=10)     18.34 ± 14%        ~ (p=0.280 n=10)     18.02 ± 14%        ~ (p=0.739 n=10)
EncodeUtf8/Big5/csv-256               810.2m ± 22%    823.4m ± 19%       ~ (p=0.868 n=10)    829.4m ± 18%        ~ (p=0.342 n=10)    821.1m ± 12%        ~ (p=0.516 n=10)
EncodeUtf8/Big5/invalid-256           433.0m ± 27%    433.3m ± 28%       ~ (p=0.869 n=10)    448.8m ± 19%        ~ (p=0.481 n=10)    434.2m ± 26%        ~ (p=0.853 n=10)
EncodeUtf8/Big5/mail-256               1.391 ± 26%     1.385 ± 24%       ~ (p=0.739 n=10)     1.508 ± 18%        ~ (p=0.529 n=10)     1.516 ± 17%        ~ (p=0.529 n=10)
EncodeUtf8/Big5/mixed-256             585.0m ± 15%    584.3m ± 19%       ~ (p=0.853 n=10)    576.0m ± 16%        ~ (p=0.481 n=10)    582.2m ± 21%        ~ (p=0.853 n=10)
EncodeUtf8/Big5/nonascii-256          720.6m ± 22%    719.7m ± 21%       ~ (p=0.853 n=10)    697.2m ± 26%        ~ (p=0.912 n=10)    722.1m ± 22%        ~ (p=0.853 n=10)
EncodeUtf8/Big5/web-256                1.473 ±  7%     1.472 ± 23%       ~ (p=0.684 n=10)     1.485 ± 22%        ~ (p=0.684 n=10)     1.439 ± 28%        ~ (p=1.000 n=10)
EncodeUtf8/Big5/csv-4096              747.2m ± 19%    731.4m ± 24%       ~ (p=0.986 n=10)    794.3m ± 15%        ~ (p=0.529 n=10)    735.7m ± 23%        ~ (p=0.684 n=10)
EncodeUtf8/Big5/ascii-4096             23.23 ±  6%     23.34 ± 22%       ~ (p=0.579 n=10)     23.77 ±  5%        ~ (p=0.529 n=10)     23.70 ±  6%        ~ (p=0.796 n=10)
EncodeUtf8/Big5/invalid-4096          410.8m ± 13%    431.4m ± 16%  +5.01% (p=0.023 n=10)    451.9m ±  9%  +10.00% (p=0.043 n=10)    409.1m ± 19%        ~ (p=0.838 n=10)
EncodeUtf8/Big5/mail-4096             876.2m ±  7%    901.3m ±  8%       ~ (p=0.684 n=10)    885.5m ±  5%        ~ (p=0.811 n=10)    890.1m ±  4%        ~ (p=0.739 n=10)
EncodeUtf8/Big5/mixed-4096            562.0m ±  3%    573.9m ±  8%       ~ (p=0.353 n=10)    572.6m ±  5%        ~ (p=0.218 n=10)    566.4m ±  5%        ~ (p=0.247 n=10)
EncodeUtf8/Big5/nonascii-4096         717.6m ±  7%    693.2m ±  7%       ~ (p=0.363 n=10)    705.2m ±  9%        ~ (p=0.684 n=10)    700.2m ±  6%        ~ (p=0.565 n=10)
EncodeUtf8/Big5/subtitles-4096        751.5m ± 25%    766.1m ± 25%       ~ (p=0.739 n=10)    777.7m ± 23%        ~ (p=0.315 n=10)    750.4m ± 27%        ~ (p=0.684 n=10)
EncodeUtf8/Big5/web-4096              710.6m ± 29%    711.8m ± 29%       ~ (p=0.912 n=10)    706.9m ± 30%        ~ (p=0.869 n=10)    708.2m ± 28%        ~ (p=0.955 n=10)
EncodeUtf8/Big5/csv-65536             703.8m ± 26%    702.0m ± 27%       ~ (p=0.971 n=10)    720.1m ± 17%        ~ (p=0.631 n=10)    710.1m ± 17%        ~ (p=0.912 n=10)
EncodeUtf8/Big5/subtitles-65536       802.0m ± 17%    784.9m ± 20%       ~ (p=0.853 n=10)    809.4m ± 16%        ~ (p=0.912 n=10)    800.0m ± 17%        ~ (p=0.971 n=10)
EncodeUtf8/Big5/web-65536             734.0m ± 16%    688.5m ± 18%       ~ (p=0.529 n=10)    772.8m ± 15%        ~ (p=0.971 n=10)    710.3m ± 19%        ~ (p=0.579 n=10)
EncodeUtf8/Big5/ascii-65536            26.06 ± 21%     25.90 ± 16%       ~ (p=0.912 n=10)     25.08 ±  7%        ~ (p=0.631 n=10)     25.61 ± 13%        ~ (p=0.853 n=10)
EncodeUtf8/Big5/invalid-65536         225.5m ± 24%    221.5m ± 27%       ~ (p=0.870 n=10)    225.1m ± 29%        ~ (p=0.912 n=10)    220.2m ± 29%        ~ (p=0.631 n=10)
EncodeUtf8/Big5/mail-65536            815.0m ± 10%    834.9m ± 23%       ~ (p=0.393 n=10)    830.3m ± 21%        ~ (p=0.579 n=10)    815.4m ±  6%        ~ (p=0.971 n=10)
EncodeUtf8/Big5/mixed-65536           570.0m ± 19%    568.1m ± 24%       ~ (p=0.912 n=10)    554.1m ±  5%        ~ (p=0.404 n=10)    550.4m ± 27%        ~ (p=0.912 n=10)
EncodeUtf8/Big5/nonascii-65536        658.4m ± 15%    656.8m ± 18%       ~ (p=0.739 n=10)    636.8m ±  6%        ~ (p=0.148 n=10)    648.6m ±  7%        ~ (p=0.481 n=10)
EncodeUtf16/Big5/ascii-16              4.819 ± 28%     4.789 ± 26%       ~ (p=0.579 n=10)     4.967 ± 23%        ~ (p=0.579 n=10)     4.833 ± 28%        ~ (p=0.912 n=10)
EncodeUtf16/Big5/csv-16                5.371 ± 15%     5.487 ± 13%       ~ (p=0.912 n=10)     4.980 ± 24%        ~ (p=0.393 n=10)     4.821 ± 26%        ~ (p=0.165 n=10)
EncodeUtf16/Big5/invalid-16           454.5m ± 18%    425.2m ± 13%       ~ (p=0.579 n=10)    432.5m ± 14%        ~ (p=0.516 n=10)    423.5m ± 13%        ~ (p=0.579 n=10)
EncodeUtf16/Big5/mail-16               5.550 ± 13%     4.956 ± 24%       ~ (p=0.315 n=10)     5.075 ± 22%        ~ (p=0.631 n=10)     5.088 ± 20%        ~ (p=0.315 n=10)
EncodeUtf16/Big5/mixed-16              1.353 ± 23%     1.256 ± 15%       ~ (p=0.739 n=10)     1.250 ± 15%        ~ (p=0.912 n=10)     1.057 ± 30%        ~ (p=0.280 n=10)
EncodeUtf16/Big5/nonascii-16          671.4m ± 28%    681.1m ± 27%       ~ (p=0.644 n=10)    680.1m ± 28%        ~ (p=0.529 n=10)    678.2m ± 29%        ~ (p=0.631 n=10)
EncodeUtf16/Big5/subtitles-16          4.841 ± 26%     4.918 ± 26%       ~ (p=0.393 n=10)     4.846 ± 27%        ~ (p=0.684 n=10)     4.781 ± 29%        ~ (p=0.796 n=10)
EncodeUtf16/Big5/web-16                4.951 ± 24%     4.938 ± 23%       ~ (p=0.853 n=10)     5.269 ± 18%        ~ (p=0.515 n=10)     4.939 ± 25%        ~ (p=0.796 n=10)
EncodeUtf16/Big5/subtitles-256         1.417 ± 13%     1.568 ± 19%       ~ (p=0.424 n=10)     1.350 ± 21%        ~ (p=0.853 n=10)     1.401 ± 18%        ~ (p=0.739 n=10)
EncodeUtf16/Big5/ascii-256             28.43 ± 20%     30.89 ± 15%       ~ (p=0.853 n=10)     27.13 ± 23%        ~ (p=0.684 n=10)     33.46 ± 16%  +17.70% (p=0.029 n=10)
EncodeUtf16/Big5/csv-256               1.229 ± 14%     1.234 ±  7%       ~ (p=0.739 n=10)     1.245 ±  4%        ~ (p=0.853 n=10)     1.261 ± 25%        ~ (p=0.218 n=10)
EncodeUtf16/Big5/invalid-256          511.5m ±  8%    525.9m ±  5%       ~ (p=0.353 n=10)    532.8m ±  4%        ~ (p=0.393 n=10)    523.0m ±  5%        ~ (p=0.912 n=10)
EncodeUtf16/Big5/mail-256              2.937 ±  5%     2.941 ±  8%       ~ (p=0.986 n=10)     2.954 ±  4%        ~ (p=0.796 n=10)     2.986 ±  4%        ~ (p=0.436 n=10)
EncodeUtf16/Big5/mixed-256            485.9m ±  5%    492.8m ±  6%       ~ (p=0.529 n=10)    487.9m ±  3%        ~ (p=0.912 n=10)    481.5m ±  4%        ~ (p=0.393 n=10)
EncodeUtf16/Big5/nonascii-256         781.2m ±  5%    785.0m ±  5%       ~ (p=0.755 n=10)    774.2m ±  4%        ~ (p=0.739 n=10)    787.4m ±  4%        ~ (p=0.987 n=10)
EncodeUtf16/Big5/web-256               3.255 ± 24%     3.202 ± 27%       ~ (p=0.971 n=10)     3.315 ± 19%        ~ (p=0.579 n=10)     3.342 ± 21%        ~ (p=0.315 n=10)
EncodeUtf16/Big5/csv-4096              1.004 ± 27%     1.004 ± 26%       ~ (p=0.529 n=10)     1.032 ± 24%        ~ (p=0.971 n=10)     1.006 ± 16%        ~ (p=0.853 n=10)
EncodeUtf16/Big5/ascii-4096            41.80 ± 26%     42.62 ± 19%       ~ (p=0.353 n=10)     42.29 ± 25%        ~ (p=0.436 n=10)     42.69 ± 28%   +2.12% (p=0.043 n=10)
EncodeUtf16/Big5/invalid-4096         526.7m ± 22%    544.6m ± 23%       ~ (p=0.393 n=10)    531.2m ± 26%        ~ (p=0.739 n=10)    533.1m ± 25%        ~ (p=0.739 n=10)
EncodeUtf16/Big5/mail-4096             1.520 ± 19%     1.522 ± 24%       ~ (p=0.725 n=10)     1.519 ±  1%        ~ (p=0.853 n=10)     1.525 ±  3%        ~ (p=0.971 n=10)
EncodeUtf16/Big5/mixed-4096           467.0m ±  4%    471.2m ±  3%       ~ (p=0.529 n=10)    477.4m ±  4%        ~ (p=0.280 n=10)    474.5m ±  3%        ~ (p=0.353 n=10)
EncodeUtf16/Big5/nonascii-4096        799.8m ± 17%    785.5m ± 23%       ~ (p=0.971 n=10)    830.1m ± 13%        ~ (p=0.218 n=10)    807.5m ±  8%        ~ (p=0.542 n=10)
EncodeUtf16/Big5/subtitles-4096        1.155 ±  9%     1.192 ± 22%       ~ (p=0.342 n=10)     1.167 ±  4%        ~ (p=1.000 n=10)     1.167 ± 20%        ~ (p=0.670 n=10)
EncodeUtf16/Big5/web-4096              1.030 ± 15%     1.013 ±  6%       ~ (p=0.699 n=10)     1.011 ±  7%        ~ (p=0.684 n=10)     1.012 ±  7%        ~ (p=0.813 n=10)
EncodeUtf16/Big5/csv-65536            986.6m ±  6%    985.0m ±  6%       ~ (p=0.853 n=10)    987.2m ± 20%        ~ (p=0.971 n=10)    990.2m ± 17%        ~ (p=0.869 n=10)
EncodeUtf16/Big5/subtitles-65536       1.264 ± 21%     1.351 ± 16%       ~ (p=0.739 n=10)     1.261 ± 10%        ~ (p=0.912 n=10)     1.222 ± 21%        ~ (p=0.912 n=10)
EncodeUtf16/Big5/web-65536           1016.2m ± 14%    995.5m ± 13%       ~ (p=0.912 n=10)   1066.5m ± 18%        ~ (p=0.853 n=10)   1097.7m ± 22%        ~ (p=0.853 n=10)
EncodeUtf16/Big5/ascii-65536           45.03 ± 23%     45.99 ± 22%       ~ (p=0.631 n=10)     43.30 ± 29%        ~ (p=0.912 n=10)     43.62 ± 29%        ~ (p=0.853 n=10)
EncodeUtf16/Big5/invalid-65536        270.9m ± 23%    271.4m ± 21%       ~ (p=0.796 n=10)    273.4m ± 20%        ~ (p=0.971 n=10)    277.8m ± 21%        ~ (p=0.529 n=10)
EncodeUtf16/Big5/mail-65536            1.466 ± 22%     1.410 ± 18%       ~ (p=0.436 n=10)     1.440 ± 16%        ~ (p=0.796 n=10)     1.441 ± 24%        ~ (p=0.853 n=10)
EncodeUtf16/Big5/mixed-65536          474.0m ± 19%    492.9m ± 14%       ~ (p=0.542 n=10)    487.9m ± 15%        ~ (p=0.796 n=10)    476.8m ± 16%        ~ (p=0.796 n=10)
EncodeUtf16/Big5/nonascii-65536       795.4m ± 21%    791.6m ± 28%       ~ (p=0.986 n=10)    795.8m ± 15%        ~ (p=1.000 n=10)    795.4m ±  4%        ~ (p=0.796 n=10)
DecodeUtf8/EUC-KR/ascii-16             3.395 ± 12%     3.079 ± 25%       ~ (p=0.393 n=10)     3.011 ± 27%        ~ (p=0.165 n=10)     2.876 ± 29%  -15.30% (p=0.029 n=10)
DecodeUtf8/EUC-KR/csv-16               3.043 ±  6%     3.079 ± 23%       ~ (p=0.684 n=10)     2.923 ±  9%        ~ (p=0.436 n=10)     2.967 ±  5%        ~ (p=0.247 n=10)
DecodeUtf8/EUC-KR/invalid-16          453.4m ±  9%    455.9m ± 13%       ~ (p=0.811 n=10)    473.6m ±  6%   +4.47% (p=0.017 n=10)    545.2m ±  5%  +20.26% (p=0.000 n=10)
DecodeUtf8/EUC-KR/mail-16              2.998 ±  9%     3.006 ±  5%       ~ (p=0.404 n=10)     3.038 ±  6%        ~ (p=0.393 n=10)     2.945 ±  3%        ~ (p=0.481 n=10)
DecodeUtf8/EUC-KR/mixed-16            690.1m ±  6%    684.1m ±  7%       ~ (p=0.684 n=10)    786.9m ± 16%  +14.04% (p=0.000 n=10)    739.8m ± 12%        ~ (p=0.052 n=10)
DecodeUtf8/EUC-KR/nonascii-16         756.3m ±  6%    749.3m ±  8%       ~ (p=0.684 n=10)    745.3m ±  8%        ~ (p=0.436 n=10)    733.4m ±  8%        ~ (p=0.280 n=10)
DecodeUtf8/EUC-KR/subtitles-16         3.000 ± 21%     2.974 ±  3%       ~ (p=0.971 n=10)     2.989 ±  4%        ~ (p=0.684 n=10)     2.938 ±  6%        ~ (p=0.579 n=10)
DecodeUtf8/EUC-KR/web-16               2.988 ± 15%     3.018 ±  5%       ~ (p=0.971 n=10)     2.897 ±  9%        ~ (p=0.280 n=10)     2.866 ±  5%   -4.08% (p=0.019 n=10)
DecodeUtf8/EUC-KR/csv-256              1.122 ± 27%     1.116 ±  6%       ~ (p=0.739 n=10)     1.127 ±  5%        ~ (p=0.796 n=10)     1.087 ± 25%        ~ (p=0.481 n=10)
DecodeUtf8/EUC-KR/ascii-256            17.97 ±  7%     17.95 ±  7%       ~ (p=0.971 n=10)     16.90 ±  7%   -5.95% (p=0.029 n=10)     17.74 ±  4%        ~ (p=0.684 n=10)
DecodeUtf8/EUC-KR/invalid-256         341.8m ±  5%    349.7m ± 22%       ~ (p=0.393 n=10)    349.6m ± 16%        ~ (p=0.699 n=10)    557.8m ±  5%  +63.22% (p=0.000 n=10)
DecodeUtf8/EUC-KR/mail-256             2.065 ± 13%     2.108 ± 16%       ~ (p=0.684 n=10)     2.072 ± 15%        ~ (p=0.529 n=10)     1.999 ± 25%        ~ (p=0.912 n=10)
DecodeUtf8/EUC-KR/mixed-256           531.8m ± 20%    546.5m ± 19%       ~ (p=0.912 n=10)    576.1m ± 13%        ~ (p=0.393 n=10)    507.5m ± 24%        ~ (p=0.190 n=10)
DecodeUtf8/EUC-KR/nonascii-256        919.4m ± 42%    917.0m ± 27%       ~ (p=0.481 n=10)    927.4m ± 26%        ~ (p=0.529 n=10)    935.3m ± 22%        ~ (p=0.739 n=10)
DecodeUtf8/EUC-KR/subtitles-256        1.086 ± 27%     1.080 ± 19%       ~ (p=0.684 n=10)     1.073 ± 28%        ~ (p=1.000 n=10)     1.050 ± 21%        ~ (p=0.631 n=10)
DecodeUtf8/EUC-KR/web-256              2.543 ± 23%     2.523 ± 14%       ~ (p=0.912 n=10)     2.568 ± 13%        ~ (p=0.971 n=10)     2.411 ± 15%        ~ (p=0.247 n=10)
DecodeUtf8/EUC-KR/subtitles-4096       1.060 ± 25%     1.095 ± 18%       ~ (p=0.739 n=10)     1.155 ± 15%        ~ (p=0.393 n=10)     1.097 ± 15%        ~ (p=0.579 n=10)
DecodeUtf8/EUC-KR/ascii-4096           22.86 ± 10%     23.78 ± 22%       ~ (p=0.436 n=10)     23.65 ± 22%        ~ (p=0.684 n=10)     22.71 ± 27%        ~ (p=1.000 n=10)
DecodeUtf8/EUC-KR/csv-4096            913.6m ± 18%    936.1m ± 19%  +2.47% (p=0.043 n=10)    920.1m ± 17%        ~ (p=1.000 n=10)    872.8m ± 25%        ~ (p=0.118 n=10)
DecodeUtf8/EUC-KR/invalid-4096        322.4m ± 22%    317.9m ± 25%       ~ (p=0.870 n=10)    314.1m ± 25%        ~ (p=0.593 n=10)    521.8m ± 26%  +61.85% (p=0.000 n=10)
DecodeUtf8/EUC-KR/mail-4096            1.163 ± 21%     1.151 ± 19%       ~ (p=0.684 n=10)     1.202 ± 21%        ~ (p=0.529 n=10)     1.091 ± 27%        ~ (p=0.075 n=10)
DecodeUtf8/EUC-KR/mixed-4096          531.1m ± 20%    529.4m ± 18%       ~ (p=0.684 n=10)    530.0m ± 22%        ~ (p=0.971 n=10)    504.2m ± 21%        ~ (p=0.143 n=10)
DecodeUtf8/EUC-KR/nonascii-4096        1.021 ± 20%     1.025 ± 20%       ~ (p=0.912 n=10)     1.088 ± 12%        ~ (p=0.796 n=10)     1.003 ± 20%        ~ (p=0.393 n=10)
DecodeUtf8/EUC-KR/web-4096             1.192 ±  6%     1.184 ± 24%       ~ (p=0.853 n=10)     1.157 ± 28%        ~ (p=0.644 n=10)     1.119 ± 26%        ~ (p=0.165 n=10)
DecodeUtf8/EUC-KR/ascii-65536          25.76 ± 20%     26.27 ± 17%       ~ (p=0.912 n=10)     25.75 ±  7%        ~ (p=0.684 n=10)     25.29 ±  9%        ~ (p=0.353 n=10)
DecodeUtf8/EUC-KR/csv-65536           799.9m ± 25%    822.8m ± 24%       ~ (p=0.218 n=10)    781.1m ± 28%        ~ (p=0.481 n=10)    773.5m ± 26%        ~ (p=0.105 n=10)
DecodeUtf8/EUC-KR/invalid-65536       197.0m ± 25%    199.1m ± 25%       ~ (p=0.362 n=10)    190.5m ± 29%        ~ (p=0.494 n=10)    230.2m ± 25%        ~ (p=0.105 n=10)
DecodeUtf8/EUC-KR/mail-65536          661.6m ± 23%    651.7m ± 12%       ~ (p=0.853 n=10)    644.5m ± 23%        ~ (p=0.218 n=10)    657.6m ± 21%        ~ (p=0.631 n=10)
DecodeUtf8/EUC-KR/mixed-65536         499.6m ± 18%    496.1m ± 26%       ~ (p=0.754 n=10)    501.5m ± 26%        ~ (p=0.529 n=10)    479.8m ± 28%        ~ (p=0.218 n=10)
DecodeUtf8/EUC-KR/nonascii-65536      949.4m ± 26%    939.4m ± 30%       ~ (p=0.306 n=10)    949.9m ± 28%        ~ (p=0.971 n=10)    926.2m ±  8%   -2.43% (p=0.035 n=10)
DecodeUtf8/EUC-KR/subtitles-65536     610.4m ±  9%    614.7m ± 17%       ~ (p=0.447 n=10)    610.9m ± 25%        ~ (p=0.481 n=10)    630.6m ± 22%        ~ (p=0.075 n=10)
DecodeUtf8/EUC-KR/web-65536           673.4m ±  4%    698.5m ± 15%       ~ (p=0.436 n=10)    695.3m ± 20%        ~ (p=0.218 n=10)    697.4m ±  5%        ~ (p=0.256 n=10)
DecodeUtf16/EUC-KR/ascii-16            2.748 ± 19%     2.694 ± 19%       ~ (p=0.739 n=10)     2.689 ± 20%        ~ (p=0.315 n=10)     2.722 ± 20%        ~ (p=0.631 n=10)
DecodeUtf16/EUC-KR/csv-16              2.558 ± 25%     2.571 ± 25%       ~ (p=0.988 n=10)     2.590 ± 23%        ~ (p=0.971 n=10)     2.644 ± 22%        ~ (p=0.353 n=10)
DecodeUtf16/EUC-KR/invalid-16         489.6m ± 23%    494.3m ± 20%       ~ (p=1.000 n=10)    508.2m ± 18%        ~ (p=0.912 n=10)    628.3m ± 17%  +28.33% (p=0.001 n=10)
DecodeUtf16/EUC-KR/mail-16             2.579 ±  5%     2.567 ±  6%       ~ (p=0.811 n=10)     2.584 ±  7%        ~ (p=0.971 n=10)     2.593 ±  7%        ~ (p=0.853 n=10)
DecodeUtf16/EUC-KR/mixed-16           818.9m ± 28%    813.9m ±  7%       ~ (p=0.971 n=10)    871.8m ±  5%        ~ (p=0.143 n=10)    821.1m ± 14%        ~ (p=0.869 n=10)
DecodeUtf16/EUC-KR/nonascii-16        960.8m ± 22%    952.8m ± 16%       ~ (p=0.529 n=10)    921.0m ± 23%        ~ (p=0.089 n=10)    957.5m ± 26%        ~ (p=0.739 n=10)
DecodeUtf16/EUC-KR/subtitles-16        2.669 ± 18%     2.659 ± 21%       ~ (p=0.971 n=10)     2.698 ±  6%        ~ (p=0.796 n=10)     2.716 ± 14%        ~ (p=0.529 n=10)
DecodeUtf16/EUC-KR/web-16              2.620 ± 24%     2.578 ± 25%       ~ (p=0.684 n=10)     2.614 ± 17%        ~ (p=0.579 n=10)     2.619 ± 21%        ~ (p=0.631 n=10)
DecodeUtf16/EUC-KR/csv-256             1.411 ± 22%     1.389 ± 24%       ~ (p=0.853 n=10)     1.382 ± 24%        ~ (p=0.529 n=10)     1.436 ± 22%        ~ (p=0.579 n=10)
DecodeUtf16/EUC-KR/ascii-256           17.74 ± 26%     17.46 ± 26%       ~ (p=0.436 n=10)     15.43 ± 24%  -13.02% (p=0.005 n=10)     16.81 ± 29%        ~ (p=0.075 n=10)
DecodeUtf16/EUC-KR/invalid-256        342.7m ±  4%    343.8m ±  3%       ~ (p=0.353 n=10)    344.2m ±  5%        ~ (p=0.149 n=10)    561.1m ±  7%  +63.74% (p=0.000 n=10)
DecodeUtf16/EUC-KR/mail-256            1.963 ±  5%     1.998 ±  4%       ~ (p=0.063 n=10)     1.989 ±  5%        ~ (p=0.052 n=10)     2.471 ±  7%  +25.88% (p=0.000 n=10)
DecodeUtf16/EUC-KR/mixed-256          537.1m ±  4%    534.3m ± 25%       ~ (p=0.631 n=10)    530.6m ± 25%        ~ (p=0.853 n=10)    586.3m ± 15%        ~ (p=0.218 n=10)
DecodeUtf16/EUC-KR/nonascii-256        1.304 ± 23%     1.283 ± 25%       ~ (p=0.853 n=10)     1.297 ± 23%        ~ (p=0.684 n=10)     1.296 ± 23%        ~ (p=0.739 n=10)
DecodeUtf16/EUC-KR/subtitles-256       1.403 ± 21%     1.402 ± 22%       ~ (p=0.853 n=10)     1.203 ± 22%  -14.28% (p=0.028 n=10)     1.423 ± 23%        ~ (p=0.579 n=10)
DecodeUtf16/EUC-KR/web-256             2.721 ± 19%     2.722 ± 21%       ~ (p=0.971 n=10)     2.687 ± 22%        ~ (p=1.000 n=10)     3.101 ± 21%        ~ (p=0.075 n=10)
DecodeUtf16/EUC-KR/subtitles-4096      1.257 ± 23%     1.239 ± 24%       ~ (p=0.853 n=10)     1.194 ± 23%        ~ (p=0.315 n=10)     1.263 ± 25%        ~ (p=0.353 n=10)
DecodeUtf16/EUC-KR/ascii-4096          24.03 ± 21%     23.80 ± 22%       ~ (p=0.684 n=10)     22.91 ± 25%        ~ (p=0.190 n=10)     23.85 ± 16%        ~ (p=0.853 n=10)
DecodeUtf16/EUC-KR/csv-4096            1.094 ±  6%     1.087 ±  5%       ~ (p=0.684 n=10)     1.047 ±  8%        ~ (p=0.063 n=10)     1.115 ±  6%        ~ (p=0.247 n=10)
DecodeUtf16/EUC-KR/invalid-4096       318.7m ± 25%    323.9m ± 22%       ~ (p=0.699 n=10)    320.2m ±  6%        ~ (p=0.971 n=10)    540.1m ±  9%  +69.47% (p=0.000 n=10)
DecodeUtf16/EUC-KR/mail-4096           1.373 ± 23%     1.347 ± 24%       ~ (p=0.684 n=10)     1.270 ±  9%   -7.52% (p=0.009 n=10)     1.394 ±  8%        ~ (p=0.631 n=10)
DecodeUtf16/EUC-KR/mixed-4096         536.4m ±  6%    535.2m ±  7%       ~ (p=0.853 n=10)    530.6m ±  8%        ~ (p=0.853 n=10)    559.7m ± 10%        ~ (p=0.393 n=10)
DecodeUtf16/EUC-KR/nonascii-4096       1.408 ± 22%     1.413 ± 16%       ~ (p=0.912 n=10)     1.424 ± 11%        ~ (p=0.971 n=10)     1.406 ± 19%        ~ (p=1.000 n=10)
DecodeUtf16/EUC-KR/web-4096            1.375 ± 25%     1.390 ± 23%       ~ (p=0.796 n=10)     1.342 ± 25%        ~ (p=0.393 n=10)     1.424 ± 13%        ~ (p=0.393 n=10)
DecodeUtf16/EUC-KR/ascii-65536         23.21 ± 11%     23.33 ± 13%       ~ (p=0.853 n=10)     23.24 ± 22%        ~ (p=0.912 n=10)     23.07 ± 27%        ~ (p=0.971 n=10)
DecodeUtf16/EUC-KR/csv-65536           1.070 ±  4%     1.089 ±  9%       ~ (p=0.280 n=10)     1.033 ± 12%        ~ (p=0.123 n=10)     1.116 ±  8%   +4.31% (p=0.029 n=10)
DecodeUtf16/EUC-KR/invalid-65536      190.1m ±  1%    193.2m ± 22%       ~ (p=0.079 n=10)    187.6m ± 26%        ~ (p=0.362 n=10)    224.2m ±  4%  +17.88% (p=0.000 n=10)
DecodeUtf16/EUC-KR/mail-65536         682.4m ± 27%    691.0m ± 27%       ~ (p=0.382 n=10)    655.5m ± 29%        ~ (p=0.063 n=10)    672.6m ± 23%        ~ (p=0.143 n=10)
DecodeUtf16/EUC-KR/mixed-65536        630.3m ± 18%    628.4m ± 17%       ~ (p=0.739 n=10)    587.9m ± 14%        ~ (p=0.739 n=10)    528.2m ± 25%        ~ (p=0.796 n=10)
DecodeUtf16/EUC-KR/nonascii-65536      1.391 ± 16%     1.397 ± 21%       ~ (p=0.739 n=10)     1.396 ± 25%        ~ (p=0.579 n=10)     1.372 ± 25%        ~ (p=0.838 n=10)
DecodeUtf16/EUC-KR/subtitles-65536    644.4m ± 25%    657.1m ± 21%       ~ (p=0.928 n=10)    633.4m ± 22%        ~ (p=0.123 n=10)    629.9m ± 27%        ~ (p=0.123 n=10)
DecodeUtf16/EUC-KR/web-65536          697.3m ± 22%    743.2m ± 17%       ~ (p=0.353 n=10)    725.8m ±  7%        ~ (p=0.165 n=10)    693.2m ±  5%        ~ (p=0.218 n=10)
EncodeUtf8/EUC-KR/ascii-16             2.618 ± 20%     2.550 ±  7%       ~ (p=0.481 n=10)     2.660 ± 20%        ~ (p=0.912 n=10)     2.504 ± 23%        ~ (p=0.123 n=10)
EncodeUtf8/EUC-KR/csv-16               2.537 ±  5%     2.501 ± 20%       ~ (p=0.247 n=10)     2.634 ± 17%        ~ (p=0.075 n=10)     2.503 ± 11%        ~ (p=0.218 n=10)
EncodeUtf8/EUC-KR/invalid-16          549.5m ±  4%    554.9m ±  2%       ~ (p=0.631 n=10)    553.1m ±  4%        ~ (p=0.542 n=10)    572.2m ± 18%        ~ (p=0.190 n=10)
EncodeUtf8/EUC-KR/mail-16              2.552 ±  7%     2.561 ±  6%       ~ (p=0.853 n=10)     2.619 ±  7%        ~ (p=0.393 n=10)     2.469 ±  8%        ~ (p=0.143 n=10)
EncodeUtf8/EUC-KR/mixed-16            589.9m ±  5%    593.3m ±  8%       ~ (p=0.579 n=10)    586.8m ± 27%        ~ (p=0.853 n=10)    596.9m ± 22%        ~ (p=0.315 n=10)
EncodeUtf8/EUC-KR/nonascii-16         605.4m ± 28%    600.4m ± 29%       ~ (p=0.754 n=10)    595.1m ± 27%        ~ (p=0.529 n=10)    616.6m ± 28%        ~ (p=0.739 n=10)
EncodeUtf8/EUC-KR/subtitles-16         2.563 ± 25%     2.558 ± 27%       ~ (p=0.955 n=10)     2.638 ± 28%        ~ (p=0.190 n=10)     2.487 ± 27%        ~ (p=0.315 n=10)
EncodeUtf8/EUC-KR/web-16               2.629 ± 24%     2.509 ±  7%  -4.58% (p=0.029 n=10)     2.635 ±  3%        ~ (p=0.912 n=10)     2.487 ±  5%   -5.42% (p=0.009 n=10)
EncodeUtf8/EUC-KR/csv-256             819.5m ±  5%    816.5m ±  8%       ~ (p=0.853 n=10)    809.8m ±  6%        ~ (p=0.280 n=10)    818.7m ±  7%        ~ (p=0.971 n=10)
EncodeUtf8/EUC-KR/ascii-256            17.12 ±  6%     17.19 ±  3%       ~ (p=0.436 n=10)     17.69 ±  4%   +3.30% (p=0.019 n=10)     17.08 ± 22%        ~ (p=0.796 n=10)
EncodeUtf8/EUC-KR/invalid-256         532.0m ±  7%    541.8m ± 20%       ~ (p=0.631 n=10)    527.9m ± 14%        ~ (p=0.739 n=10)    523.6m ±  8%        ~ (p=0.739 n=10)
EncodeUtf8/EUC-KR/mail-256             1.426 ±  7%     1.413 ± 17%       ~ (p=0.436 n=10)     1.414 ±  9%        ~ (p=0.218 n=10)     1.419 ±  7%        ~ (p=0.631 n=10)
EncodeUtf8/EUC-KR/mixed-256           456.2m ± 14%    455.6m ± 13%       ~ (p=0.912 n=10)    454.4m ± 11%        ~ (p=0.579 n=10)    458.2m ±  9%        ~ (p=1.000 n=10)
EncodeUtf8/EUC-KR/nonascii-256        553.2m ±  6%    553.4m ±  6%       ~ (p=1.000 n=10)    532.7m ±  8%        ~ (p=0.280 n=10)    542.3m ±  9%        ~ (p=0.579 n=10)
EncodeUtf8/EUC-KR/subtitles-256       799.2m ± 10%    795.7m ± 11%       ~ (p=0.912 n=10)    782.8m ± 14%        ~ (p=0.280 n=10)    800.9m ± 12%        ~ (p=1.000 n=10)
EncodeUtf8/EUC-KR/web-256              1.726 ± 23%     1.829 ± 16%       ~ (p=0.796 n=10)     1.678 ± 22%        ~ (p=0.280 n=10)     1.747 ± 23%        ~ (p=0.796 n=10)
EncodeUtf8/EUC-KR/subtitles-4096      852.3m ± 12%    860.7m ± 15%       ~ (p=0.218 n=10)    750.0m ± 26%        ~ (p=0.210 n=10)    806.5m ± 18%        ~ (p=0.853 n=10)
EncodeUtf8/EUC-KR/ascii-4096           24.41 ± 20%     23.99 ± 22%       ~ (p=1.000 n=10)     24.56 ± 21%        ~ (p=0.631 n=10)     23.87 ± 22%        ~ (p=0.853 n=10)
EncodeUtf8/EUC-KR/csv-4096            660.6m ± 22%    672.0m ± 25%       ~ (p=0.393 n=10)    672.5m ± 26%        ~ (p=0.684 n=10)    650.9m ±  4%        ~ (p=0.739 n=10)
EncodeUtf8/EUC-KR/invalid-4096        475.7m ± 18%    478.0m ± 23%       ~ (p=0.684 n=10)    449.5m ± 27%        ~ (p=0.579 n=10)    454.1m ± 24%        ~ (p=0.529 n=10)
EncodeUtf8/EUC-KR/mail-4096           812.9m ± 27%    836.6m ± 25%       ~ (p=0.149 n=10)    938.0m ± 14%        ~ (p=0.143 n=10)    829.9m ± 27%        ~ (p=0.529 n=10)
EncodeUtf8/EUC-KR/mixed-4096          524.3m ± 18%    480.7m ± 29%       ~ (p=0.542 n=10)    470.4m ± 30%        ~ (p=0.143 n=10)    483.7m ± 29%        ~ (p=0.579 n=10)
EncodeUtf8/EUC-KR/nonascii-4096       554.4m ±  5%    542.4m ±  7%       ~ (p=1.000 n=10)    581.9m ± 24%        ~ (p=0.089 n=10)    552.8m ± 16%        ~ (p=0.436 n=10)
EncodeUtf8/EUC-KR/web-4096            860.2m ± 23%    853.4m ± 25%       ~ (p=0.481 n=10)    855.6m ± 21%        ~ (p=0.853 n=10)    838.9m ± 17%        ~ (p=0.529 n=10)
EncodeUtf8/EUC-KR/ascii-65536          25.32 ± 28%     24.97 ± 11%       ~ (p=0.579 n=10)     25.47 ±  9%        ~ (p=0.739 n=10)     25.43 ± 24%        ~ (p=0.971 n=10)
EncodeUtf8/EUC-KR/csv-65536           548.9m ± 26%    557.5m ± 26%       ~ (p=0.912 n=10)    537.1m ± 24%        ~ (p=0.436 n=10)    536.7m ± 27%        ~ (p=0.739 n=10)
EncodeUtf8/EUC-KR/invalid-65536       255.0m ± 18%    270.3m ± 13%       ~ (p=0.481 n=10)    240.9m ± 25%        ~ (p=0.363 n=10)    237.9m ± 26%        ~ (p=0.315 n=10)
EncodeUtf8/EUC-KR/mail-65536          508.2m ± 27%    546.1m ± 19%       ~ (p=0.481 n=10)    503.2m ± 26%        ~ (p=0.382 n=10)    516.2m ± 24%        ~ (p=0.592 n=10)
EncodeUtf8/EUC-KR/mixed-65536         444.6m ± 28%    443.3m ± 28%       ~ (p=0.853 n=10)    436.6m ± 28%        ~ (p=0.165 n=10)    440.6m ± 27%        ~ (p=0.289 n=10)
EncodeUtf8/EUC-KR/nonascii-65536      495.9m ± 26%    501.0m ± 23%       ~ (p=0.424 n=10)    481.7m ±  7%        ~ (p=0.183 n=10)    497.1m ± 11%        ~ (p=0.617 n=10)
EncodeUtf8/EUC-KR/subtitles-65536     491.6m ± 19%    493.9m ± 23%       ~ (p=0.813 n=10)    476.3m ± 19%        ~ (p=0.247 n=10)    492.0m ±  8%        ~ (p=0.853 n=10)
EncodeUtf8/EUC-KR/web-65536           521.0m ± 19%    523.8m ± 26%       ~ (p=0.796 n=10)    506.1m ± 24%        ~ (p=0.353 n=10)    530.3m ± 17%        ~ (p=0.853 n=10)
EncodeUtf16/EUC-KR/ascii-16            4.948 ± 24%     4.963 ± 22%       ~ (p=0.971 n=10)     4.971 ± 16%        ~ (p=0.739 n=10)     4.893 ± 16%        ~ (p=0.247 n=10)
EncodeUtf16/EUC-KR/csv-16              4.917 ± 26%     5.062 ± 22%       ~ (p=0.853 n=10)     4.937 ±  6%        ~ (p=0.631 n=10)     4.866 ± 26%        ~ (p=0.436 n=10)
EncodeUtf16/EUC-KR/invalid-16         837.5m ± 23%    842.9m ±  9%       ~ (p=0.853 n=10)    835.0m ± 19%        ~ (p=0.912 n=10)    799.2m ± 25%        ~ (p=0.529 n=10)
EncodeUtf16/EUC-KR/mail-16             5.023 ± 24%     5.038 ± 24%       ~ (p=0.912 n=10)     5.013 ± 25%        ~ (p=0.739 n=10)     5.042 ± 22%        ~ (p=0.853 n=10)
EncodeUtf16/EUC-KR/mixed-16            1.189 ± 23%     1.211 ± 22%       ~ (p=0.529 n=10)     1.195 ± 24%        ~ (p=0.684 n=10)     1.096 ± 20%        ~ (p=0.469 n=10)
EncodeUtf16/EUC-KR/nonascii-16        777.4m ± 24%    775.5m ± 22%       ~ (p=0.756 n=10)    787.0m ± 20%        ~ (p=0.739 n=10)    535.3m ± 23%  -31.15% (p=0.000 n=10)
EncodeUtf16/EUC-KR/subtitles-16        5.080 ± 22%     5.178 ± 20%       ~ (p=0.739 n=10)     4.885 ± 28%        ~ (p=0.739 n=10)     4.906 ± 23%        ~ (p=0.315 n=10)
EncodeUtf16/EUC-KR/web-16              4.999 ± 24%     5.652 ± 15%       ~ (p=0.912 n=10)     5.003 ± 24%        ~ (p=0.739 n=10)     5.463 ± 13%        ~ (p=0.529 n=10)
EncodeUtf16/EUC-KR/csv-256             1.351 ± 25%     1.361 ± 24%       ~ (p=0.853 n=10)     1.357 ± 24%        ~ (p=0.971 n=10)     1.358 ± 24%        ~ (p=0.853 n=10)
EncodeUtf16/EUC-KR/ascii-256           31.45 ± 25%     31.96 ± 23%       ~ (p=0.739 n=10)     31.73 ± 20%        ~ (p=0.971 n=10)     26.57 ± 26%  -15.52% (p=0.005 n=10)
EncodeUtf16/EUC-KR/invalid-256        682.6m ± 27%    701.2m ± 25%       ~ (p=0.393 n=10)    687.5m ± 28%        ~ (p=0.631 n=10)    690.5m ± 26%        ~ (p=0.684 n=10)
EncodeUtf16/EUC-KR/mail-256            3.008 ± 21%     3.008 ± 21%       ~ (p=0.971 n=10)     3.018 ± 21%        ~ (p=0.971 n=10)     2.929 ± 19%        ~ (p=0.280 n=10)
EncodeUtf16/EUC-KR/mixed-256          582.9m ± 13%    581.9m ± 11%       ~ (p=0.781 n=10)    572.6m ± 11%        ~ (p=0.896 n=10)    526.1m ± 18%        ~ (p=0.101 n=10)
EncodeUtf16/EUC-KR/nonascii-256      1000.2m ± 17%    918.5m ± 20%       ~ (p=0.739 n=10)    920.7m ± 20%        ~ (p=0.912 n=10)    981.0m ± 14%        ~ (p=0.393 n=10)
EncodeUtf16/EUC-KR/subtitles-256       1.387 ± 17%     1.381 ± 17%       ~ (p=0.684 n=10)     1.495 ± 15%        ~ (p=1.000 n=10)     1.358 ± 20%        ~ (p=0.853 n=10)
EncodeUtf16/EUC-KR/web-256             3.606 ± 19%     3.677 ± 15%       ~ (p=0.853 n=10)     3.584 ± 15%        ~ (p=0.971 n=10)     3.562 ± 17%        ~ (p=0.739 n=10)
EncodeUtf16/EUC-KR/subtitles-4096      1.167 ± 23%     1.215 ± 19%       ~ (p=0.631 n=10)     1.223 ± 21%        ~ (p=0.165 n=10)     1.201 ± 19%        ~ (p=0.739 n=10)
EncodeUtf16/EUC-KR/ascii-4096          45.88 ± 19%     46.57 ± 17%       ~ (p=1.000 n=10)     45.43 ± 19%        ~ (p=0.796 n=10)     42.43 ± 26%        ~ (p=0.165 n=10)
EncodeUtf16/EUC-KR/csv-4096          1010.1m ± 17%   1002.8m ± 21%       ~ (p=0.869 n=10)   1010.7m ± 22%        ~ (p=0.631 n=10)    959.9m ± 23%        ~ (p=0.481 n=10)
EncodeUtf16/EUC-KR/invalid-4096       567.2m ± 20%    588.5m ± 25%       ~ (p=0.436 n=10)    557.7m ±  6%        ~ (p=0.436 n=10)    563.1m ±  7%        ~ (p=0.579 n=10)
EncodeUtf16/EUC-KR/mail-4096           1.282 ±  4%     1.317 ± 23%       ~ (p=0.105 n=10)     1.320 ± 24%        ~ (p=0.218 n=10)     1.248 ± 21%        ~ (p=0.393 n=10)
EncodeUtf16/EUC-KR/mixed-4096         480.9m ±  7%    484.1m ±  8%       ~ (p=0.853 n=10)    503.7m ± 22%        ~ (p=0.591 n=10)    497.7m ± 22%        ~ (p=0.436 n=10)
EncodeUtf16/EUC-KR/nonascii-4096      947.5m ± 10%    961.8m ± 19%       ~ (p=0.481 n=10)    980.9m ± 17%        ~ (p=0.315 n=10)    978.2m ± 17%        ~ (p=0.280 n=10)
EncodeUtf16/EUC-KR/web-4096            1.427 ± 17%     1.517 ± 12%       ~ (p=0.315 n=10)     1.518 ± 11%        ~ (p=0.481 n=10)     1.393 ± 17%        ~ (p=0.579 n=10)
EncodeUtf16/EUC-KR/ascii-65536         43.13 ± 21%     43.59 ± 28%       ~ (p=0.481 n=10)     43.46 ± 23%        ~ (p=0.971 n=10)     42.62 ± 18%        ~ (p=0.684 n=10)
EncodeUtf16/EUC-KR/csv-65536          850.7m ± 21%    853.4m ± 24%       ~ (p=0.631 n=10)    862.3m ± 20%        ~ (p=0.971 n=10)    823.8m ±  9%        ~ (p=0.280 n=10)
EncodeUtf16/EUC-KR/invalid-65536      278.8m ±  6%    284.6m ± 23%       ~ (p=0.393 n=10)    286.4m ± 23%        ~ (p=0.631 n=10)    276.9m ± 23%        ~ (p=0.912 n=10)
EncodeUtf16/EUC-KR/mail-65536         799.0m ± 23%    815.6m ± 19%       ~ (p=1.000 n=10)    816.8m ±  8%        ~ (p=0.912 n=10)    815.8m ±  4%        ~ (p=0.853 n=10)
EncodeUtf16/EUC-KR/mixed-65536        479.7m ±  5%    483.1m ±  6%       ~ (p=0.912 n=10)    483.1m ± 22%        ~ (p=0.739 n=10)    482.1m ± 25%        ~ (p=0.529 n=10)
EncodeUtf16/EUC-KR/nonascii-65536     912.6m ± 24%    902.5m ± 26%       ~ (p=0.955 n=10)    894.5m ± 19%        ~ (p=0.579 n=10)    885.3m ±  6%        ~ (p=0.315 n=10)
EncodeUtf16/EUC-KR/subtitles-65536    748.0m ±  5%    753.0m ±  6%       ~ (p=0.159 n=10)    758.5m ±  6%        ~ (p=0.382 n=10)    771.1m ±  5%   +3.09% (p=0.022 n=10)
EncodeUtf16/EUC-KR/web-65536          862.7m ± 25%    860.2m ± 27%       ~ (p=0.436 n=10)    846.7m ±  7%        ~ (p=0.218 n=10)    854.0m ±  7%        ~ (p=0.796 n=10)
geomean                                1.326           1.328        +0.19%                    1.322         -0.26%                    1.339         +0.98%
```

`base` and `dead` on GBK and gb18030:

```
                                    │     base     │                 dead                  │
                                    │     GB/s     │     GB/s       vs base                │
DecodeUtf8/GBK/ascii-16                2.630 ± 26%     2.295 ± 23%  -12.77% (p=0.019 n=10)
DecodeUtf8/GBK/csv-16                  2.557 ± 32%     2.435 ± 18%        ~ (p=0.280 n=10)
DecodeUtf8/GBK/invalid-16             443.2m ± 24%    500.3m ± 23%  +12.87% (p=0.029 n=10)
DecodeUtf8/GBK/mail-16                 2.595 ±  8%     2.293 ± 18%        ~ (p=0.089 n=10)
DecodeUtf8/GBK/mixed-16               593.2m ±  9%    721.8m ± 15%  +21.67% (p=0.001 n=10)
DecodeUtf8/GBK/nonascii-16            628.2m ±  4%    674.0m ±  8%   +7.29% (p=0.023 n=10)
DecodeUtf8/GBK/subtitles-16            2.617 ± 16%     2.215 ±  7%  -15.38% (p=0.000 n=10)
DecodeUtf8/GBK/web-16                  2.592 ± 21%     2.307 ± 22%        ~ (p=0.143 n=10)
DecodeUtf8/GBK/csv-256                 1.023 ±  8%     1.060 ±  8%        ~ (p=0.315 n=10)
DecodeUtf8/GBK/subtitles-256          914.9m ± 21%    963.7m ± 21%        ~ (p=0.052 n=10)
DecodeUtf8/GBK/ascii-256               16.01 ±  8%     16.15 ±  7%        ~ (p=0.684 n=10)
DecodeUtf8/GBK/invalid-256            529.6m ± 29%    549.9m ± 28%        ~ (p=0.315 n=10)
DecodeUtf8/GBK/mail-256                1.541 ± 19%     1.682 ± 23%   +9.16% (p=0.005 n=10)
DecodeUtf8/GBK/mixed-256              494.3m ± 28%    511.9m ± 25%        ~ (p=0.315 n=10)
DecodeUtf8/GBK/nonascii-256           859.8m ± 26%    865.1m ± 27%        ~ (p=0.684 n=10)
DecodeUtf8/GBK/web-256                 1.754 ± 28%     1.818 ± 27%        ~ (p=0.280 n=10)
DecodeUtf8/GBK/csv-4096               894.9m ± 27%    941.8m ± 24%        ~ (p=0.382 n=10)
DecodeUtf8/GBK/ascii-4096              22.67 ± 23%     22.77 ± 26%        ~ (p=0.853 n=10)
DecodeUtf8/GBK/invalid-4096           563.1m ± 25%    569.2m ±  1%        ~ (p=0.393 n=10)
DecodeUtf8/GBK/mail-4096              976.2m ± 29%   1027.4m ± 40%        ~ (p=0.247 n=10)
DecodeUtf8/GBK/mixed-4096             494.5m ±  5%    504.8m ± 15%        ~ (p=0.436 n=10)
DecodeUtf8/GBK/nonascii-4096          889.1m ±  6%    907.8m ±  4%        ~ (p=0.075 n=10)
DecodeUtf8/GBK/subtitles-4096         932.9m ± 28%    967.8m ±  6%        ~ (p=0.159 n=10)
DecodeUtf8/GBK/web-4096               905.4m ±  4%    921.7m ±  2%        ~ (p=0.052 n=10)
DecodeUtf8/GBK/mail-65536             956.1m ±  4%   1012.0m ± 19%   +5.85% (p=0.003 n=10)
DecodeUtf8/GBK/web-65536              809.9m ±  5%    843.6m ± 13%        ~ (p=0.063 n=10)
DecodeUtf8/GBK/ascii-65536             25.13 ± 23%     25.01 ±  7%        ~ (p=0.190 n=10)
DecodeUtf8/GBK/csv-65536              929.1m ±  4%    956.2m ± 24%        ~ (p=0.529 n=10)
DecodeUtf8/GBK/invalid-65536          268.4m ± 25%    275.3m ±  1%        ~ (p=0.256 n=10)
DecodeUtf8/GBK/mixed-65536            489.8m ±  3%    488.5m ±  4%        ~ (p=0.631 n=10)
DecodeUtf8/GBK/nonascii-65536         905.2m ± 11%    904.4m ±  9%        ~ (p=0.912 n=10)
DecodeUtf8/GBK/subtitles-65536        880.9m ± 18%    918.5m ±  6%        ~ (p=0.393 n=10)
DecodeUtf16/GBK/ascii-16               2.457 ± 15%     2.454 ± 20%        ~ (p=0.971 n=10)
DecodeUtf16/GBK/csv-16                 2.387 ±  4%     2.386 ± 21%        ~ (p=0.796 n=10)
DecodeUtf16/GBK/invalid-16            508.3m ±  3%    525.6m ±  6%        ~ (p=0.190 n=10)
DecodeUtf16/GBK/mail-16                2.398 ± 10%     2.396 ±  5%        ~ (p=0.393 n=10)
DecodeUtf16/GBK/mixed-16              753.9m ± 25%    783.4m ± 24%        ~ (p=0.353 n=10)
DecodeUtf16/GBK/nonascii-16           774.1m ± 14%    749.8m ± 31%        ~ (p=0.315 n=10)
DecodeUtf16/GBK/subtitles-16           2.467 ± 25%     2.490 ± 25%        ~ (p=0.739 n=10)
DecodeUtf16/GBK/web-16                 2.420 ± 27%     2.456 ± 27%        ~ (p=0.481 n=10)
DecodeUtf16/GBK/csv-256                1.353 ± 24%     1.397 ± 20%        ~ (p=0.684 n=10)
DecodeUtf16/GBK/subtitles-256          1.207 ± 21%     1.122 ± 27%        ~ (p=0.247 n=10)
DecodeUtf16/GBK/ascii-256              15.51 ± 26%     16.17 ± 29%        ~ (p=0.105 n=10)
DecodeUtf16/GBK/invalid-256           571.1m ±  3%    567.9m ± 23%        ~ (p=1.000 n=10)
DecodeUtf16/GBK/mail-256               1.880 ± 28%     1.892 ±  5%        ~ (p=0.796 n=10)
DecodeUtf16/GBK/mixed-256             526.4m ± 24%    589.8m ± 15%        ~ (p=0.143 n=10)
DecodeUtf16/GBK/nonascii-256           1.062 ± 28%     1.075 ± 28%        ~ (p=0.315 n=10)
DecodeUtf16/GBK/web-256                2.111 ± 27%     2.142 ± 25%        ~ (p=0.796 n=10)
DecodeUtf16/GBK/csv-4096               1.098 ± 26%     1.119 ± 27%        ~ (p=0.811 n=10)
DecodeUtf16/GBK/ascii-4096             22.62 ± 26%     22.90 ± 28%        ~ (p=0.481 n=10)
DecodeUtf16/GBK/invalid-4096          595.9m ± 28%    602.3m ±  5%        ~ (p=0.853 n=10)
DecodeUtf16/GBK/mail-4096              1.188 ± 11%     1.205 ±  6%        ~ (p=0.436 n=10)
DecodeUtf16/GBK/mixed-4096            524.2m ± 25%    521.1m ± 21%        ~ (p=0.684 n=10)
DecodeUtf16/GBK/nonascii-4096          1.141 ± 12%     1.161 ± 24%        ~ (p=0.579 n=10)
DecodeUtf16/GBK/subtitles-4096         1.147 ± 17%     1.082 ± 14%        ~ (p=0.105 n=10)
DecodeUtf16/GBK/web-4096               1.095 ±  7%     1.102 ± 24%        ~ (p=0.796 n=10)
DecodeUtf16/GBK/mail-65536             1.129 ± 28%     1.145 ± 26%        ~ (p=0.393 n=10)
DecodeUtf16/GBK/web-65536             967.4m ± 28%    971.7m ± 26%        ~ (p=0.739 n=10)
DecodeUtf16/GBK/ascii-65536            22.73 ± 29%     23.47 ± 12%        ~ (p=0.739 n=10)
DecodeUtf16/GBK/csv-65536              1.099 ±  7%     1.089 ± 20%        ~ (p=0.971 n=10)
DecodeUtf16/GBK/invalid-65536         275.5m ±  7%    272.8m ±  3%        ~ (p=0.631 n=10)
DecodeUtf16/GBK/mixed-65536           527.5m ± 18%    521.9m ± 23%        ~ (p=0.853 n=10)
DecodeUtf16/GBK/nonascii-65536         1.095 ±  7%     1.138 ± 18%        ~ (p=0.280 n=10)
DecodeUtf16/GBK/subtitles-65536        1.010 ± 24%     1.013 ± 11%        ~ (p=0.912 n=10)
EncodeUtf8/GBK/ascii-16                2.795 ± 23%     2.619 ± 28%        ~ (p=0.315 n=10)
EncodeUtf8/GBK/csv-16                  2.718 ± 25%     2.671 ± 25%        ~ (p=0.529 n=10)
EncodeUtf8/GBK/invalid-16             439.8m ± 10%    463.4m ± 26%        ~ (p=0.315 n=10)
EncodeUtf8/GBK/mail-16                 2.807 ± 22%     2.636 ± 26%        ~ (p=0.089 n=10)
EncodeUtf8/GBK/mixed-16               628.8m ± 22%    616.5m ± 28%        ~ (p=0.725 n=10)
EncodeUtf8/GBK/nonascii-16            493.2m ± 26%    575.1m ±  6%        ~ (p=0.075 n=10)
EncodeUtf8/GBK/subtitles-16            2.678 ±  6%     2.674 ±  7%        ~ (p=0.853 n=10)
EncodeUtf8/GBK/web-16                  2.775 ± 23%     2.694 ± 26%        ~ (p=0.315 n=10)
EncodeUtf8/GBK/csv-256                740.6m ± 23%    781.0m ± 20%        ~ (p=0.315 n=10)
EncodeUtf8/GBK/subtitles-256          715.5m ±  7%    733.6m ± 26%        ~ (p=0.218 n=10)
EncodeUtf8/GBK/ascii-256               17.49 ±  9%     15.80 ± 19%   -9.67% (p=0.029 n=10)
EncodeUtf8/GBK/invalid-256            469.0m ±  6%    494.8m ±  6%        ~ (p=0.052 n=10)
EncodeUtf8/GBK/mail-256               988.0m ± 26%   1105.7m ±  5%  +11.91% (p=0.015 n=10)
EncodeUtf8/GBK/mixed-256              484.9m ±  6%    493.4m ±  7%        ~ (p=0.393 n=10)
EncodeUtf8/GBK/nonascii-256           536.8m ± 21%    573.4m ± 19%        ~ (p=0.190 n=10)
EncodeUtf8/GBK/web-256                 1.253 ± 24%     1.398 ± 22%  +11.61% (p=0.005 n=10)
EncodeUtf8/GBK/csv-4096               618.9m ± 22%    645.6m ± 21%        ~ (p=0.393 n=10)
EncodeUtf8/GBK/ascii-4096              22.72 ± 27%     22.83 ± 27%        ~ (p=0.912 n=10)
EncodeUtf8/GBK/invalid-4096           455.1m ± 28%    489.8m ± 28%        ~ (p=0.089 n=10)
EncodeUtf8/GBK/mail-4096              663.2m ± 22%    696.4m ± 27%        ~ (p=0.110 n=10)
EncodeUtf8/GBK/mixed-4096             483.8m ± 12%    503.3m ± 18%        ~ (p=0.436 n=10)
EncodeUtf8/GBK/nonascii-4096          524.0m ± 14%    544.9m ± 23%        ~ (p=0.218 n=10)
EncodeUtf8/GBK/subtitles-4096         675.5m ± 24%    665.9m ±  7%        ~ (p=0.363 n=10)
EncodeUtf8/GBK/web-4096               589.2m ±  4%    615.9m ±  5%   +4.52% (p=0.034 n=10)
EncodeUtf8/GBK/mail-65536             525.7m ±  8%    511.4m ±  5%        ~ (p=0.165 n=10)
EncodeUtf8/GBK/web-65536              449.4m ±  6%    443.4m ±  7%        ~ (p=0.699 n=10)
EncodeUtf8/GBK/ascii-65536             25.60 ± 22%     25.25 ±  4%        ~ (p=0.739 n=10)
EncodeUtf8/GBK/csv-65536              540.2m ± 24%    544.1m ± 14%        ~ (p=0.853 n=10)
EncodeUtf8/GBK/invalid-65536          202.7m ±  8%    205.2m ±  8%        ~ (p=0.684 n=10)
EncodeUtf8/GBK/mixed-65536            400.7m ±  8%    394.3m ±  4%        ~ (p=0.697 n=10)
EncodeUtf8/GBK/nonascii-65536         428.9m ±  3%    425.4m ±  5%        ~ (p=0.225 n=10)
EncodeUtf8/GBK/subtitles-65536        503.2m ±  4%    506.1m ± 24%        ~ (p=0.529 n=10)
EncodeUtf16/GBK/ascii-16               4.849 ± 17%     4.708 ± 26%        ~ (p=0.393 n=10)
EncodeUtf16/GBK/csv-16                 4.847 ± 20%     4.831 ±  6%        ~ (p=0.971 n=10)
EncodeUtf16/GBK/invalid-16            570.1m ± 11%    621.8m ± 20%   +9.05% (p=0.005 n=10)
EncodeUtf16/GBK/mail-16                4.777 ±  4%     4.854 ± 10%        ~ (p=0.853 n=10)
EncodeUtf16/GBK/mixed-16              905.3m ± 12%    912.7m ± 19%        ~ (p=0.971 n=10)
EncodeUtf16/GBK/nonascii-16           580.0m ± 23%    580.2m ± 27%        ~ (p=0.853 n=10)
EncodeUtf16/GBK/subtitles-16           4.971 ± 21%     4.841 ± 10%        ~ (p=0.123 n=10)
EncodeUtf16/GBK/web-16                 4.807 ± 19%     4.890 ± 21%        ~ (p=0.853 n=10)
EncodeUtf16/GBK/csv-256                1.084 ±  2%     1.097 ± 20%        ~ (p=0.739 n=10)
EncodeUtf16/GBK/subtitles-256          1.167 ±  4%     1.158 ±  6%        ~ (p=0.796 n=10)
EncodeUtf16/GBK/ascii-256              28.90 ± 29%     29.07 ± 26%        ~ (p=0.796 n=10)
EncodeUtf16/GBK/invalid-256           565.1m ± 19%    586.9m ± 18%        ~ (p=0.853 n=10)
EncodeUtf16/GBK/mail-256               2.329 ± 22%     2.405 ± 19%        ~ (p=0.971 n=10)
EncodeUtf16/GBK/mixed-256             471.2m ± 22%    467.1m ± 23%        ~ (p=0.684 n=10)
EncodeUtf16/GBK/nonascii-256          610.9m ± 27%    609.7m ± 27%        ~ (p=0.853 n=10)
EncodeUtf16/GBK/web-256                3.051 ± 25%     3.323 ± 15%        ~ (p=0.684 n=10)
EncodeUtf16/GBK/csv-4096              918.4m ± 25%    891.5m ± 25%        ~ (p=0.631 n=10)
EncodeUtf16/GBK/ascii-4096             44.55 ± 26%     43.96 ± 24%        ~ (p=0.579 n=10)
EncodeUtf16/GBK/invalid-4096          561.1m ± 27%    606.5m ± 23%        ~ (p=0.123 n=10)
EncodeUtf16/GBK/mail-4096              1.272 ± 26%     1.113 ± 23%        ~ (p=0.529 n=10)
EncodeUtf16/GBK/mixed-4096            458.4m ± 23%    517.0m ± 16%        ~ (p=0.699 n=10)
EncodeUtf16/GBK/nonascii-4096         634.6m ± 25%    634.4m ± 27%        ~ (p=0.971 n=10)
EncodeUtf16/GBK/subtitles-4096         1.017 ±  7%     1.017 ±  8%        ~ (p=1.000 n=10)
EncodeUtf16/GBK/web-4096              831.6m ±  9%    840.9m ±  3%        ~ (p=0.853 n=10)
EncodeUtf16/GBK/mail-65536            774.1m ± 25%    771.0m ±  9%        ~ (p=0.739 n=10)
EncodeUtf16/GBK/web-65536             620.5m ± 20%    600.2m ± 17%        ~ (p=0.739 n=10)
EncodeUtf16/GBK/ascii-65536            42.83 ± 28%     42.76 ± 22%        ~ (p=0.739 n=10)
EncodeUtf16/GBK/csv-65536             902.7m ± 17%    923.6m ± 21%        ~ (p=0.315 n=10)
EncodeUtf16/GBK/invalid-65536         234.1m ± 23%    234.6m ± 23%        ~ (p=0.725 n=10)
EncodeUtf16/GBK/mixed-65536           379.6m ± 26%    377.9m ± 28%        ~ (p=1.000 n=10)
EncodeUtf16/GBK/nonascii-65536        424.7m ± 25%    424.7m ±  7%        ~ (p=0.971 n=10)
EncodeUtf16/GBK/subtitles-65536       705.0m ± 27%    687.2m ± 14%        ~ (p=0.684 n=10)
DecodeUtf8/gb18030/ascii-16            2.648 ± 24%     2.232 ± 26%        ~ (p=0.165 n=10)
DecodeUtf8/gb18030/csv-16              2.556 ± 10%     2.227 ± 12%  -12.89% (p=0.002 n=10)
DecodeUtf8/gb18030/invalid-16         739.9m ± 11%    783.0m ±  8%   +5.84% (p=0.043 n=10)
DecodeUtf8/gb18030/mail-16             2.615 ±  9%     2.222 ± 10%  -15.03% (p=0.002 n=10)
DecodeUtf8/gb18030/mixed-16           591.2m ± 21%    736.6m ± 28%  +24.60% (p=0.000 n=10)
DecodeUtf8/gb18030/nonascii-16        639.2m ± 28%    696.5m ± 27%        ~ (p=0.089 n=10)
DecodeUtf8/gb18030/subtitles-16        2.644 ± 28%     2.272 ± 27%        ~ (p=0.143 n=10)
DecodeUtf8/gb18030/web-16              2.629 ± 31%     2.264 ± 25%        ~ (p=0.393 n=10)
DecodeUtf8/gb18030/csv-256             1.053 ± 26%     1.060 ± 28%        ~ (p=0.723 n=10)
DecodeUtf8/gb18030/subtitles-256      928.1m ± 25%    956.4m ± 27%        ~ (p=0.579 n=10)
DecodeUtf8/gb18030/ascii-256           16.11 ± 28%     18.69 ± 18%        ~ (p=0.353 n=10)
DecodeUtf8/gb18030/invalid-256        600.3m ± 21%    581.2m ±  7%        ~ (p=0.579 n=10)
DecodeUtf8/gb18030/mail-256            1.583 ± 15%     1.660 ± 23%        ~ (p=0.190 n=10)
DecodeUtf8/gb18030/mixed-256          493.4m ± 23%    513.3m ± 25%        ~ (p=0.123 n=10)
DecodeUtf8/gb18030/nonascii-256       842.3m ± 26%    850.1m ± 21%        ~ (p=0.739 n=10)
DecodeUtf8/gb18030/web-256             1.803 ±  5%     1.854 ± 19%        ~ (p=0.105 n=10)
DecodeUtf8/gb18030/csv-4096           883.1m ± 24%    928.9m ± 20%        ~ (p=0.190 n=10)
DecodeUtf8/gb18030/ascii-4096          22.95 ± 25%     22.62 ± 11%        ~ (p=0.529 n=10)
DecodeUtf8/gb18030/invalid-4096       545.9m ± 16%    550.6m ± 27%        ~ (p=0.631 n=10)
DecodeUtf8/gb18030/mail-4096           1.205 ± 19%     1.212 ± 15%        ~ (p=0.796 n=10)
DecodeUtf8/gb18030/mixed-4096         492.5m ± 22%    498.9m ± 28%        ~ (p=0.579 n=10)
DecodeUtf8/gb18030/nonascii-4096      903.0m ± 25%    877.0m ± 24%        ~ (p=0.739 n=10)
DecodeUtf8/gb18030/subtitles-4096     956.8m ± 26%    963.8m ± 13%        ~ (p=1.000 n=10)
DecodeUtf8/gb18030/web-4096           898.3m ±  8%    914.7m ±  6%        ~ (p=0.739 n=10)
DecodeUtf8/gb18030/mail-65536         969.2m ± 10%   1012.5m ± 23%   +4.47% (p=0.023 n=10)
DecodeUtf8/gb18030/web-65536          814.0m ± 12%    846.9m ±  3%   +4.05% (p=0.015 n=10)
DecodeUtf8/gb18030/ascii-65536         25.30 ±  6%     25.76 ±  5%        ~ (p=0.436 n=10)
DecodeUtf8/gb18030/csv-65536          939.8m ±  2%    966.7m ±  6%   +2.87% (p=0.035 n=10)
DecodeUtf8/gb18030/invalid-65536      265.0m ± 15%    273.5m ±  6%        ~ (p=0.063 n=10)
DecodeUtf8/gb18030/mixed-65536        493.9m ± 26%    506.1m ± 22%        ~ (p=0.987 n=10)
DecodeUtf8/gb18030/nonascii-65536     911.0m ± 26%   1095.8m ± 19%        ~ (p=0.280 n=10)
DecodeUtf8/gb18030/subtitles-65536    887.6m ± 19%    917.2m ± 19%        ~ (p=0.305 n=10)
DecodeUtf16/gb18030/ascii-16           2.421 ±  4%     2.438 ± 27%        ~ (p=0.436 n=10)
DecodeUtf16/gb18030/csv-16             2.536 ± 23%     2.453 ± 25%        ~ (p=0.631 n=10)
DecodeUtf16/gb18030/invalid-16        882.2m ± 21%    921.3m ± 15%        ~ (p=0.247 n=10)
DecodeUtf16/gb18030/mail-16            2.531 ± 23%     2.531 ± 23%        ~ (p=0.739 n=10)
DecodeUtf16/gb18030/mixed-16          754.1m ± 20%    844.4m ± 14%        ~ (p=0.089 n=10)
DecodeUtf16/gb18030/nonascii-16       698.1m ± 24%    773.9m ± 26%        ~ (p=0.052 n=10)
DecodeUtf16/gb18030/subtitles-16       2.446 ±  3%     2.470 ± 25%        ~ (p=0.739 n=10)
DecodeUtf16/gb18030/web-16             2.422 ± 25%     2.438 ±  5%        ~ (p=0.436 n=10)
DecodeUtf16/gb18030/csv-256            1.323 ±  8%     1.325 ±  6%        ~ (p=0.796 n=10)
DecodeUtf16/gb18030/subtitles-256      1.148 ±  5%     1.149 ±  9%        ~ (p=0.631 n=10)
DecodeUtf16/gb18030/ascii-256          15.73 ±  4%     16.59 ± 23%   +5.47% (p=0.019 n=10)
DecodeUtf16/gb18030/invalid-256       607.5m ± 27%    611.3m ± 27%        ~ (p=0.393 n=10)
DecodeUtf16/gb18030/mail-256           1.869 ± 29%     1.899 ± 25%        ~ (p=0.684 n=10)
DecodeUtf16/gb18030/mixed-256         518.7m ± 28%    591.7m ± 14%        ~ (p=0.052 n=10)
DecodeUtf16/gb18030/nonascii-256       1.065 ± 27%     1.069 ± 26%        ~ (p=0.739 n=10)
DecodeUtf16/gb18030/web-256            2.225 ± 21%     2.209 ± 21%        ~ (p=0.971 n=10)
DecodeUtf16/gb18030/csv-4096           1.087 ± 24%     1.110 ± 21%        ~ (p=0.529 n=10)
DecodeUtf16/gb18030/ascii-4096         22.53 ±  6%     23.00 ± 27%        ~ (p=0.089 n=10)
DecodeUtf16/gb18030/invalid-4096      571.4m ±  8%    586.8m ± 25%        ~ (p=0.123 n=10)
DecodeUtf16/gb18030/mail-4096          1.190 ± 20%     1.244 ± 22%        ~ (p=0.105 n=10)
DecodeUtf16/gb18030/mixed-4096        579.6m ± 12%    579.8m ± 15%        ~ (p=0.393 n=10)
DecodeUtf16/gb18030/nonascii-4096      1.169 ± 25%     1.153 ± 19%        ~ (p=0.579 n=10)
DecodeUtf16/gb18030/subtitles-4096     1.146 ± 28%     1.135 ± 25%        ~ (p=0.684 n=10)
DecodeUtf16/gb18030/web-4096           1.100 ± 28%     1.085 ± 28%        ~ (p=0.529 n=10)
DecodeUtf16/gb18030/mail-65536         1.146 ±  6%     1.135 ±  7%        ~ (p=0.631 n=10)
DecodeUtf16/gb18030/web-65536         982.7m ± 24%    976.6m ± 19%        ~ (p=0.739 n=10)
DecodeUtf16/gb18030/ascii-65536        23.10 ± 26%     23.58 ± 25%        ~ (p=0.353 n=10)
DecodeUtf16/gb18030/csv-65536          1.112 ± 25%     1.091 ± 22%        ~ (p=0.579 n=10)
DecodeUtf16/gb18030/invalid-65536     286.3m ± 21%    276.4m ±  4%   -3.47% (p=0.035 n=10)
DecodeUtf16/gb18030/mixed-65536       529.5m ± 21%    532.5m ± 24%        ~ (p=0.739 n=10)
DecodeUtf16/gb18030/nonascii-65536     1.164 ± 27%     1.201 ± 23%        ~ (p=0.529 n=10)
DecodeUtf16/gb18030/subtitles-65536    1.027 ± 25%     1.022 ± 15%        ~ (p=0.912 n=10)
EncodeUtf8/gb18030/ascii-16            2.750 ± 23%     2.680 ± 29%        ~ (p=0.353 n=10)
EncodeUtf8/gb18030/csv-16              2.733 ±  9%     2.769 ± 23%        ~ (p=0.796 n=10)
EncodeUtf8/gb18030/invalid-16         630.5m ±  4%    625.3m ±  9%        ~ (p=0.971 n=10)
EncodeUtf8/gb18030/mail-16             2.818 ± 23%     2.715 ± 23%        ~ (p=0.393 n=10)
EncodeUtf8/gb18030/mixed-16           734.2m ± 14%    662.8m ± 21%        ~ (p=0.494 n=10)
EncodeUtf8/gb18030/nonascii-16        571.3m ± 20%    685.4m ± 24%        ~ (p=0.105 n=10)
EncodeUtf8/gb18030/subtitles-16        2.806 ± 24%     2.747 ± 22%        ~ (p=0.393 n=10)
EncodeUtf8/gb18030/web-16              2.818 ± 22%     3.046 ± 22%        ~ (p=0.684 n=10)
EncodeUtf8/gb18030/csv-256            774.3m ± 23%    773.0m ±  3%        ~ (p=0.912 n=10)
EncodeUtf8/gb18030/subtitles-256      741.9m ± 26%    753.6m ± 28%        ~ (p=0.190 n=10)
EncodeUtf8/gb18030/ascii-256           17.54 ± 25%     16.22 ± 25%        ~ (p=0.089 n=10)
EncodeUtf8/gb18030/invalid-256        411.5m ± 13%    432.9m ± 15%        ~ (p=0.143 n=10)
EncodeUtf8/gb18030/mail-256            1.096 ±  5%     1.112 ±  5%        ~ (p=0.123 n=10)
EncodeUtf8/gb18030/mixed-256          491.3m ± 10%    506.7m ± 16%        ~ (p=0.218 n=10)
EncodeUtf8/gb18030/nonascii-256       566.4m ± 19%    583.9m ±  9%        ~ (p=0.529 n=10)
EncodeUtf8/gb18030/web-256             1.425 ± 26%     1.456 ± 24%        ~ (p=0.631 n=10)
EncodeUtf8/gb18030/csv-4096           634.3m ± 23%    637.7m ± 25%        ~ (p=0.631 n=10)
EncodeUtf8/gb18030/ascii-4096          28.74 ± 21%     23.97 ± 20%        ~ (p=0.143 n=10)
EncodeUtf8/gb18030/invalid-4096       385.0m ± 18%    395.9m ± 26%        ~ (p=0.123 n=10)
EncodeUtf8/gb18030/mail-4096          666.1m ± 16%    678.0m ± 26%        ~ (p=0.739 n=10)
EncodeUtf8/gb18030/mixed-4096         485.1m ±  5%    491.2m ± 16%        ~ (p=0.631 n=10)
EncodeUtf8/gb18030/nonascii-4096      489.2m ±  6%    491.5m ±  5%        ~ (p=0.684 n=10)
EncodeUtf8/gb18030/subtitles-4096     691.4m ± 19%    692.4m ± 20%        ~ (p=0.853 n=10)
EncodeUtf8/gb18030/web-4096           622.7m ± 21%    605.9m ±  7%        ~ (p=0.529 n=10)
EncodeUtf8/gb18030/mail-65536         540.5m ±  8%    554.6m ± 26%        ~ (p=0.143 n=10)
EncodeUtf8/gb18030/web-65536          451.7m ±  7%    456.6m ±  4%        ~ (p=1.000 n=10)
EncodeUtf8/gb18030/ascii-65536         25.36 ± 24%     25.57 ± 26%        ~ (p=0.481 n=10)
EncodeUtf8/gb18030/csv-65536          567.1m ± 21%    589.1m ± 24%        ~ (p=0.218 n=10)
EncodeUtf8/gb18030/invalid-65536      226.6m ± 14%    224.3m ± 14%        ~ (p=0.952 n=10)
EncodeUtf8/gb18030/mixed-65536        407.7m ± 24%    409.5m ± 25%        ~ (p=0.912 n=10)
EncodeUtf8/gb18030/nonascii-65536     452.9m ± 13%    439.4m ±  8%        ~ (p=0.579 n=10)
EncodeUtf8/gb18030/subtitles-65536    528.0m ± 26%    543.6m ± 23%        ~ (p=0.190 n=10)
EncodeUtf16/gb18030/ascii-16           4.944 ± 22%     4.975 ± 25%        ~ (p=1.000 n=10)
EncodeUtf16/gb18030/csv-16             4.889 ± 28%     4.962 ± 19%        ~ (p=0.912 n=10)
EncodeUtf16/gb18030/invalid-16        753.4m ± 27%    784.9m ± 26%        ~ (p=0.247 n=10)
EncodeUtf16/gb18030/mail-16            4.925 ± 24%     4.926 ± 24%        ~ (p=0.739 n=10)
EncodeUtf16/gb18030/mixed-16           1.037 ± 15%     1.022 ± 16%        ~ (p=0.579 n=10)
EncodeUtf16/gb18030/nonascii-16       545.7m ± 21%    538.1m ±  7%        ~ (p=0.481 n=10)
EncodeUtf16/gb18030/subtitles-16       4.951 ± 20%     4.972 ± 19%        ~ (p=0.684 n=10)
EncodeUtf16/gb18030/web-16             5.157 ± 20%     5.015 ± 12%        ~ (p=0.684 n=10)
EncodeUtf16/gb18030/csv-256            1.364 ± 17%     1.260 ± 13%        ~ (p=0.631 n=10)
EncodeUtf16/gb18030/subtitles-256      1.328 ± 14%     1.209 ± 27%        ~ (p=0.912 n=10)
EncodeUtf16/gb18030/ascii-256          30.01 ± 24%     30.49 ± 26%        ~ (p=0.481 n=10)
EncodeUtf16/gb18030/invalid-256       665.3m ± 27%    628.0m ± 12%        ~ (p=0.684 n=10)
EncodeUtf16/gb18030/mail-256           2.474 ± 20%     2.790 ± 17%        ~ (p=0.529 n=10)
EncodeUtf16/gb18030/mixed-256         476.7m ± 21%    460.9m ± 26%        ~ (p=0.542 n=10)
EncodeUtf16/gb18030/nonascii-256      639.8m ± 23%    621.5m ± 28%        ~ (p=0.481 n=10)
EncodeUtf16/gb18030/web-256            3.120 ± 14%     3.118 ± 27%        ~ (p=0.684 n=10)
EncodeUtf16/gb18030/csv-4096          921.6m ± 23%    913.4m ±  6%        ~ (p=0.529 n=10)
EncodeUtf16/gb18030/ascii-4096         44.14 ±  3%     44.80 ± 19%        ~ (p=0.481 n=10)
EncodeUtf16/gb18030/invalid-4096      461.6m ±  5%    473.8m ±  6%        ~ (p=0.063 n=10)
EncodeUtf16/gb18030/mail-4096          1.102 ±  5%     1.083 ± 10%        ~ (p=0.436 n=10)
EncodeUtf16/gb18030/mixed-4096        441.6m ± 27%    442.6m ±  3%        ~ (p=0.754 n=10)
EncodeUtf16/gb18030/nonascii-4096     652.4m ± 22%    651.0m ±  8%        ~ (p=0.684 n=10)
EncodeUtf16/gb18030/subtitles-4096     1.065 ± 23%     1.065 ± 24%        ~ (p=0.812 n=10)
EncodeUtf16/gb18030/web-4096          866.4m ± 24%    860.7m ± 26%        ~ (p=0.971 n=10)
EncodeUtf16/gb18030/mail-65536        799.1m ± 23%    780.1m ±  6%        ~ (p=0.684 n=10)
EncodeUtf16/gb18030/web-65536         529.1m ±  8%    540.1m ± 16%        ~ (p=0.315 n=10)
EncodeUtf16/gb18030/ascii-65536        42.49 ± 28%     43.01 ± 25%        ~ (p=0.739 n=10)
EncodeUtf16/gb18030/csv-65536         918.9m ± 20%    933.8m ±  3%        ~ (p=0.315 n=10)
EncodeUtf16/gb18030/invalid-65536     209.6m ± 28%    214.3m ± 11%        ~ (p=0.404 n=10)
EncodeUtf16/gb18030/mixed-65536       379.8m ± 26%    380.1m ± 25%        ~ (p=0.869 n=10)
EncodeUtf16/gb18030/nonascii-65536    439.4m ±  5%    438.8m ± 24%        ~ (p=0.725 n=10)
EncodeUtf16/gb18030/subtitles-65536   705.6m ±  6%    718.2m ±  9%        ~ (p=0.684 n=10)
geomean                                1.278           1.290         +0.95%
```

`base64` and `shared64`, the decoders:

```
                                   │    base64     │               shared64               │
                                   │     GB/s      │     GB/s      vs base                │
DecodeUtf8/Big5/ascii-16               2.515 ± 29%    2.827 ± 26%        ~ (p=0.105 n=10)
DecodeUtf8/Big5/csv-16                 2.526 ± 17%    2.829 ± 24%  +12.03% (p=0.043 n=10)
DecodeUtf8/Big5/invalid-16            221.7m ± 29%   287.6m ± 25%  +29.78% (p=0.011 n=10)
DecodeUtf8/Big5/mail-16                2.509 ± 30%    2.820 ± 16%        ~ (p=0.436 n=10)
DecodeUtf8/Big5/mixed-16              498.9m ± 24%   581.2m ± 31%        ~ (p=0.075 n=10)
DecodeUtf8/Big5/nonascii-16           455.8m ± 30%   441.4m ± 30%        ~ (p=0.353 n=10)
DecodeUtf8/Big5/subtitles-16           2.601 ± 29%    2.872 ± 17%        ~ (p=0.247 n=10)
DecodeUtf8/Big5/web-16                 2.563 ± 25%    2.813 ± 20%        ~ (p=0.165 n=10)
DecodeUtf8/Big5/subtitles-256          1.040 ± 20%    1.071 ± 26%        ~ (p=0.853 n=10)
DecodeUtf8/Big5/ascii-256              18.32 ± 25%    17.43 ± 22%        ~ (p=0.218 n=10)
DecodeUtf8/Big5/csv-256               819.8m ± 10%   865.1m ±  7%        ~ (p=0.143 n=10)
DecodeUtf8/Big5/invalid-256           275.9m ±  8%   408.2m ±  6%  +47.97% (p=0.000 n=10)
DecodeUtf8/Big5/mail-256               1.692 ± 26%    1.679 ± 28%        ~ (p=0.796 n=10)
DecodeUtf8/Big5/mixed-256             479.8m ± 23%   486.5m ± 25%        ~ (p=0.739 n=10)
DecodeUtf8/Big5/nonascii-256          701.1m ± 16%   700.4m ± 22%        ~ (p=0.529 n=10)
DecodeUtf8/Big5/web-256                1.732 ± 27%    1.778 ± 27%        ~ (p=0.481 n=10)
DecodeUtf8/Big5/csv-4096              779.7m ± 24%   753.1m ± 25%        ~ (p=0.190 n=10)
DecodeUtf8/Big5/ascii-4096             22.49 ± 27%    22.10 ± 30%        ~ (p=0.912 n=10)
DecodeUtf8/Big5/invalid-4096          319.5m ± 28%   453.7m ± 30%  +42.00% (p=0.000 n=10)
DecodeUtf8/Big5/mail-4096             978.7m ± 31%   946.1m ± 37%        ~ (p=0.869 n=10)
DecodeUtf8/Big5/mixed-4096            570.7m ± 23%   510.8m ± 14%        ~ (p=0.447 n=10)
DecodeUtf8/Big5/nonascii-4096         694.8m ± 24%   690.0m ± 27%        ~ (p=0.912 n=10)
DecodeUtf8/Big5/subtitles-4096        796.6m ± 21%   800.7m ± 19%        ~ (p=0.986 n=10)
DecodeUtf8/Big5/web-4096              755.0m ± 22%   756.4m ± 15%        ~ (p=0.529 n=10)
DecodeUtf8/Big5/csv-65536             724.9m ± 29%   708.8m ± 20%        ~ (p=0.393 n=10)
DecodeUtf8/Big5/subtitles-65536       772.6m ± 30%   792.7m ± 22%        ~ (p=0.853 n=10)
DecodeUtf8/Big5/web-65536             686.4m ± 14%   700.9m ± 25%        ~ (p=0.393 n=10)
DecodeUtf8/Big5/ascii-65536            23.21 ± 24%    25.10 ± 24%        ~ (p=0.280 n=10)
DecodeUtf8/Big5/invalid-65536         186.4m ± 25%   193.0m ± 29%        ~ (p=0.280 n=10)
DecodeUtf8/Big5/mail-65536            866.9m ± 20%   896.8m ± 18%        ~ (p=0.631 n=10)
DecodeUtf8/Big5/mixed-65536           458.2m ± 10%   451.1m ±  9%        ~ (p=0.315 n=10)
DecodeUtf8/Big5/nonascii-65536        688.1m ± 30%   650.0m ± 15%        ~ (p=0.739 n=10)
DecodeUtf16/Big5/ascii-16              2.346 ± 13%    2.428 ± 11%        ~ (p=0.190 n=10)
DecodeUtf16/Big5/csv-16                2.294 ± 10%    2.439 ±  9%        ~ (p=0.190 n=10)
DecodeUtf16/Big5/invalid-16           228.5m ± 15%   337.4m ± 12%  +47.64% (p=0.000 n=10)
DecodeUtf16/Big5/mail-16               2.374 ± 12%    2.531 ± 25%        ~ (p=0.089 n=10)
DecodeUtf16/Big5/mixed-16             745.0m ± 15%   736.3m ± 17%        ~ (p=0.516 n=10)
DecodeUtf16/Big5/nonascii-16          714.8m ± 11%   657.4m ± 14%   -8.03% (p=0.005 n=10)
DecodeUtf16/Big5/subtitles-16          2.348 ± 11%    2.513 ± 10%        ~ (p=0.105 n=10)
DecodeUtf16/Big5/web-16                2.346 ± 16%    2.484 ± 28%        ~ (p=0.315 n=10)
DecodeUtf16/Big5/subtitles-256         1.050 ± 21%    1.020 ± 29%        ~ (p=0.393 n=10)
DecodeUtf16/Big5/ascii-256             16.01 ± 23%    14.92 ± 20%        ~ (p=0.353 n=10)
DecodeUtf16/Big5/csv-256               1.027 ± 19%    1.048 ± 24%        ~ (p=0.529 n=10)
DecodeUtf16/Big5/invalid-256          285.1m ± 26%   448.4m ± 25%  +57.32% (p=0.000 n=10)
DecodeUtf16/Big5/mail-256              1.990 ± 16%    1.948 ± 24%        ~ (p=0.631 n=10)
DecodeUtf16/Big5/mixed-256            512.0m ±  6%   500.2m ±  2%        ~ (p=0.052 n=10)
DecodeUtf16/Big5/nonascii-256         854.0m ± 13%   852.8m ± 24%        ~ (p=1.000 n=10)
DecodeUtf16/Big5/web-256               2.095 ± 18%    2.048 ± 13%        ~ (p=0.631 n=10)
DecodeUtf16/Big5/csv-4096             961.5m ± 32%   927.4m ± 26%        ~ (p=1.000 n=10)
DecodeUtf16/Big5/ascii-4096            22.33 ± 25%    22.59 ± 23%        ~ (p=0.684 n=10)
DecodeUtf16/Big5/invalid-4096         325.9m ± 14%   484.9m ± 27%  +48.79% (p=0.000 n=10)
DecodeUtf16/Big5/mail-4096             1.198 ± 17%    1.220 ±  9%        ~ (p=0.684 n=10)
DecodeUtf16/Big5/mixed-4096           502.1m ± 25%   508.2m ± 25%        ~ (p=0.739 n=10)
DecodeUtf16/Big5/nonascii-4096        902.4m ± 22%   866.7m ± 13%        ~ (p=0.481 n=10)
DecodeUtf16/Big5/subtitles-4096       923.0m ± 20%   966.9m ± 29%        ~ (p=0.853 n=10)
DecodeUtf16/Big5/web-4096             947.7m ± 19%   949.8m ± 21%        ~ (p=0.579 n=10)
DecodeUtf16/Big5/csv-65536            907.1m ± 29%   910.1m ± 28%        ~ (p=0.739 n=10)
DecodeUtf16/Big5/subtitles-65536      946.1m ± 26%   929.0m ± 18%        ~ (p=0.436 n=10)
DecodeUtf16/Big5/web-65536            841.9m ±  8%   839.8m ±  9%        ~ (p=0.912 n=10)
DecodeUtf16/Big5/ascii-65536           21.54 ± 30%    22.14 ± 11%        ~ (p=1.000 n=10)
DecodeUtf16/Big5/invalid-65536        191.6m ± 22%   210.2m ± 23%        ~ (p=0.190 n=10)
DecodeUtf16/Big5/mail-65536            1.123 ±  4%    1.098 ±  6%        ~ (p=0.218 n=10)
DecodeUtf16/Big5/mixed-65536          567.7m ± 16%   530.6m ± 20%        ~ (p=0.436 n=10)
DecodeUtf16/Big5/nonascii-65536       895.0m ± 27%   911.2m ± 26%        ~ (p=0.617 n=10)
DecodeUtf8/EUC-KR/ascii-16             2.900 ± 24%    2.931 ± 20%        ~ (p=0.912 n=10)
DecodeUtf8/EUC-KR/csv-16               2.926 ± 26%    2.819 ± 16%        ~ (p=0.165 n=10)
DecodeUtf8/EUC-KR/invalid-16          468.6m ± 22%   557.2m ± 12%  +18.91% (p=0.011 n=10)
DecodeUtf8/EUC-KR/mail-16              2.902 ± 19%    2.930 ± 11%        ~ (p=0.971 n=10)
DecodeUtf8/EUC-KR/mixed-16            774.5m ± 11%   799.4m ± 21%        ~ (p=0.631 n=10)
DecodeUtf8/EUC-KR/nonascii-16         757.2m ±  8%   758.3m ± 23%        ~ (p=0.796 n=10)
DecodeUtf8/EUC-KR/subtitles-16         2.950 ±  3%    2.920 ±  4%        ~ (p=0.579 n=10)
DecodeUtf8/EUC-KR/web-16               2.892 ± 16%    2.896 ±  9%        ~ (p=0.971 n=10)
DecodeUtf8/EUC-KR/csv-256              1.102 ±  6%    1.108 ± 16%        ~ (p=0.631 n=10)
DecodeUtf8/EUC-KR/ascii-256            17.62 ± 12%    17.29 ± 10%        ~ (p=0.280 n=10)
DecodeUtf8/EUC-KR/invalid-256         337.1m ± 26%   558.1m ± 26%  +65.60% (p=0.000 n=10)
DecodeUtf8/EUC-KR/mail-256             2.058 ± 23%    2.038 ± 27%        ~ (p=0.739 n=10)
DecodeUtf8/EUC-KR/mixed-256           571.6m ± 13%   525.2m ± 23%        ~ (p=0.325 n=10)
DecodeUtf8/EUC-KR/nonascii-256        939.6m ± 20%   923.5m ± 16%        ~ (p=0.617 n=10)
DecodeUtf8/EUC-KR/subtitles-256        1.077 ± 28%    1.033 ± 29%        ~ (p=0.190 n=10)
DecodeUtf8/EUC-KR/web-256              2.385 ±  5%    2.366 ± 21%        ~ (p=0.631 n=10)
DecodeUtf8/EUC-KR/subtitles-4096     1008.4m ± 19%   987.1m ± 26%        ~ (p=0.739 n=10)
DecodeUtf8/EUC-KR/ascii-4096           22.55 ± 20%    22.24 ± 26%        ~ (p=0.436 n=10)
DecodeUtf8/EUC-KR/csv-4096            906.7m ±  7%   886.1m ± 26%        ~ (p=0.247 n=10)
DecodeUtf8/EUC-KR/invalid-4096        302.3m ± 12%   517.6m ± 27%  +71.24% (p=0.000 n=10)
DecodeUtf8/EUC-KR/mail-4096            1.122 ± 28%    1.075 ± 30%        ~ (p=0.247 n=10)
DecodeUtf8/EUC-KR/mixed-4096          499.1m ± 14%   493.0m ±  4%        ~ (p=0.247 n=10)
DecodeUtf8/EUC-KR/nonascii-4096       942.6m ± 26%   946.5m ± 27%        ~ (p=1.000 n=10)
DecodeUtf8/EUC-KR/web-4096             1.150 ± 29%    1.118 ± 30%        ~ (p=0.684 n=10)
DecodeUtf8/EUC-KR/ascii-65536          24.86 ± 29%    24.81 ± 29%        ~ (p=0.853 n=10)
DecodeUtf8/EUC-KR/csv-65536           795.1m ± 23%   697.5m ± 28%  -12.28% (p=0.009 n=10)
DecodeUtf8/EUC-KR/invalid-65536       188.0m ± 23%   219.6m ± 20%        ~ (p=0.052 n=10)
DecodeUtf8/EUC-KR/mail-65536          632.7m ±  4%   611.0m ± 24%        ~ (p=0.579 n=10)
DecodeUtf8/EUC-KR/mixed-65536         495.7m ± 21%   493.7m ± 26%        ~ (p=0.912 n=10)
DecodeUtf8/EUC-KR/nonascii-65536      931.3m ±  2%   919.5m ±  8%        ~ (p=0.393 n=10)
DecodeUtf8/EUC-KR/subtitles-65536     618.6m ±  5%   580.1m ± 10%   -6.22% (p=0.002 n=10)
DecodeUtf8/EUC-KR/web-65536           689.2m ± 28%   639.6m ± 29%   -7.20% (p=0.043 n=10)
DecodeUtf16/EUC-KR/ascii-16            2.545 ± 18%    2.494 ± 30%        ~ (p=0.353 n=10)
DecodeUtf16/EUC-KR/csv-16              2.519 ± 25%    2.508 ± 15%        ~ (p=0.986 n=10)
DecodeUtf16/EUC-KR/invalid-16         471.2m ± 19%   566.4m ± 13%  +20.18% (p=0.015 n=10)
DecodeUtf16/EUC-KR/mail-16             2.472 ± 22%    2.416 ± 26%        ~ (p=1.000 n=10)
DecodeUtf16/EUC-KR/mixed-16           833.9m ± 23%   807.1m ± 24%        ~ (p=0.684 n=10)
DecodeUtf16/EUC-KR/nonascii-16        849.5m ± 20%   915.0m ± 11%        ~ (p=0.315 n=10)
DecodeUtf16/EUC-KR/subtitles-16        2.527 ± 26%    2.459 ± 32%        ~ (p=1.000 n=10)
DecodeUtf16/EUC-KR/web-16              2.380 ± 33%    2.389 ± 11%        ~ (p=0.739 n=10)
DecodeUtf16/EUC-KR/csv-256             1.310 ± 26%    1.357 ± 28%        ~ (p=0.143 n=10)
DecodeUtf16/EUC-KR/ascii-256           15.07 ± 30%    16.83 ± 29%        ~ (p=0.165 n=10)
DecodeUtf16/EUC-KR/invalid-256        343.1m ± 28%   575.9m ± 24%  +67.85% (p=0.000 n=10)
DecodeUtf16/EUC-KR/mail-256            2.092 ± 27%    2.396 ± 28%        ~ (p=0.315 n=10)
DecodeUtf16/EUC-KR/mixed-256          518.8m ± 28%   517.7m ± 10%        ~ (p=0.912 n=10)
DecodeUtf16/EUC-KR/nonascii-256        1.213 ± 16%    1.209 ±  8%        ~ (p=0.684 n=10)
DecodeUtf16/EUC-KR/subtitles-256       1.140 ±  4%    1.342 ± 16%  +17.70% (p=0.035 n=10)
DecodeUtf16/EUC-KR/web-256             2.550 ± 26%    2.887 ± 23%  +13.21% (p=0.029 n=10)
DecodeUtf16/EUC-KR/subtitles-4096      1.152 ± 23%    1.241 ± 28%        ~ (p=0.063 n=10)
DecodeUtf16/EUC-KR/ascii-4096          21.53 ± 19%    22.58 ± 26%        ~ (p=0.353 n=10)
DecodeUtf16/EUC-KR/csv-4096            1.020 ± 25%    1.089 ±  7%        ~ (p=0.315 n=10)
DecodeUtf16/EUC-KR/invalid-4096       313.5m ± 26%   521.2m ± 28%  +66.27% (p=0.000 n=10)
DecodeUtf16/EUC-KR/mail-4096           1.240 ± 22%    1.347 ± 26%   +8.62% (p=0.041 n=10)
DecodeUtf16/EUC-KR/mixed-4096         518.5m ± 16%   517.5m ± 21%        ~ (p=0.927 n=10)
DecodeUtf16/EUC-KR/nonascii-4096       1.327 ± 28%    1.345 ± 26%        ~ (p=0.912 n=10)
DecodeUtf16/EUC-KR/web-4096            1.384 ± 17%    1.385 ± 25%        ~ (p=0.529 n=10)
DecodeUtf16/EUC-KR/ascii-65536         24.87 ± 26%    24.39 ± 31%        ~ (p=0.631 n=10)
DecodeUtf16/EUC-KR/csv-65536           1.036 ± 25%    1.111 ± 25%        ~ (p=0.631 n=10)
DecodeUtf16/EUC-KR/invalid-65536      198.6m ± 20%   238.8m ± 18%        ~ (p=0.050 n=10)
DecodeUtf16/EUC-KR/mail-65536         776.7m ± 16%   821.0m ± 21%        ~ (p=0.796 n=10)
DecodeUtf16/EUC-KR/mixed-65536        526.1m ± 25%   615.0m ± 18%        ~ (p=0.271 n=10)
DecodeUtf16/EUC-KR/nonascii-65536      1.508 ± 16%    1.424 ± 22%        ~ (p=0.481 n=10)
DecodeUtf16/EUC-KR/subtitles-65536    705.1m ± 15%   690.1m ± 16%        ~ (p=0.631 n=10)
DecodeUtf16/EUC-KR/web-65536          702.5m ± 25%   654.3m ± 17%        ~ (p=0.123 n=10)
geomean                                1.222          1.280         +4.81%
```

`base64` and `shared64`, EUC-KR's encoder:

```
                                   │    base64    │               shared64               │
                                   │     GB/s     │     GB/s       vs base               │
EncodeUtf8/EUC-KR/ascii-16            2.760 ± 18%     2.887 ± 18%       ~ (p=0.218 n=10)
EncodeUtf8/EUC-KR/csv-16              3.096 ± 16%     2.953 ± 16%       ~ (p=1.000 n=10)
EncodeUtf8/EUC-KR/invalid-16         568.3m ± 19%    565.0m ±  9%       ~ (p=0.912 n=10)
EncodeUtf8/EUC-KR/mail-16             2.608 ±  3%     2.644 ±  9%       ~ (p=0.481 n=10)
EncodeUtf8/EUC-KR/mixed-16           599.6m ± 17%    598.0m ± 20%       ~ (p=0.684 n=10)
EncodeUtf8/EUC-KR/nonascii-16        560.3m ± 28%    614.3m ± 25%       ~ (p=1.000 n=10)
EncodeUtf8/EUC-KR/subtitles-16        2.729 ± 24%     2.813 ± 20%       ~ (p=0.739 n=10)
EncodeUtf8/EUC-KR/web-16              2.853 ± 20%     2.828 ± 38%       ~ (p=0.631 n=10)
EncodeUtf8/EUC-KR/csv-256            911.4m ± 16%    916.9m ± 14%       ~ (p=0.971 n=10)
EncodeUtf8/EUC-KR/ascii-256           16.12 ± 21%     15.52 ±  8%       ~ (p=0.280 n=10)
EncodeUtf8/EUC-KR/invalid-256        527.1m ± 10%    542.4m ± 10%       ~ (p=0.684 n=10)
EncodeUtf8/EUC-KR/mail-256            1.465 ± 22%     1.428 ± 19%       ~ (p=0.218 n=10)
EncodeUtf8/EUC-KR/mixed-256          461.9m ± 25%    459.8m ±  6%       ~ (p=0.315 n=10)
EncodeUtf8/EUC-KR/nonascii-256       578.8m ± 28%    592.7m ± 25%       ~ (p=0.315 n=10)
EncodeUtf8/EUC-KR/subtitles-256      805.8m ± 28%    799.7m ± 10%       ~ (p=0.494 n=10)
EncodeUtf8/EUC-KR/web-256             1.655 ± 29%     1.658 ± 30%       ~ (p=0.631 n=10)
EncodeUtf8/EUC-KR/subtitles-4096     760.6m ± 25%    750.3m ± 27%       ~ (p=0.796 n=10)
EncodeUtf8/EUC-KR/ascii-4096          22.81 ± 26%     23.55 ± 25%       ~ (p=0.280 n=10)
EncodeUtf8/EUC-KR/csv-4096           671.7m ± 24%    663.6m ± 22%       ~ (p=0.542 n=10)
EncodeUtf8/EUC-KR/invalid-4096       445.9m ± 24%    445.5m ± 23%       ~ (p=0.912 n=10)
EncodeUtf8/EUC-KR/mail-4096          809.7m ± 27%    803.0m ± 27%       ~ (p=0.684 n=10)
EncodeUtf8/EUC-KR/mixed-4096         495.4m ± 24%    495.9m ± 24%       ~ (p=0.912 n=10)
EncodeUtf8/EUC-KR/nonascii-4096      584.1m ± 25%    567.9m ± 28%       ~ (p=0.912 n=10)
EncodeUtf8/EUC-KR/web-4096           840.4m ± 26%    846.6m ± 23%       ~ (p=0.912 n=10)
EncodeUtf8/EUC-KR/ascii-65536         25.28 ± 28%     25.36 ± 26%       ~ (p=0.529 n=10)
EncodeUtf8/EUC-KR/csv-65536          547.4m ± 19%    545.4m ± 27%       ~ (p=0.971 n=10)
EncodeUtf8/EUC-KR/invalid-65536      243.9m ± 22%    243.5m ± 19%       ~ (p=0.631 n=10)
EncodeUtf8/EUC-KR/mail-65536         516.8m ± 25%    533.2m ± 17%       ~ (p=0.739 n=10)
EncodeUtf8/EUC-KR/mixed-65536        465.8m ± 30%    474.8m ± 35%       ~ (p=0.811 n=10)
EncodeUtf8/EUC-KR/nonascii-65536     527.4m ± 24%    566.0m ± 26%       ~ (p=0.724 n=10)
EncodeUtf8/EUC-KR/subtitles-65536    515.7m ± 18%    530.7m ± 20%       ~ (p=0.529 n=10)
EncodeUtf8/EUC-KR/web-65536          543.8m ± 25%    539.5m ± 27%       ~ (p=0.986 n=10)
EncodeUtf16/EUC-KR/ascii-16           4.831 ±  5%     4.744 ±  4%       ~ (p=0.631 n=10)
EncodeUtf16/EUC-KR/csv-16             4.716 ± 10%     4.716 ± 15%       ~ (p=0.853 n=10)
EncodeUtf16/EUC-KR/invalid-16        697.5m ± 25%    795.1m ± 19%       ~ (p=0.075 n=10)
EncodeUtf16/EUC-KR/mail-16            4.940 ± 20%     5.611 ± 16%       ~ (p=0.280 n=10)
EncodeUtf16/EUC-KR/mixed-16          997.6m ± 25%   1033.3m ± 23%       ~ (p=0.971 n=10)
EncodeUtf16/EUC-KR/nonascii-16       754.0m ± 21%    759.2m ± 21%       ~ (p=0.739 n=10)
EncodeUtf16/EUC-KR/subtitles-16       4.802 ± 22%     4.718 ± 24%       ~ (p=0.529 n=10)
EncodeUtf16/EUC-KR/web-16             4.734 ±  8%     4.836 ±  7%       ~ (p=0.529 n=10)
EncodeUtf16/EUC-KR/csv-256            1.353 ± 18%     1.339 ±  4%       ~ (p=0.971 n=10)
EncodeUtf16/EUC-KR/ascii-256          30.33 ± 18%     29.67 ± 23%       ~ (p=0.971 n=10)
EncodeUtf16/EUC-KR/invalid-256       671.7m ± 24%    674.4m ±  9%       ~ (p=0.912 n=10)
EncodeUtf16/EUC-KR/mail-256           2.891 ± 24%     2.914 ± 21%       ~ (p=0.912 n=10)
EncodeUtf16/EUC-KR/mixed-256         496.0m ± 15%    494.9m ± 11%       ~ (p=0.853 n=10)
EncodeUtf16/EUC-KR/nonascii-256      851.2m ± 39%    853.6m ± 23%       ~ (p=0.739 n=10)
EncodeUtf16/EUC-KR/subtitles-256      1.326 ± 19%     1.354 ± 19%       ~ (p=0.631 n=10)
EncodeUtf16/EUC-KR/web-256            3.380 ± 25%     3.373 ± 25%       ~ (p=0.971 n=10)
EncodeUtf16/EUC-KR/subtitles-4096     1.116 ± 28%     1.127 ± 25%       ~ (p=0.796 n=10)
EncodeUtf16/EUC-KR/ascii-4096         44.39 ± 19%     44.05 ± 22%       ~ (p=0.796 n=10)
EncodeUtf16/EUC-KR/csv-4096          955.1m ± 23%    919.4m ± 26%  -3.74% (p=0.015 n=10)
EncodeUtf16/EUC-KR/invalid-4096      553.1m ± 31%    556.9m ± 15%       ~ (p=0.796 n=10)
EncodeUtf16/EUC-KR/mail-4096          1.260 ± 25%     1.219 ± 28%       ~ (p=0.315 n=10)
EncodeUtf16/EUC-KR/mixed-4096        473.1m ± 26%    468.1m ± 27%       ~ (p=0.393 n=10)
EncodeUtf16/EUC-KR/nonascii-4096     900.1m ± 24%    896.5m ± 27%       ~ (p=0.739 n=10)
EncodeUtf16/EUC-KR/web-4096           1.309 ± 25%     1.317 ± 17%       ~ (p=1.000 n=10)
EncodeUtf16/EUC-KR/ascii-65536        42.32 ± 26%     41.55 ± 33%       ~ (p=0.315 n=10)
EncodeUtf16/EUC-KR/csv-65536         884.8m ± 16%    840.2m ± 21%       ~ (p=0.739 n=10)
EncodeUtf16/EUC-KR/invalid-65536     274.8m ± 25%    275.1m ± 20%       ~ (p=0.912 n=10)
EncodeUtf16/EUC-KR/mail-65536        842.5m ± 23%    806.4m ± 24%       ~ (p=0.393 n=10)
EncodeUtf16/EUC-KR/mixed-65536       572.4m ± 21%    505.6m ± 19%       ~ (p=0.481 n=10)
EncodeUtf16/EUC-KR/nonascii-65536    885.3m ± 27%    890.1m ± 28%       ~ (p=0.869 n=10)
EncodeUtf16/EUC-KR/subtitles-65536   773.5m ± 26%    762.7m ± 27%       ~ (p=0.315 n=10)
EncodeUtf16/EUC-KR/web-65536         852.9m ±  3%    852.8m ± 10%       ~ (p=0.853 n=10)
geomean                               1.346           1.349        +0.29%
```
