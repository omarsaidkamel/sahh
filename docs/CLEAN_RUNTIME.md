# Clean runtime verification

The test programs execute packaged binaries, not `flutter run`. They do not install the Flutter or Dart SDK in the runtime environment.

## Problems reproduced in v2.0.1

1. A clean Ubuntu 22.04 container aborted at startup because `libGLESv2.so.2` was absent. The DEB did not declare it. The package now requires `libegl1` and `libgles2`; the portable installation instructions include both.
2. The X11 selected-text shortcut failed against an independent GTK text entry. Blocking waits prevented GTK clipboard ownership changes from being processed at the right time. Correction now uses asynchronous clipboard callbacks, waits for modifiers to be released, checks the target window, and has a two-second deadline.
3. Review identified a clipboard race during cancellation or paste. Each clipboard write now has an invalidatable provider token and an X selection ownership check. A newer copy is neither pasted as the correction nor overwritten during rollback. Modifiers are rechecked immediately before injecting copy and paste.

4. On Windows the public v2.0.1 ZIP showed its first frame and loaded app-local dependencies, but the selected-text shortcut left an external EDIT control unchanged. Foreground focus and shortcut registration were verified; the clipboard stayed at its sentinel value. The synchronous modifier/clipboard waits blocked the platform thread that owns the low-level keyboard hook. A Win32 timer now advances correction while the message loop remains live. It bounds waits, checks window and focused control, rejects a clipboard owner from another process, and cancels pre-injection correction on real keyboard navigation/typing. Successful injection completes immediately, avoiding a stale busy operation or a false failure after replacement.

## Runtime tests

### Windows

A separate Windows Server 2022 GitHub VM downloads the public ZIP, verifies its SHA-256, and starts the executable with a new settings directory and a child PATH limited to Windows. It checks a visible Flutter first-frame window, startup errors, and loaded DLL paths. Flutter, the application plugins and the numbered Microsoft VC runtime DLLs must load from the application directory; dependencies from a development-tool directory are rejected. JSON module lists, logs and a PNG screenshot are retained.

A real native Windows EDIT control runs on its own STA/message-loop thread in the PowerShell test process, independently of Sahh. The test sends the actual global shortcut with modifiers held, checks English-to-Arabic replacement and its reverse, and checks that empty selection leaves both text and clipboard intact. The preflight verifies focus, selected range, native copying, and that the correction shortcut is registered.

The v2.0.1 startup-only baseline passed: https://github.com/omarsaidkamel/sahh/actions/runs/49732162971. The deeper external-edit test then reproduced the functional failure: https://github.com/omarsaidkamel/sahh/actions/runs/49740458963.

The Windows runner has development tools preinstalled, but this test installs no Flutter/Dart SDK, excludes development paths from the app environment, and rejects loaded modules outside the package or Windows directory. The required engine, plugin and VC redistributable DLLs are audited as app-local. This proves the tested app does not borrow its runtime from a Flutter installation. It does not substitute for a pristine physical Windows 10/11 installation or every graphics driver. Flutter UIA exposed only a native view on this runner; internal Windows manual-converter controls are not automated by this suite.

### Linux

A fresh Ubuntu image installs the DEB through apt. It contains a virtual display, accessibility test tools, fonts and a software graphics driver. No Flutter/Dart SDK or C/C++ compiler is installed. The actual tests run as an ordinary user with no network, no host mounts and all container capabilities dropped.

Both the installed DEB and portable tar.gz run with separate new settings/cache directories. The tests check rendered UI, English/Arabic conversion, reverse conversion, copying the result, selected-text replacement in another process while the hotkey is held, and preserving the previous clipboard when no text is selected. Screenshots, accessibility state and JSON results are retained. A native GTK regression also verifies that independent same-process clipboard copies invalidate a correction's ownership.

Local candidates passed the DEB and portable cases before publication. The release workflow additionally rebuilds from source and requires both clean runtime jobs to pass before publication. The standalone published-package workflow can test Ubuntu 22.04 and 24.04.

## Candidate release evidence

The v2.0.2 Windows runtime job passed both external correction directions and empty-selection safety, with app-local runtime libraries: https://github.com/omarsaidkamel/sahh/actions/runs/49741492489/job/153233028734. The same native EDIT test failed against v2.0.1, providing a before/after regression check. Final published-download results are recorded in VERIFICATION.md.

## Reproduce

- Windows: `./scripts/test-windows-runtime.ps1 -Tag v2.0.2`
- Download Linux: `python3 scripts/download-linux-release.py v2.0.2 dist`
- Ubuntu 22.04: `bash scripts/test-linux-runtime.sh dist runtime-results/linux 22.04`
- Ubuntu 24.04: `bash scripts/test-linux-runtime.sh dist runtime-results/linux 24.04`

Docker is required for the Linux harness. The network is used to build the test image and download dependencies, then disabled for application execution. The results describe X11; Wayland global input restrictions remain.

## Scope and remaining limitations

The fixtures cover a native Windows EDIT control and a GTK entry under X11; they do not prove every third-party editor, elevated application, or rich clipboard format. Windows real-key cancellation and clipboard-contention timing were reviewed in code but are not physical-key automation coverage. Linux clipboard rollback preserves plain text, not arbitrary image/rich clipboard formats. Windows packages remain unsigned. See VERIFICATION.md for the final release evidence.
