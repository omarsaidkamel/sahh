#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
packages=$(realpath "${1:-$root/dist}")
results=$(realpath -m "${2:-$root/runtime-results/linux}")
ubuntu_version=${3:-22.04}
test "$ubuntu_version" = 22.04 || test "$ubuntu_version" = 24.04
stage=$(mktemp -d)
name="sahh-runtime-$(date +%s)-$RANDOM"
cleanup() {
  mkdir -p "$results"
  docker cp "$name:/home/tester/results/." "$results/" 2>/dev/null || true
  docker rm -f "$name" >/dev/null 2>&1 || true
  docker image rm "$name" >/dev/null 2>&1 || true
  rm -rf "$stage"
}
trap cleanup EXIT
mkdir "$stage/packages"
cp "$root/test/runtime/linux/"{Dockerfile,probe.py,external_entry.py} "$stage/"
cp "$packages/"*.deb "$packages/"*.tar.gz "$stage/packages/"
docker build --build-arg "UBUNTU_VERSION=$ubuntu_version" --tag "$name" "$stage"
# Run as the image's unprivileged user, without network, host mounts or capabilities.
docker run --name "$name" --network none --cap-drop ALL "$name"
