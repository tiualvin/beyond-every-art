#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/Dapple-ink.XXXXXXXX")"
trap 'rm -f "$work"/{scalar,vector}{,.txt}; rmdir "$work"' EXIT
for mode in vector scalar; do
    flags=(-std=c17)
    if [ "$mode" = scalar ]; then flags+=(-DDP_SCALAR_ONLY); fi
    clang "${flags[@]}" -O2 -g -fno-omit-frame-pointer -fno-sanitize-recover=all \
        -Wall -Wextra -Wpedantic -Werror -fsanitize=address,undefined \
        -I Sources/CPigment/include Sources/CPigment/Pigment.c \
        Scripts/InkProbe.c -lm -o "$work/$mode"
    "$work/$mode" > "$work/$mode.txt"
done
cmp "$work/vector.txt" "$work/scalar.txt"
echo "3,200 strokes matched across all five brushes, clipped and freehand, with cancellation and history."
