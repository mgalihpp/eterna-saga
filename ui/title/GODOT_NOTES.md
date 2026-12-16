# Eterna Saga main menu: how to install in Godot 4.8

Everything here goes into **res://ui/title/** (keep the subfolders). `main_menu_spec.json` holds every
number; this file explains how to build it. Mockups in `mockups/` show the target at several
resolutions. The title scene already exists: `scenes/title/title_screen.tscn` (empty, plays bgm_title).

## 1. Import settings
- `bg/*@2x.png`, `logo/logo@2x.png`: use the @2x files, scale 0.5 on the node, mipmaps ON,
  filter Linear Mipmap. They stay sharp at 1440p/4K.
- `frames/*.png` (9-slice): use the 1x files, mipmaps off. StyleBoxTexture has no scale, so @2x
  would draw twice as big. (The @2x frames are for the web preview and a later 2x UI theme.)
- `icons/*.png` are 64px drawn at 34px: TextureRect expand + keep aspect, mipmaps ON.
- Fonts already in the project: `res://ui/fonts/FredokaOne-Regular.ttf`, `Inter-*.otf`.

## 2. Scene tree (`title_screen.tscn`)
```
TitleScreen (Control, full rect)  <- script: adapt title_screen_reference.gd
├─ Background (Control, no anchors; script sets scale/position for "cover")
│  ├─ Sky   (TextureRect bg_sky@2x, scale .5)
│  ├─ Clouds (Node2D; 5 Sprite2D built in code, drift right and wrap)
│  ├─ Far   (TextureRect bg_far@2x, scale .5)
│  ├─ Mid   (TextureRect bg_mid@2x, scale .5)
│  └─ Near  (TextureRect bg_near@2x, scale .5)
├─ Motes (CPUParticles2D, particles/mote.png + seed.png)
├─ Group (Control 1920x1080, anchors PRESET_CENTER)  <- keeps logo+menu centred on any aspect
│  ├─ Rays  (TextureRect logo/sunrays.png 1240x1240, pivot centre, centred on the logo's sun)
│  ├─ Logo  (TextureRect logo@2x, 860x370 at (530, 54))
│  ├─ Card  (PanelContainer, StyleBoxTexture frames/menu_card.png, 460x436 at (730, 430))
│  │  └─ Buttons (VBoxContainer, separation 10, margins 28)
│  │     ├─ NewGame  ├─ Continue  ├─ Settings  ├─ Credits  └─ Quit   (Button 404x68)
│  └─ Cursor (TextureRect icons/menu_cursor.png 30x30)
├─ Version (Label bottom-left, margin 28)        "Eterna Saga v0.1.0 · Build 2026-12-16"
├─ Hints   (HBoxContainer bottom-right, margin 28) keycaps + labels
├─ Dim (ColorRect #2e1a24 alpha .45, full rect, hidden)
└─ ExitDialog, NewGameDialog, CreditsWindow (hidden; PanelContainer with frames/window.png)
```

## 3. Button styles
For each Button set theme overrides `normal`, `hover`, `pressed`, `disabled`, `focus`:
- StyleBoxTexture, texture `frames/btn_<state>.png` (gold: `btn_primary_<state>`, red: `btn_danger_<state>`)
- texture_margin L24 T24 R24 B28, expand_margin 8 on all sides (the texture has 8px of glow room)
- content_margin left 72 (icon sits at x 42), top 0; on `pressed` and `disabled` add content_margin_top +5
  (the face drops onto the lip)
- `focus` = the hover texture, so keyboard and gamepad focus look like mouse hover
- font Fredoka One 26; colours in spec `buttons.content.text_colour`
- Icon: a TextureRect child 34x34 at x 25 (centre 42); swap to the `_primary`/`_disabled` variant with the style
- Lanjutkan has a sublabel (Inter 14.5): "Belum ada simpanan" when disabled, else the save summary
- Primary (gold): Lanjutkan when a save exists, otherwise Mulai Baru. Default focus goes to the primary.
- Hover: scale 1.02 over 0.08s (pivot centre). No bobbing anywhere.

## 4. Actions
| Button | Does |
|---|---|
| Mulai Baru | save exists: NewGameDialog ("Simpanan lama ... akan diganti"), else go to character creation |
| Lanjutkan | disabled without a save; else load save and enter the world |
| Pengaturan | open the existing Settings window (same as Esc in game) |
| Kredit | CreditsWindow, text from `credits.json`, then append `Engine.get_license_text()` under Engine |
| Keluar | ExitDialog: Batal (default focus) / Keluar (red) -> fade 0.5s, `get_tree().quit()` |
Esc closes the open dialog, or opens ExitDialog on the menu.

## 5. Sound (audio pack already in res://audio)
bgm_title loop (fade in 1s) · press ui_click · pressing a disabled button ui_error ·
dialog open/close ui_window_open / ui_window_close. No sound on focus move.

## 6. Motion
Intro: bg fade 0.8s, logo fade+scale .94->1 at 0.3s, card at 0.6s, buttons stagger 60ms with 12px rise.
Idle: clouds drift, sun rays rotate 2°/s and breathe, motes rise slowly, mouse parallax
(sky 4, clouds 6, far 8, mid 16, near 28 px, eased). No bobbing.

## 7. Checklist for the Godot session
1. Copy this folder to `res://ui/title/` (mockups/ and the .svg files are optional).
2. Build the scene as above, script from `title_screen_reference.gd` (untested, adapt names).
3. Check 1920x1080, 1280x720, 1366x768, 2560x1080, 1920x1200 windowed (user does not want fullscreen).
4. Keyboard, mouse and gamepad: focus order, Esc, disabled Lanjutkan skipped.
5. Run tests: `--headless -s res://tests/run_tests.gd`, then commit and push.
