# Credits

## Contributors

**sqorchtech (Mystellic)** — the pistol, rifle, shotgun and sniper viewmodels with their textures,
the SMG viewmodel with its fire animation and muzzle VFX, the RC-XD mesh, the UAV mesh, the
speed-lines shader and the main menu song "Reload". Permission for their use in this game, including
a paid (Steam) release, was given to Gianni on 11 December 2026 (the viewmodels, SMG, RC-XD, UAV)
and on 12 December 2026 (the shader and the song); the written messages are held by Gianni. Credit:
sqorchtech (Mystellic).

## Discord

Rich Presence uses [discord-rich-presence-godot](https://github.com/SlayHorizon/discord-rich-presence-godot) by SlayHorizon, MIT, in `addons/discord_rich_presence/`. On Linux without `nc` or `ncat`, that copy relays the local socket through `python3` instead.

## Shaders

| Shader | Source | Author | License |
| --- | --- | --- | --- |
| `shaders/speed_lines.gdshader` | Speedlines shader, PR #420 | sqorchtech (Mystellic) | toestemming 2026-12-12, incl. commercieel |

## Sounds

All third-party sounds below are **CC0 1.0 (public domain)**. No attribution is required; we credit them anyway.
They were trimmed, mixed to mono, faded and normalized with `tools/build_sfx.py`.

| File in `assets/sounds/` | Source | Author | License |
| --- | --- | --- | --- |
| `rifle_fire.wav` | The Free Firearm Sound Library, *AR-15* `D_32P.wav` (near) | Ben Jaszczak, Brian Nelson, Kevin Heras, Matthew Nanney | CC0 |
| `pistol_fire.wav` | The Free Firearm Sound Library, *Walther PPQ* `X_39P.wav` (near) | same | CC0 |
| `shotgun_fire.wav` | The Free Firearm Sound Library, *Benelli Nova* `O_21P.wav` (near), with a bass shelf, plus Kenney *Sci-fi Sounds* `lowFrequency_explosion_000.ogg` as tail rumble, a synthesized sub thump and noise crack (own work), saturated together | same + Kenney | CC0 |
| `sniper_fire.wav` | The Free Firearm Sound Library, *Tikka T3* `W_29P.wav` (near) | same | CC0 |
| `smg_fire.wav` | The Free Firearm Sound Library, *PPSh-41* `P_22P.wav` (near), short cut for the 1200 rpm loop | same | CC0 |
| `revolver_fire.wav` | The Free Firearm Sound Library, *Ruger Single Six* `S_11P.wav` (near) | same | CC0 |
| `knife_hit.wav` | Kenney *Impact Sounds* `impactMetal_light_002.ogg` + `impactWood_light_001.ogg` | Kenney | CC0 |
| `knife_throw.wav` | Synthesized in `tools/build_sfx.py` (band-passed noise whoosh with a spin flutter) | this project | CC0 |
| `step.wav`, `step_1.wav` … `step_4.wav` | Kenney *Impact Sounds* `footstep_concrete_000…004.ogg` | Kenney (kenney.nl) | CC0 |
| `hurt.wav` | Kenney *Impact Sounds* `impactPunch_medium_000.ogg` | Kenney | CC0 |
| `grenade_boom.wav` | Kenney *Sci-fi Sounds* `explosionCrunch_001.ogg` + `lowFrequency_explosion_000.ogg` | Kenney | CC0 |
| `rcxd_boom.wav` | Synthesized in `tools/build_sfx.py` (falling boom, speaker overtones, crunch and a short crack) | this project | CC0 |
| `rcxd_drive.wav` | Synthesized in `tools/build_sfx.py` (looping electric motor and two gear meshes) | this project | CC0 |
| `impact_stone_0.wav` … `_2`, `impact_metal_0.wav` … `_2`, `impact_wood_0.wav` … `_2` | Kenney *Impact Sounds* `impactMining_001…003.ogg` (stone), `impactMetal_light_000…002.ogg` (metal), `impactPlank_medium_000…002.ogg` (wood); cut, high-passed and faded in `tools/build_impact_sfx.py` | Kenney | CC0 |
| `trickshot.wav` | Kenney *Interface Sounds* `maximize_005.ogg` (rising sweep) + `confirmation_002.ogg` (chime, plus an octave-up copy), mixed and saturated in `tools/build_sfx.py` | Kenney | CC0 |
| `combo_ding.wav`, `combo_special.wav`, `combo_land.wav`, `combo_bail.wav` | Turntable scratches, drums and register clunk synthesised from scratch in `tools/gen_combo_sfx.py` (numpy, fixed seed; no samples) | MezzoSplash | CC0 |
| `melee_swing.wav` | Synthesized in `tools/build_sfx.py` (band-passed noise whoosh) | this project | CC0 |
| `whizz.wav` | Synthesized in `tools/build_sfx.py` (noise through a resonator falling in pitch as the round passes, a faint whistle and a soft snap; #528 point 6) | this project | CC0 |
| `lmg_fire.wav`, `slug_fire.wav`, `reload.wav`, `radar_standby.wav`, `round_starting.wav`, `land.wav`, `slide.wav`, `round_start.wav` | Synthesized from scratch in `tools/gen_unknown_sfx.py` (stdlib, fixed seeds, no samples). These eight replaced files whose origin was not documented (#135) | this project | CC0 |
| `move_jump.wav`, `move_walljump.wav`, `move_dive.wav`, `wallrun_loop.wav`, `slide_loop.wav` | Synthesized from scratch in `tools/gen_move_sfx.py` (stdlib, fixed seeds, no samples), #594 | this project | CC0 |
| `meteor_launch.wav`, `meteor_fall.wav`, `gravity_pull.wav` | Synthesized from scratch in `tools/gen_streak_sfx.py` (stdlib, fixed seeds, no samples), #619, #620 | this project | CC0 |
| `shield_up.wav`, `shield_crack.wav`, `shield_break.wav`, `blackout.wav` | Synthesized from scratch in `tools/gen_streak_sfx.py` (stdlib, fixed seeds, no samples), #617, #618 | this project | CC0 |
| `hit_body_0.wav` … `_3`, `hit_head_0.wav`, `_1`, `hit_armor_0.wav`, `_1`, `hit_kill.wav`, `hit_kill_head.wav`, `melee_hit_0.wav`, `_1`, `knife_flesh_0.wav`, `_1`, `knife_stick.wav` | Synthesized from scratch in `tools/gen_hit_sfx.py` (stdlib, fixed seeds, no samples), #628 | this project | CC0 |
| `last_*.wav`, `dry_*.wav` (pistol, rifle, smg, lmg, sniper, revolver, shotgun), `mag_low.wav` | Synthesized from scratch in `tools/gen_hit_sfx.py` (stdlib, fixed seeds, no samples), #628 | this project | CC0 |
| `radar_friendly.wav`, `radar_enemy.wav`, `rcxd_ready.wav`, `rcxd_friendly.wav`, `rcxd_enemy.wav` | "Friendly radar online." / "Enemy radar online." / "RCXplodie ready for deployment." / "Friendly RCXplodie deployed." / "Enemy RCXplodie inbound." spoken by the [Piper](https://github.com/rhasspy/piper) TTS, voice `en_US-ljspeech-high`, then radio-filtered in `tools/build_sfx.py` | voice: Bryce Beattie, trained on the LJ Speech dataset (Keith Ito, Linda Johnson) | voice model MIT, training data public domain; we release the clips as CC0 |


Music cues `music_round_start.wav` (round goes live) and `music_round_final.wav` (looping, last 30 s or a leader 3 kills from the limit) are synthesized from scratch in `tools/gen_music.py` (no samples): this project, CC0.

Main menu song "Reload" (`assets/sounds/songs/Reload.ogg`, 2:16, looped): made by sqorchtech (Mystellic) for this project; it passed Mystellic's checks. Permission for use in this game, including a paid (Steam) release, was given to Gianni on 12 December 2026; the written message is held by Gianni.

- The Free Firearm Sound Library: <https://opengameart.org/content/the-free-firearm-sound-library> ("Prepared SFX Library")
- Kenney Impact Sounds: <https://kenney.nl/assets/impact-sounds>
- Kenney Sci-fi Sounds: <https://kenney.nl/assets/sci-fi-sounds>
- Kenney Interface Sounds: <https://kenney.nl/assets/interface-sounds>
- Piper voice `en_US-ljspeech-high`: <https://huggingface.co/rhasspy/piper-voices/tree/main/en/en_US/ljspeech/high> (repository license MIT; model card: dataset license public domain)
- LJ Speech dataset: <https://keithito.com/LJ-Speech-Dataset/> (public domain)

## Icons and models

`assets/ui/icon_melee.svg`, `icon_smg.svg`, `icon_revolver.svg` and `icon_knife.svg` (kill feed) are drawn for this project, like the other `icon_*.svg` files.

The revolver and throwing-knife models (`assets/weapons/revolver.tscn`, `knife.tscn`) are low-poly boxes and cylinders built for this project by `tools/build_lowpoly_weapons.py` (CC0). The pistol, rifle, shotgun and sniper viewmodels (`assets/weapons/<id>/weapon_*.glb`), the SMG viewmodel (`assets/weapons/smg/smg.tscn`, with its fire clip and muzzle flash), the RC-XD mesh (`assets/gadgets/RCExplody.glb`) and the UAV mesh are by sqorchtech; permission for commercial use was given on 11 December 2026 (see Contributors).

The whoosh and the speed wind (`wind_loop.wav`) in `assets/sounds/` come from `tools/gen_sounds.py`. So do the ambience loops in `assets/sounds/ambience/` (`amb_air_bed.wav`: low wind with slow gusts, the default bed of every map; #546), written by `python3 tools/gen_sounds.py <name>`, own work, CC0. Every other sound is listed in the tables above; nothing in `assets/sounds/` is left without a source.

Foundry ambience (#548), also from `tools/gen_sounds.py`, own work, CC0: `amb_foundry_bed.wav` (factory hum), `amb_foundry_press.wav` (rhythmic press), `amb_foundry_steam.wav` (steam valve hiss), `amb_foundry_fan.wav` (stack fan), `amb_foundry_lamp.wav` (lamp buzz), `amb_foundry_creak.wav`, `amb_foundry_chain.wav` and `amb_foundry_clang.wav` (metal one-shots).
Quay ambience (#549), also from `tools/gen_sounds.py`, own work, CC0: `amb_quay_bed.wav` (waves and sea wind), `amb_quay_lap.wav` (water under the jetties), `amb_quay_rope.wav` (mooring line creak), `amb_quay_crane.wav` (gantry hum and groan), `amb_quay_flag.wav` (pennant), `amb_quay_gull.wav`, `amb_quay_foghorn.wav` and `amb_quay_ship.wav` (one-shots).
Rooftops ambience (#550), also from `tools/gen_sounds.py`, own work, CC0: `amb_rooftops_bed.wav` (city murmur), `amb_rooftops_ac.wav` (AC unit), `amb_rooftops_drip.wav` (dripping drainpipe), `amb_rooftops_sign.wav` (buzzing sign), `amb_rooftops_flag.wav` (flag on a pole), `amb_rooftops_siren.wav`, `amb_rooftops_horn.wav` and `amb_rooftops_pigeons.wav` (one-shots).
Skyline ambience (#551), also from `tools/gen_sounds.py`, own work, CC0: `amb_skyline_bed.wav` (gusty high wind), `amb_skyline_antenna.wav` (antenna hum), `amb_skyline_lift.wav` (lift motor), `amb_skyline_rattle.wav` (loose panel), `amb_skyline_whistle.wav` (wind in a cable), `amb_skyline_heli.wav`, `amb_skyline_plane.wav` and `amb_skyline_siren.wav` (one-shots).
Townhouses ambience (#552), also from `tools/gen_sounds.py`, own work, CC0: `amb_townhouses_bed.wav` (birds, wind and a far street), `amb_townhouses_radio.wav` (radio behind a window), `amb_townhouses_dog.wav` (a dog barking), `amb_townhouses_crane.wav` (yard crane creak), `amb_townhouses_bell.wav`, `amb_townhouses_door.wav`, `amb_townhouses_mower.wav` and `amb_townhouses_chime.wav` (one-shots).
