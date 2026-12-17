# Eterna Saga server

One Go program (`cmd/eterna-server`) with three modules that can be split into processes later:
`login` (accounts, sessions), `char` (characters, saving), `world` (maps, A*, area of interest).
Protocol: binary WebSocket (`/ws`), protobuf, schema in `../proto/eterna.proto` (shared with the Godot client).
Design data (jobs, skills, items, maps) is read from `../data` at start; accounts and characters live in PostgreSQL.

## Run locally
1. PostgreSQL: database `eterna_saga` and a role that owns it. Copy `.env.example` to `.env` and fill `DATABASE_URL`.
2. `go run ./cmd/eterna-server` from `server/` (migrations run at start, listens on `:8080`).
3. Game: `godot --path . -- --server=127.0.0.1:8080` (or put `[server] url="ws://host:8080/ws"` in `user://net.cfg`). `--offline` plays the old local mode.

## Tests
`go test ./...` from `server/` (needs `TEST_DATABASE_URL`, an empty throwaway database).
`godot --headless --path . -s res://tests/online_smoke.gd -- --server=127.0.0.1:8080` plays two real clients against a running server.

## Deploy to a Linux VPS (systemd)
1. `bash server/deploy/build.sh` builds `server/bin/release/` (Linux binary, `data/`, hair colours, scripts).
2. Copy that folder to the VPS, e.g. `scp -r server/bin/release user@host:/tmp/eterna-release`.
3. On the VPS as root: `bash setup-postgres.sh` (creates role and database, writes `/opt/eterna/.env` with a generated password, mode 600), then `bash install.sh` (user `eterna`, `/opt/eterna`, systemd unit, starts it).
4. Open TCP 8080 in the firewall, or put nginx/caddy with TLS in front and use `wss://domain/ws`.
5. Client: `--server=host:8080` or `user://net.cfg`. Logs: `journalctl -u eterna-server -f`. Update: rebuild, copy, run `install.sh` again.
