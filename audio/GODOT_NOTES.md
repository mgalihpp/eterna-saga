# Audio Eterna Saga: catatan buat Godot 4.8

Taruh seluruh folder `audio/` (tanpa `src/`) ke `res://audio/`. Semua path di `manifest.json` relatif ke folder itu.

## File
- `bgm/*.ogg` (7 lagu): Import > Loop = On, Loop Offset = 0. Tiap file udah loop mulus dari ujung ke awal.
  - Field BPM / Beat Count / Bar Beats di import dock (opsional, buat musik interaktif nanti) ada di `manifest.json` > `bgm.<id>` (`bpm`, `beat_count`, `bar_beats`). Catatan: `bgm_field_forest` itu 3/4, jadi Bar Beats = 3 (BPM 138, Beat Count 144). Sisanya 4/4.
  - Lagu per peta: `padang_embun` dan map test pakai `bgm_field_grass`, `hutan_getah` pakai `bgm_field_forest`, `lereng_sabak` pakai `bgm_field_highland`. Kunci ini udah sama persis dengan yang dipakai di paket world_maps, jadi fallback ke `bgm_field_grass` otomatis nggak kepake lagi begitu dua file ini ada.
- `sfx/<kategori>/*.wav` (153 file): kategori ui, combat, ambience, monster, voice, skill, status.
  - Loop: `sfx/ambience/amb_field_grass.wav` dan `sfx/skill/sk_cast_loop.wav` > Loop Mode = Forward.
  - Sisanya: Loop Mode = Disabled. Boleh Force Mono + Compress QOA.
- `manifest.json`: peta file ke pemakaian. `analysis.json`: hasil ukur loudness/peak/loop.

## Bus (Audio > Buses)
Master 0 dB, Music -2, SFX 0, UI -2, Voice 0, Ambience -3. Slider volume di Pengaturan "Efek & Suara" tinggal atur bus ini.

## Kunci di manifest
- `bgm.<id>`: file, use, bpm, bars, loop.
- `sfx.<kategori>.<id>`: file, use, channels, seconds.
- `maps.<map>`: bgm, ambience, footsteps (grass/stone). Map test = `test_grass_field`. `hutan_getah` dan `lereng_sabak` juga ada di sini (ambience `amb_forest` / `amb_highland` dan langkah per permukaan datang dari paket world_maps, `footsteps: per_surface`).
- `boss_bgm_trigger`: crossfade 1.5 detik ke `bgm_boss` pas Mossback (atau MVP lain) aggro, balik ke BGM map pas dia mati.
- `weapon_hits.<weapon_type>`: list 2 varian hit. `weapon_swing.<weapon_type>`: suara ayunan.
- `monsters.<mob>`: idle/attack/hit/die. `monsters.mossback.skills.<skill>`: warn (pas telegraph) + release.
- `voices.m|f`: attack (3 varian), hurt (2), death, cast, levelup. Pakai sesuai jenis kelamin karakter. Semua suara ini rekaman suara manusia asli (CC0), sumbernya di `CREDITS.md`. Taruh CREDITS.md di folder audio game dan tampilkan nama pengisi suara di layar kredit (nggak wajib, tapi sopan).
- `skills.<skill_id>`: kunci opsional `cast` (mulai cast), `release` (pas skill keluar), `impact` (kena target), `status` (status nempel), `off` (toggle mati). Semua 237 skill ada.

## Ganti lagu antar peta
- Pas pindah peta, crossfade 1.5-2 detik dari lagu lama ke lagu baru (dua AudioStreamPlayer di bus Music, tween volume_db). Kalau lagunya sama (misal Padang Embun ke map test), jangan restart, biarin lanjut.

## Saran pemakaian
- Varian (hit, langkah, voice) masukin ke AudioStreamRandomizer, random pitch 1.05, random volume 1 dB.
- Hit dipanggil di frame kena animasi attack, bukan di awal animasi (kayak RO, suara nempel di frame).
- Langkah: frame 2 dan 6 dari walk 8 frame, pilih grass/stone dari `maps.<map>.footsteps`.
- Monster & skill pakai AudioStreamPlayer2D/3D biar ada jarak dan arah. UI pakai AudioStreamPlayer biasa di bus UI.
- Batasi polyphony: max_polyphony 4 buat hit, 2 buat voice, biar nggak numpuk.
- `sk_cast_loop` diputar selama cast bar jalan, stop pas release.
