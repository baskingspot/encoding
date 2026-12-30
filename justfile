# encoding: Legacy text encodings in Zig with no C: the WHATWG Encoding Standard's Shift_JIS, GBK, Big5, EUC-KR, windows-125x, and the rest. `just --list` shows the recipes.
# AGENTS.md holds the working conventions.

markdown := "README.md AGENTS.md CHANGELOG.md THIRD_PARTY.md docs/content docs/config.toml docs/slop bench/README.md test/detect/README.md .github wrangler.jsonc"
zig_dirs := "src gen test docs/examples bench/zig build.zig build.zig.zon bench/build.zig bench/build.zig.zon bench/io/build.zig bench/io/build.zig.zon bench/io/main.zig bench/io/size.zig bench/comptime/build.zig bench/comptime/build.zig.zon bench/comptime/size.zig"

[private]
default:
    @just --list

[doc("Every test, built in Debug by bs, our Zig compiler")]
[group("test")]
test:
    bs build test

# single_byte.zig picks its block lookup from the CPU at compile time, and
# only with LLVM: baseline has none, v2 SSSE3, v3 AVX2, v4 AVX-512.
[doc("Every test built by zig: with its own Debug backend, then with LLVM for each x86-64 level this machine runs with run-time dispatch off")]
[group("test")]
test-zig:
    #!/usr/bin/env bash
    set -euo pipefail
    zig build test
    cpus="x86_64 x86_64_v2 x86_64_v3"
    if grep -q avx512vl /proc/cpuinfo; then cpus+=" x86_64_v4"; else echo "no AVX-512 here: not tested"; fi
    for cpu in $cpus; do
        echo "== $cpu"
        zig build test -Dllvm -Dcpu="$cpu" -Ddispatch=false
    done

# The x86-64 baseline build with utf's default run-time SIMD dispatch. The
# test-zig lanes turn dispatch off, so this covers the default kernels.
[doc("Every test built for x86-64 baseline with the default run-time SIMD dispatch")]
[group("test")]
test-dispatch:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ "$(uname -m)" != x86_64 ]; then
        echo "test-dispatch: not an x86-64 host, skipped" >&2
        exit 0
    fi
    echo "== baseline (default dispatch)"
    zig build test -Dllvm -Dcpu=baseline

[doc("Every test on big-endian s390x under qemu")]
[group("test")]
test-big-endian:
    zig build test -Dtarget=s390x-linux-musl -fqemu

[doc("Every test on aarch64 under qemu, where single-byte decode looks blocks up with NEON")]
[group("test")]
test-aarch64:
    zig build test -Dllvm -Dtarget=aarch64-linux-musl -fqemu

[doc("The committed tables are what `just gen` writes, and vendor/ matches its checksums")]
[group("test")]
check:
    bs build gen-check
    cd vendor/whatwg-encoding && sha256sum --quiet --check SHA256SUMS
    cd vendor/wpt && sha256sum --quiet --check SHA256SUMS
    cd vendor/unicode && sha256sum --quiet --check SHA256SUMS
    cd vendor/wikipedia && sha256sum --quiet --check SHA256SUMS

[doc("Write the tables under src/tables/ from vendor/ (gen/sources.zig lists them)")]
[group("test")]
gen:
    bs build gen

[doc("Lint Zig, Rust, Go, Shell, Nix, Markdown, the workflows, and this justfile")]
[group("lint")]
lint:
    ziglint
    baskingspot-lint src
    ziglint fmt --check {{ zig_dirs }}
    shfmt -d .agents/setup bench/sizes.sh
    shellcheck .agents/setup bench/sizes.sh
    cargo fmt --check --manifest-path test/oracle/rs/Cargo.toml
    cargo fmt --check --manifest-path bench/rust/Cargo.toml
    cargo fmt --check --manifest-path test/detect/rs/Cargo.toml
    test -z "$(gofmt -l bench/go)"
    nix fmt -- --ci
    oxfmt --check {{ markdown }}
    actionlint
    zizmor .
    just --fmt --check

[doc("Format everything lint checks")]
[group("lint")]
fmt:
    ziglint fmt {{ zig_dirs }}
    shfmt -w .agents/setup bench/sizes.sh
    cargo fmt --manifest-path test/oracle/rs/Cargo.toml
    cargo fmt --manifest-path bench/rust/Cargo.toml
    cargo fmt --manifest-path test/detect/rs/Cargo.toml
    gofmt -w bench/go
    nix fmt
    oxfmt {{ markdown }}
    just --fmt

