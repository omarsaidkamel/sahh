#!/usr/bin/env bash
set -e
if ! command -v apt-get >/dev/null 2>&1; then
  echo "This helper targets Debian/Ubuntu. Install equivalent packages for your distribution:"
  echo "GTK3 dev, keybinder-3.0 dev, AppIndicator/Ayatana dev, libnotify dev, X11 dev, Xtst dev, clang, cmake, ninja, pkg-config."
  exit 1
fi
sudo apt-get update
sudo apt-get install -y \
  clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev \
  libkeybinder-3.0-dev libayatana-appindicator3-dev libnotify-dev \
  libx11-dev libxtst-dev libegl1 libgles2
