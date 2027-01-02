# Single-byte decode to small UTF-8 buffers, 2027-01-01

With a 16-byte destination, windows-1251 throughput rose from 0.0995 to
0.302 GB/s (3.04x). The decoder made the same 841 calls on the same input.
The total number of UTF-16 units it passed to `bmpToUtf8` fell from 211,216
to 13,424.

## Why the limit works

[WHATWG §9.1](https://encoding.spec.whatwg.org/#single-byte-decoder) gives
one character or an error per byte. Each character needs at least one UTF-8
byte. The decoder now stages only whole blocks up to the space left in the
destination. A multibyte character can still force a second lookup.

A fatal error needs no output space. If the last character fills the buffer,
the scalar loop still reports a malformed byte directly after it. The
windows-1253 test covers this case and the replacement that does not fit.

A local test wrapped `utf.convert.bmpToUtf8` to count input units before
each call to the real converter. It checked the UTF-8 bytes on each return.
For the ten destination sizes below, the input exceeded the available bytes
on 2,391 calls at `e0f00c5` and none after the change.

```text
destination B     calls    peak units old/new    total units old/new
           15       881               0/0                      0/0
           16       841             256/16                211216/13424
           17       778             256/16                195440/12416
           31       427             256/16                107312/6816
           64       204             256/64                 51312/12992
          128       102             256/128                25712/12976
          255        51             256/240                12928/12128
          256        51             256/256                12880/12880
          257        51             256/256                12816/12816
         4096         4             256/256                 8048/7376
```

Both revisions matched `test/reference.zig` in 92,340 cases. The check
compared the status, `read`, `written` and the UTF-8 prefix. It also checked
that bytes outside the destination stayed intact. The cases covered:

- All 30 single-byte codecs in both error modes.
- Every destination size from 0 through 512 bytes.
- Three 640-byte inputs: all byte values, an ASCII prefix before dense text,
  and one high byte per block.

## Measurements

Arm Neoverse-V3, aarch64 Linux, Zig 0.17.1, native `fast`, `taskset -c 7`.
The old binary used `e0f00c5` with the same tests and benchmark rows.
The `Dst` rows decode all 7,360 input bytes to 12,960 UTF-8 bytes per iteration.
Each call resumes at the first unread byte. The controls use one call each.

```sh
zig build bench -j1 -- --count=5 --filter=Windows1251DecodeUtf8,Windows1252DecodeUtf8,Iso88592DecodeUtf8 --benchtime=40ms --no-env
```

The separate A/B used the two binaries with `--count=1 --benchtime=50ms`
for eight rounds. The first binary alternated each round. The table gives
median input GB/s and the `benchstat` comparison. The intervals for the new
16 to 128 byte rows span 14% to 28%. All samples count, even the slow sixth round.

| Input                            |    Old |    New |   Change |
| -------------------------------- | -----: | -----: | -------: |
| windows-1251, 16 B destination   | 0.0995 | 0.3021 | +203.68% |
| windows-1251, 64 B destination   | 0.3754 | 0.8694 | +131.57% |
| windows-1251, 128 B destination  | 0.6771 | 1.0269 |  +51.65% |
| windows-1251, 4096 B destination | 1.5919 | 1.6611 |   +4.35% |
| windows-1251                     | 1.7053 | 1.7072 |  p=0.505 |
| windows-1252                     | 1.8451 | 1.8437 |  p=0.574 |
| windows-1252, 64 B input         | 2.8220 | 2.8031 |   -0.67% |
| ISO-8859-2                       | 2.0956 | 2.0981 |  p=0.574 |

`size -A` reported the same sizes for both benchmark binaries: 571,664
bytes of `.rodata` and 661,292 bytes of `.text`.

## Raw throughput

Each row omits the `Benchmark` prefix. The first five samples are the
separate runs in MB/s. The next eight are the interleaved A/B in MB/s.

```text
Windows1252DecodeUtf8          old 1828.40 1844.68 1838.41 1845.30 1844.39 | 1839.75 1842.89 1839.46 1845.02 1846.36 1847.54 1846.03 1845.19
Windows1252DecodeUtf8          new 1826.23 1843.64 1843.41 1842.94 1844.13 | 1846.52 1840.01 1845.52 1374.16 1842.48 1843.31 1845.09 1843.99
Windows1252DecodeUtf8Short     old 2824.06 2830.57 2825.86 2828.25 2828.27 | 2794.15 2828.29 2818.95 2822.79 2822.75 2820.33 2821.17 2826.74
Windows1252DecodeUtf8Short     new 2775.30 2774.91 2774.44 2774.14 2774.15 | 2810.22 2806.99 2804.91 2801.31 2769.85 2769.30 2742.44 2808.40
Windows1251DecodeUtf8          old 1710.52 1709.58 1709.10 1710.12 1710.64 | 1699.13 1708.15 1708.79 1708.70 1703.82 1698.15 1706.09 1704.43
Windows1251DecodeUtf8          new 1707.33 1706.74 1706.32 1708.05 1707.41 | 1702.21 1705.67 1703.77 1709.42 1706.83 1707.54 1707.87 1709.65
Windows1251DecodeUtf8Dst16     old 99.61 99.54 99.63 99.55 99.64 | 98.99 99.45 99.42 99.56 99.55 99.13 99.54 99.56
Windows1251DecodeUtf8Dst16     new 300.60 300.72 300.68 300.75 300.22 | 299.27 304.16 303.34 303.87 300.95 218.42 300.70 303.97
Windows1251DecodeUtf8Dst64     old 375.89 375.90 375.80 375.76 375.78 | 373.18 375.73 375.69 375.98 375.46 373.90 375.16 375.40
Windows1251DecodeUtf8Dst64     new 865.75 865.57 865.14 865.94 866.52 | 865.41 873.66 872.89 876.19 865.88 678.56 865.84 875.88
Windows1251DecodeUtf8Dst128    old 678.45 678.52 678.14 678.51 677.88 | 674.71 677.51 677.30 678.27 677.19 675.69 677.08 676.85
Windows1251DecodeUtf8Dst128    new 1024.60 1024.69 1024.50 1024.52 1023.25 | 1024.95 1028.78 1028.41 1030.63 1025.33 883.16 1024.46 1030.66
Windows1251DecodeUtf8Dst4096   old 1593.46 1595.15 1594.92 1595.94 1594.62 | 1592.58 1592.89 1589.83 1594.50 1592.17 1591.29 1591.65 1590.45
Windows1251DecodeUtf8Dst4096   new 1661.11 1661.52 1660.71 1661.28 1660.27 | 1660.79 1660.89 1656.66 1665.31 1661.40 1651.08 1661.33 1665.18
Iso88592DecodeUtf8             old 2096.28 2095.94 2097.44 2097.14 2096.73 | 2098.33 2098.78 2094.43 2100.04 2095.46 2094.69 2095.81 2094.57
Iso88592DecodeUtf8             new 2096.22 2099.52 2097.99 2097.99 2098.43 | 2094.52 2094.75 2096.23 2098.86 2099.40 2098.01 2098.23 2098.27
```
