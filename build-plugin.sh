#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
OUT="${1:-$ROOT/dist/LCDock.dylib}"
mkdir -p build dist

COMMON=(-arch arm64 -isysroot "$SDK" -miphoneos-version-min=16.0 -fobjc-arc -O2)
xcrun clang "${COMMON[@]}" -c LCDockPlugin/LCDockRuntime.m -o build/LCDockRuntime.o
xcrun clang "${COMMON[@]}" -c LCDockPlugin/LCDockPluginEntry.m -o build/LCDockPluginEntry.o

xcrun swiftc \
  -target arm64-apple-ios16.0 \
  -sdk "$SDK" \
  -swift-version 5 \
  -O \
  -emit-library \
  -module-name LCDockPlugin \
  -import-objc-header "$ROOT/LCDockPlugin/LCDockPlugin-Bridging.h" \
  -Xlinker -install_name -Xlinker @rpath/LCDock.dylib \
  -Xlinker -undefined -Xlinker dynamic_lookup \
  -framework Foundation -framework UIKit -framework SwiftUI -framework Combine \
  -framework UniformTypeIdentifiers \
  "$ROOT/build/LCDockRuntime.o" "$ROOT/build/LCDockPluginEntry.o" \
  "$ROOT/LCDockPlugin/LCDPController.swift" \
  "$ROOT/LCDockPlugin/LCDPEntryView.swift" \
  "$ROOT/LCDockPlugin/LCDPModel.swift" \
  "$ROOT/LCDockPlugin/LCDPPreferences.swift" \
  "$ROOT/LCDockPlugin/LCDPSettingsView.swift" \
  "$ROOT/LCDockPlugin/LCDPView.swift" \
  "$ROOT/LCDockPlugin/LCDockPluginMain.swift" \
  -o "$OUT"

file "$OUT"
xcrun lipo -info "$OUT"
xcrun nm -gU "$OUT" | grep -E 'LCDockPluginStart|LCDPController' | head -20 || true
