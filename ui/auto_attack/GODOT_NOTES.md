# Auto Serang UI, notes for the Godot session

Install: copy the whole `export/` folder to `res://ui/auto_attack/` (the res:// paths in auto_attack_spec.json assume that).
Design base is 1280x720 like res://ui/ui_spec.json; the game runs 1920x1080 windowed, so everything shows at 1.5x.
Use the @2x PNGs where the 1x looks soft.

What to build (UI only, this pack is the design):
1. AutoDock (TextureButton, 62x62 at 1280 base) right of the hotbar: x = hotbar right + 6, same y as hotbar.
   Textures frames/dock/auto_dock_<state>.png are 70x70 with 4px padding, so place the texture at (-4,-4).
   States: off, hover, pressed, on, paused, stopped, disabled. In state `on` add auto_spinner.png centred on
   the medallion (31,26) and rotate it 90 deg/s. Gear button (gear_btn.png) at (57,5) opens the window; right click too.
2. Status chip above the dock (9-slice chip_bg + chip_border_<state>, dot, Inter SemiBold 10.5). Text rules in the spec.
3. AutoSerangWindow 360x420, the 5 tabs Target, Jangkauan, Skill, Aman, Loot. Every label, option and default is in
   `settings`. Tabs follow the b2b0a78 style (bold + gold underline). Reuse ui_kit window, buttons, inset, tooltip.
4. World markers: target_chevron over the current auto target, range_ring ground decal (squash y 0.42),
   start_flag at the range centre, "dilewati auto" label under skipped monsters.
5. Minimap: dashed gold frame + target rings for Seluruh peta, minimap_range_ring for tile ranges.
6. Target frame tag "Auto" (#7a2e44) when the target was picked by auto.

Numbers marked proposal (range stops, potion %, stop HP, resume 3 s, hotkeys) are suggestions to tune in play.
Logic (auto hunting itself) is described in `behaviour` but is not part of this design task.
