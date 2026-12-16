# Release verification — 2026-12-16

## Published

- Public source: https://github.com/omarsaidkamel/sahh
- Release: https://github.com/omarsaidkamel/sahh/releases/tag/v2.0.1
- Verified release build: https://github.com/omarsaidkamel/sahh/actions/runs/49653614164
- Release tag points to source commit `3a948c13711770f580f1996e611861323a75057a`.
- MIT license approved by the owner; caches and local state excluded.

## Passed

- Flutter 3.47.1 / Dart 3.13.1 lockfile installation, analysis and all 3 layout-conversion tests on both Windows Server 2022 and Ubuntu 22.04 GitHub runners.
- Native Windows and Linux release builds, platform packaging and public release publication.
- Native Linux regression tests for stale callbacks, repeated unregister and the physical-Space mapping.
- Local Linux debug startup and hot reload; the initial Space binding failures disappeared after fixing its alias.
- Formatting check for the modified Dart entry point.
- Public downloads of all 3 application packages and SHA256SUMS.txt succeeded. Computed SHA-256 digests match GitHub asset digests and the published checksum manifest.
- Windows ZIP integrity verified; executable, Flutter DLL, Microsoft CRT DLLs, ICU data, Flutter assets and license notices present.
- Linux tar integrity and executable/engine/assets/license contents verified.
- Published DEB inspected for executable, desktop entry and launcher symlink.
- All 92 initial public source files were compared byte-for-byte with the prepared local tree.
- Shell syntax and workflow release gating checked; targeted scan found no private key headers, GitHub token patterns or AWS access-key patterns. This is not a comprehensive security audit.

## Not verified

- Interactive application behavior and clean installation on a physical Windows machine.
- Clean-system DEB installation and text replacement inside third-party applications.
- Distribution-specific desktop integration beyond the tested Linux startup.

## Remaining limitations

- Windows binaries are unsigned; signing is recommended.
- Linux automatic monitoring is unavailable. X11 supports selected-text correction; Wayland restricts global keyboard operations and supports the manual converter.
- Legacy AppIndicator deprecation warnings remain.
- macOS source is retained, but there is no macOS release in this pipeline.
