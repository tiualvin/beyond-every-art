#!/bin/bash
# Simulator only. Do not pass a device destination or provisioning arguments.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodebuild >/dev/null || ! command -v xcrun >/dev/null; then
    echo "Open Dapple.xcodeproj on a Mac with Xcode and an installed iOS 17+ Simulator." >&2
    exit 2
fi
work="$(mktemp -d "${TMPDIR:-/tmp}/Dapple-check.XXXXXXXX")"
echo "Logs, test reports and screen captures will be in $work"
xcodebuild -version | tee "$work/xcode.txt"
xcrun simctl list devices available -j | xcrun swift Scripts/SimulatorTargets.swift > "$work/targets.tsv"

common=(-project Dapple.xcodeproj -scheme Dapple -derivedDataPath "$work/DerivedData" DEVELOPMENT_TEAM=)
xcodebuild "${common[@]}" -configuration Release -sdk iphonesimulator \
    -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build \
    2>&1 | tee "$work/release.log"

count=0
failed=0
while IFS=$'\t' read -r kind identifier version name; do
    echo "Testing $name, $version"
    count=$((count + 1))
    if ! xcodebuild "${common[@]}" -configuration Debug -sdk iphonesimulator \
        -destination "platform=iOS Simulator,id=$identifier" \
        -parallel-testing-enabled NO -resultBundlePath "$work/$kind.xcresult" \
        CODE_SIGN_IDENTITY=- test </dev/null 2>&1 | tee "$work/$kind.log"; then
        failed=1
    fi
done < "$work/targets.tsv"
echo "Review the .xcresult reports in $work"
if [ "$count" -lt 2 ]; then
    echo "The full check needs an available iPhone and iPad Simulator running iOS 17 or later." >&2
    exit 2
fi
exit "$failed"
