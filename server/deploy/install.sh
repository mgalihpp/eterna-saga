#!/usr/bin/env bash
# Run as root inside the uploaded release folder after setup-postgres.sh: puts the files in /opt/eterna and starts the service.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
id eterna >/dev/null 2>&1 || useradd --system --home /opt/eterna --shell /usr/sbin/nologin eterna
install -d -m 755 /opt/eterna
src="$(cd "$(dirname "$0")" && pwd)"
install -m 755 "$src/eterna-server" /opt/eterna/eterna-server
rm -rf /opt/eterna/data /opt/eterna/ui
cp -r "$src/data" /opt/eterna/data
cp -r "$src/ui" /opt/eterna/ui
chown -R root:eterna /opt/eterna; chmod 640 /opt/eterna/.env
install -m 644 "$src/eterna-server.service" /etc/systemd/system/eterna-server.service
systemctl daemon-reload
systemctl enable --now eterna-server
sleep 2
systemctl --no-pager status eterna-server | head -12
