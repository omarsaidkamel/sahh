#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/sahh"

echo "=============================================="
echo "Sahh 2.0.1 - Linux setup and run"
echo "=============================================="

if ! command -v flutter >/dev/null 2>&1; then
  echo "ERROR: Flutter was not found in PATH."
  exit 1
fi

missing=0
for module in gtk+-3.0 keybinder-3.0 libnotify x11 xtst; do
  if ! pkg-config --exists "$module" 2>/dev/null; then
    echo "Missing Linux development package: $module"
    missing=1
  fi
done

# tray_manager uses Ayatana/AppIndicator. Accept either implementation.
if ! pkg-config --exists ayatana-appindicator3-0.1 2>/dev/null && \
   ! pkg-config --exists appindicator3-0.1 2>/dev/null; then
  echo "Missing AppIndicator/Ayatana development package."
  missing=1
fi

if [ $missing -ne 0 ]; then
  echo
  echo "On Ubuntu/Debian run from the project root:"
  echo "  ./INSTALL_LINUX_DEPS.sh"
  echo "Then run ./RUN_LINUX.sh again."
  exit 1
fi

flutter config --enable-linux-desktop >/dev/null 2>&1 || true

if [ ! -d "linux/runner" ]; then
  echo "[1/4] Creating the Linux runner using your installed Flutter version..."
  flutter create --platforms=linux --project-name smart_language . || exit 1
else
  echo "[1/4] Linux runner already exists."
fi

echo "[2/4] Resolving Flutter packages..."
flutter pub get || exit 1

echo "[3/4] Session: ${XDG_SESSION_TYPE:-unknown}"
if [ "${XDG_SESSION_TYPE:-}" = "wayland" ]; then
  echo "NOTE: Wayland blocks generic global keyboard monitoring/injection."
  echo "Sahh will still run; use the built-in manual converter."
else
  echo "X11 detected: selected-text correction is enabled."
fi

echo "[4/4] Starting Sahh on Linux..."
flutter run -d linux