[doc("Run the generated tests with new seeds for SECONDS. FILTER picks tests by name. A failure prints its seed: rerun it with `bs build test -Dseed=N`")]
[group("test")]
fuzz SECONDS="600" *FILTER:
    #!/usr/bin/env bash
    set -euo pipefail
    bs build generated-tests
    while (( SECONDS < {{ SECONDS }} )); do
        zig-out/bin/generated-tests --timeout=60s --seed="$SRANDOM" {{ prepend("--filter=", FILTER) }}
    done

[doc("Build the encoding_rs oracle, test/oracle/rs, with the dev shell's cargo")]
[group("oracle")]
oracle-build:
    cargo build --quiet --locked --manifest-path test/oracle/rs/Cargo.toml

[doc("Compare every implemented codec and the label table with encoding_rs: N random inputs per codec (default 300) plus the exhaustive sets (test/oracle.zig)")]
[group("oracle")]
oracle N="300" SEED="1": oracle-build
    bs build oracle
    zig-out/bin/oracle-compare test/oracle/rs/target/debug/encoding-oracle --random {{ N }} --seed {{ SEED }}

[doc("Run the web-platform-tests encoding tests under Node against the package built as WebAssembly; fails on a test that does not match test/wpt/expectations.txt")]
[group("test")]
wpt *ARGS:
    zig build wpt-wasm
    node test/wpt/run.mjs {{ ARGS }}

[doc("Run the microbenchmarks through testingx's Go benchmark engine; args pass through: just bench --benchtime=250ms --filter=Windows1252. The numbers are not claims")]
[group("bench")]
bench *ARGS:
    zig build bench -- {{ ARGS }}

[doc("Run every benchmark once: proves the suite builds and runs, without measuring")]
[group("bench")]
bench-smoke:
    zig build bench -- --benchtime=8x --count=1 --no-env

# The arms `just bench-compare` times, encoding_rs (rust) first: every
# other arm is checked against it. Override with `just arms="rust zig"
# bench-compare`.
arms := "rust zig icu iconv libiconv go"

[doc("Fetch the corpus sources into bench/corpus-gen/sources/, generate every encoding's inputs, and verify all of it against bench/corpus/SHA256SUMS")]
[group("bench")]
bench-corpus:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p bench/corpus-gen/sources
    grep -v '^#' bench/corpus/sources.tsv | while IFS=$'\t' read -r name url; do
        [ -f "bench/corpus-gen/sources/$name" ] && continue
        curl -sSfL -A 'baskingspot-encoding-corpus/1 (https://github.com/baskingspot/encoding)' \
            -o "bench/corpus-gen/sources/$name" "$url"
        sleep 1
    done
    cargo build --quiet --release --locked --manifest-path bench/rust/Cargo.toml
    bench/rust/target/release/bench-corpus
    cd bench/corpus-gen && sha256sum --quiet --strict --check ../corpus/SHA256SUMS

[doc("Rewrite bench/corpus/SHA256SUMS from bench/corpus-gen/ (the sources and every encoding's inputs; the .utf8 files are their decodes), after a deliberate change to the corpus")]
[group("bench")]
bench-corpus-sums:
    cd bench/corpus-gen && { find sources -type f; find . -name '*.bin' | cut -c3-; } | LC_ALL=C sort | xargs sha256sum > ../corpus/SHA256SUMS

# Every arm, into zig-out/bin/bench-<arm>.
[private]
bench-build:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p zig-out/bin
    (cd bench && zig build -p ../zig-out)
    cargo build --quiet --release --locked --manifest-path bench/rust/Cargo.toml
    cp bench/rust/target/release/bench-rust zig-out/bin/
    cc -O2 -std=c11 -Wall -Wextra -Werror -DARM_ICU -o zig-out/bin/bench-icu bench/c/arm.c $(pkg-config --cflags --libs icu-uc)
    cc -O2 -std=c11 -Wall -Wextra -Werror -DARM_ICONV -o zig-out/bin/bench-iconv bench/c/arm.c
    cc -O2 -std=c11 -Wall -Wextra -Werror -DARM_LIBICONV -o zig-out/bin/bench-libiconv bench/c/arm.c -liconv
    go build -C bench/go -o ../../zig-out/bin/bench-go .

