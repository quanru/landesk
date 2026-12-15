#!/usr/bin/env bash
set -euo pipefail
dest=${1:?output directory}
dest=$(cd "$dest" && pwd)
cd "$(dirname "$0")"
# Go 1.27 raises the macOS deployment target above LanDesk 12.3.
if [[ ${GOOS:-$(go env GOOS)} == darwin ]]; then export GOTOOLCHAIN=go1.26.10; fi
build=$(tr -d '\r' < ../../flutter/pubspec.yaml | sed -n 's/^version: .*+\([0-9][0-9]*\)$/\1/p')
test -n "$build"
flags="-s -w -X main.buildNumber=$build"
ext=
if [[ $(go env GOOS) == windows ]]; then
  ext=.exe
  flags="$flags -H=windowsgui"
fi
CGO_ENABLED=0 go build -buildvcs=false -trimpath -ldflags "$flags" -o "$dest/landesk-update$ext" .
