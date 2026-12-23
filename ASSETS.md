# Asset inventory and licenses

Audit of every non-code asset in the repo (`git ls-files`, 1 Nov 2026), for a future commercial (Steam) release.
Credit lines live in [CREDITS.md](CREDITS.md). Open items are tracked in #135.

Status: **OK** = own work or CC0/MIT, fine for commercial use · **ATTR** = fine, but a notice must ship with the game ·
**VERIFY** = origin or license not documented; replace or get it in writing before release.

## Summary

| Group | Files | Source | License | Status |
| --- | --- | --- | --- | --- |
| Gun sounds (`rifle/pistol/shotgun/sniper/smg/revolver_fire.wav`) | 6 | The Free Firearm Sound Library (OpenGameArt), via `tools/build_sfx.py` | CC0 | OK |
| Kenney-based sounds (steps, hurt, knife/melee hit, grenade boom, trickshot, shotgun tail) | 11 | Kenney Impact / Sci-fi / Interface Sounds | CC0 | OK |
| Synthesized sounds (knife throw, melee swing, RC-XD boom/drive, empty, hit, headshot, kill, whoosh) | 9 | `tools/build_sfx.py`, `tools/gen_sounds.py` | own (CC0) | OK |
| Foundry map textures (`assets/maps/foundry/{rust,iron,firebrick,concrete}.png`) | 4 | Generated from scratch by `tools/gen_foundry_textures.py` (deterministic, no samples or downloads) | own (CC0) | OK |
| Foundry detail: pipes, valves, crane chains, hot metal, hazard lines, team rails, ramp and landing supports (`scripts/map_detail_foundry.gd`) | 0 files | Built in code at map load (MultiMeshes, primitives only) | own (CC0) | OK |
| Townhouses map textures (`assets/maps/townhouses/{brick,cobble,rooftile,quay}.png`) | 4 | Generated from scratch by `tools/gen_townhouses_textures.py` (deterministic, no samples or downloads) | own (CC0) | OK |
| Townhouses facade detail: windows, doors, gables, roof trims, lamps, mooring posts, boats, bikes (`scripts/map_detail.gd`, stijl A) | 0 files | Built in code at map load (MultiMeshes, primitives only; no external mesh, texture or sound) | own (CC0) | OK |
| Speed FX wind loop (`wind_loop.wav`, generated placeholder) | 1 | `tools/gen_sounds.py` (`wind_loop()`, deterministic, cross-faded so it loops) | own (CC0) | GENERATE |
| Map ambience bed (`ambience/amb_air_bed.wav`, #546) | 1 | `tools/gen_sounds.py amb_air_bed` (deterministic, 40 s, equal-power cross-fade so it loops) | own (CC0) | OK |
| Foundry ambience (`amb_foundry_bed.wav`, `amb_foundry_press.wav`, `amb_foundry_steam.wav`, `amb_foundry_fan.wav`, `amb_foundry_lamp.wav`, `amb_foundry_creak.wav`, `amb_foundry_chain.wav`, `amb_foundry_clang.wav`, #548) | 8 | `tools/gen_sounds.py amb_foundry_*` (deterministic, seamless loops + one-shots) | own (CC0) | OK |
| Quay ambience (`amb_quay_bed.wav`, `amb_quay_rope.wav`, `amb_quay_crane.wav`, `amb_quay_lap.wav`, `amb_quay_flag.wav`, `amb_quay_gull.wav`, `amb_quay_foghorn.wav`, `amb_quay_ship.wav`, #549) | 8 | `tools/gen_sounds.py amb_quay_*` (deterministic, seamless loops + one-shots) | own (CC0) | OK |
| Rooftops ambience (`amb_rooftops_bed.wav`, `amb_rooftops_ac.wav`, `amb_rooftops_flag.wav`, `amb_rooftops_sign.wav`, `amb_rooftops_drip.wav`, `amb_rooftops_siren.wav`, `amb_rooftops_horn.wav`, `amb_rooftops_pigeons.wav`, #550) | 8 | `tools/gen_sounds.py amb_rooftops_*` (deterministic, seamless loops + one-shots) | own (CC0) | OK |
| Skyline ambience (`amb_skyline_bed.wav`, `amb_skyline_antenna.wav`, `amb_skyline_rattle.wav`, `amb_skyline_whistle.wav`, `amb_skyline_lift.wav`, `amb_skyline_heli.wav`, `amb_skyline_plane.wav`, `amb_skyline_siren.wav`, #551) | 8 | `tools/gen_sounds.py amb_skyline_*` (deterministic, seamless loops + one-shots) | own (CC0) | OK |
| Townhouses ambience (`amb_townhouses_bed.wav`, `amb_townhouses_radio.wav`, `amb_townhouses_dog.wav`, `amb_townhouses_crane.wav`, `amb_townhouses_bell.wav`, `amb_townhouses_door.wav`, `amb_townhouses_mower.wav`, `amb_townhouses_chime.wav`, #552) | 8 | `tools/gen_sounds.py amb_townhouses_*` (deterministic, seamless loops + one-shots) | own (CC0) | OK |
| Combo SFX (`combo_*.wav`, "THUG2-style") | 4 | Synthesized from scratch in `tools/gen_combo_sfx.py` (no samples) | own (CC0) | OK* |
| Music (`music_round_start/round_final.wav`) | 2 | Synthesized in `tools/gen_music.py` | own (CC0) | OK |
| Menu song (`songs/Reload.ogg`, "Reload") | 1 | Made by sqorchtech (Mystellic) with the project owner. Toestemming voor gebruik incl. commerciële release gegeven aan Gianni op 2026-12-12; bewijs (zijn bericht) ligt bij Gianni. Mystellic's eigen checks zijn gehaald. | toestemming gegeven | OK (schriftelijke toestemming) |
| Announcer lines (radar / RC-XD) | 5 | Piper TTS `en_US-ljspeech-high` | MIT model, PD dataset | OK (keep credit) |
| `lmg_fire.wav`, `slug_fire.wav` (#135) | 2 | Synthesized from scratch by `tools/gen_unknown_sfx.py` (stdlib, fixed seeds, no samples) | own (CC0) | OK |
| `reload.wav`, `radar_standby.wav`, `round_starting.wav` (#135) | 3 | Synthesized from scratch by `tools/gen_unknown_sfx.py` | own (CC0) | OK |
| `land.wav`, `slide.wav`, `round_start.wav` (#135) | 3 | Synthesized from scratch by `tools/gen_unknown_sfx.py` | own (CC0) | OK |
| `move_jump.wav`, `move_walljump.wav`, `move_dive.wav`, `wallrun_loop.wav`, `slide_loop.wav` (#594) | 5 | Synthesized from scratch by `tools/gen_move_sfx.py` | own (CC0) | OK |
| `meteor_launch.wav`, `meteor_fall.wav`, `gravity_pull.wav` (#619, #620) | 3 | Synthesized from scratch by `tools/gen_streak_sfx.py` | own (CC0) | OK |
| `shield_up.wav`, `shield_crack.wav`, `shield_break.wav`, `blackout.wav` (#617, #618) | 4 | Synthesized from scratch by `tools/gen_streak_sfx.py` | own (CC0) | OK |
| Viewmodels pistol, rifle, shotgun and sniper (`weapon_pistol.glb` / `weapon_rifle.glb` / `weapon_shotgun_auto.glb` / `weapon_sniper.glb`, each imported to `<id>.tscn` with one gradient palette texture; the older `pistol.glb` + loose `*_N.png` files are gone from the tree) | 4 + 1 texture each | Gemaakt door sqorchtech (repo contributor), Paint 3D ("Microsoft GLTF Exporter"). Toestemming voor gebruik incl. commerciële release gegeven aan Gianni op 2026-12-11; bewijs (het bericht van sqorchtech) ligt bij Gianni. **Correctie Gianni 2026-12-11:** hier stond eerder Pizdover voor pistol, rifle en shotgun; dat klopt niet, alle vier zijn van sqorchtech. | toestemming gegeven | OK (schriftelijke toestemming) |
| SMG viewmodel, fire anim, muzzle VFX (`assets/weapons/smg/`) | 13 | Gemaakt door sqorchtech (repo contributor), Blender. Toestemming voor gebruik incl. commerciële release gegeven aan Gianni op 2026-12-11; bewijs (het bericht van sqorchtech) ligt bij Gianni. | toestemming gegeven | OK (schriftelijke toestemming) |
| RC-XD mesh (`assets/gadgets/RCExplody.glb` + palette) | 2 | Gemaakt door sqorchtech. Toestemming voor gebruik incl. commerciële release gegeven aan Gianni op 2026-12-11; bewijs (het bericht van sqorchtech) ligt bij Gianni. | toestemming gegeven | OK (schriftelijke toestemming) |
| UAV mesh (`assets/gadgets/UAV.glb` + palette) | 2 | Gemaakt door sqorchtech. Toestemming voor gebruik incl. commerciële release gegeven aan Gianni op 2026-12-11; bewijs (het bericht van sqorchtech) ligt bij Gianni. | toestemming gegeven | OK (schriftelijke toestemming) |
| Low-poly revolver, knife, LMG, slug (`*.tscn`) | 4 | `tools/build_lowpoly_weapons.py` | own | OK |
| Kill-feed icons (`assets/ui/icon_*.svg`) | 13 | Drawn for this project | own | OK |
| G2 logo: boot splash and app icon (`assets/ui/logo_g2.png`, `assets/ui/splash.png`, `icon.png`) | 3 | Supplied by the project owner | own | OK |
| Speed-lines shader (`shaders/speed_lines.gdshader`) | 1 | Gemaakt door sqorchtech (Mystellic), PR #420. Toestemming voor gebruik incl. commerciële release gegeven aan Gianni op 2026-12-12; bewijs (zijn bericht) ligt bij Gianni. | toestemming gegeven | OK (schriftelijke toestemming) |
| Other shaders (`brick_paint`, `greyscale`, `world_paint`) | 3 | Written for this project | own | OK |
| Maps, UI theme | – | Generated by `tools/gen_*.py`, `tools/build_ui_theme.gd` | own | OK |
| Fonts | 0 | Godot's built-in default font | engine (OFL-style, ships with Godot) | ATTR (engine notice) |
| `addons/discord_rich_presence/` | 1 script | SlayHorizon, discord-rich-presence-godot | MIT | ATTR (ship LICENSE) |
| Godot Engine 4.7 | – | godotengine.org | MIT + third-party notices | ATTR (ship notice) |
| Moodboard `docs/art/board/*.jpg` | 6 | Reference images, origin not recorded | unknown | **VERIFY** / keep out of builds |

\* "THUG2-style" means the feel; the script builds every sound from noise and oscillators with a fixed seed. No game audio is sampled.

## Required notices in a shipped build

- Godot Engine MIT license and its third-party notices (Engine.get_license_text / `COPYRIGHT.txt`).
- MIT notice for discord-rich-presence-godot (`addons/discord_rich_presence/LICENSE`).
- Piper voice credit and MIT notice, as in CREDITS.md (courtesy; the clips are released CC0).
- CC0 packs need no credit; keep the CREDITS.md lines anyway.

## Build hygiene

`export_presets.cfg` (both presets) uses `export_filter="all_resources"` with
`exclude_filter="testmodels/*, docs/*, tools/*"`, so the moodboard JPGs, PR screenshots and the
generator scripts stay out of the build. `include_filter="LICENSES.txt"` puts the notices in the
pack; a release zip must also carry `LICENSES.txt` next to the binary, since the PCK is embedded.
`tools/check_licenses.gd` fails when either filter or a notice goes missing.

## Shipped notices

[LICENSES.txt](LICENSES.txt) is the file that ships with the build: Godot MIT plus the pointer to
the engine's third-party notices, the MIT notice for discord-rich-presence-godot, the Piper voice
credit, and the CC0 credits for Kenney and The Free Firearm Sound Library.
