# The README's sizes and detection, 2026-12-25

Sizes at `2aae2a8` and detection at `8d727e9`, whose detector is the same,
with utf v0.2.5 and Zig 0.17.1, on an Intel Xeon Processor @ 2.60GHz (Ice
Lake server, 4 vCPUs in an orb, AVX-512), Linux 6.1. Timed programs are
pinned to core 3. A shared host: read ratios.

## Headline

- A windows-1252 `DecoderFor` links 1,810 bytes in a native AVX-512 build,
  3,057 on 2026-11-04. Other builds changed by less than 0.9 KB. The encoding
  tables are still 307,099 bytes.
- Detection's mean accuracy is 92.3, 95.4, and 99.7% at 16 bytes, 32 bytes,
  and on whole articles (92.0, 95.3, and 99.7% on 2026-11-03), since a
  character cut off at the end now counts against UTF-8. windows-1252 at 16
  bytes went from 91 to 94%. Tables are 32,256 bytes and a `Detector` 864, as
  before.
- The slow AVX-512 decode of permute-block-20261225.md was the only
  regression found at 64 KiB: no other family is slow, natively or built for
  x86-64-v3 or baseline.

## Sizes

`zig build sizes -Doptimize=ReleaseSmall` in `bench/comptime`, alone and with
`-Dcpu=x86_64_v3`, `-Dcpu=baseline`, each also with `-Ddispatch=false`, and
`-Dtarget=aarch64-linux-musl`: bytes of `.rodata`, then `.text`, net of
`none`.

```
avx512 ct_1252 276 1534
avx512 ct_1252_sniff 2760 16631
avx512 ct_enc_1252 952 5093
avx512 ct_enc_sjis 36768 2562
avx512 ct_euc_kr 47636 2471
avx512 ct_gb18030 48850 3550
avx512 ct_nocjk_label 17679 19051
avx512 ct_sjis 16626 2559
avx512 ct_utf8_1252 9515 7121
avx512 label 8509 421
avx512 none 0 0
avx512 rt_enc_label 167053 18497
avx512 rt_label 185691 32143
v3 ct_1252 13157 8786
v3 ct_1252_sniff 38203 37051
v3 ct_enc_1252 8961 11767
v3 ct_enc_sjis 36800 2523
v3 ct_euc_kr 47634 2479
v3 ct_gb18030 48842 3554
v3 ct_nocjk_label 60294 39754
v3 ct_sjis 16618 2564
v3 ct_utf8_1252 23428 17407
v3 label 8545 398
v3 none 0 0
v3 rt_enc_label 175754 28844
v3 rt_label 228342 52809
v3-nodispatch ct_1252 9296 5122
v3-nodispatch ct_1252_sniff 31402 22791
v3-nodispatch ct_enc_1252 4480 6858
v3-nodispatch ct_enc_sjis 36800 2523
v3-nodispatch ct_euc_kr 47634 2479
v3-nodispatch ct_gb18030 48842 3554
v3-nodispatch ct_nocjk_label 53493 25414
v3-nodispatch ct_sjis 16618 2564
v3-nodispatch ct_utf8_1252 18347 11722
v3-nodispatch label 8545 398
v3-nodispatch none 0 0
v3-nodispatch rt_enc_label 170057 21741
v3-nodispatch rt_label 221501 38469
baseline ct_1252 13549 13151
baseline ct_1252_sniff 59381 62637
baseline ct_enc_1252 9648 20456
baseline ct_enc_sjis 36784 2666
baseline ct_euc_kr 47616 2415
baseline ct_gb18030 48832 3477
baseline ct_nocjk_label 74368 65528
baseline ct_sjis 16592 2484
baseline ct_utf8_1252 23520 30225
baseline label 8528 414
baseline none 0 0
baseline rt_enc_label 176672 46521
baseline rt_label 242408 78577
baseline-nodispatch ct_1252 480 6357
baseline-nodispatch ct_1252_sniff 1376 15202
baseline-nodispatch ct_enc_1252 512 8588
baseline-nodispatch ct_enc_sjis 36784 2666
baseline-nodispatch ct_euc_kr 47616 2415
baseline-nodispatch ct_gb18030 48832 3477
baseline-nodispatch ct_nocjk_label 16400 17885
baseline-nodispatch ct_sjis 16592 2484
baseline-nodispatch ct_utf8_1252 8944 11200
baseline-nodispatch label 8528 414
baseline-nodispatch none 0 0
baseline-nodispatch rt_enc_label 166032 22468
baseline-nodispatch rt_label 184416 30934
aarch64 ct_1252 9168 3436
aarch64 ct_1252_sniff 30928 18484
aarch64 ct_enc_1252 4416 6988
aarch64 ct_enc_sjis 36784 2732
aarch64 ct_euc_kr 47616 2476
aarch64 ct_gb18030 48800 3460
aarch64 ct_nocjk_label 52944 21236
aarch64 ct_sjis 16592 2580
aarch64 ct_utf8_1252 18144 11064
aarch64 label 8528 436
aarch64 none 0 0
aarch64 rt_enc_label 169776 23048
aarch64 rt_label 220752 33724
```

