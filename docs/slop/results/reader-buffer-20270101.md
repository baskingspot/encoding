# DecodingReader with an unbuffered writer, 2027-01-01

A 4 KiB reader buffer cut the number of positional writes per 64 KiB of
ASCII from 258 to 16. CPU time per stream to `/dev/null` fell from 37.985
µs to 3.662 µs. Without a reader buffer, both versions made 258 writes.
`@sizeOf(DecodingReader(Decoder))` stayed at 368 bytes on aarch64.

## Where the bytes wait

Zig 0.17.1 `std/Io/Reader.zig:168` sends buffered bytes first. The adapter
now decodes into the caller's empty reader buffer if it exceeds 255 bytes
and no spill remains. The first write still happens in that call. The
limit caps the write, not the decode. A short write advances `seek` by
only the accepted count. A failed write leaves the whole batch for retry.

`peekDelimiterInclusive` calls the stream vtable directly with a full
reader buffer and `Writer.failing` (`Reader.zig:866`). The adapter must
keep the original bytes ahead of the probe's output. That probe and small
reader buffers still use the 255-byte spill.

The write-count test on `f6d20ad` failed with `expected 16, found 258`.
The tests also cover `StreamTooLong`, zero and short writes, a limit inside
a UTF-8 character, and `WriteFailed` before a fatal `ReadFailed` at input
offset 6.

A separate local test compared both versions with `test/reference.zig`.
Each passed 3,024 cases. The test checked every output prefix, the final
error twice, `read` and `malformed`. It used these inputs and options:

- All 42 codecs in both error modes with `.bom = .keep`.
- Reader buffers of 0, 1, 254, 255, 256, 257, 300, 1024 and 4096 bytes.
- Four 4,609-byte inputs: ASCII with `FF` at offset 4,096, all byte values
  in sequence, a final `E2 82`, and four-byte characters across boundaries.
- Variable limits and write lengths, with a refusal every seventh call.

## Measurements

Arm Neoverse-V3, aarch64 Linux, Zig 0.17.1, native `fast`, `taskset -c 7`.
The old binary used `f6d20ad` with the same tests and benchmark rows.

```sh
zig build bench -j1 -- --filter=DecodingReader --benchtime=40ms --count=5 --no-env
```

The separate A/B alternated the first binary for eight rounds. Each round
used `--benchtime=50ms --count=1` and a local file test. The table gives
median input GB/s and the `benchstat` comparison.

| Writer              | Reader buffer |    Old |    New |   Change |
| ------------------- | ------------: | -----: | -----: | -------: |
| Fixed, windows-1252 |          64 B |  1.809 |  1.808 |  p=0.721 |
| Discarding          |           0 B | 10.822 | 10.798 |  p=0.574 |
| Discarding          |         4 KiB | 10.820 | 37.741 | +248.79% |
| `/dev/null`         |           0 B |  1.724 |  1.746 |   +1.24% |
| `/dev/null`         |         4 KiB |  1.725 | 17.898 | +937.35% |

The unbuffered rows use `streamRemaining` on 65,536 copies of `a` in a
fixed reader, with `Decoder.init(.utf_8, .{ .bom = .keep })`. The file test
used `file.writer(io, &.{})` and `Io.Clock.cpu_process` for 10,000 streams
per sample. A separate stream counted `Io.VTable.fileWritePositional` calls
with a wrapper that forwarded each call to the original function. The
file test did not measure disk or socket throughput.

`size -A` on the benchmark binaries gave 637,328 bytes of `.rodata` for
both. The `.text` section grew by 448 bytes, from 661,964 to 662,412.

## Raw throughput

Each row omits the `Benchmark` prefix. The five samples before `|` are the
standalone runs in MB/s. The eight after it are the interleaved A/B in MB/s.
The local file test ran only in the A/B.

```text
DecodingReader                 old 1725.26 1784.20 1735.62 1785.84 1729.76 | 1805.30 1808.02 1811.21 1807.56 1805.18 1813.89 1809.75 1809.06
DecodingReader                 new 1794.35 1812.07 1812.50 1813.73 1807.50 | 1808.36 1809.48 1813.39 1808.68 1807.19 1808.52 1806.02 1801.92
DecodingReaderUnbuffered0      old 10591.86 9941.71 10480.89 10376.05 10447.96 | 10825.22 10838.80 10829.05 10819.01 10568.83 10853.70 10792.76 10575.41
DecodingReaderUnbuffered0      new 10669.32 10675.14 10672.77 10548.54 9124.24 | 10679.79 10545.54 10819.96 10555.92 10861.60 10806.68 10788.45 10851.27
DecodingReaderUnbuffered4096   old 10141.96 10414.20 10216.36 10537.46 10171.46 | 10819.13 10821.76 10842.25 10829.13 10557.39 10842.34 10802.39 10569.72
DecodingReaderUnbuffered4096   new 37741.12 37742.51 37589.42 36224.24 37887.37 | 37710.75 37533.23 37776.58 37569.28 37807.60 37820.54 37568.79 37771.18
DecodingReaderFile0            old  | 1722.58 1725.40 1720.23 1723.93 1721.67 1726.18 1726.17 1724.81
DecodingReaderFile0            new  | 1725.14 1743.53 1748.41 1743.87 1747.64 1747.92 1747.75 1743.76
DecodingReaderFile4096         old  | 1727.02 1725.37 1722.36 1724.43 1724.34 1728.98 1731.11 1725.29
DecodingReaderFile4096         new  | 18095.01 17634.55 18010.06 17878.57 17916.90 17811.28 17691.50 17930.30
```
