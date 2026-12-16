# Clean runtime verification

The test programs execute packaged binaries, not `flutter run`. They do not install the Flutter or Dart SDK in the runtime environment.

## Problems reproduced in v2.0.1

1. A clean Ubuntu 22.04 container aborted at startup because `libGLESv2.so.2` was absent. The DEB did not declare it. The package now requires `libegl1` and `libgles2`; the portable installation instructions include both.
2. The X11 selected-text shortcut failed against an independent GTK text entry. Blocking waits prevented GTK clipboard ownership changes from being processed at the right time. Correction now uses asynchronous clipboard callbacks, waits for modifiers to be released, checks the target window, and has a two-second deadline.
3. Review identified a clipboard race during cancellation or paste. Each clipboard write now has an invalidatable provider token and an X selection ownership check. A newer copy is neither pasted as the correction nor overwritten during rollback. Modifiers are rechecked immediately before injecting copy and paste.

## Runtime tests

### Windows

A separate Windows Server 2022 GitHub VM downloads the public ZIP, verifies its SHA-256, and starts the executable with a new settings directory and a child PATH limited to Windows. It checks a visible Flutter first-frame window, startup errors, and loaded DLL paths. Flutter, the application plugins and the numbered Microsoft VC runtime DLLs must load from the application directory; dependencies from a development-tool directory are rejected. JSON module lists, logs and a PNG screenshot are retained.

The v2.0.1 baseline passed: https://github.com/omarsaidkamel/sahh/actions/runs/49732162971

This test proves startup and runtime dependency independence. It does not substitute for interactive testing on every Windows 10/11 graphics driver.

### Linux

A fresh Ubuntu image installs the DEB through apt. It contains a virtual display, accessibility test tools, fonts and a software graphics driver. No Flutter/Dart SDK or C/C++ compiler is installed. The actual tests run as an ordinary user with no network, no host mounts and all container capabilities dropped.

Both the installed DEB and portable tar.gz run with separate new settings/cache directories. The tests check rendered UI, English/Arabic conversion, reverse conversion, copying the result, selected-text replacement in another process while the hotkey is held, and preserving the previous clipboard when no text is selected. Screenshots, accessibility state and JSON results are retained. A native GTK regression also verifies that independent same-process clipboard copies invalidate a correction's ownership.

Local candidates passed the DEB and portable cases before publication. The release workflow additionally rebuilds from source and requires both clean runtime jobs to pass before publication. The standalone published-package workflow can test Ubuntu 22.04 and 24.04.

## Reproduce

- Windows: `./scripts/test-windows-runtime.ps1 -Tag v2.0.2`
- Download Linux: `python3 scripts/download-linux-release.py v2.0.2 dist`
- Ubuntu 22.04: `bash scripts/test-linux-runtime.sh dist runtime-results/linux 22.04`
- Ubuntu 24.04: `bash scripts/test-linux-runtime.sh dist runtime-results/linux 24.04`

Docker is required for the Linux harness. The network is used to build the test image and download dependencies, then disabled for application execution. The results describe X11; Wayland global input restrictions remain.
