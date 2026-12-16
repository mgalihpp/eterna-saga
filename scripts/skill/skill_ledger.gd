class_name SkillLedger
## What the skill handlers do not do, and why. A test checks that every modifier key in
## skills_all.json is either applied by the code (the key is named in a script), handled by its skill
## through HANDLED_BY_ID, or listed in LIMITS with the reason. The report of a change is written
## from this file, so nothing is left unsaid.

## Modifier keys a skill handles by its own id instead of a generic mod() lookup: key -> where.
const HANDLED_BY_ID := {
	"atk_flat_fire": "Codex Field (SkillZones._codex_buff)",
	"def_earth": "Codex Field (SkillZones._codex_buff)",
	"flee_wind": "Codex Field (SkillZones._codex_buff)",
	"counter_block": "Bladecatch Stance (Defense.blocked)",
	"untargetable": "Lie Still (Unit.targetable_by)",
	"no_regen": "Lie Still (Player._regen)",
	"weapon_element_holy": "Fontkissed Arms (SkillBuffs._tune)",
	"redirect_damage_to_caster_pct": "Vigil Tether (Defense.redirect_target)",
}

## Keys (or whole skills) with no effect yet, and the reason.
const LIMITS := {
	"forge_pct": "belum ada sistem menempa (forging), jadi bonus tempa tidak punya tempat kerja",
	"forge_t3_pct": "belum ada sistem menempa (forging)",
	"forge_buff_dur_pct": "belum ada sistem menempa; durasi Bellows Fury/Red-Hot Edge tidak diubah olehnya",
	"ore_drop_pct": "monster belum punya drop bijih khusus yang bisa ditambah",
	"brew_pct": "peluang meracik belum memakai bonus ini (resep Alembic dibuat sederhana)",
	"weight": "belum ada sistem berat bawaan",
	"weight_limit_flat_mounted": "belum ada sistem berat bawaan",
	"mounted_aspd_of_normal_pct": "kecepatan serang saat naik tunggang hanya diubah lewat aspd_pct_mounted",
	"atk_flat_vs_demon_undead": "bonus lawan ras tertentu belum dihitung di Combat",
	"def_flat_vs_demon_undead": "bonus lawan ras tertentu belum dihitung di Combat",
	"atk_pct_vs_dragon": "monster naga belum ada, bonus lawan naga belum dihitung",
	"matk_pct_vs_dragon": "monster naga belum ada",
	"atk_vs_brute": "bonus lawan ras tertentu belum dihitung di Combat",
	"atk_vs_insect": "bonus lawan ras tertentu belum dihitung di Combat",
	"res_fire_pct": "resist api pasif belum dihitung di Defense",
	"cast_aspd_pct": "Wandering Recital (gerak sambil merapal) belum ada",
	"cast_move_pct": "Wandering Recital (gerak sambil merapal) belum ada",
	"cast_cancel_refund_pct": "Wandering Recital belum ada",
	"fire_bonus_dmg_pct": "Emberquake: bonus damage api per HP yang dibayar belum dihitung",
	"unlock_tier": "pembuka tier job dibaca langsung dari level skill, bukan modifier",
	"protect_head": "belum ada durabilitas perlengkapan, jadi tidak ada yang perlu dilindungi (buff tetap terpasang)",
	"protect_armor": "belum ada durabilitas perlengkapan (buff tetap terpasang)",
	"protect_shield": "belum ada durabilitas perlengkapan (buff tetap terpasang)",
	"protect_weapon": "belum ada durabilitas perlengkapan (buff tetap terpasang)",
	"range": "pasif jangkauan (Farreach Draw) belum mengubah jarak serang; hanya HIT-nya yang dipakai",
	"hp_regen_moving_pct": "Marching Mend (pulih saat jalan) belum dihitung",
}

## Behaviours of the handlers that depend on a system the game does not have.
const GENERAL := [
	"Tidak ada multiplayer: 'party' = pemain + Ally (kawan tiruan dari panel debug). Skill PvP, drain SP pemain lawan (Drainsway Rumba) dan pembeli lapak sungguhan tidak ada; Vending diuji lewat stall_sell.",
	"Skill dengan quest: true tidak dikunci quest apa pun (belum ada sistem quest skill); job level maksimal 10, jadi syarat 'job lv 30/35/40' di catatan skill tidak dicek.",
	"Pasif passive_stat/passive_mastery: hanya kunci di Player.PASSIVE_KEYS yang bekerja (flee, hit, stat, aspd, HP/SP regen, bonus beli/jual NPC, naik tunggang, gerobak); sisanya ada di LIMITS.",
	"Biaya tambahan skill lama (anak panah per tembakan, Pebble Chip, Coinpurse, HP Emberquake, Radiant Crucible) belum dipotong; biaya skill baru di data/skill_costs.json sudah.",
	"Sistem tempa (Edgecraft/Heavycraft/forge_pct) dan durabilitas perlengkapan tidak ada; Gleamcoat memasang buff tanpa efek nyata.",
	"Heal ke Blisterbloat orb, Water Undertow Spheres dan salinan skill Borrowed Craft (copy_skill) belum ada.",
]