## Detection

`just detect-score`, then five speed rounds of each arm with `BENCH_MS=1500`.
Medians: this package 70.4 MB/s on whole articles and 4.8 µs a 32-byte call,
chardetng 9.6 MB/s and 7.0 µs, uchardet 4.8 MB/s and 11.4 µs.

Accuracy, the percentage of samples guessed right, by encoding and size in bytes (each cell: zig / chardetng / uchardet). The last row averages the encodings.

| Encoding     | 16             | 32             | 64             | 128            | 256            | 1024           | 4096           | article        |
| ------------ | -------------- | -------------- | -------------- | -------------- | -------------- | -------------- | -------------- | -------------- |
| windows-1252 | 94/96/84       | 96/96/84       | 97/96/85       | 98/98/86       | 98/97/85       | 99/98/89       | 99/99/89       | 99/99/90       |
| windows-1250 | 77/89/84       | 83/92/89       | 86/93/91       | 92/95/96       | 97/95/98       | 99/96/98       | 98/99/98       | 99/98/99       |
| ISO-8859-2   | 75/90/81       | 81/93/86       | 85/95/89       | 92/96/93       | 97/96/95       | 99/97/97       | 99/99/97       | 99/99/97       |
| windows-1251 | 99/87/90       | 100/98/94      | 100/100/96     | 100/99/97      | 100/100/98     | 100/100/99     | 100/100/100    | 100/100/99     |
| KOI8-U       | 99/96/68       | 100/100/68     | 100/100/67     | 100/100/68     | 100/100/67     | 100/100/65     | 100/100/63     | 100/100/66     |
| ISO-8859-5   | 99/98/96       | 100/99/99      | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    |
| IBM866       | 99/99/89       | 99/100/96      | 100/100/97     | 100/100/100    | 100/99/99      | 100/100/99     | 100/100/99     | 100/100/100    |
| windows-1253 | 99/96/100      | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/98     | 100/100/98     | 100/100/94     | 100/100/100    |
| ISO-8859-7   | 99/96/98       | 100/100/100    | 100/100/100    | 99/99/99       | 97/98/99       | 95/100/98      | 96/96/92       | 95/100/90      |
| windows-1254 | 92/85/67       | 93/89/77       | 99/93/76       | 100/95/76      | 100/99/74      | 99/99/67       | 100/99/62      | 100/100/67     |
| windows-1255 | 100/97/96      | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/99     | 100/100/100    |
| ISO-8859-8   | 96/81/96       | 100/92/99      | 100/96/100     | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    |
| windows-1256 | 100/95/72      | 99/98/86       | 100/100/89     | 100/100/91     | 100/100/95     | 100/100/97     | 100/100/99     | 100/100/98     |
| ISO-8859-6   | 96/78/93       | 99/91/99       | 100/98/99      | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/98/100     |
| windows-1257 | 72/62/72       | 80/64/84       | 92/70/82       | 97/75/70       | 100/81/56      | 100/94/29      | 100/98/2       | 100/95/10      |
| ISO-8859-4   | 59/67/72       | 78/65/83       | 89/65/91       | 95/72/95       | 99/70/99       | 100/82/100     | 100/90/100     | 100/80/100     |
| ISO-8859-13  | 65/56/72       | 84/65/91       | 90/61/97       | 97/75/99       | 99/84/99       | 99/94/100      | 98/97/100      | 100/95/100     |
| windows-1258 | 90/77/78       | 98/92/86       | 100/94/100     | 99/100/99      | 99/99/99       | 100/100/100    | 100/100/100    | 100/100/100    |
| windows-874  | 100/96/75      | 100/100/90     | 100/99/93      | 100/100/91     | 100/100/94     | 100/100/97     | 100/100/96     | 100/100/95     |
| Shift_JIS    | 100/95/82      | 100/97/97      | 100/100/98     | 100/100/99     | 100/100/96     | 100/100/98     | 100/100/100    | 100/100/100    |
| EUC-JP       | 100/97/78      | 100/100/95     | 100/100/97     | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    |
| ISO-2022-JP  | 100/100/100    | 99/100/100     | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    |
| EUC-KR       | 100/98/81      | 100/96/92      | 100/98/98      | 100/97/99      | 100/98/99      | 100/100/100    | 100/100/100    | 100/100/100    |
| GBK          | 98/96/57       | 100/99/97      | 100/100/99     | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    |
| Big5         | 99/97/45       | 99/100/91      | 100/100/97     | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    | 100/100/100    |
| mean         | 92.3/88.9/81.0 | 95.4/93.0/91.4 | 97.5/94.2/93.6 | 98.7/95.9/94.2 | 99.4/96.6/94.0 | 99.6/98.4/93.2 | 99.6/99.0/91.6 | 99.7/98.6/92.5 |

