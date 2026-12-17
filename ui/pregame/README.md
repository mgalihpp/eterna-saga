Eterna Saga, pre-game UI pack (login, register, server select, character select, character creation, loading), made 2026-12-17
Install target: res://ui/pregame/   (read GODOT_NOTES.md first; reuses res://ui/title/ for buttons, window, background, logo)

frames/          text field x4 states, checkbox, banners, server rows, hair tiles, gender switch, character slot (filled, empty, glow),
                 panels, stage backdrop, platforms, rotate buttons, progress bar, spinners, dots, pips, pills, HP/SP bars,
                 frames/swatch/ hair colour swatches (9 colours x normal/hover/selected)
icons/           white 64px icons for tinting (user, lock, eye, eye_off, check, plus, male, female, trash, play, globe, back, arrows); bang_err, info_info, info_ok and sparkle come coloured
sprites/preview/ creation/select preview sheets: body + 4 hair styles per gender split into back/front, idle, 8 directions
sprites/ingame/  the same split for idle, walk, attack, death at in-game size; sheets.json has every cell size and timing
hair/            hair_recolor.gdshader, 9 colour ramps (256x1), hair_colors.json
thumbs/          grey hair tile thumbs (back/front per style + body), recoloured by the same shader
mockups/         16 screens at 1920x1080: login (normal, error, connecting), register (normal, error), server select (normal, full),
                 character select (normal, empty, delete), create (female, male, name taken, creating), loading, connection lost
pregame_spec.json  every rect, colour, font size, frame, proposal and the character sheet metadata

Choices: gender per character (not per account), 4 hairstyles per gender, 9 hair colours, 5 slots per server, no stat roll
Hairstyles (id: label). Male: jabrik Jabrik, mangkok Mangkok, belah Belah Samping, ikat Ikat Panjang. Female: lurus Panjang Lurus, bob Bob, kuncirdua Kuncir Dua, kuda Kuncir Kuda. Each has its own silhouette in all 8 directions.
(everyone starts as Fledgling). Numbers under `proposals` in the spec are suggestions to tune.
All art is original to Eterna Saga, drawn with the game's own UI kit. Every frame PNG has an @2x copy and an SVG.
