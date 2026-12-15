#!/bin/bash
set -u
cd "$(dirname "$0")"
# Reuse the setup logic by ensuring the runner exists and is patched first.
if [ ! -d "sahh/macos/Runner" ]; then
  echo "Run RUN_MACOS.command once first so the macOS runner is generated and patched."
  exit 1
fi
cd sahh
flutter pub get || exit 1
flutter build macos --release
