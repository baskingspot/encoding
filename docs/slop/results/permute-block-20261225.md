# Single-byte decode with AVX-512 after the Zig 0.17 port, 2026-12-25

`permuteBlock` in `src/single_byte.zig` loaded its table with
`const t: [4]@Vector(32, u16) = @bitCast(table.*);`. Zig 0.16 compiled that
to four loads. Zig 0.17.1 compiles it to about 2,000 scalar moves and shifts,
once per block of 16 bytes, so since the port (`4c4a7eb`) single-byte
decoding with AVX-512 ran at 0.03-0.04x encoding_rs's speed. Reading the
table through a pointer cast gives the loads back: **87x faster, 3.0x
encoding_rs to UTF-16 and 3.25x to UTF-8** (geometric means).

The tests could not see it: the output was right. After a Zig upgrade, run
`just arms="rust zig" bench-compare` before trusting the port.
`@bitCast` between an array of vectors and an array is the pattern to look
for; utf v0.2.5's `convert.zig` works around the same thing.

## Method

`old` is `fd61cae`, `zig` is `7016bf8` with this change, `rust` is
encoding_rs 0.8.44. ReleaseFast for the host, Zig 0.17.1. Intel(R) Xeon(R)
Processor @ 2.60GHz (Ice Lake server, 4 vCPUs, AVX-512) in an orb, a shared
host. `just bench-compare`'s harness: the arms as servers pinned to the last
core with `taskset`, each row timed by every arm back to back in rotating
order, 5 rounds of 20 ms samples. Rows: `web` at 16, 256, 4096, and 65536
bytes and `nonascii` at 65536, for every encoding and operation, 800 in all.
Ratios are medians of the rounds' paired ratios, above 1 faster. All arms'
output matched encoding_rs's.

The other families did not change beyond the noise of 5 short rounds on a
shared host.

## Raw output

The columns after the row's name are GB/s: old, zig, and rust in the first
list; zig and rust in the last.

```text
op family rows new/old min max | old/rust new/rust
DecodeUtf16 CJK 35 0.985 0.738 1.342 | 1.82 1.79
DecodeUtf16 UTF 15 0.993 0.876 1.061 | 6.94 6.83
DecodeUtf16 single-byte 150 86.213 0.928 595.114 | 0.03 2.97
DecodeUtf16 x-user-defined 5 1.002 0.982 1.033 | 2.06 2.05
DecodeUtf8 CJK 35 0.987 0.814 1.082 | 1.64 1.61
DecodeUtf8 UTF 15 0.995 0.907 1.044 | 2.81 2.79
DecodeUtf8 single-byte 150 88.099 0.746 440.527 | 0.04 3.25
DecodeUtf8 x-user-defined 5 0.978 0.963 0.999 | 4.00 3.83
EncodeUtf16 CJK 35 1.010 0.938 1.147 | 10.27 10.37
EncodeUtf16 UTF 5 0.975 0.877 1.021 | 5.26 5.11
EncodeUtf16 single-byte 150 0.992 0.819 1.279 | 4.22 4.19
EncodeUtf16 x-user-defined 5 0.981 0.948 1.008 | 3.02 3.03
EncodeUtf8 CJK 35 1.007 0.953 1.111 | 7.23 7.26
EncodeUtf8 UTF 5 0.988 0.905 1.081 | 0.36 0.35
EncodeUtf8 single-byte 150 1.009 0.855 1.151 | 3.65 3.67
EncodeUtf8 x-user-defined 5 0.993 0.962 1.025 | 2.05 2.03
slowest vs old
0.738 DecodeUtf16/ISO-2022-JP/web-4096 1.3506 0.9482 0.4289
0.746 DecodeUtf8/macintosh/web-256 16.4734 12.3995 6.3819
0.814 DecodeUtf8/EUC-KR/nonascii-65536 0.7075 0.547 0.6794
0.819 EncodeUtf16/ISO-8859-5/web-16 3.2012 2.7768 2.046
0.854 DecodeUtf16/ISO-2022-JP/nonascii-65536 1.3195 1.1265 0.2547
0.855 EncodeUtf8/windows-1251/web-256 2.7199 2.0066 0.9172
0.861 EncodeUtf16/windows-1258/web-16 3.2182 2.1145 1.3442
0.862 EncodeUtf16/ISO-8859-14/web-16 3.0904 2.6629 1.8338
0.864 EncodeUtf16/ISO-8859-14/web-256 29.4909 23.7894 7.7548
0.876 DecodeUtf16/UTF-16BE/web-4096 49.8711 43.8489 2.1244
0.877 EncodeUtf16/UTF-8/nonascii-65536 9.485 8.3218 0.7795
0.878 DecodeUtf16/gb18030/nonascii-65536 0.9373 0.8209 0.2965
others best
1.147 EncodeUtf16/ISO-2022-JP/nonascii-65536
1.151 EncodeUtf8/IBM850/web-16
1.172 EncodeUtf16/IBM850/web-256
1.203 EncodeUtf16/ISO-8859-3/web-4096
1.279 EncodeUtf16/ISO-8859-4/nonascii-65536
1.342 DecodeUtf16/EUC-JP/nonascii-65536
below encoding_rs: 18 of 760
0.15 EncodeUtf8/UTF-8/web-4096 14.9502 98.1373
0.29 EncodeUtf8/UTF-8/web-65536 13.1057 45.4616
0.30 EncodeUtf8/UTF-8/nonascii-65536 13.168 43.6217
0.60 EncodeUtf8/UTF-8/web-256 11.5722 19.2136
0.71 DecodeUtf8/Shift_JIS/web-4096 0.4882 0.6853
0.74 DecodeUtf8/windows-1252/web-256 3.9067 5.312
0.79 EncodeUtf8/UTF-8/web-16 1.2387 1.5668
0.81 DecodeUtf8/EUC-KR/nonascii-65536 0.547 0.6794
0.81 DecodeUtf8/ISO-8859-13/web-256 4.2306 5.215
0.84 DecodeUtf16/Big5/web-4096 0.7648 0.9075
0.84 DecodeUtf8/Big5/web-4096 0.561 0.6654
0.86 EncodeUtf8/windows-1254/web-256 2.4374 2.8351
0.86 DecodeUtf8/Big5/web-256 1.3046 1.5155
0.89 DecodeUtf8/ISO-8859-16/web-256 4.2715 4.8187
0.89 DecodeUtf16/Big5/web-256 1.6436 1.8438
0.89 DecodeUtf8/Shift_JIS/web-256 1.3408 1.5033
0.90 DecodeUtf8/windows-1252/web-4096 3.9255 4.3457
0.95 DecodeUtf8/ISO-8859-2/web-256 4.0057 4.2381
0.97 DecodeUtf8/macintosh/web-65536 4.6282 4.7633
0.97 DecodeUtf8/ISO-8859-3/web-256 3.5222 3.6226
0.98 DecodeUtf8/UTF-8/web-16 0.8712 0.8891
1.00 DecodeUtf8/EUC-KR/web-256 1.8762 1.8744
1.01 DecodeUtf16/UTF-8/web-16 0.8928 0.8814
1.02 DecodeUtf8/UTF-8/web-256 7.7639 7.5883
1.04 DecodeUtf8/EUC-KR/web-4096 0.8819 0.8515
```
