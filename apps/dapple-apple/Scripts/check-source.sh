#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
swift Scripts/check-project.swift
swiftc -frontend -parse App/*.swift Sources/DappleCore/*.swift Tests/DappleCoreTests/*.swift NativeTests/*.swift UITests/*.swift
clang -std=c17 -I Sources/CPigment/include -Wall -Wextra -Wpedantic -Werror -fsyntax-only Sources/CPigment/Pigment.c
shasum -a 256 -c <<'HASHES'
5d01de40371ead5d161048da8f76b2b25e66510aae77dd7ee579d93677215328  App/Resources/bakery-nap.jpg
a50a1e0586207046ffcedd6c96d179640de323ae331c7515fc2fed8be5d6d1aa  App/Resources/bakery-nap.json
c4429a1e98ee5cfae491765f0a99bf692dbb12ee6d9e32b6c8116f08bfe63664  App/Resources/bakery-nap.regions
637c397ed4509c347aa6e9b84540c9446a8d6556086b6a54b752bbbe1eb61c60  App/Assets.xcassets/AppIcon.appiconset/Dapple.png
HASHES
# Catch non-Sendable captures in the engine even under the app's Swift 5 language mode.
swift build --target DappleCore -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors
swift test -c release
