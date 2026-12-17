# Pre-game UI: notes for the Godot session

Install: extract the zip so this folder is **res://ui/pregame/** (the paths in `pregame_spec.json` assume that).
It reuses the title pack in **res://ui/title/** (buttons, window, close button, keycaps, background, logo), so keep that folder.
Design base is 1920x1080, the same as the title screen; the game runs windowed at 1920x1080, so 1 design px = 1 screen px.
Every rect is in `pregame_spec.json > rects`; the mockups in `mockups/` are the target for each state. Match them pixel for pixel.
Numbers in `pregame_spec.json > proposals` (5 slots, name 4–16, ID 4–16, password 8+, server names, timings) are suggestions.

This pack is the UI design. There is no real server yet: build each screen against a small `NetClient` interface
(section 4) and back it with a local fake for now, so the real server can drop in later without touching the screens.

## 1. Flow
```
Title (res://ui/title) --Mulai Baru--> Login --ok--> Server --enter--> CharacterSelect --Main--> Loading --> game map
                                         |  Buat Akun -> RegisterDialog (modal)          |  empty slot -> CharacterCreate --ok--> CharacterSelect (new char selected)
                                         |  Keluar -> quit                               |  Hapus -> DeleteDialog (modal)
                                                                                         |  Ganti Server -> Server
Any screen: connection lost -> MessageDialog "Koneksi Terputus" (Ke Layar Judul / Sambung Lagi)
```
One scene per screen under `scenes/pregame/`, plus one shared `PregameBackground` (the title background + veil) kept alive
across screens so it never reloads. Esc = back on every screen (Login: quit dialog). Tab/Shift+Tab move focus in the order the fields are drawn.

