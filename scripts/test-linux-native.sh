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
clang++ -std=c++17 -Werror=sometimes-uninitialized \
  test/native/clipboard_ownership_test.cc -I "$engine" \
  $(pkg-config --cflags --libs gtk+-3.0 x11 xtst) \
  -L "$engine" -Wl,-rpath,"$engine" -lflutter_linux_gtk -o "$binary"
display_file=$(mktemp)
Xvfb -displayfd 3 -screen 0 1024x768x24 -nolisten tcp 3>"$display_file" >/dev/null 2>&1 &
display_pid=$!
trap 'kill "$display_pid" 2>/dev/null || true; rm -f "$binary" "$display_file"' EXIT
for attempt in $(seq 1 50); do
  test -s "$display_file" && break
  sleep 0.1
done
test -s "$display_file"
DISPLAY=":$(cat "$display_file")" timeout 20s "$binary"
echo 'Linux clipboard ownership regression checks passed.'
