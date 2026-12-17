#!/usr/bin/env bash
# Creates the eterna_app role and the eterna_saga database on the VPS's PostgreSQL and writes /opt/eterna/.env.
# Run as root:  bash setup-postgres.sh
# The password is generated here and only ever written to /opt/eterna/.env (mode 600). Nothing is echoed.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
install -d -m 755 /opt/eterna
pw="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 28)"
if sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='eterna_app'" | grep -q 1; then
  echo "role eterna_app exists: keeping its password, keeping .env if present"
  [ -f /opt/eterna/.env ] || { echo "no /opt/eterna/.env: set DATABASE_URL there by hand"; exit 1; }
else
  sudo -u postgres psql -v ON_ERROR_STOP=1 -c "CREATE ROLE eterna_app LOGIN PASSWORD '$pw'"
  sudo -u postgres psql -v ON_ERROR_STOP=1 -c "CREATE DATABASE eterna_saga OWNER eterna_app"
  umask 077
  cat > /opt/eterna/.env <<ENV
DATABASE_URL=postgres://eterna_app:${pw}@127.0.0.1:5432/eterna_saga?sslmode=disable
LISTEN_ADDR=:8080
REPO_ROOT=/opt/eterna
AUTOSAVE_SECONDS=300
TICK_HZ=20
ENV
fi
echo "ok: database eterna_saga ready, config in /opt/eterna/.env"
