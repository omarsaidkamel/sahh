# Verification — 2026-12-15

## Passed locally

- Flutter 3.47.1 / Dart 3.13.1; lockfile installation with `--enforce-lockfile`.
- `dart format --output=none --set-exit-if-changed lib/main.dart`.
- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: 3 layout conversion tests passed.
- Native Linux regression: original hotkey plugin fails compilation for uninitialized identifiers; patched plugin compiles and passes stale-callback, repeated-unregister and Space-alias checks.
- `flutter build linux --release --no-pub`: succeeded after the final native changes.
- Linux debug startup and hot reload succeeded. The initial Space shortcut binding failures disappeared after normalizing the keypad alias.
- Linux tar.gz and DEB generated successfully; inspected executable, Flutter library, assets, NOTICES.Z, desktop entry, symlink and included licenses.
- Workflow YAML, read-only build permission and dependent release job checked; shell scripts pass `bash -n`.
- Targeted source scan found no private key headers, GitHub token patterns or AWS access-key patterns. This is not a comprehensive security audit.

## Environment and limits

Local Linux compilation used Ubuntu's installed Clang 21 and temporarily extracted official dependency packages. No system packages were installed. Public Linux binaries must be built on the workflow's Ubuntu 22.04 runner before claiming compatibility with Ubuntu 22.04; local validation binaries were not published.

Windows native compilation, PowerShell packaging and a clean Windows install have not been executed. GitHub-hosted workflows have not run. GitHub repository creation and release publication are blocked on browser sign-in. Existing connector access supports code edits but does not expose repository creation.

No end-to-end verification of correcting text in another application or clean-system DEB installation was performed. Legacy AppIndicator deprecation warnings remain. Windows builds are unsigned. macOS is not part of this release pipeline.

## Before public release

1. Sign into GitHub, create the public repository and upload this clean source.
2. Build Windows and Linux using the workflow and confirm all release assets exist.
3. Check the packaged downloads on clean Windows and Linux systems, including the X11 selected-text shortcut and manual conversion.
4. Recommended: sign Windows binaries when a signing certificate is available.
