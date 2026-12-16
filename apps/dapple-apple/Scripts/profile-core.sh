#!/bin/bash
# A CPU probe for the same Swift and C files that ship in the iOS target.
set -eu
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/dapple-probe.XXXXXXXX")"
trap 'rm -f "$work/Pigment.o" "$work/probe"; rmdir "$work"' EXIT
clang -std=c17 -O3 -I Sources/CPigment/include -c Sources/CPigment/Pigment.c -o "$work/Pigment.o"
swiftc -O -whole-module-optimization -swift-version 5 -parse-as-library \
  -I Sources/CPigment/include Sources/DappleCore/*.swift Scripts/CoreProbe.swift \
  "$work/Pigment.o" -o "$work/probe"
"$work/probe"
