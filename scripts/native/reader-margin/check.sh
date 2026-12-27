#!/bin/bash
set -eu
out="${1:-build/apple/reader-margin}"
mkdir -p "$out"
files=(apple/Shared/ReaderVerse.swift apple/Shared/ReaderMargin.swift)
xcrun swiftc -swift-version 6 -module-cache-path "$out/modules" "${files[@]}" scripts/native/reader-margin/main.swift -o "$out/reader-margin"
"$out/reader-margin"
xcrun --sdk iphonesimulator swiftc -swift-version 6 -module-cache-path "$out/modules" -typecheck -target arm64-apple-ios18.0-simulator "${files[@]}"
