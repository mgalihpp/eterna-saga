# Catatan riset: cara audio game kayak RO dibikin

Hampir semua audio Eterna Saga dibikin dari nol (disintesis pakai kode). Pengecualiannya: suara karakter cowok/cewek dan vokal monster Mossback dan Chirpkin pakai rekaman asli berlisensi CC0 (bebas dipakai komersial), daftarnya di CREDITS.md. Nggak ada satu pun file dari Ragnarok Online yang dipakai, karena musik dan SFX RO itu punya Gravity. Yang kita "amati dan tiru" itu gayanya, bukan filenya.

## 1. Musik RO itu kayak gimana

- **Siapa yang bikin:** SoundTeMP, tim musik Korea yang berdiri 1992. Komposer utamanya Lee Seock-Jin ("BlueBlue"). Mereka juga ngerjain Lord of Vermilion dan Granado Espada. [1]
- **Genrenya campur aduk:** techno, rock, jazz fusion, akustik, ambient, sampai new-age. Satu OST isinya beda-beda mood tergantung tempat. [2][3]
- **Satu lagu per tempat:** tiap map punya lagu sendiri dan nomornya dipetain per map. Contoh: 08 Theme of Prontera (kota, agak techno), 14 Payon, 13 Geffen, 11 Morroc, 15 Alberta, 03 Peaceful Forest, 05 Tread on the ground (field Prontera), 20 Ancient groover (Payon Cave), 21 Through the tower, 19 Under the ground. [3]
- **Pola mood-nya:** kota itu santai dan hangat (pemain lama nongkrong, jualan, ngobrol), field lebih semangat dan "jalan-jalan", dungeon gelap dan muter-muter, boss paling kenceng. Lagunya panjang dan loop, jadi nggak bikin capek walau di-loop berjam-jam. [2][4]

Yang kita ambil buat Eterna Saga:

| Lagu kita | Ditiru dari mood RO | Kunci | Tempo | Instrumen utama |
|---|---|---|---|---|
| bgm_title | intro/login yang megah tapi lembut | D mayor | 76 BPM | ocarina, flute, harpa, pad, choir, timpani |
| bgm_town | kota santai (Prontera/Alberta) | G mayor | 108 BPM | flute + akordeon, gitar strum, pizzicato bass, glock |
| bgm_field_grass | field ceria (Tread on the ground / Peaceful Forest) | A mayor | 132 BPM | ocarina + lead, piano offbeat, bass, drum ringan |
| bgm_dungeon | dungeon gelap (Payon Cave / Under the ground) | D minor | 96 BPM | strings rendah, ocarina, pad, bell, tom |
| bgm_boss | MVP / mini boss | E minor | 152 BPM | brass + lead, strings 16-an, synth stab, drum rock |
| bgm_field_forest | field hutan (Hutan Getah, Lv 7-14): adem, agak misterius tapi tetap jalan-jalan | E dorian | 138 BPM, 3/4 | flute + biola/cello, harpa, marimba kayu, pizzicato bass, perkusi tangan, glock kunang-kunang |
| bgm_field_highland | field bukit berangin (Lereng Sabak, Lv 13-20): luas, berani, petualangan | C mixolydian | 112 BPM | horn (brass) + flute, strings, drone C-G kayak bagpipe, gitar chop, bass gallop, snare march, timpani |

Kenapa 3 lagu field dibikin beda (17 Des 2026): di RO tiap daerah field punya lagu sendiri, jadi pemain langsung "ngerasa" pindah daerah walau monsternya mirip. Field kita dibedain lewat 4 hal sekaligus: kunci/mode (A mayor ceria, E dorian adem, C mixolydian luas), birama (4/4 vs 3/4), tempo (132, 138, 112), dan instrumen utama (ocarina+piano, flute+harpa+marimba, horn+strings+drone). Yang disamain biar tetap kerasa satu game: mesin suara yang sama di `src/dsp.py`, frase 8 bar, reverb ringan, loudness -18 LUFS, dan loop panjang 1 menitan.

## 2. Cara RO nyimpen dan muter suara

