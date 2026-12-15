# Sahh GitHub Release Implementation Plan

**Goal:** Public MIT source and downloadable Windows/Linux desktop releases.
**Architecture:** Existing Flutter app in `sahh/`; root GitHub workflow performs platform builds then publishes an all-platform release.
**Tech stack:** Flutter 3.47.1, native C++ bridges, GitHub Actions, ZIP/tar/DEB.
**Spec:** ../specs/2026-12-15-github-release-design.md

## Constraints and review focus

Keep caches and local configuration private. Preserve existing correction behavior and document Wayland limits. Validate version tags, include all native libraries, do not publish partially failed builds, and report unsigned Windows binaries.

- [x] Restore missing Windows/Linux runners using the installed Flutter templates; preserve plugin source and branding.
- [x] Add MIT license, source ignores, user download instructions and build documentation.
- [x] Add root Actions workflow and packaging scripts with version/license checks and complete-release gating.
- [x] Verify analysis, existing unit tests, Linux native build and packaging; record environment-dependent limitations. See ../../VERIFICATION.md.
- [ ] Create public repository, publish source, build both platforms and verify release downloads. Requires browser GitHub sign-in for repository creation.
