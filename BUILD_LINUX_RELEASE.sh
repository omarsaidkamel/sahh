#!/usr/bin/env bash
set -e
cd "$(dirname "$0")/sahh"
if [ ! -d "linux/runner" ]; then
  flutter create --platforms=linux --project-name smart_language .
fi
flutter pub get
flutter build linux --release
