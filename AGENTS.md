# Gevechtspel

Feel-first arena FPS built around style and movement: surf, wallrun, dive, slide, and land Tony Hawk style combos and trickshots. If a change does not make shooting, moving or pulling off tricks more satisfying, it is out of scope. When making maps, props or weapons, follow [docs/art/index.html](docs/art/index.html).

Current game: 7 modes (TDM, FFA, Style TDM, Style FFA, Gun Game, CTF on Quay, Defuse on Quay and Foundry), 5 maps (Townhouses, Foundry, Rooftops, Quay, Skyline; see `scripts/maps.gd`), 8 guns plus frag, knife and melee, a grapple, bots up to 16, scorestreaks (`shared/streak_defs.gd`: UAV, Crystal Shield, Blackout, RC-XD, Meteor, Gravity Bomb, LOS, Overdrive), MVP killcam, B1 crystal bodies.

## Stack

- Godot **4.7** + **GDScript**. No C#.
- One Godot project. Dedicated server is a launch flag (`-- --server`), not a second repo.
- Run editor/binary: `~/.local/bin/godot` (Godot 4.7.2). Prefer `./run.sh`.

## Architecture

- Server is authority. Clients never decide hits, deaths, or bot actions.
- Shared weapon stats live in `data/weapons/` + `shared/weapon_def.gd`. Do not duplicate numbers in client and server scripts.
- Bots are server pawns using the same simulation as players. They are not client puppets.
- Hitscan first. No projectiles until the three guns feel good.
- A listen host opens UDP `port` and `port + 1` on the router over UPnP (`shared/port_forward.gd`, #425)
  in a thread, with a one-hour lease it renews while hosting, and closes them when it stops hosting or
  the window closes; a dedicated server skips it. If the router refuses, the host line says which
  ports to forward - never pretend it worked.

## Direction

- Hectic and chaotic. Avoid anything that makes players stand still or camp.
- Movement feels very fluid and slightly floaty (light apex hang time, generous air control), but stays responsive.
- No-scoping stays viable. Do not nerf it.
- Characters are B1: abstract, non-gendered crystal bodies with floating hands and feet (`scripts/crystal_*.gd`, poses in `scripts/body_pose.gd`). Every new move needs a pose; wall run, crouch and dive must keep working.

## Feel rules

- TTK target ~0.4–0.8s on body. Headshots matter.
- The sniper (0.87s) and the slug (0.91s) are deliberately slower than that band, and the shotgun is faster (one close hit with all pellets is a kill). A sniper headshot is an instant kill: 50 damage x 2.0. Do not "fix" those three into the band.
- Every shot: muzzle flash, camera kick, tracer, audio. Confirmed hit: hit marker + tick. Kill: red marker + hitstop + distinct sound.
- Ground movement is quake-style accel/friction, not Godot's default character. Air feel is tuned in `scripts/player.gd` (`APEX_*`, `AIR_*`, `DIVE_*`).
- Mouse look is raw. No input smoothing. The right stick (#430) is the exception and gets a radial deadzone and a curve (`PadInput.look_step`); there is no aim assist, out of fairness to mouse players.
- The local camera is drawn between the last two physics ticks (`scripts/pawn_view.gd`, #591), so it moves on every frame above 60 Hz. Set `move_pitch`, `move_roll`, eye height and `_step_view` in the tick and never the camera's position; `tools/check_smooth_camera` measures it at 240 frames a second.

## Scope

Polish what is there before adding more. New modes, maps or guns only when they serve the style/movement loop and come with a headless check. No shops, cosmetics or matchmaking yet. The master server (online server list, #425 route 2, and the Trials leaderboards, #426) is in on Gianni's go of 2026-12-13; Steam (#425 route 3) waits for a Steamworks account and App ID.

## Code structure

- `shared/game.gd` (autoload `Game`) is being split. Pure logic moves into `RefCounted` helpers with static functions (`shared/tricks.gd`, `shared/combo_ledger.gd`, `shared/match_rules.gd`). State, signals and every `@rpc` stay in `game.gd` on the same node path, and the old function names stay as thin wrappers. `player.gd` follows the same pattern with `shared/style_track.gd`: a helper may hold state, as long as it is one job, stays off the network and stays reachable through the pawn's own function names. `hud.gd` follows the HUD's own pattern: each piece is a node or helper in `scripts/hud/` (`ScoreboardView`, `ComboMeter`, `SpeedMeter`, `DeathReport`, `HudChat`, `PerfOverlay`, `WeaponBar`, `StreakColumn`, `HudSkin`, `HudBoard`, `EndScreen`, `TrickPopup`, `StandingLine`, `HudOverlay`, `HudVitals`) and `Hud` keeps the scene nodes, the signal hookups, the key handling and its old function names as wrappers (#315, done). A new HUD piece gets its own file there, not a block in `hud.gd`.
- One responsibility per file, a file stops around 700 lines and a function around 60; going past that is a signal, not a rule. `game.gd` and `player.gd` still carry more than one job and are split in that order (`hud.gd` is done, #315). One source per data table: a second copy of the same mapping (shadow quality, layout offsets, score order) is a bug waiting for one side to change.
- A change to anything sent over the network bumps `NET_VERSION`. A refactor must not.

## Language (#432)

- English is the source: every UI text in the code stays English and is the msgid. Dutch lives in `i18n/nl.po`. Settings > Game > Language picks System (the OS language if there is a translation, else English), English or Nederlands; `shared/language.gd` applies it.
- A Label, Button, OptionButton item, tooltip or placeholder translates its own `.text` when it equals a msgid. Text built in code (`"%d kills" % n`, joined pieces) goes through `tr()`, or `Language.t()` in static code, with the format string as msgid: `tr("first to %d kills") % n`. Measure shown text with `atr(text)` (see `HudSkin.fit_label`). A label that shows a player name or chat gets `auto_translate_mode = DISABLED`.
- Stay English on purpose: trick words, the combo and speed meters, weapon, class, map, streak and mode names, key and pad names, STYLE / STYLE KING / FINAL KILLCAM, the perf overlay and the licence text.
- Names (#529, `tools/check_names`): one name per thing from one source (`data/weapons`, `StreakDefs`, `Game.MODE_*`, `Maps`); other code reads it and never types it again. Names are Title Case, abbreviations all caps (SMG, UAV, TDM), RCXplodie keeps its spelling (#146). HUD titles come from that name with `to_upper()`; actions (keys, buttons) are sentence case. The kill feed shows one name per thing; a frag is "Frag" everywhere.
- New UI text means a new `nl.po` entry in the same PR. `tools/check_i18n` fails on a `tr("…")` literal or a shown English text without one, on placeholders that differ, and on English left in the Dutch menu or HUD. Checks always run in English (`Language.is_check_run`); `check_i18n`, `check_home_rows_nl` and `check_hud_layout_nl` switch to Dutch themselves.

## Checks

- `tools/run_checks.sh` imports the project and runs every headless `tools/check_*`; CI runs it on every push and PR. It must exit 0 before a merge, and only merge when the PR's own CI is green: no overrides or auto-merge on red. Known-failing and skipped checks are listed at the top of the script. It gives Godot a fresh `XDG_DATA_HOME` per run, so checks neither read nor overwrite your own `user://` (the menu saves every match choice to `settings.cfg`); `CHECK_KEEP_USER_DATA=1` turns that off.
- Add a `tools/check_*.tscn` for new behaviour.
- `tools/check_scripts` loads every `.gd` under `scripts/`, `shared/` and `tools/` and fails when one
  does not compile: `--import` only parses files whose import cache is stale, so a broken script
  slips through an incremental run and only fails for the first player who touches that path.
- Before every commit, read `git diff --stat` (or `git diff --cached --stat`): a scene file, a
  baseline or an `.import` that rode along by accident has bitten us more than once (#416 shipped
  without its scene nodes for exactly that reason).
- `tools/replay_match` (#250): the same seeded bot match per map (TDM, 6 Hard bots, seed 1234, 45 s) diffed against `tools/replay_baseline/<map>.json`. CI runs it as the `replay` job, one job per map, and a red replay blocks the merge like any check. A CI runner plays the exact same match as a dev machine (0/9 hashes different on all five maps) since #417: the harness starts on the target map instead of loading Townhouses first, and fails if another map scene enters the tree. Counts may drift 20%, position hashes are reported and never failed on, a script error is never allowed. Run it locally with `tools/replay_match.sh [map] [--update-baseline]` (fresh `user://`, fixed 60 fps). A PR that changes gameplay or geometry on purpose refreshes the baseline of that map only, in its own commit, and puts the replay diff in the PR description.
- `tools/net_late_join.sh` (#250 step 2): a dedicated server plays CTF on Quay with 6 bots and writes its view four times a second; a client joins 20 s in and must see the same scores, team kills, flags and captures, pickup pads, and HP/armour per pawn. CI runs it as the `late-join` job; `run_checks` skips both halves (they need their own server). It found two join bugs at once (pads wiped by the second match config, no vitals for pawns hurt before the join); a new piece of match state that a joiner must see belongs in this snapshot.
- `tools/net_draw.sh` (#588): a dedicated TDM server lets the clock run out on 0-0, 3-3, 4-3 and 3-4; a real client must hear and show two draws, then blue, then orange. CI runs it in the `late-join` job; `run_checks` skips both halves.
- `tools/net_spectate.sh` (#431): a dedicated FFA server on Quay with 4 bots and `--spectators 1`; one client joins with `--spectate` and must get no pawn, see the 4 bots, follow one in 3rd person and switch with Fire; a second spectator is refused ("spectator slots full"). CI runs it as the `spectate` job; `run_checks` skips its client half.
- `tools/net_master.sh` (#425): a master, a dedicated server that announces itself and one with `--private`; a client opens Join and must see the first as an online row with its own status, and not the second. Then (#426) a second client races Trials on the same master: world record and gold ghost in, a walked run sent and accepted as #1. CI runs it as the `master` job; `run_checks` skips both client halves. `tools/check_master` (in `run_checks`) covers the list rules with a fake clock and the sockets in one process, `tools/check_master_board` the run check and the boards.
- Every other test server starts with `--master-server none`, in the scripts and by hand. Without it a test announces itself to the real master and takes one of the four places per address, and the official server can be refused when it restarts.
- A check ends with `finish()` or `quit(code)`; `check_scripts` fails on a bare `quit()` in `tools/check_*.gd`.

## Master server (#425)

- One binary, one more launch flag: `-- --master [--master-port 7790] [--public-ip A.B.C.D]`. `scripts/master_server.gd` does the sockets, `shared/master_list.gd` the list rules (pure, fake clock in the check), `shared/master_link.gd` the protocol: TCP, one request per connection, a frame is a 4-byte little-endian length plus a JSON object. Its own version (`"p": "GVM1"`), so it does not touch `NET_VERSION`.
- A server announces every 45 s (`MasterClient`, `Game.master`). The master then asks it itself with the info query (UDP, game port + 1); only a server that answers is listed, and one without a heartbeat for 120 s drops off. Four servers per address, 60 requests a minute per public address (LAN never limited), 64 open connections.
- A dedicated server announces by default (`--private` keeps it off); a listen host only with "List online" ticked on the Host tab (`Game.host_public`, settings.cfg `[net] public`). `--master-server host:port` points the game at another master, `none` turns it off. The default is `MasterLink.DEFAULT_ADDRESS`, next to the official server.
- `--public-ip`: a server on the master's own LAN (the official server) announces from a LAN or loopback address; the master lists it under this address and still checks it on the real one.
- The Join tab asks the master on every refresh: each online server becomes a row with its own info query and ping, like a saved one (+ saves it). No master: "Online list unreachable." and the rest works as before.

## Online leaderboards (#426)

- On the same master: `shared/master_board.gd` (ops `submit`, `board`, `ghost` through `MasterServer.handlers`). One board per Trials line (`<map>_<line>`) and one per day for the daily (`daily_<date>`, only that day's line, date within a day of the master's UTC date, kept 14 days). Best time per player, top 100, the top 10 keep their ghost. Stored as JSON and ghost files in the master's `user://master`.
- A player is a random token (`settings.cfg [trials] online_id`); the master keeps only a hash. Settings > Game > "Online leaderboards" (`Game.trials_online`) turns it all off.
- `shared/ghost_check.gd` checks a run before it goes on a board: the ghost length fits the time (30 Hz), it starts at the start, no step faster than 30 m/s flat or 54 m/s up/down (the game stays under 25.2 and 45) except a fall reset onto a checkpoint you already had, and every checkpoint is passed at its split. A plausibility check, not a re-simulation: a made-up ghost that follows these rules gets through. If the movement gets faster (a new boost), raise `H_CAP`/`V_CAP` with it, or real runs get refused.
- In a run, `scripts/trials_online.gd` (node `Online` under the runner, `run.online`) fetches the board on every line, the world #1 ghost (gold, next to your own cyan one) and sends a finish that beats your time on the board. The HUD line `World` shows your place and the record.

## Spectators (#431)

- `scripts/spectator.gd` (node `Main/Spectate`) holds both sides. A client connects with `--spectate` or the Watch button; its auth carries `"|spectate"` after `NET_VERSION`. The server keeps it in `watchers` without a pawn, a lobby seat or a team, so bots, team balance and the score board never count it. Slots: `--spectators N` (default 2) on top of the 10 player seats, with its own refusal text.
- The spectator follows a player in 3rd person (the Defuse shoulder camera), 1st person or a free camera; Fire / Aim switch players, Reload the camera. The followed player's combo meter is forwarded (`Spectator.forward_combo` from `ComboLedger.send`). A new piece of per-player HUD a spectator should see goes through the same forward.
- `NET_VERSION` 0.5.27 came with #431: a 0.5.26 peer is refused.

## Rules from past work

Each rule below was set by the issue in brackets. The story behind it (what broke, how it was proven)
is in `docs/ARCHIVE-recent-work.md`; search it for the number. Player-facing release notes are in
`CHANGELOG.md`. A change that sets a new lasting rule adds one bullet here; its story goes in the PR.

**Network and server**
- A human pawn's server copy moves only through `PawnNet.accept_claim` or a respawn;
  `push_remote_pose` does nothing for it on the server (#141). A public server from before that fix
  counts as vulnerable.
- Position claims are judged by the sender's clock (`net_sent_ms`), over a window clamped at
  `NET_CLAIM_MAX_DT` (0.5 s), with 400 ms of grace after a respawn. After a correction comes a quiet
  window (`NET_CORRECTION_QUIET_MS`, 600 ms), and a client closing in on its server copy gets no new
  one (#141). Checks: `check_net_claim_rules`, `check_net_claim`, `tools/net_claim.sh`.
- A correction glides in `CORRECTION_GLIDE_S` (0.2 s); a second one within `CORRECTION_SNAP_MS` (1 s)
  snaps. One refused claim costs exactly one correction. `shared/correction_log.gd` logs a peer's first
  correction and then one summary per 30 s (#141). Checks: `check_position_correction`,
  `check_correction_log`.
- Remote poses carry their sender's stamp and are drawn from `PawnNet`'s buffer `Game.net_delay_ms`
  behind the newest; extrapolation is horizontal only, at most `EXTRAP_MAX_MS` (80 ms), and
  `LagComp.view_ms` rewinds a shot to what the shooter drew (#361, #365). Checks: `check_net_interp`,
  `check_lag_comp`.
- Every `@rpc("any_peer")` in `shared/game.gd` checks its arguments first through
  `shared/rpc_guard.gd`: NaN/INF refused, length caps on names and lists, a token bucket per peer on
  the RPCs that are broadcast (#457). `check_rpc_validation` fails on a new any_peer RPC without a
  guard; `check_rpc_args` fails on an `.rpc(` call with the wrong argument count (#338).
- Connections are limited per public address in `shared/net_guard.gd`: `MAX_PER_IP` (4) at once,
  `MAX_ATTEMPTS` (12) per `WINDOW_S` (60 s), then `COOLDOWN_S` (120 s). LAN, loopback, link-local and
  Tailscale (100.64/10) are never limited, so friends behind one router can play.
  `GSP_IP_LIMIT_TEST_WINDOW` can only widen the window (#457). Checks: `check_ip_limit`,
  `tools/net_ip_limit.sh`.
- Every `tools/net_*.sh` takes a free UDP port from `tools/net_port.sh`, hands it to the client as
  `-- port=NNNN` and keeps its own `mktemp` log: no fixed ports or `/tmp` paths (#141). Every Godot
  it starts gets its own `XDG_DATA_HOME`: a run neither reads nor overwrites your own `user://`.
- The build version is `Game.build_version()`, read from `config/version` in `project.godot`; the
  release PR bumps it with `export_presets.cfg` and `check_version_source` fails when they drift. Only
  `NET_VERSION` decides whether a client may join (#356).
- Nothing that is exported may load from a folder `export_presets.cfg` leaves out, such as `tools/`
  (`check_export_deps`).

**Bots and determinism**
- Gameplay randomness in bot scripts comes from `BotBrain.rng` (seeded per peer id), the match's from
  `Game._match_rng` (`Game.set_rng_seed`); the global generator is for presentation only (#404).
  `check_bot_rng` fails on a global `randf()` in a bot script.
- A refactor of bots or movement stays byte-identical in `tools/bot_parity.sh` (seeded Hard TDM on
  Quay, Foundry, Townhouses and Rooftops) and `tools/probe_move_trace`. Both run with their own
  `XDG_DATA_HOME`.
- The MVP killcam picks the biggest combo payout; on a tie a human's kill beats a bot's, then a kill on
  a real player beats one on a bot (#358, `check_best_combo_cam`).

**Splits (#316, #317)**
- `game.gd`, `player.gd`, `main.gd`, the menu, `weapon.gd`, `bot_brain.gd` and `rc_xd.gd` were split
  into static helpers on their owner (`PawnNet`, `PawnVitals`, `PawnKit`, `PawnBody`, `PawnSetup`,
  `PawnFeel`, `MoveTick`, `BotTricks`, `BotGrenade`, `BotCover`, `BotRoster`, `Streaks`, `MatchFlow`
  and others). The owner keeps the state and every old name as a wrapper, so checks may call either.
  A split changes no behaviour and no protocol, and proves that with the parity traces above.

**Modes and content**
- A team round that is level when the clock runs out is a draw, 0-0 too: `round_ended` carries
  `Game.TEAM_DRAW` (-1). Ask `Game.is_draw(winner)`, never `winner == -1`: in FFA that is a bot's peer id
  (#588). Checks: `check_draw`, `tools/net_draw.sh`.
- Defuse (#161) lives in `shared/defuse.gd`, static on Game like CTF, inside one Game round: first to
  `ROUNDS_TO_WIN` (6), sides swap after 5, `PLANT_TIME` 3 s, `DEFUSE_TIME` 5 s, a 35 s fuse checked
  before the defuse, lethal to `LETHAL_RADIUS` 14 m and nothing past `BLAST_RADIUS` 22 m. Attackers
  spawn on side 0 (+Z); the sites (`Maps.bomb_sites`) sit on the -Z half, A west, B east.
  `check_defuse_sites` holds every site to the fairness bounds of `tools/defuse_site_metrics.gd`
  (defenders first by 2..6 s, attackers' walks to A and B within 1.5 s, no spawn sees a site).
  Checks: `check_defuse`, `check_defuse_bots`, `check_defuse_sites`, `tools/net_defuse.sh`.
- An artist adds or replaces a gun without code: `assets/weapons/<id>/<id>.tscn` (or `.glb`) plus
  sounds named `fire*`, `reload`, `draw`, `dry` in the same folder. The scene contract is in
  `WeaponModel`: a `Muzzle` node (tracers leave there, everything under it is the flash), an optional
  `Sight`, clips `fire` / `reload` / `draw`. Artist guide: `docs/art/wapens.md`;
  `WeaponKit.problems(id)` names what is wrong; `tools/weapon_lab` shows every gun
  (`check_weapon_kits`).
- Hit sounds go through `HitSounds.play` (own hits, #207/#239) and empty-gun sounds through `DryFire`,
  both on `SfxVoices` players so they never cut each other off. The server sends the hit kind
  (`HitSounds.BODY/PLATE/MELEE`); the client never predicts a hit sound. The files come from
  `tools/gen_hit_sfx.py` (#628). Checks: `check_hit_sfx`, `check_dry_fire`, `tools/net_hit.sh`.
- The frag is one node, `GrenadeLook`, for the flying grenade and the killcam's replay (#342,
  `check_grenade_look`).
- Townhouses: nothing solid may stick out of a surf roof (`check_townhouses`).
- Light (#631): `MapLook.BASE` and `MapLook.SUN` are the same on every map and shadow qualities live only in `Gfx.SHADOW_ROWS`. Graphics and Shadows are saved as numbers, so a new level goes at the end. `tools/check_map_look` also fails on a map material that goes black in the shade.
- Keeping this file short: `tools/check_agents_doc` fails when it grows past its line budget or names a
  `check_*` that does not exist (#530).

## Release

1. Branch `chore/release-X.Y.Z` from `main`, bump `config/version` in `project.godot` and the three
   export paths plus `application/file_version` / `application/product_version` in
   `export_presets.cfg`. Add the Dutch `CHANGELOG.md` entry and say there whether `NET_VERSION` moved
   and whether a client of the previous version is refused (AGENTS.md gets no release line since #530).
2. PR; the reviewer merges it (a release PR is the only one we merge ourselves when asked).
3. From the merged `main`, export three builds into `Exportbuilds/`:
   `godot --headless --path . --export-release "Windows Desktop" …-windows-x86_64.exe`,
   `… --export-release "Linux" …-linux-x86_64`, and for arm64 flip `binary_format/architecture`
   in the Linux preset to `arm64` for the export and put it back afterwards. Do not override
   `XDG_DATA_HOME`: Godot then looks for the export templates in the temp dir and the export fails.
4. Smoke test the linux-x86_64 build: start it headless as a dedicated server on a free port and ask
   the status query (`tools`-side script or the GVQ1 probe); it must answer with the new build and the
   current `NET_VERSION`, and the log must have no `ERROR`/`SCRIPT ERROR` line.
5. `gh release create vX.Y.Z --latest` with the three binaries, the changelog text and the sha256 per
   binary. Tag pushed, assets uploaded (`gh release view` shows all three as `uploaded`).
6. The live server, its systemd unit and `~/gevechtspel2` are not part of a release: Homelab updates
   those.

## Commands

```
./run.sh                  # play
./run.sh --editor         # editor
./run.sh --headless --quit-after 1
tools/run_checks.sh       # all headless checks
```
