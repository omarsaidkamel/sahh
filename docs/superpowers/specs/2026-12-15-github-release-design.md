# Sahh public desktop release

The owner requested public open-source hosting and directly downloadable Windows and Linux applications, and selected MIT. Publish under `omarsaidkamel/sahh` with the existing `sahh/` application layout, keeping generated caches and private settings out of source control.

## Approach

Use GitHub Actions to build on each target OS and attach Windows x64 ZIP, Linux x64 tar.gz and Ubuntu-compatible amd64 DEB to GitHub Releases. Native runners are committed rather than generated during each build. Release is gated on analysis, existing unit tests and both native builds. Pin Flutter 3.47.1 and the dependency lockfile. Include app-local Windows CRT DLLs and checksum manifests.

Existing scripts produce local builds, but do not provide public downloads. Actions artifacts alone require GitHub sign-in and expire; Releases meet the requested public distribution goal. App stores and signing certificates are beyond this change.

## Limits

No feature redesign. Linux X11 supports selected-text correction; Wayland supports the manual converter subject to session restrictions. Windows binaries are unsigned. macOS native plugin source remains available but macOS is not an advertised release target. Runtime desktop checks and clean-system installs must be reported separately from compilation.