[doc("Compare with encoding_rs, ICU, glibc iconv, GNU libiconv, and Go's x/text on this machine: checksums against encoding_rs, peak RSS, then rounds on one core that time the arms on each row back to back, benchstat, a summary per operation and encoding, and the per-call cost on short inputs. FILTER, extended regular expressions, picks rows by name (Op/encoding/shape-size); the default is every row this package has. The numbers are not claims")]
[group("bench")]
[positional-arguments]
bench-compare ROUNDS="10" *FILTER: bench-corpus bench-build
    #!/usr/bin/env bash
    set -euo pipefail
    out=zig-out/bench-compare
    rm -rf "$out" && mkdir -p "$out"
    arms=({{ arms }})
    export BENCHTIME_MS="${BENCHTIME_MS:-50}"
    for arm in "${arms[@]}"; do
        zig-out/bin/bench-$arm check > "$out/check-$arm.txt" 2> "$out/stderr-$arm.txt" ||
            { cat "$out/stderr-$arm.txt"; exit 1; }
    done
    {
        echo "zig: ReleaseFast, native, $(git describe --always --dirty)"
        echo "rust: encoding_rs $(grep -A1 'name = "encoding_rs"' bench/rust/Cargo.lock | sed -n 's/version = //p' | tr -d '"'); icu $(pkg-config --modversion icu-uc); go: x/text $(awk '/golang.org\/x\/text/ { print $NF }' bench/go/go.mod)"
        echo "buffers: input ${BENCH_IN_OFFSET:-0} bytes past a page, output ${BENCH_OUT_OFFSET:-2048}; ${BENCHTIME_MS} ms a sample, {{ ROUNDS }} rounds"
        lscpu | grep -E '^(Model name|CPU\(s\))' || true
    } | tee "$out/config.txt"
    # The reference checksum of a row is encoding_rs's, or this package's
    # where encoding_rs lacks the encoding. This package must match it; any
    # other arm's row that does not is left out, and counted.
    awk -F'\t' '!/^#/ { print }' "$out/check-rust.txt" | sort > "$out/ref.txt"
    join -t $'\t' -v 2 "$out/ref.txt" <(grep -v '^#' "$out/check-zig.txt" | sort) > "$out/ref-zig.txt"
    cat "$out/ref-zig.txt" >> "$out/ref.txt"
    sort -o "$out/ref.txt" "$out/ref.txt"
    join -t $'\t' "$out/ref.txt" <(grep -v '^#' "$out/check-zig.txt" | sort) | awk -F'\t' '$2 != $3' > "$out/check-diff-zig.txt"
    if [ -s "$out/check-diff-zig.txt" ]; then
        echo "this package's output differs from encoding_rs's (row, encoding_rs, zig):"
        cat "$out/check-diff-zig.txt"
        exit 1
    fi
    filter=("${@:2}")
    pattern=$(IFS='|'; echo "${filter[*]:-.}")
    grep -v '^#' "$out/check-zig.txt" | cut -f1 | grep -E -e "$pattern" > "$out/rows.list" || true
    [ -s "$out/rows.list" ] || { echo "no rows match $pattern"; exit 1; }
    declare -A has
    : > "$out/checks.txt"
    for arm in "${arms[@]}"; do
        join -t $'\t' "$out/ref.txt" <(grep -v '^#' "$out/check-$arm.txt" | sort) |
            awk -F'\t' -v m="$out/match-$arm.txt" -v d="$out/check-diff-$arm.txt" '$2 == $3 { print $1 > m; next } { print > d }'
        touch "$out/match-$arm.txt" "$out/check-diff-$arm.txt"
        while read -r row; do has[$arm/$row]=1; done < "$out/match-$arm.txt"
        printf '%-9s %5d rows match the reference, %4d differ (%s), %d skipped\n' "$arm" \
            "$(wc -l < "$out/match-$arm.txt")" "$(wc -l < "$out/check-diff-$arm.txt")" "$out/check-diff-$arm.txt" \
            "$(grep -c '^# SKIP' "$out/check-$arm.txt" || true)" >> "$out/checks.txt"
    done
    cat "$out/checks.txt"
    echo
    # Peak RSS of one pass over every encoding's inputs per operation: the
    # inputs and output buffers, which every arm holds alike, plus the arm.
    {
        printf '%-14s' "peak RSS (MiB)"; printf '%9s' "${arms[@]}"; echo
        for op in decode-utf8 decode-utf16 encode-utf8 encode-utf16; do
            printf '%-14s' "$op"
            for arm in "${arms[@]}"; do
                command time -f %M -o "$out/rss-run.txt" zig-out/bin/bench-$arm check "$op" > "$out/rss-check.txt" 2> /dev/null
                if ! grep -qv '^#' "$out/rss-check.txt"; then printf '%9s' -; continue; fi
                awk '{ printf "%9.1f", $1 / 1024 }' "$out/rss-run.txt"
            done
            echo
        done
    } | tee "$out/rss.txt"
    echo
    # The rounds, as in baskingspot/utf's harness: each arm a server pinned
    # to the last core, each row timed by every arm that has it back to
    # back in an order that rotates from row to row and round to round, so
    # the arms' samples of a row see the same machine. Round 0 sizes each
    # row's loop to BENCHTIME_MS and is not counted.
    core=$(( $(nproc) - 1 ))
    taskset -cp 0 $$ > /dev/null
    declare -A iters to from
    mapfile -t rows < "$out/rows.list"
    fifos=$(mktemp -d)
    trap 'rm -rf "$fifos"' EXIT
    start() {
        for arm in "${arms[@]}"; do
            mkfifo "$fifos/$arm.in" "$fifos/$arm.out"
            taskset -c "$core" zig-out/bin/bench-$arm serve < "$fifos/$arm.in" > "$fifos/$arm.out" 2>> "$out/stderr-$arm.txt" &
            exec {fd}> "$fifos/$arm.in"
            to[$arm]=$fd
            exec {fd}< "$fifos/$arm.out"
            from[$arm]=$fd
        done
    }
    stop() {
        for arm in "${arms[@]}"; do eval "exec ${to[$arm]}>&-"; done
        wait
        for arm in "${arms[@]}"; do eval "exec ${from[$arm]}<&-"; done
        rm -f "$fifos"/*
    }
    declare -A arg_of=([DecodeUtf8]=decode-utf8 [DecodeUtf16]=decode-utf16 [EncodeUtf8]=encode-utf8 [EncodeUtf16]=encode-utf16)
    # One row on one arm, N iterations (0: BENCHTIME_MS), into $line.
    sample() {
        local rest=${2#*/}
        printf '%s %s %s %s\n' "${arg_of[${2%%/*}]}" "${rest%/*}" "${rest##*/}" "$3" >&"${to[$1]}"
        if ! IFS= read -r line <&"${from[$1]}" || [[ $line != Benchmark* ]]; then
            echo "bench-$1 failed on $2: $line"
            cat "$out/stderr-$1.txt"
            exit 1
        fi
    }
    for round in $(seq 0 {{ ROUNDS }}); do
        start
        j=0
        for row in "${rows[@]}"; do
            present=()
            for arm in "${arms[@]}"; do [ -n "${has[$arm/$row]:-}" ] && present+=("$arm"); done
            for i in "${!present[@]}"; do
                arm=${present[$(( (round + j + i) % ${#present[@]} ))]}
                if [ "$round" = 0 ]; then
                    sample "$arm" "$row" 0
                    IFS=$'\t' read -r _ n _ <<< "$line"
                    iters[$arm/$row]=$n
                else
                    sample "$arm" "$row" "${iters[$arm/$row]}"
                    echo "$line" >> "$out/raw-$arm.txt"
                fi
            done
            j=$(( j + 1 ))
        done
        stop
        echo "round $round of {{ ROUNDS }} done at $(date +%T)"
    done
    files=()
    for arm in "${arms[@]}"; do
        [ -s "$out/raw-$arm.txt" ] || continue
        awk '/^Benchmark/ { for (i = 3; i < NF; i += 2) if ($(i + 1) == "MB/s") printf "%s\t%s\t%.4f GB/s\n", $1, $2, $i / 1000 }' \
            "$out/raw-$arm.txt" > "$out/$arm.txt"
        files+=("$arm=$out/$arm.txt")
    done
    benchstat "${files[@]}" > "$out/benchstat.txt"
    echo "benchstat: $out/benchstat.txt"
    echo
    just bench-summary "$out" | tee "$out/summary.txt"

[doc("Summarize a bench-compare run in DIR: per operation and encoding, this package's geomean throughput against each arm's, every row's ratio with its interval into DIR/rows.txt, and the per-call cost on inputs up to 256 bytes")]
[group("bench")]
bench-summary DIR="zig-out/bench-compare":
    #!/usr/bin/env bash
    set -euo pipefail
    files=()
    raws=()
    for arm in zig rust icu iconv libiconv go; do
        [ -s "{{ DIR }}/$arm.txt" ] && files+=("{{ DIR }}/$arm.txt") && raws+=("{{ DIR }}/raw-$arm.txt")
    done
    : > "{{ DIR }}/rows.txt"
    awk -v rows="{{ DIR }}/rows.txt" -f bench/summary.awk "${files[@]}"
    echo
    awk -f bench/short.awk "${raws[@]}"

[doc("The bytes this package's generated tables take in its arm binary and in encoding_rs's (which shares only the single-byte layout), encoding_rs's own data tables by symbol, and each binary's .rodata")]
[group("bench")]
bench-rodata: bench-build
    zig build rodata -- zig-out/bin/bench-zig zig-out/bin/bench-rust
    nm -S -C zig-out/bin/bench-rust | awk '$3 == "r" && $4 ~ /^encoding_rs::data::/ { n += strtonum("0x" $2) } END { print "zig-out/bin/bench-rust: encoding_rs::data, " n " bytes" }'
    size -A zig-out/bin/bench-zig zig-out/bin/bench-rust | grep -E '^(zig-out|\.rodata|\.text) '

[doc("Everything CI runs")]
[group("ci")]
ci: test bench-smoke check lint oracle wpt test-zig test-dispatch test-big-endian test-aarch64 doc-examples doc

# Detection (src/detect.zig, test/detect/README.md). The corpus, its
# training text, and the test samples go under the gitignored zig-out/detect/.
detect_ua := "baskingspot-encoding-detect/1 (https://github.com/baskingspot/encoding)"
detect_api := "w/api.php?action=query&format=json&formatversion=2"

# The corpus tool and the chardetng arm, test/detect/rs.
[private]
detect-build:
    cargo build --quiet --release --locked --manifest-path test/detect/rs/Cargo.toml --target-dir zig-out/detect/target

[doc("Pick detection's corpus anew into gen/detect/sources.tsv: 60 random articles of 6000 bytes or more per language, Chinese split by script. Random by design; its output is what is pinned. Then run `just detect-fetch`")]
[group("detect")]
detect-select: detect-build
    #!/usr/bin/env bash
    set -euo pipefail
    bin=zig-out/detect/target/release/detect-corpus
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    get() { curl -sSf --retry 3 -A '{{ detect_ua }}' -o "$2" "$1"; sleep 1; }
    pick() { # WIKI N: N revisions of random long articles, one per line
        : > "$tmp/picked"
        for round in 1 2 3 4 5 6; do
            get "https://$1.wikipedia.org/{{ detect_api }}&generator=random&grnnamespace=0&grnlimit=500&prop=info" "$tmp/info.json"
            "$bin" select "$tmp/info.json" >> "$tmp/picked"
            sort -u "$tmp/picked" -o "$tmp/picked.u"
            [ "$(wc -l < "$tmp/picked.u")" -ge "$2" ] && break
        done
        awk '!seen[$0]++' "$tmp/picked" | head -n "$2"
    }
    : > "$tmp/sources.tsv"
    grep '^#' gen/detect/sources.tsv > "$tmp/sources.tsv"
    grep -v '^#' gen/detect/sources.tsv | while IFS=$'\t' read -r lang wiki group _; do
        if [ "$wiki" = zh ]; then
            if [ ! -f "$tmp/zh.split" ]; then
                pick zh 600 > "$tmp/zh.revs"
                split -l 50 "$tmp/zh.revs" "$tmp/zh.batch."
                for b in "$tmp"/zh.batch.*; do
                    get "https://zh.wikipedia.org/{{ detect_api }}&prop=revisions&rvprop=ids|content&rvslots=main&revids=$(paste -sd'|' "$b")" "$b.json"
                    "$bin" zh-split "$b.json" >> "$tmp/zh.split"
                done
            fi
            revs=$(awk -v s="${lang#zh-}" '$1 == s { print $2 }' "$tmp/zh.split" | head -n 60)
        else
            revs=$(pick "$wiki" 60)
        fi
        printf '%s\t%s\t%s\t%s\n' "$lang" "$wiki" "$group" "$(echo "$revs" | paste -sd,)" >> "$tmp/sources.tsv"
        echo "$lang: $(echo "$revs" | grep -c .) articles"
    done
    cp "$tmp/sources.tsv" gen/detect/sources.tsv

[doc("Unpack detection's corpus, vendor/wikipedia/, into zig-out/detect/wiki/ and write the training text and the test samples")]
[group("detect")]
detect-corpus: detect-build
    cd vendor/wikipedia && sha256sum --quiet --check SHA256SUMS
    mkdir -p zig-out/detect
    tar -xJf vendor/wikipedia/wiki.tar.xz -C zig-out/detect
    zig-out/detect/target/release/detect-corpus build

[doc("After `just detect-select` or an edit of gen/detect/sources.tsv: fetch the articles vendor/wikipedia/ lacks from Wikipedia and pack it again")]
[group("detect")]
detect-fetch: detect-build
    #!/usr/bin/env bash
    set -euo pipefail
    bin=zig-out/detect/target/release/detect-corpus
    mkdir -p zig-out/detect/fetch
    tar -xJf vendor/wikipedia/wiki.tar.xz -C zig-out/detect
    grep -v '^#' gen/detect/sources.tsv | while IFS=$'\t' read -r lang wiki _ revs; do
        dir=zig-out/detect/wiki/$lang
        missing=$(tr , '\n' <<< "$revs" | while read -r r; do [ -f "$dir/$r.wiki" ] || echo "$r"; done)
        [ -z "$missing" ] && continue
        echo "$missing" | split -l 50 - "zig-out/detect/fetch/$lang."
        for b in zig-out/detect/fetch/"$lang".??; do
            # The API can answer 200 without some revisions' content, so
            # fetch the batch again until every revision is on disk.
            for attempt in 1 2 3 4 5; do
                curl -sSf --retry 3 -A '{{ detect_ua }}' -o "$b.json" \
                    "https://$wiki.wikipedia.org/{{ detect_api }}&prop=revisions&rvprop=ids|content&rvslots=main&revids=$(paste -sd'|' "$b")"
                "$bin" unpack "$b.json" "$dir" || true
                sleep "$attempt"
                complete=yes
                while read -r r; do [ -f "$dir/$r.wiki" ] || complete=no; done < "$b"
                [ "$complete" = yes ] && break
                [ "$attempt" = 5 ] && { echo "$lang: revisions missing after 5 fetches: $b" >&2; exit 1; }
            done
            rm "$b" "$b.json"
        done
    done
    # The same articles pack to the same bytes.
    grep -v '^#' gen/detect/sources.tsv | while IFS=$'\t' read -r lang _ _ revs; do
        tr , '\n' <<< "$revs" | sed "s|.*|wiki/$lang/&.wiki|"
    done | LC_ALL=C sort > zig-out/detect/files
    tar -C zig-out/detect --format=ustar --owner=0 --group=0 --numeric-owner --mtime=@0 --mode=644 \
        -cf - -T zig-out/detect/files | xz -9e -T1 > zig-out/detect/wiki.tar.xz
    mv zig-out/detect/wiki.tar.xz vendor/wikipedia/
    cd vendor/wikipedia && sha256sum LICENSE NOTICE wiki.tar.xz > SHA256SUMS

[doc("Write src/detect/tables.zig, detection's models, from the corpus's training text (gen/detect/train.zig)")]
[group("detect")]
detect-gen: detect-corpus
    bs build detect-train
    zig-out/bin/detect-train write

[doc("The committed src/detect/tables.zig is what `just detect-gen` writes from the corpus")]
[group("detect")]
detect-check: detect-corpus
    bs build detect-train
    zig-out/bin/detect-train check

# The uchardet arm of the scoring harness.
[private]
detect-uchardet:
    cc -O2 -std=c11 -Wall -Wextra -Werror -o zig-out/detect/detect-uchardet test/detect/uchardet.c $(pkg-config --cflags --libs uchardet)

[doc("Score detection against chardetng and uchardet on the corpus's test samples: accuracy by encoding and size, bytes needed, and accuracy by language into zig-out/detect/report.md, then each arm's speed on whole articles, pinned to CPU")]
[group("detect")]
detect-score CPU="3": detect-corpus detect-uchardet
    #!/usr/bin/env bash
    set -euo pipefail
    zig build detect-score -Doptimize=ReleaseFast
    samples=zig-out/detect/samples.txt
    g=zig-out/detect/guesses
    mkdir -p $g
    zig-out/bin/detect-score guess $samples > $g/zig.txt
    zig-out/detect/target/release/detect-chardetng guess $samples > $g/chardetng.txt
    zig-out/detect/detect-uchardet guess $samples > $g/uchardet.txt
    zig-out/bin/detect-score report $samples zig=$g/zig.txt chardetng=$g/chardetng.txt uchardet=$g/uchardet.txt > zig-out/detect/report.md
    echo "accuracy: zig-out/detect/report.md"
    for arm in zig-out/bin/detect-score zig-out/detect/target/release/detect-chardetng zig-out/detect/detect-uchardet; do
        taskset -c {{ CPU }} $arm bench $samples
    done

[doc("Score the trainer's variants (gen/detect/train.zig) against each other for decision 5: each one's tables, in bytes, then accuracy and bytes needed into zig-out/detect/variants.md")]
[group("detect")]
detect-variants NAMES="hybrid pairs unigram max joint split-latin k256 k1024 k2048 c32 c64 k1024-c64": detect-corpus
    #!/usr/bin/env bash
    set -euo pipefail
    bs build detect-train
    mkdir -p zig-out/detect/variants zig-out/detect/guesses
    arms=()
    for v in {{ NAMES }}; do
        zig-out/bin/detect-train variant "$v" "zig-out/detect/variants/$v.zig"
        zig build detect-score -Doptimize=ReleaseFast "-Ddetect-tables=zig-out/detect/variants/$v.zig" -p "zig-out/detect/$v"
        "zig-out/detect/$v/bin/detect-score" tables "$v"
        "zig-out/detect/$v/bin/detect-score" guess zig-out/detect/samples.txt > "zig-out/detect/guesses/$v.txt"
        arms+=("$v=zig-out/detect/guesses/$v.txt")
    done
    zig-out/bin/detect-score report zig-out/detect/samples.txt "${arms[@]}" > zig-out/detect/variants.md
    echo "accuracy: zig-out/detect/variants.md"

# The one-call conversions and the stream adapters (src/convert.zig,
# src/io.zig), measured by bench/io/.

[doc("Time the one-call conversions against calling Decoder and Encoder directly (16 B to 64 KiB), and DecodingReader and EncodingWriter against a loop of calls, interleaved on one CPU, then benchstat. Needs `just bench-corpus`")]
[group("bench")]
bench-io ROUNDS="12" CPU="3":
    #!/usr/bin/env bash
    set -euo pipefail
    (cd bench/io && zig build bench)
    out=zig-out/io-bench
    lscpu | grep -E '^Model name' || true
    for mode in percall adapters; do
        taskset -c {{ CPU }} bench/io/zig-out/bin/bench-io "$mode" {{ ROUNDS }} "$out/$mode"
    done
    benchstat "$out/percall/direct.txt" "$out/percall/convert.txt" | tee "$out/percall.txt"
    benchstat "$out/adapters/direct.txt" "$out/adapters/adapter.txt" "$out/adapters/adapter64.txt" | tee "$out/adapters.txt"

[doc("The .rodata and .text each way of calling the conversions and adapters links, in ReleaseSmall and ReleaseFast, net of a program that copies stdin to stdout (bench/io/size.zig)")]
[group("bench")]
bench-io-sizes:
    bench/sizes.sh io

[doc("Compile and run the guide examples as a separate consumer of the package")]
[group("docs")]
doc-examples:
    cd docs/examples && zig build test --summary all

[doc("Build the site into zig-out/site/encoding/: the guide (Zola, from docs/) and the API reference (docgen JSON, rendered by the theme's api.html) under api/. The router in baskingspot/site serves /encoding/... from it")]
[group("docs")]
doc: api
    baskingspot-docs build encoding

[doc("Edit the guide with live reload (http://127.0.0.1:1111), API reference included")]
[group("docs")]
guide: api
    baskingspot-docs serve encoding

# The API reference data. docgen comes from the baskingspot flake's docs shell,
# so this is not a Zig build dependency.
[private]
api:
    docgen --root src/root.zig --title encoding --repo-url https://github.com/baskingspot/encoding --rev main --format json --out docs/data

[doc("Deploy the rendered docs to Cloudflare as an assets-only Worker (config in wrangler.jsonc). Needs CLOUDFLARE_API_TOKEN in the environment, plus CLOUDFLARE_ACCOUNT_ID if the token can see more than one account")]
[group("docs")]
doc-deploy: doc
    wrangler deploy