- **Format:** BGM di client RO pakai MP3, SFX pakai WAV. [5]
- **Suara nempel di animasi:** file animasi (ACT) punya daftar suara, jadi tiap frame serangan/skill bisa manggil suara sendiri. Itu kenapa suara tebasan pas banget sama frame kena. [5]
- **Suara lingkungan dipasang di map:** file map RSW nyimpen sumber suara: nama file, posisi, volume 0-1, lebar/tinggi area, jangkauan, dan jeda ulang (default 4 detik). Jadi suara air terjun atau burung bunyi kalau pemain deket situ aja. [6]

Buat Godot: pola yang sama kita pakai. SFX dipanggil dari event animasi (frame kena), ambience pakai AudioStreamPlayer2D/3D di posisi tertentu.

## 3. Cara bikin SFX game (umumnya)

- **Layering:** satu SFX bagus biasanya tumpukan 3-4 lapis: transient (bunyi "tak" di awal), body (badan suara), mekanik (gesekan/dentingan), tail (ekor/gaung). [7]
- **Variasi:** suara yang sering muncul (hit, langkah) dibikin 2-4 versi dan pitch-nya diacak dikit (sekitar ±5%) biar nggak kedengeran kayak mesin. [7]
- **Envelope:** tiap bunyi diatur attack (seberapa cepet muncul), sustain (seberapa lama), decay (seberapa cepet hilang), plus bentuk gelombang. Ini yang diajarin sfxr/Bfxr, tool klasik buat SFX game retro. [8]
- **Headroom:** jangan semua dibikin kenceng mentok. Sisain ruang biar pas banyak suara bunyi bareng nggak pecah. [7]

## 4. Loudness (biar volume semua file rata)

- Industri game pakai satuan LUFS (ngukur kerasnya suara kayak telinga manusia). Rekomendasi G.A.N.G./Sony: konsol sekitar -23 LUFS ±2, handheld (PS Vita) -18 LUFS, true peak maksimal -1 dBFS. [4]
- Kita pakai: BGM -18, ambience -26, UI -20, combat -17, skill -17, status -19, monster -18, voice -19 LUFS. Semua true peak ≤ -1 dBTP dan nol sampel yang clipping.

## 5. Format buat Godot 4.8

- **BGM:** Ogg Vorbis, import pakai Loop nyala dan Loop Offset 0. Field BPM/Beat Count/Bar Beats bisa diisi buat musik interaktif nanti. [9]
- **SFX:** WAV pendek. Bisa Force Mono dan kompresi QOA biar hemat memori. Loop pendek (ambience, cast) pakai Loop Mode Forward. [9]

## 6. Tool gratis buat belajar sendiri

- **Bfxr / jsfxr / sfxr:** bikin SFX retro dalam detik, enak buat ngerti envelope dan gelombang. [8]
- **ChipTone:** mirip Bfxr, di browser.
- **Audacity:** edit, potong, fade, normalize.
- **LMMS:** bikin musik (DAW gratis).
- **MuseScore:** nulis not balok/partitur.
- **Surge XT / Vital:** synth gratis buat suara yang lebih kaya.
- **Godot import dock:** atur loop, mono, kompresi.

Saran belajar: mulai dari Bfxr buat ngerti SFX, terus LMMS buat bikin satu loop field 8 bar. Pakai file di `audio/src/` sebagai contoh: tiap lagu ditulis not per not di `bgm.py`.

## Sumber yang dibaca

1. https://en.wikipedia.org/wiki/SoundTeMP
2. https://www.rpgfan.com/music-review/ragnarok-online-original-soundtrack/
3. https://irowiki.org/wiki/Original_Soundtrack
4. https://designingsound.org/2013/02/loudness-in-game-audio/
5. https://github.com/rdw-archive/RagnarokFileFormats/blob/master/README.MD
6. https://ragnarokresearchlab.github.io/file-formats/rsw
7. https://violetrecording.com/how-to-design-weapon-sounds/
8. https://code.tutsplus.com/quick-tip-make-retro-low-fi-game-sound-effects-with-bfxr--gamedev-11579t
9. https://docs.godotengine.org/en/4.8/tutorials/assets_pipeline/importing_audio_samples.html
10. https://mmos.com/music/ragnarok-online-soundtrack
