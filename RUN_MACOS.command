#!/bin/bash
set -u
cd "$(dirname "$0")/sahh"

echo "=============================================="
echo "Sahh 2.0.1 - macOS setup and run"
echo "=============================================="

if ! command -v flutter >/dev/null 2>&1; then
  echo "ERROR: Flutter was not found in PATH."
  echo "Install Flutter, then run this file again."
  read -r -p "Press Enter to close..." _
  exit 1
fi

flutter config --enable-macos-desktop >/dev/null 2>&1 || true

if [ ! -d "macos/Runner" ]; then
  echo "[1/5] Creating the macOS runner using your installed Flutter version..."
  flutter create --platforms=macos --project-name smart_language . || exit 1
else
  echo "[1/5] macOS runner already exists."
fi

# Sahh needs Accessibility/keyboard event APIs, which are not compatible with
# the default app sandbox used by a generic Flutter macOS template.
echo "[2/5] Applying Sahh macOS permissions/build settings..."
for f in macos/Runner/DebugProfile.entitlements macos/Runner/Release.entitlements; do
  if [ -f "$f" ]; then
    /usr/libexec/PlistBuddy -c "Set :com.apple.security.app-sandbox false" "$f" >/dev/null 2>&1 || \
      /usr/libexec/PlistBuddy -c "Add :com.apple.security.app-sandbox bool false" "$f" >/dev/null 2>&1 || true
  fi
done

if [ -f "macos/Runner/Info.plist" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName صَحِّح" macos/Runner/Info.plist >/dev/null 2>&1 || \
    /usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string صَحِّح" macos/Runner/Info.plist >/dev/null 2>&1 || true
fi

if [ -f "macos/Runner/Configs/AppInfo.xcconfig" ]; then
  /usr/bin/sed -i '' 's/^PRODUCT_NAME = .*/PRODUCT_NAME = Sahh/' macos/Runner/Configs/AppInfo.xcconfig || true
  /usr/bin/sed -i '' 's/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = com.sahh.desktop/' macos/Runner/Configs/AppInfo.xcconfig || true
fi

# Replace the generated Flutter icon with Sahh's icon where the standard
# template filenames are present.
ICON="assets/app_icon.png"
ICON_DIR="macos/Runner/Assets.xcassets/AppIcon.appiconset"
if command -v sips >/dev/null 2>&1 && [ -d "$ICON_DIR" ]; then
  for size in 16 32 64 128 256 512 1024; do
    target="$ICON_DIR/app_icon_${size}.png"
    if [ -f "$target" ]; then
      sips -z "$size" "$size" "$ICON" --out "$target" >/dev/null 2>&1 || true
    fi
  done
fi

echo "[3/5] Resolving Flutter packages..."
flutter pub get || exit 1

echo "[4/5] Checking macOS desktop toolchain..."
flutter doctor -v

echo "[5/5] Starting Sahh on macOS..."
echo "On first use, macOS may ask for Accessibility/Input Monitoring permission."
echo "Allow Sahh, return to the app, and enable Monitoring again."
flutter run -d macos
status=$?

if [ $status -ne 0 ]; then
  echo
  echo "Sahh did not start. Keep this window open and send the error shown above."
  read -r -p "Press Enter to close..." _
fi
exit $status
