# Shift_JIS decode with one check of the lead byte, 2026-12-25

`sjisPair` in `src/japanese.zig` checked a lead byte against both ranges the
fast path wants, 0x81 to 0x9F and 0xE0 to 0xEA. Now it checks only for
half-width katakana, 0xA0 to 0xDF: 0x80 and the bytes from 0xFD give a pointer
past the index, which the table's bounds check already answers with 0, and the
private use leads give empty cells. Decoding is **4.4% faster to UTF-8 and 7.4%
to UTF-16** (geometric means), with less code.

Shift_JIS decode to UTF-8 is still 0.75-0.96x encoding_rs on 12 rows from 64
bytes to 4 KiB, and faster from 64 KiB.

## Method

`old` is `47acfef`, `zig` the same with this change, `rust` encoding_rs
0.8.44. ReleaseFast for the host, Zig 0.17.1, Intel(R) Xeon(R) Processor @
2.60GHz (Ice Lake server, 4 vCPUs) in an orb, a shared host, with nothing else
running in it. `just bench-compare`'s harness, all 88 Shift_JIS decode rows: the
arms pinned to the last core with `taskset`, each row timed by every arm back to
back in rotating order, 8 rounds of 20 ms samples.

## Raw output

benchstat, in GB/s:

```text
                                       │     GB/s      │     GB/s       vs base               │     GB/s       vs base               │
DecodeUtf8/Shift_JIS/ascii-16              1.716 ± 15%     1.696 ± 52%        ~ (p=0.645 n=8)     1.140 ± 53%  -33.58% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/csv-16                1.671 ± 51%     1.787 ± 22%   +6.94% (p=0.010 n=8)     1.138 ± 58%  -31.89% (p=0.028 n=8)
DecodeUtf8/Shift_JIS/invalid-16           323.6m ± 10%    346.9m ± 24%        ~ (p=0.442 n=8)    197.6m ± 39%  -38.93% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mail-16               1.588 ± 26%     1.452 ± 29%        ~ (p=0.721 n=8)     1.088 ± 37%  -31.48% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mixed-16             454.6m ± 25%    521.7m ± 34%  +14.76% (p=0.021 n=8)    336.1m ± 34%  -26.06% (p=0.001 n=8)
DecodeUtf8/Shift_JIS/nonascii-16          379.4m ± 14%    418.5m ± 20%  +10.30% (p=0.038 n=8)    403.4m ± 34%        ~ (p=0.442 n=8)
DecodeUtf8/Shift_JIS/subtitles-16          1.696 ± 48%     1.707 ± 44%        ~ (p=0.574 n=8)     1.135 ± 50%  -33.08% (p=0.007 n=8)
DecodeUtf8/Shift_JIS/web-16                1.663 ± 48%     1.603 ± 17%        ~ (p=0.798 n=8)     1.101 ± 27%  -33.81% (p=0.005 n=8)
DecodeUtf8/Shift_JIS/subtitles-64         837.7m ± 21%    890.9m ± 18%        ~ (p=0.130 n=8)   1041.6m ± 35%  +24.34% (p=0.020 n=8)
DecodeUtf8/Shift_JIS/ascii-64              5.621 ± 31%     5.722 ± 41%        ~ (p=0.878 n=8)     3.173 ± 16%  -43.55% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/csv-64                1.088 ± 18%     1.214 ± 20%        ~ (p=0.195 n=8)     1.198 ± 27%        ~ (p=0.878 n=8)
DecodeUtf8/Shift_JIS/invalid-64           346.8m ± 19%    349.0m ± 11%        ~ (p=0.798 n=8)    261.1m ± 20%  -24.72% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mail-64               5.509 ± 20%     5.516 ± 20%        ~ (p=0.721 n=8)     3.282 ± 27%  -40.41% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mixed-64             532.2m ± 31%    587.1m ± 21%        ~ (p=0.234 n=8)    371.1m ± 29%  -30.28% (p=0.002 n=8)
DecodeUtf8/Shift_JIS/nonascii-64          438.4m ± 44%    435.1m ± 38%        ~ (p=1.000 n=8)    531.1m ± 46%        ~ (p=0.161 n=8)
DecodeUtf8/Shift_JIS/web-64                5.118 ± 38%     5.278 ± 16%        ~ (p=0.442 n=8)     3.160 ± 29%  -38.25% (p=0.007 n=8)
DecodeUtf8/Shift_JIS/subtitles-256        663.9m ± 14%    691.9m ±  8%        ~ (p=0.225 n=8)    717.0m ± 37%        ~ (p=0.487 n=8)
DecodeUtf8/Shift_JIS/ascii-256            13.189 ± 24%    12.858 ± 24%        ~ (p=0.645 n=8)     6.489 ± 48%  -50.80% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/csv-256              618.3m ± 14%    623.0m ± 19%        ~ (p=0.382 n=8)    743.1m ± 31%  +20.19% (p=0.010 n=8)
DecodeUtf8/Shift_JIS/invalid-256          398.4m ±  9%    400.6m ± 39%        ~ (p=0.721 n=8)    307.0m ± 44%  -22.94% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mail-256             934.3m ± 49%   1047.6m ± 53%        ~ (p=0.161 n=8)   1139.6m ± 40%        ~ (p=0.130 n=8)
DecodeUtf8/Shift_JIS/mixed-256            589.9m ± 11%    601.8m ± 35%        ~ (p=0.721 n=8)    354.0m ± 22%  -39.99% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/nonascii-256         458.8m ± 30%    468.1m ± 41%        ~ (p=0.442 n=8)    518.9m ± 24%  +13.10% (p=0.005 n=8)
DecodeUtf8/Shift_JIS/web-256               1.327 ± 11%     1.397 ± 24%        ~ (p=0.130 n=8)     1.482 ± 22%  +11.65% (p=0.010 n=8)
DecodeUtf8/Shift_JIS/subtitles-4096       595.3m ± 23%    608.1m ± 26%        ~ (p=0.065 n=8)    760.8m ± 44%  +27.79% (p=0.010 n=8)
DecodeUtf8/Shift_JIS/web-4096             518.8m ± 30%    543.5m ± 10%   +4.76% (p=0.010 n=8)    670.1m ± 24%  +29.15% (p=0.005 n=8)
DecodeUtf8/Shift_JIS/ascii-4096           20.997 ± 41%    21.386 ± 13%        ~ (p=0.878 n=8)     9.016 ± 11%  -57.06% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/csv-4096             510.7m ±  9%    561.5m ±  7%   +9.95% (p=0.003 n=8)    661.6m ±  9%  +29.55% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/invalid-4096         370.2m ± 11%    386.1m ± 16%        ~ (p=0.169 n=8)    278.2m ± 15%  -24.85% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mail-4096            597.0m ± 20%    630.0m ± 18%        ~ (p=0.065 n=8)    771.1m ± 17%  +29.16% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mixed-4096           598.6m ± 14%    632.6m ± 21%   +5.68% (p=0.028 n=8)    352.8m ± 25%  -41.08% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/nonascii-4096        458.4m ± 37%    478.5m ± 36%        ~ (p=0.083 n=8)    638.4m ± 34%  +39.27% (p=0.007 n=8)
DecodeUtf8/Shift_JIS/csv-65536            550.1m ± 34%    575.2m ± 38%   +4.56% (p=0.010 n=8)    302.0m ± 22%  -45.11% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/web-65536            478.8m ± 31%    494.4m ± 18%        ~ (p=0.328 n=8)    247.3m ± 27%  -48.34% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/ascii-65536           23.25 ± 16%     24.35 ±  8%        ~ (p=0.130 n=8)     10.06 ± 18%  -56.76% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/invalid-65536        134.8m ± 10%    135.3m ±  3%        ~ (p=0.934 n=8)    102.5m ±  4%  -24.00% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mail-65536           614.2m ±  5%    635.1m ± 16%        ~ (p=0.382 n=8)    325.9m ±  6%  -46.93% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mixed-65536          598.6m ± 14%    616.2m ± 15%        ~ (p=0.442 n=8)    216.7m ± 14%  -63.80% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/nonascii-65536       466.4m ± 11%    493.0m ± 13%        ~ (p=0.195 n=8)    239.2m ±  2%  -48.71% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/subtitles-65536      580.1m ± 10%    609.2m ±  4%   +5.02% (p=0.004 n=8)    292.0m ±  5%  -49.67% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/web-1048576          466.1m ± 31%    496.1m ±  4%   +6.44% (p=0.015 n=8)    245.5m ±  3%  -47.32% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/ascii-1048576        15.128 ± 13%    15.514 ± 22%        ~ (p=0.798 n=8)     9.085 ±  9%  -39.94% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/mixed-1048576        547.5m ± 15%    634.5m ±  8%  +15.89% (p=0.010 n=8)    218.8m ± 13%  -60.05% (p=0.000 n=8)
DecodeUtf8/Shift_JIS/nonascii-1048576     459.4m ± 21%    475.6m ± 31%        ~ (p=0.505 n=8)    233.8m ±  7%  -49.11% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/ascii-16             1.528 ± 24%     1.609 ± 29%        ~ (p=0.382 n=8)     1.110 ± 28%  -27.37% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/csv-16               1.539 ± 39%     1.617 ± 33%   +5.01% (p=0.021 n=8)     1.103 ± 12%  -28.36% (p=0.010 n=8)
DecodeUtf16/Shift_JIS/invalid-16          388.3m ± 26%    384.9m ± 18%        ~ (p=0.721 n=8)    186.9m ± 19%  -51.89% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/mail-16              1.602 ±  8%     1.628 ± 12%        ~ (p=0.195 n=8)     1.076 ± 12%  -32.84% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/mixed-16            593.1m ± 59%    593.2m ± 57%        ~ (p=0.505 n=8)    330.4m ± 58%  -44.29% (p=0.007 n=8)
DecodeUtf16/Shift_JIS/nonascii-16         477.5m ± 18%    584.5m ± 23%  +22.41% (p=0.030 n=8)    388.8m ± 15%  -18.57% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/subtitles-16         1.600 ± 20%     1.523 ± 45%        ~ (p=0.959 n=8)     1.085 ± 54%  -32.17% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/web-16               1.558 ±  5%     1.639 ± 18%        ~ (p=0.234 n=8)     1.124 ± 16%  -27.85% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/subtitles-64       1127.3m ±  8%   1242.0m ± 21%        ~ (p=0.083 n=8)    941.0m ± 11%  -16.52% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/ascii-64             5.302 ± 25%     5.442 ± 13%        ~ (p=0.234 n=8)     3.133 ± 16%  -40.90% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/csv-64               1.557 ±  9%     1.758 ± 12%  +12.92% (p=0.010 n=8)     1.158 ± 16%  -25.63% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/invalid-64          420.2m ± 31%    450.4m ± 27%        ~ (p=0.161 n=8)    259.0m ±  8%  -38.37% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/mail-64              5.175 ± 40%     5.117 ± 34%        ~ (p=0.959 n=8)     3.155 ± 50%  -39.03% (p=0.002 n=8)
DecodeUtf16/Shift_JIS/mixed-64            757.8m ± 18%    837.0m ± 14%  +10.44% (p=0.010 n=8)    347.2m ± 26%  -54.18% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/nonascii-64         641.6m ±  4%    711.2m ±  6%  +10.86% (p=0.000 n=8)    516.6m ± 29%  -19.48% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/web-64               4.744 ± 14%     5.045 ± 10%        ~ (p=0.442 n=8)     3.072 ± 25%  -35.24% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/subtitles-256       960.6m ± 26%   1069.9m ± 17%  +11.37% (p=0.038 n=8)    712.1m ± 30%  -25.87% (p=0.002 n=8)
DecodeUtf16/Shift_JIS/ascii-256           12.240 ± 14%    12.778 ± 37%        ~ (p=0.442 n=8)     6.233 ±  9%  -49.07% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/csv-256             872.9m ± 21%    931.5m ± 34%        ~ (p=0.279 n=8)    714.9m ± 12%  -18.09% (p=0.005 n=8)
DecodeUtf16/Shift_JIS/invalid-256         449.8m ± 26%    537.8m ± 32%  +19.56% (p=0.028 n=8)    315.8m ± 35%  -29.79% (p=0.002 n=8)
DecodeUtf16/Shift_JIS/mail-256             1.474 ± 30%     1.535 ± 25%        ~ (p=0.382 n=8)     1.120 ± 32%  -23.99% (p=0.003 n=8)
DecodeUtf16/Shift_JIS/mixed-256           851.2m ± 31%    866.2m ± 37%        ~ (p=0.328 n=8)    354.0m ± 37%  -58.41% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/nonascii-256        654.0m ± 46%    732.4m ± 30%        ~ (p=0.105 n=8)    477.9m ± 43%  -26.91% (p=0.007 n=8)
DecodeUtf16/Shift_JIS/web-256              1.671 ± 43%     1.721 ± 29%        ~ (p=0.721 n=8)     1.385 ± 42%  -17.15% (p=0.038 n=8)
DecodeUtf16/Shift_JIS/subtitles-4096      733.5m ± 20%    867.5m ± 41%        ~ (p=0.065 n=8)    711.2m ± 30%        ~ (p=0.574 n=8)
DecodeUtf16/Shift_JIS/web-4096            750.0m ± 19%    817.5m ± 20%        ~ (p=0.161 n=8)    661.9m ± 20%  -11.75% (p=0.010 n=8)
DecodeUtf16/Shift_JIS/ascii-4096          18.619 ± 30%    21.017 ±  9%  +12.88% (p=0.001 n=8)     7.965 ±  8%  -57.22% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/csv-4096            752.3m ± 43%    801.0m ± 21%        ~ (p=0.328 n=8)    640.9m ± 42%  -14.81% (p=0.007 n=8)
DecodeUtf16/Shift_JIS/invalid-4096        439.9m ± 35%    504.5m ± 49%        ~ (p=0.065 n=8)    300.6m ± 54%  -31.67% (p=0.003 n=8)
DecodeUtf16/Shift_JIS/mail-4096           819.8m ± 38%    915.2m ± 40%        ~ (p=0.328 n=8)    746.3m ± 25%        ~ (p=0.279 n=8)
DecodeUtf16/Shift_JIS/mixed-4096          835.9m ± 33%    845.5m ± 12%        ~ (p=0.645 n=8)    360.5m ±  9%  -56.87% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/nonascii-4096       693.8m ± 15%    782.1m ± 25%  +12.74% (p=0.050 n=8)    601.6m ± 19%  -13.28% (p=0.003 n=8)
DecodeUtf16/Shift_JIS/csv-65536           680.2m ± 17%    838.1m ± 49%  +23.21% (p=0.021 n=8)    334.2m ± 16%  -50.86% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/web-65536           633.6m ± 45%    745.8m ± 21%  +17.73% (p=0.038 n=8)    265.9m ±  9%  -58.02% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/ascii-65536         21.256 ± 14%    19.179 ±  4%        ~ (p=0.083 n=8)     8.202 ± 12%  -61.41% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/invalid-65536       144.5m ± 11%    137.2m ± 11%        ~ (p=0.505 n=8)    109.0m ± 26%  -24.54% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/mail-65536          861.9m ± 11%    922.0m ± 33%        ~ (p=0.195 n=8)    357.9m ± 18%  -58.47% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/mixed-65536         839.9m ± 59%    969.4m ± 61%  +15.41% (p=0.007 n=8)    229.5m ±  2%  -72.67% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/nonascii-65536      664.9m ± 57%    781.9m ± 59%  +17.60% (p=0.028 n=8)    274.2m ± 34%  -58.76% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/subtitles-65536     790.3m ± 51%    928.6m ± 51%        ~ (p=0.130 n=8)    314.9m ± 33%  -60.15% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/web-1048576         682.5m ± 13%    697.1m ± 15%        ~ (p=0.574 n=8)    271.8m ± 13%  -60.18% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/ascii-1048576        9.980 ± 10%     9.939 ± 10%        ~ (p=0.574 n=8)     7.824 ± 23%  -21.60% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/mixed-1048576       828.1m ± 36%    870.0m ± 11%        ~ (p=0.130 n=8)    227.8m ±  9%  -72.49% (p=0.000 n=8)
DecodeUtf16/Shift_JIS/nonascii-1048576    639.2m ± 30%    775.6m ± 39%        ~ (p=0.065 n=8)    252.2m ± 18%  -60.54% (p=0.000 n=8)
geomean                                    1.059           1.122         +5.89%                  700.9m        -33.83%
```
