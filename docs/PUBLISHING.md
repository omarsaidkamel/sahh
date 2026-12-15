# GitHub publishing

Repository layout: Flutter application in `sahh/`; GitHub workflows in the repository root.

1. The project uses the MIT license, approved by its owner. Preserve LICENSE in source and binary distributions.
2. Create a public repository named `sahh` on the connected GitHub account. Initialize it with a README so the connector can attach a commit.
3. Upload the clean source tree, excluding caches, local settings and generated build files.
4. Push a version tag matching `sahh/pubspec.yaml` (currently `v2.0.1`).
5. The release workflow runs analysis/tests, builds Windows and Linux independently, packages both and publishes only after both succeed.
6. Check the release assets and test the downloads on clean systems. A GitHub connector commit may require starting the workflow manually from Actions; use its **Run workflow** input `v2.0.1`; select the `main` branch. The workflow creates a missing tag only after both builds succeed and rejects an existing tag that points at another commit.

## Verification

- `cd sahh && flutter pub get --enforce-lockfile`
- `cd sahh && flutter analyze --no-pub`
- `cd sahh && flutter test --no-pub`
- `cd sahh && flutter build linux --release --no-pub`
- On Windows: `cd sahh && flutter build windows --release --no-pub`
- `bash scripts/package-linux.sh`
- On Windows: `powershell -File scripts/package-windows.ps1`

The version tag must match the manifest. Releases include SHA256SUMS.txt. Windows binaries are unsigned; signing is a future improvement. Linux packages target x86_64 Ubuntu 22.04+ and compatible distributions. Linux global selected-text correction requires X11; Wayland retains the manual converter.
