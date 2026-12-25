#!/usr/bin/env bash
# .rodata and .text of each of a directory's link-size programs (its
# size.zig), in ReleaseSmall and ReleaseFast, and each net of `none`. More
# arguments go to `zig build`, such as -Dcpu or -Dtarget. In the dev shell:
#
#     bench/sizes.sh comptime|io [ARG...]
set -euo pipefail
cd "$(dirname "$0")/$1"
shift
for mode in ReleaseSmall ReleaseFast; do
	zig build sizes -Doptimize="$mode" -p "zig-out/$mode" "$@"
	echo "== $mode"
	printf '%-18s %9s %9s %9s %9s\n' program rodata text +rodata +text
	read -r r0 t0 < <(size -A "zig-out/$mode/bin/size-none" | awk '$1==".rodata"{r=$2} $1==".text"{t=$2} END{print r, t}')
	for f in "zig-out/$mode"/bin/size-*; do
		read -r r t < <(size -A "$f" | awk '$1==".rodata"{r=$2} $1==".text"{t=$2} END{print r, t}')
		printf '%-18s %9d %9d %9d %9d\n' "${f##*/size-}" "$r" "$t" $((r - r0)) $((t - t0))
	done
done
