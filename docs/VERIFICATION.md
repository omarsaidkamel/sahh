# Release verification — 2026-12-16

## Published

- Public MIT source: https://github.com/omarsaidkamel/sahh
- Corrected release: https://github.com/omarsaidkamel/sahh/releases/tag/v2.0.2
- Immutable release source: `389ec3038a1d2f204c4ef4cf44105407840dd10a`.
- Builds, native regressions and packaged runtime gates: https://github.com/omarsaidkamel/sahh/actions/runs/49741492489
- Independent tests of public downloads: https://github.com/omarsaidkamel/sahh/actions/runs/49742397584
- Permanent structured results: [runtime-results-2.0.2.json](runtime-results-2.0.2.json). Harness, reproduced failures and scope: [CLEAN_RUNTIME.md](CLEAN_RUNTIME.md).

## Windows — verified

The public ZIP ran on a separate Windows Server 2022 VM. No Flutter/Dart SDK was installed by the test or available on PATH. The application used a fresh profile and a PATH limited to Windows. All loaded modules were audited; the Flutter engine, keyboard plugin and numbered VC runtime DLLs loaded from the application directory. A visible first-frame window, continued process lifetime and absence of startup errors passed.

The actual Ctrl+Alt+Space shortcut corrected selected text in an independent native Windows EDIT control in both directions (`hgsghl ugd;l` ↔ `السلام عليكم`). An empty selection changed neither text nor clipboard. The same functional test failed against public v2.0.1 before the asynchronous fix, while focus, native copy and shortcut registration were verified.

The runner includes development tools, so this is dependency-isolated execution on a hosted VM, not a pristine physical Windows 10/11 image. Module auditing prevents borrowing a runtime from those development directories. Internal Flutter converter controls were not available through UIA on this runner.

## Linux — verified

Both the DEB and portable tar.gz passed independently on clean Ubuntu 22.04 and 24.04 images. No Flutter/Dart SDK or C/C++ compiler was present. Runtime execution used a normal user, no network, no host mounts and no container capabilities.

Each package passed startup, rendered UI, manual English/Arabic conversion and reverse conversion, copy-result, the real X11 selected-text shortcut against an independent GTK entry, and preservation of text/clipboard when no selection exists. The DEB installed through apt using its declared dependencies, including the newly required EGL/GLES libraries.

Native regressions passed for hotkey registration guards and clipboard ownership invalidation when another same-process GTK provider copies newer data.

## Build and download integrity — verified

Both platform builds passed lockfile installation, static analysis and all three Dart tests with Flutter 3.47.1 / Dart 3.13.1. Native Windows/Linux release builds and packaging passed. The release tag resolves to the tested source commit. The release workflow requires both packaged runtime jobs before publishing and pins checkout to the triggering SHA.

All three public package downloads succeeded. Their computed SHA-256 values matched both SHA256SUMS.txt and GitHub asset digests. ZIP integrity and required Windows engine/CRT/assets files passed; Linux tar contents and DEB metadata/dependencies were inspected.

| Asset | SHA-256 |
| --- | --- |
| Windows ZIP | `25a321219be1e51feee45f74488327e9b75f221e31d28cec3ce9d735cc7a2006` |
| Linux tar.gz | `dd9721ee46030c611e37f491c34faf88663a34eee24f38d9abc0978c1424fb44` |
| Linux DEB | `1eae12c12238aa7fafaae1e853d1b011fa7bbc70558a69fafdd718f69b215689` |

Screenshots, application logs, module lists and accessibility snapshots are retained in the published-download run artifacts (subject to GitHub retention):

- [Windows](https://github.com/omarsaidkamel/sahh/actions/runs/49742397584/artifacts/16972462859)
- [Ubuntu 22.04](https://github.com/omarsaidkamel/sahh/actions/runs/49742397584/artifacts/16973505125)
- [Ubuntu 24.04](https://github.com/omarsaidkamel/sahh/actions/runs/49742397584/artifacts/16971744147)

## Remaining limitations and recommendations

- Recommended: sign Windows binaries and add physical Windows 10/11 testing with real graphics drivers.
- External-edit tests cover standard EDIT/GTK controls, not every editor or elevated application. Physical-key cancellation and clipboard-contention timing were reviewed, not fully automated.
- Linux selected-text correction requires X11. Wayland supports the manual converter; Linux automatic monitoring remains unavailable.
- Clipboard rollback on Linux preserves plain text, not arbitrary image/rich clipboard formats.
- Legacy AppIndicator deprecation warnings remain. macOS source is retained without a published macOS package.
