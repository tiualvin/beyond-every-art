#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
swift Scripts/check-project.swift
swiftc -frontend -parse App/*.swift Sources/DappleCore/*.swift Tests/DappleCoreTests/*.swift NativeTests/*.swift UITests/*.swift
clang -std=c17 -I Sources/CPigment/include -Wall -Wextra -Wpedantic -Werror -fsyntax-only Sources/CPigment/Pigment.c
shasum -a 256 -c Scripts/Artwork.sha256
# Catch non-Sendable captures in the engine even under the app's Swift 5 language mode.
swift build --target DappleCore -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors
swift test -c release
