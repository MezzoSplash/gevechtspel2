<div align="center">

[![Checks](https://github.com/MezzoSplash/gevechtspel2/actions/workflows/checks.yml/badge.svg?branch=main)](https://github.com/MezzoSplash/gevechtspel2/actions/workflows/checks.yml)

# Gevechtspel

**A fast little arena shooter for Linux and Windows. Surf, strafe, and outplay your friends.**

<img width="1080" height="1080" alt="image" src="https://github.com/user-attachments/assets/4e8daae6-9dc6-4691-8135-47efd86c3735" />

[Download](https://github.com/MezzoSplash/gevechtspel2/releases) · [Changelog](CHANGELOG.md) · [Maps](docs/MAPS.md) · [Credits](CREDITS.md)

</div>

Gevechtspel is a multiplayer first-person shooter built in Godot 4. Matches are quick, movement matters, and stylish kills earn bonus points. Play alone against bots, host a match for friends on your network, or run a dedicated server.

## Features

- **5 maps:** Townhouses, Foundry, Rooftops, Quay and Skyline ([map guide](docs/MAPS.md))
- **7 modes:** Team Deathmatch and Free For All with your own kill limit and round length, their Style versions (most style points wins), Gun Game, Capture the Flag (Quay) and Defuse (Quay, Foundry: plant or defuse one bomb, no respawns, first to 6 rounds)
- **8 guns:** Rifle, SMG, Shotgun, Sniper, LMG and Slug Shotgun as primaries, and Pistol or Revolver as secondaries. You also get frag grenades, throwing knives and a melee bash.
- **Custom classes:** up to 8 loadouts, each with a primary, a secondary and 3 throwables
- **Scorestreaks:** pick up to three, one per number of kills in one life:
  - 3 kills: **UAV** (enemies show on the minimap), **Crystal Shield** (50 extra armour until it breaks) or **Blackout** (20 seconds of noise on the enemy's minimap, and their UAV comes down)
  - 5 kills: **RCXplodie** (a drivable explosive car), **Meteor** (shoot up, pick a spot and come down on it) or **Gravity Bomb** (pulls enemies in for 2 seconds, then blows up)
  - 7 kills: **LOS** (your hands leave your body and fight on their own) or **Overdrive** (10 seconds of extra speed)
- **Style tricks:** bonus points for NOSCOPE, 360 NOSCOPE, AIRSHOT, LONGSHOT, SURF KILL, RUN & GUN, SIX SHOOTER, MOW DOWN, SLUG SNIPE, YEET and more
- **Surfing and air strafing:** ride the ramps, keep your speed, and cross a LINE strip for extra points
- **Bots:** up to 16. They switch guns every life, throw grenades and use scorestreaks.
- **Online play:** host from the menu or run a headless dedicated server. There is a server list with status, ping and player count, and **Find LAN** finds servers on your home network.
- **Final killcam:** everyone watches the last kill of the round
- **Settings:** video, mouse, key rebinding, crosshair, accessibility options, and separate Master, SFX, Music, UI and Enemies volume (enemy gunshots and footsteps get their own slider, louder by default)
- **Music:** a calm menu loop, a build-up when the round starts, and tense music in the final 30 seconds or when someone is close to winning

## Play

1. Download the latest Windows or Linux build from [Releases](https://github.com/MezzoSplash/gevechtspel2/releases).
2. Start the game and pick **Singleplayer** to play against bots, or **Multiplayer** to host or join. Under **Bot skill** you pick Easy, Medium (default) or Hard; Hard is how the bots played up to v0.4.1.
3. Keep the game and the server up to date. Some versions can play together, and the release notes say which. If yours is too old for a server, it turns you away with a message.

### Controls

All keys can be changed in **Settings**.

| Action | Key |
| --- | --- |
| Move / jump | **WASD** / **Space** |
| Sprint / crouch (crouch while sprinting to slide) | **Shift** / **Ctrl** or **C** |
| Dive (jump out of a slide, or crouch in the air while sprinting); you roll on landing | **Shift** + **Ctrl**, then **Space** |
| Wallrun: hold sprint + forward in the air along a wall; jump to wall jump | **Shift** + **W** |
| Fire / aim or scope | **Left mouse** / **Right mouse** |
| Reload | **R** |
| Switch weapon | **Q**, or **1** / **2** |
| Frag grenade / throwing knife | **G** / **F** |
| Melee | **E** |
| Use scorestreak 1 / 2 / 3 | **3** / **4** / **5** |
| Pick a scorestreak / use the picked one | **Up**/**Down** / **Enter** |
| Chat | **T** |
| Scoreboard | **Tab** |
| Pause menu | **Esc** |

## Host a dedicated server

The server runs headless with `run-server.sh` (the first argument is the port):

```bash
./run-server.sh 7777                                    # Townhouses, Team Deathmatch
./run-server.sh 7777 --map skyline --mode ffa --bots 12 --bot-difficulty hard
./run-server.sh 7777 --map quay --mode tdm --kills 30 --time 10 --bots 9
```

| Option | Values |
| --- | --- |
| `--port` | game port, default `7777` |
| `--map` | `townhouses`, `foundry`, `rooftops`, `quay`, `skyline` |
| `--mode` | `tdm`, `ffa`, `style-tdm` or `style-ffa` (most style points wins), `gungame`, `ctf` (Quay) or `defuse` (Quay, Foundry) |
| `--kills` | 5–50 (style modes: style per minute in hundreds; 25 × 10 min = 25 000 to win) |
| `--style` | style modes: total style to win, e.g. `25000` (turned into a per-minute rate) |
| `--time` | round length in minutes, 1–20 |
| `--bots` | 0–16 |
| `--bot-difficulty` | `easy`, `medium` (default) or `hard` (how bots played up to v0.4.1) |

**Guided setup:** `./server-menu.sh` walks you through map, mode, bots, bot difficulty, kill limit, time limit and port, shows the exact command and starts the server. It uses the newest exported `gevechtspel-*-linux-x86_64` next to the script (or `GEVECHTSPEL_BIN=...`), otherwise it runs from source. It can save your choices as defaults (`./server-menu.sh --defaults` starts with them right away) and, after you confirm, install them as the `gevechtspel-server` systemd user service (the old service file is backed up first).

**Ports (UDP):** the game uses `7777`. The server list reads status, ping and players on the game port + 1 (`7778`). To be reachable from outside your network, forward both ports on your router and open them in your firewall. Joining works without `7778`, but then the status doesn't show.

To connect from the command line: `./run.sh -- --connect 1.2.3.4:7777 --name Friend`

## Build from source

You need **Godot 4.7** (the scripts expect a portable `godot` binary at `~/.local/bin/godot`).

```bash
git clone https://github.com/MezzoSplash/gevechtspel2.git
cd gevechtspel2
./run.sh            # play
./run.sh --editor   # open in the Godot editor
```

On Windows, open `project.godot` in Godot 4.7. To make Windows and Linux x86_64 builds, use the export presets in `export_presets.cfg`.

Foundry, Rooftops and Quay are generated by the scripts in `tools/` (`gen_foundry.py`, `gen_rooftops.py`, `gen_quay.py`). After you change Quay, run `godot --headless --path . -s res://tools/check_quay.gd` to check collision, routes, bot navigation and the surfs.

## Checks

`tools/run_checks.sh` imports the project headless and runs every `tools/check_*` scene or script, each with a timeout and a retry: a check that fails once and passes on the retry is reported as FLAKY. It prints PASS / FAIL / KNOWN_FAIL / SKIP per check and exits non-zero on a failure (non-zero exit, `SCRIPT ERROR`, `ERROR:` or a `CHECK ... FAIL` line). Godot comes from `$GODOT`, `/workspace/tools/godot/…`, `godot` on PATH or `~/.local/bin/godot`. Pass a name to run a subset: `tools/run_checks.sh combo`. Skipped and known-failing checks are listed at the top of the script. CI runs it on every push and pull request (`.github/workflows/checks.yml`).

## Credits

Made by [MezzoSplash](https://github.com/MezzoSplash). The gun, footstep, impact and UI sounds are CC0, from the Free Firearm Sound Library and Kenney. The radar voice lines use Piper TTS, and the music is synthesized in this project. Discord Rich Presence uses an MIT addon. See [CREDITS.md](CREDITS.md) for the full list.
