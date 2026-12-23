#!/bin/bash
# Compiles the app's pure logic together with Tests/main.swift and runs it (macOS only).
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${TMPDIR:-/tmp}/easydock-tests"
xcrun swiftc -O -o "$OUT" Tests/main.swift Tests/Stubs.swift EasyDock/Dock/{DockLayout,WindowFitRules}.swift \
    EasyDock/Services/Calculator.swift EasyDock/Support/{SecretDetector,Updater,GitHubParser}.swift
"$OUT"