```
zig	10563627 bytes x 11	75.5 MB/s	(sink 0)
zig	32-byte windows x 317485	4766 ns per call	(sink 48)
chardetng	10563627 bytes x 2	10.1 MB/s	(sink 0)
chardetng	32-byte windows x 226775	6695 ns per call	(sink 1)
uchardet	10563627 bytes x 1	4.8 MB/s	(sink 15)
uchardet	32-byte windows x 126994	11841 ns per call	(sink 15)
zig	10563627 bytes x 10	70.4 MB/s	(sink 0)
zig	32-byte windows x 326556	4628 ns per call	(sink 0)
chardetng	10563627 bytes x 2	9.7 MB/s	(sink 0)
chardetng	32-byte windows x 217704	7092 ns per call	(sink 0)
uchardet	10563627 bytes x 1	4.8 MB/s	(sink 15)
uchardet	32-byte windows x 136065	11295 ns per call	(sink 25)
zig	10563627 bytes x 9	61.8 MB/s	(sink 0)
zig	32-byte windows x 308414	4976 ns per call	(sink 0)
chardetng	10563627 bytes x 2	9.6 MB/s	(sink 0)
chardetng	32-byte windows x 226775	6755 ns per call	(sink 1)
uchardet	10563627 bytes x 1	5.1 MB/s	(sink 15)
uchardet	32-byte windows x 145136	10777 ns per call	(sink 15)
zig	10563627 bytes x 11	71.7 MB/s	(sink 0)
zig	32-byte windows x 335627	4537 ns per call	(sink 48)
chardetng	10563627 bytes x 2	9.6 MB/s	(sink 0)
chardetng	32-byte windows x 217704	7099 ns per call	(sink 0)
uchardet	10563627 bytes x 1	4.6 MB/s	(sink 15)
uchardet	32-byte windows x 136065	11728 ns per call	(sink 25)
zig	10563627 bytes x 10	69.4 MB/s	(sink 0)
zig	32-byte windows x 317485	4823 ns per call	(sink 48)
chardetng	10563627 bytes x 2	9.6 MB/s	(sink 0)
chardetng	32-byte windows x 217704	7033 ns per call	(sink 0)
uchardet	10563627 bytes x 1	4.8 MB/s	(sink 15)
uchardet	32-byte windows x 136065	11406 ns per call	(sink 25)
```

## Other families and CPU levels

Every encoding but IBM437, IBM850, and replacement, on `web` and `nonascii`
at 64 KiB, three interleaved rounds after a sizing round, 20 ms a sample:
encoding_rs's time over each build's, geomean. `head` is native `8d727e9`,
`fixed` the same with `permuteBlock`'s pointer cast; `v3` and `base` are
x86-64-v3 and baseline with `-Ddispatch=false`, which is why their UTF-8,
UTF-16, and x-user-defined rows are low.

```
                             head    fixed       v3     base   (rust ns / arm ns)
Chinese   DecodeUtf16        2.31     2.27     2.38     2.22
Chinese   DecodeUtf8         2.31     2.30     2.51     2.33
Chinese   EncodeUtf16       38.77    37.98    38.70    27.12
Chinese   EncodeUtf8        22.94    23.77    23.55    18.70
Japanese  DecodeUtf16        3.73     3.37     3.65     3.71
Japanese  DecodeUtf8         2.49     2.36     2.37     2.34
Japanese  EncodeUtf16       15.23    15.19    15.48    10.69
Japanese  EncodeUtf8         9.49     9.65     9.56     7.10
Korean    DecodeUtf16        1.45     1.38     1.44     1.14
Korean    DecodeUtf8         1.14     1.13     1.10     1.15
Korean    EncodeUtf16        9.62    10.22     9.75     7.35
Korean    EncodeUtf8         5.38     5.36     5.14     4.59
UTF-16    DecodeUtf16       14.24    14.33    13.42     9.45
UTF-16    DecodeUtf8         7.40     6.52     6.05     0.70
UTF-8     DecodeUtf16        4.11     4.01     2.77     0.48
UTF-8     DecodeUtf8         1.33     1.28     0.98     0.08
UTF-8     EncodeUtf16       10.83    10.97     7.82     0.77
UTF-8     EncodeUtf8         0.33     0.33     0.23     0.02
single    DecodeUtf16        0.01     4.15     3.15     2.03
single    DecodeUtf8         0.02     6.12     1.56     1.65
single    EncodeUtf16        8.21     8.20     5.88     3.99
single    EncodeUtf8         8.08     8.21     5.06     2.79
xud       DecodeUtf16        2.07     2.05     1.82     1.08
xud       DecodeUtf8         3.69     3.65     1.79     0.76
xud       EncodeUtf16        2.45     2.44     2.05     2.23
xud       EncodeUtf8         1.78     2.04     1.26     0.67
```

## Not measured

The README's speed tables, which are from before the Zig 0.17 port: the full
`just bench-compare` takes about three hours. Dispatched x86-64 builds and
x86-64-v2 were not timed, and aarch64 is built, not timed.
