#!/bin/sh
# Compiles the step rules for the Mac and runs their tests (needs Xcode).
set -e
cd "$(dirname "$0")/../.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
xcrun swiftc -o "$out/tests" ios/FaceSteps.swift tests/ios/main.swift
"$out/tests"
