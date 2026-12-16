# Sahh project instructions

## Project facts

- Product: صَحِّح (Sahh), Arabic/English desktop keyboard layout correction.
- Client: Flutter desktop; Dart UI with native Windows, Linux and macOS keyboard bridges.
- Backend/authentication: none.
- Storage: local JSON settings and optional correction history; no database server.
- State management: AppController (ChangeNotifier).
- Distribution: public GitHub source and Windows/Linux x64 GitHub Releases.
- Environments: local development and GitHub Actions release builds.

## Repository map

- App: `sahh/lib/`
- Native plugin: `sahh/packages/smart_keyboard_windows/`
- Vendored hotkey fix: `sahh/packages/hotkey_manager_linux/` (preserve MIT license and SAHH_PATCHES.md).
- Tests: `sahh/test/`, `test/native/`
- Packaging: `scripts/`
- CI: `.github/workflows/desktop-release.yml`

## Commands

Run Flutter commands from `sahh/` with Flutter 3.47.1:

- Install: `flutter pub get --enforce-lockfile`
- Format: `dart format lib test`
- Analyze: `flutter analyze --no-pub`
- Unit tests: `flutter test --no-pub`
- Build debug: `flutter build linux --debug` or `flutter build windows --debug`
- Build release: `flutter build linux --release --no-pub` or `flutter build windows --release --no-pub`

Run from the repository root after building:

- Native Linux regression (requires Xvfb): `bash scripts/test-linux-native.sh`
- Linux packaging: `bash scripts/package-linux.sh`
- Windows packaging: `powershell -File scripts/package-windows.ps1`

## Constraints

Arabic RTL is first-class. Conversion runs locally. Never commit settings/history or build caches. Linux selected-text correction requires X11; do not promise global keyboard injection on Wayland. Keep licenses in distributions. Version tags must match pubspec.yaml. Both platform builds must pass before publishing a release. Run native checks after changing the vendored hotkey patch.

- Clean packaged Linux runtime: `bash scripts/test-linux-runtime.sh dist runtime-results/linux 22.04`
- Published Windows runtime: `powershell -File scripts/test-windows-runtime.ps1 -Tag v2.0.2`
