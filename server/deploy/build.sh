#!/usr/bin/env bash
# Builds the Linux server and a release folder to copy to the VPS.  Run from anywhere:  bash server/deploy/build.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../.." && pwd)"
out="$repo/server/bin/release"
rm -rf "$out"; mkdir -p "$out/ui/pregame/hair"
(cd "$repo/server" && GOOS=linux GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o "$out/eterna-server" ./cmd/eterna-server)
cp -r "$repo/data" "$out/data"
cp "$repo/ui/pregame/hair/hair_colors.json" "$out/ui/pregame/hair/"
cp "$here/setup-postgres.sh" "$here/eterna-server.service" "$here/install.sh" "$out/"
echo "release folder: $out"
