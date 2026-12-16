#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' sahh/pubspec.yaml)
bundle=sahh/build/linux/x64/release/bundle
test -x "$bundle/smart_language"
test -s LICENSE
mkdir -p dist
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/Sahh"
cp -a "$bundle/." "$stage/Sahh/"
cp LICENSE README.md "$stage/Sahh/"
flutter_root=$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")
mkdir -p "$stage/Sahh/licenses/flutter-engine"
cp "$flutter_root/LICENSE" "$stage/Sahh/licenses/Flutter-LICENSE"
for engine in "$flutter_root"/bin/cache/artifacts/engine/linux-x64*; do
  test -d "$engine" || continue
  mkdir -p "$stage/Sahh/licenses/flutter-engine/$(basename "$engine")"
  find "$engine" -maxdepth 1 -type f -name 'LICENSE*' -exec cp {} "$stage/Sahh/licenses/flutter-engine/$(basename "$engine")/" \;
done
tar -C "$stage" -czf "dist/Sahh-$version-linux-x64.tar.gz" Sahh

deb="$stage/deb"
mkdir -p "$deb/opt/sahh" "$deb/usr/bin" "$deb/usr/share/applications" "$deb/usr/share/icons/hicolor/256x256/apps" "$deb/usr/share/doc/sahh" "$deb/DEBIAN"
cp -a "$bundle/." "$deb/opt/sahh/"
cp LICENSE "$deb/usr/share/doc/sahh/copyright"
cp -a "$stage/Sahh/licenses" "$deb/usr/share/doc/sahh/"
cp sahh/assets/app_icon.png "$deb/usr/share/icons/hicolor/256x256/apps/sahh.png"
ln -s /opt/sahh/smart_language "$deb/usr/bin/sahh"
cat > "$deb/usr/share/applications/io.github.omarsaidkamel.sahh.desktop" <<'EOF'
[Desktop Entry]
Name=Sahh
Name[ar]=صحح
Comment=Correct Arabic and English keyboard layout mistakes
Exec=sahh
Icon=sahh
Terminal=false
Type=Application
Categories=Utility;Accessibility;
StartupWMClass=io.github.omarsaidkamel.smart_language
EOF
cat > "$deb/DEBIAN/control" <<EOF
Package: sahh
Version: $version
Section: utils
Priority: optional
Architecture: amd64
Maintainer: Omar Said Kamel <75030145+omarsaidkamel@users.noreply.github.com>
Depends: libegl1, libgles2, libgtk-3-0, libkeybinder-3.0-0, libayatana-appindicator3-1, libnotify4, libx11-6, libxtst6, libstdc++6, libc6 (>= 2.35)
Description: Arabic and English keyboard layout correction assistant
 Local desktop utility with manual conversion and X11 selected-text correction.
EOF
chmod -R u=rwX,go=rX "$deb"
dpkg-deb --root-owner-group --build "$deb" "dist/Sahh-$version-linux-amd64.deb"