## 2. Shared pieces
- Background: reuse the title Background node and parallax. Over it a `ColorRect` veil `#2e1a24` at alpha .28 (screens), .5 (loading), .45 (modal dim).
- Logo (login, server, loading): `res://ui/title/logo/logo@2x.png` at rect `logo`, with the title sunrays behind it.
- Window: StyleBoxTexture `res://ui/title/frames/window.png` + header title Fredoka 24 cream at x+46; header 52 px.
- Buttons: Button with the title StyleBoxTextures (`btn_*`, `btn_primary_*`, `btn_danger_*`). Icon left of the label, 10 px gap, icon = font size + 4, both centred as a group. Icons are white PNGs in `icons/`: set `modulate` from `icon_tints`.
- Text field (LineEdit): StyleBoxTexture `frames/field_<state>.png`, texture margins 20, **expand margins 4** (the texture has a 4 px glow pad). Content margin left 18 (52 with icon), font Inter Regular 18. Icon 22 px at x+30. Password: `secret = true`, secret char `●`, eye button 26 px at right-30 toggles it.
- Hint line under a field: 18 px tall, Inter SemiBold 14.5; muted / err (icons/bang_err) / ok (icons/check tinted #4f8a3a), icon 16 at x+8, text at x+22.
- Banner (status row): `frames/banner_<err|info|ok>.png` 9-slice 16, 44 px tall (36 on the create screen), icon 22 at x+24 (icons/bang_err, info_info, info_ok), text Inter SemiBold 15.5 at x+44.
- Keycap hints bottom-right and version bottom-left at margin 28, same as the title screen.
- Busy button: primary button in disabled style + `frames/spinner_small.png` rotating, label "Menghubungkan…" / "Membuat…".

## 3. Screens (node trees, states, data)

### 3.1 Login (`login.tscn`)
```
Login (Control full rect)
├─ Logo
└─ Window (window.png, rect login.window, title "Masuk Akun", no close)
   └─ Form (VBox at x+32, separation per rects)
      ├─ LabId "ID Akun"           ├─ IdField (icon user)
      ├─ LabPw "Kata Sandi"        ├─ PwField (icon lock, secret, eye)
      ├─ Remember (CheckBox "Ingat ID akun", frames/checkbox_*)
      ├─ Status (44: server line OR banner)
      ├─ LoginBtn (primary, play icon, "Masuk", 68)
      └─ Row2: RegisterBtn ("Buat Akun", plus) | QuitBtn ("Keluar")
```
States (mockups 01–03): normal (status row shows a green dot + "Server login online · N server aktif"),
error (fields red, banner err with the server's message), connecting (fields + buttons disabled, banner info, busy button).
Remember ID: save the ID only (never the password) in `user://account.cfg`; on open, fill ID and focus the password field.
Enter submits. Validate locally before sending: empty ID or password -> field error, no request.

### 3.2 Register (`register_dialog.tscn`, modal over Login)
Window "Buat Akun Baru" with close button. ID / Kata Sandi / Ulangi Kata Sandi, each with a hint line.
Live checks while typing: ID format (debounce 400 ms, then `check_account_id`), password strength, passwords match.
Buttons Kembali (200 wide) | Buat Akun (primary, check icon). Buat Akun disabled until all three are ok (mockup 05 shows errors).
The info banner states that gender is picked per character. On success: close, fill the ID on Login, info banner "Akun dibuat. Silakan masuk."

### 3.3 Server select (`server_select.tscn`)
Window "Pilih Server" with 4 rows (80 tall, gap 10). Row: status dot, name (Fredoka 22), "Terakhir dipakai" pill on the last used,
region · ping line, load label + 5 pips on the right. Row states: normal, hover, selected (gold bar left), disabled (maintenance: grey, shows the return time).
Full servers stay selectable; entering one shows MessageDialog "Server Penuh" (Coba Lagi / Pilih Lain), mockup 07.
Status banner: "Masuk sebagai <id> · N karakter di server <name>". Buttons Keluar Akun | Masuk Server. Double click a row = enter.
Up/Down move the selection; the last used server is selected on open.

### 3.4 Character select (`character_select.tscn`)
```
CharacterSelect
├─ Title "Pilih Karakter" (Fredoka 46, cream, outline 7 ink)     ├─ ServerChip (pill, right aligned)
├─ Slots (5 x SlotCard 300x500, gap 24)
│   SlotCard filled: slot_glow_* (hover/selected) + slot_card_* + platform_small + CharacterPreview (scale .78, feet at (150,360), dir S, idle)
│                    + Name (Fredoka 27) + "Job · Lv N" (Inter 16 plum) + map (14.5 muted)
│   SlotCard empty : slot_empty_* + plus circle + "Buat Karakter" + "Slot N kosong"
├─ InfoPanel (card_panel_plain, rect info): name + job pill, Base/Job level, Lokasi, Terakhir main, HP/SP bars, hair + gender line
│                    empty server: "Belum ada karakter di server ini" + hint (mockup 09)
├─ PlayBtn (primary 512x80, "Main")   ├─ DeleteBtn (danger) | ChangeServerBtn
└─ Status banner (info)
```
Only the selected card animates (idle loop); others hold frame 0. Double click a filled card = Main; click an empty card = create in that slot.
Delete: DeleteDialog asks to type the exact name; the Hapus button enables only on an exact match (mockup 10).

### 3.5 Character creation (`character_create.tscn`)
```
CharacterCreate
├─ Title "Buat Karakter"
├─ Stage (card_panel, rect create.stage)
│  ├─ StageInset (frames/stage_inset.png)      ├─ Platform (platform_big, centre create.platform)
│  ├─ CharacterPreview (scale 1.6, feet = platform centre + (0,4))    ├─ NameTag (Inter Bold 20 cream, outline 5)
│  ├─ RotateLeft / RotateRight (64x64)          ├─ DirDots (8)        └─ DirLabel "Arah: …"
└─ Window "Penampilan" (rect create.window)
   ├─ "Jenis Kelamin" + Segmented [Laki-laki | Perempuan]
   ├─ "Gaya Rambut" + current name right aligned + 4 HairTiles (188, gap 16): tile_* + thumb 150x150 + label
   ├─ "Warna Rambut" + current name + 9 swatches (76, gap 14), frames/swatch/swatch_<id>_<state>.png
   ├─ "Nama Karakter" + counter "n/16" + NameField + hint
   ├─ Status banner (36)
   └─ Kembali | Buat Karakter (primary, sparkle)
```
- No stat roll: every character starts as Fledgling with the same base stats (banner says so).
- Gender switch keeps the colour, resets the style to the first of that gender. Tiles and thumbs always show the current colour.
- Rotate: arrows or ←/→ step one direction (S, SW, W, NW, N, NE, E, SE); drag on the stage also rotates (every 60 px = one step).
  After 4 s without input, auto-rotate one step every 1.2 s (proposal). The preview plays idle (4 frames, 300 ms).
- Name: counter updates live; local rules first (hint red on fail), then `check_name` debounced 400 ms -> ok "Nama tersedia." or taken.
- States (mockups 11–14): typing (focus), ok, taken (field + hint red, banner err, Buat disabled), creating (everything disabled, busy button).
- On success return to CharacterSelect with the new character selected.

### 3.6 Loading (`loading.tscn`)
Logo + rays, card (rect loading.card): "Memasuki dunia sebagai <name>", spinner top right, progress bar 880x30 (track + fill + stripes),
status line left and percent right, tip under the card. Steps and their bar share: connect map server 0–20 %, load map 20–80 %,
spawn + first sync 80–100 %. Show at least 600 ms. Lost connection: MessageDialog "Koneksi Terputus" (Ke Layar Judul / Sambung Lagi), mockup 16.

## 4. Data each screen needs (NetClient interface; fake it locally for now)
All calls are async and return `{ok: bool, error: String, ...}`. Error codes map to Indonesian texts shown in the UI.

| Call | Request | Response | Errors (text) |
|---|---|---|---|
| `login` | id, password | session_token, account_id, servers[] (see below), last_server_id | `bad_credentials` "ID atau kata sandi salah. Periksa lalu coba lagi.", `banned`, `already_online` "Akun ini sedang dipakai.", `maintenance`, `timeout` |
| `check_account_id` | id | available: bool | `taken` "ID ini sudah dipakai akun lain." |
| `register` | id, password | ok | `taken`, `weak_password`, `rate_limited` |
| server entry | id, name, region, ping_ms, load 0–5, status (online, full, maintenance), maintenance_until, char_count | | |
| `enter_server` | session_token, server_id | characters[] | `server_full` "Server <name> sedang penuh (online/cap pemain).", `maintenance` |
| character entry | slot, char_id, name, gender (m/f), hair_style, hair_color, job, base_level, job_level, hp, hp_max, sp, sp_max, map_name, last_played | | |
| `check_name` | server_id, name | available: bool | `taken`, `invalid`, `reserved` |
| `create_character` | server_id, slot, name, gender, hair_style, hair_color | character entry | `taken` "Nama \"<name>\" sudah dipakai pemain lain.", `slot_used`, `invalid` |
| `delete_character` | server_id, char_id, typed_name | ok | `name_mismatch`, `in_guild` (proposal) |
| `enter_world` | server_id, char_id | map_host, map_port, map_ticket, map_id, spawn position + dir | `timeout`, `map_offline` |

The server must re-check every rule (name format, uniqueness, slot range, hair ids) and never trust the client.
Passwords: send only over an encrypted connection; never store them client side.

## 5. Character sprites (also used in game)
- Every character is three stacked layers on one node, same frame and same cell: **hair back -> body -> hair front**.
  Body sheets have the hair removed and a neutral brow. Hair sheets are grey and recoloured by `hair/hair_recolor.gdshader`
  with the ramp `hair/ramps/hair_<color>.png` (ShaderMaterial per layer, set `ramp`). Hair ties keep their own colour.
- Preview sheets (`sprites/preview/`, idle only): cell 300x441, feet at (150,420), rows S, SW, W, NW, N, NE, E, SE, 4 frames × 300 ms.
- In-game sheets (`sprites/ingame/`, `sprites/sheets.json` has cell, frames and ms per file): idle 65x96 4f 300 ms, walk 65x96 8f 100 ms,
  attack 104x110 6f 120 ms, death 104x96 5f 150 ms. Same 8 rows. These are the Fledgling body; job bodies will need the same
  hair split later (one body per job, the 8 hair layers are shared by every job).
- Thumbs (`thumbs/`): 200x200 grey layers cropped from the SW preview cell; stack back + body + front with the same shader, show at 150x150.
- Suggested node: `CharacterPreview` (Node2D) with three Sprite2D children (hframes/vframes from the sheet, `frame = row*frames + k`), one script that
  sets gender, style, colour, direction and anim on all three at once. Reuse it on select, create, and later in the game.
