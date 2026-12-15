#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
engine="$PWD/sahh/linux/flutter/ephemeral"
test -f "$engine/libflutter_linux_gtk.so"
binary=$(mktemp)
trap 'rm -f "$binary"' EXIT
# Word splitting is intentional for pkg-config compiler and linker arguments.
clang++ -std=c++17 -Werror=sometimes-uninitialized \
  test/native/hotkey_missing_registration_test.cc -I "$engine" \
  $(pkg-config --cflags --libs gtk+-3.0 keybinder-3.0) \
  -L "$engine" -Wl,-rpath,"$engine" -lflutter_linux_gtk -o "$binary"
"$binary"
echo 'Linux missing-registration regression checks passed.'
