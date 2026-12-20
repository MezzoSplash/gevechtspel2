# Gevechtspel

Feel-first arena FPS built around style and movement: surf, wallrun, dive, slide, and land Tony Hawk style combos and trickshots. If a change does not make shooting, moving or pulling off tricks more satisfying, it is out of scope. When making maps, props or weapons, follow [docs/art/index.html](docs/art/index.html).

Current game: 7 modes (TDM, FFA, Style TDM, Style FFA, Gun Game, CTF on Quay, Defuse on Quay and Foundry), 5 maps (Townhouses, Foundry, Rooftops, Quay, Skyline; see `scripts/maps.gd`), 8 guns plus frag, knife and melee, a grapple, bots up to 16, UAV (a physical drone you can shoot down), RC-XD and LOS scorestreaks, MVP killcam, B1 crystal bodies.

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

## Scope

Polish what is there before adding more. New modes, maps or guns only when they serve the style/movement loop and come with a headless check. No shops, cosmetics or matchmaking yet. The master server (online server list, #425 route 2, and the Trials leaderboards, #426) is in on Gianni's go of 2026-12-13; Steam (#425 route 3) waits for a Steamworks account and App ID.

## Code structure

- `shared/game.gd` (autoload `Game`) is being split. Pure logic moves into `RefCounted` helpers with static functions (`shared/tricks.gd`, `shared/combo_ledger.gd`, `shared/match_rules.gd`). State, signals and every `@rpc` stay in `game.gd` on the same node path, and the old function names stay as thin wrappers. `player.gd` follows the same pattern with `shared/style_track.gd`: a helper may hold state, as long as it is one job, stays off the network and stays reachable through the pawn's own function names. `hud.gd` follows the HUD's own pattern: each piece is a node or helper in `scripts/hud/` (`ScoreboardView`, `ComboMeter`, `SpeedMeter`, `DeathReport`, `HudChat`, `PerfOverlay`, `WeaponBar`, `StreakColumn`, `HudSkin`, `HudBoard`, `TrickPopup`, `StandingLine`, `HudOverlay`, `HudVitals`) and `Hud` keeps the scene nodes, the signal hookups, the key handling and its old function names as wrappers (#315, done). A new HUD piece gets its own file there, not a block in `hud.gd`.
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
- `tools/net_spectate.sh` (#431): a dedicated FFA server on Quay with 4 bots and `--spectators 1`; one client joins with `--spectate` and must get no pawn, see the 4 bots, follow one in 3rd person and switch with Fire; a second spectator is refused ("spectator slots full"). CI runs it as the `spectate` job; `run_checks` skips its client half.
- `tools/net_master.sh` (#425): a master, a dedicated server that announces itself and one with `--private`; a client opens Join and must see the first as an online row with its own status, and not the second. Then (#426) a second client races Trials on the same master: world record and gold ghost in, a walked run sent and accepted as #1. CI runs it as the `master` job; `run_checks` skips both client halves. `tools/check_master` (in `run_checks`) covers the list rules with a fake clock and the sockets in one process, `tools/check_master_board` the run check and the boards.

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
- `NET_VERSION` 0.5.27 since #431: a 0.5.26 peer is refused.

## Recent work

- **Beveiliging (#141), voor de release note:** `PawnNet.push_remote_pose` schreef de servercopy van een
  mensenpawn ongecontroleerd bij (`p.position = pos`) zonder de claim-check van #B1. Dat zat ook in
  v0.6.7 en op main, dus de positiecontrole was op een live server te omzeilen via dat posebuffer-pad.
  Sinds deze PR doet die functie op de server niets meer voor een mensenpawn; alleen `accept_claim` en
  een respawn verzetten de copy. Een publieke server van vóór deze PR moet als kwetsbaar gelden.
- Servercopy van een client-pawn (#141): de server mag die copy alleen via de claimcontrole verplaatsen.
  `PawnNet.push_remote_pose` schreef `p.position` ongecontroleerd binnen (het posebuffer-pad), waardoor
  een stilstaande client zijn copy 65 m zag wegschuiven en daarna een "idle correctie" kreeg — de bug
  die in vier reeksen telkens één keer op tien opdook. Die functie doet op de server nu niets voor een
  mensenpawn; alleen `accept_claim` (en een respawn) verzetten hem. Na een respawn volgt een adempauze
  van 400 ms waarin poses van vóór de respawn geen beweging zijn, met een volle emmer. Bewijs: de
  flood-fase accepteert precies `cap × tijd` (50,4 m in 2 s, grens 63) en de client-corrections matchen
  de serverregels (`client=8 server=8`). `NET_VERSION` blijft 0.5.24.

- Claimvenster begrensd (#141): de drie flakheidsbronnen uit de `net_claim`-runs op een belaste
  machine zijn geen timing meer maar regels. (1) Het oordeelsvenster was `now - laatste claim` zonder
  plafond: drie seconden stilte gaf `cap × 3 s` ≈ 40 m gratis teleport in één pakket, en de run met
  92,9 m afstand was precies dat — geaccepteerde sprongen, geen correcties. Het venster is nu
  geklemd (`PawnNet.claim_window`, `NET_CLAIM_MAX_DT` 0,5 s), dus één pakket koopt hooguit
  `cap × 0,5 s + slack`. (2) De correctie-glide van de client (40 m in 0,2 s) is zélf een claim die de
  regel weigert, dus de tweede correctie landde binnen `CORRECTION_SNAP_MS` en werd een knip; na een
  correctie volgt nu een rustvenster (`NET_CORRECTION_QUIET_MS` 600 ms), en zolang de client de afstand
  tot de servercopy kleiner maakt is er helemaal geen nieuwe correctie — dat is de glide, en op een
  geteisterde client duurt die langer dan 0,2 s. (3) Een claim wordt nu met de klok van de zender
  beoordeeld (`net_sent_ms`), niet met de aankomsttijd: een burst van pakketten in één frame is dan
  nog steeds 50 ms beweging, en een pakket dat later aankomt dan een nieuwer pakket wordt weggegooid in
  plaats van als sprong beoordeeld. Nieuw `tools/check_net_claim_rules` houdt de regel vast zonder
  netwerk. Bewijs: `net_claim.sh` 10× op rij groen onder last (8 spinners, client op nice 10) en 10×
  groen met de mc-container draaiend (load 2–4,5) — de patronen die eerst faalden (2 correcties +
  knip, de geaccepteerde teleport, de idle-correctie) zijn alle drie groen. `NET_VERSION` blijft 0.5.24.

- Netchecks op een vrije poort (#141): elke `tools/net_*.sh` vraagt de kernel om een vrije UDP-poort
  (`tools/net_port.sh`), start zijn server daarop, geeft de client dezelfde poort mee (`-- port=NNNN`,
  gelezen door `_port()` in elke client-check) en houdt zijn eigen `mktemp`-log dat via de trap wordt
  opgeruimd. Voorheen stonden 7797/7798/7799 hard in de scripts plus een vast `/tmp/net_*_server.log`,
  dus twee checks die tegelijk liepen konden elkaars server raken of elkaars log lezen — een client
  verbonden met de verkeerde run, en "server did not start" was niets anders dan een bezette poort.
  Bewijs: twee `net_claim.sh` tegelijk, beide OK, elk op een eigen poort en met een eigen log. Geen
  protocolwijziging: `NET_VERSION` blijft 0.5.24.

- End-split (#317): hoe een RC-XD eindigt (een schot, de 25 s-timer, de klik van de bestuurder, een
  dood of een rondewissel, en de camera die na een blast `VIEW_HOLD` blijft hangen) is uit
  `scripts/rc_xd.gd` verplaatst naar `scripts/rc_xd_end.gd`, als pure verhuizing met de auto als
  parameter: `rc_xd.gd` houdt `dismiss_visual`/`shutdown`/`client_end`/`_close`/`_end_linger`/
  `cut_view` als dunne wrappers en `VIEW_HOLD` als alias. `rc_xd.gd` 519 -> 476. Bewijs: de pose-csv
  is byte-identiek met main, `check_rcxd` en de replay quay zijn OK. `NET_VERSION` blijft 0.5.24.

- Menu-split (#317), eerste snede: de match-rijen van het menu (de map- en mode-chips, de kills-/
  time-/bots-/skill-pickers, de handlers die de Solo- en Host-tweeling gelijk houden, en wat
  `set_match_choice` terugleest) zijn uit `scripts/menu.gd` verplaatst naar
  `scripts/menu_match_rows.gd`, als pure verhuizing met het menu als parameter: de state (de
  optie-arrays en `_filling_match`) blijft op het menu, want de rest van het menu en
  `check_menu_choices` lezen die. `menu.gd` 1209 -> 969 regels en houdt alle 24 namen als dunne
  wrappers, dus geen aanroep en geen check verandert. Nieuw bewijs: `tools/menu_state.sh
  <andere-checkout>` dumpt per map × mode elke waarde die de matchflow leest, de zichtbaarheid van
  de rijen, de chip-standen en de blurb, en vergelijkt twee checkouts: 41 regels byte-identiek met
  main. Geen gedragswijziging; `NET_VERSION` blijft 0.5.24.

- Menu-split (#317), tweede snede: het Multiplayer-scherm (de Host/Join-tabs, de officiële server, de
  lijst met opgeslagen en LAN-servers met hun statusregels, direct connect, recente servers) staat nu
  in `scripts/menu_servers.gd`, en de eenmalige tutorial-kaart ("NEW HERE?", #429) in
  `scripts/menu_tutorial_offer.gd`. Pure verhuizing met het menu als parameter; de state blijft op het
  menu en elke naam die een ander script of een check aanroept blijft een dunne wrapper. `menu.gd`
  1050 -> 675 regels. Bewijs: `tools/menu_state.sh` byte-identiek met main, de suite en de replay.

- Main-split (#317): `scripts/main.gd` 1250 -> 637 regels. Het netwerkdeel (versie-handshake, join
  en leave met de IP-begrenzing en `TEST_PUBLIC_IP`, de UPnP-poorten van #425) staat in
  `scripts/main_net.gd` (`MainNet`), het spawndeel (pawns maken en spiegelen via `apply_pawns`,
  team- en FFA-spawnpunten, `PLAYER_SCENE`, `FFA_RECENT_SPAWN`, de botvulling) in
  `scripts/main_spawn.gd` (`MainSpawn`) en het sessiedeel (solo, Trials, tutorial, hosten, joinen,
  terug naar het menu, `_reset_match_state`) in `scripts/main_sessions.gd` (`MainSessions`). Het zijn
  statische functies met Main als parameter; alle staat, `MatchState`, `_ready`, de matchklok en de
  RPC `sync_pawns` blijven op Main. Main houdt een dunne wrapper voor elke naam die een signaal,
  `call_deferred`, de spawner, `Game.spawn_picker` of een check gebruikt. Trials en tutorial delen nu
  `MainSessions.start_solo_course` (hun begin was regel voor regel gelijk). Eén bewuste fix: bij een
  versieverschil verbreken beide kanten 0,3 s na het versiepakket, en won de client die race dan kreeg
  de speler "Server left." zonder versievenster. `_on_server_disconnected` vangt dat nu op met
  `_version_mismatch` (twee-processentest tegen een 0.6.3-server: 4 van 4 het venster, was 1 van 3).
  Verder geen gedragswijziging; `NET_VERSION` blijft ongewijzigd.

- Trials op alle maps en een dagelijkse uitdaging (#426, #325 offline deel): Foundry, Rooftops, Quay
  en Skyline hebben elk drie lijnen in `data/trials/<map>.json`, met een eigen `fall_y` per map die
  boven de `kill_y` van die map moet liggen (Skyline 3.0, de rest -3). Trials start op de map die in
  het menu gekozen is (`Trials.course_map`, Townhouses als die map geen lijnen heeft); N na de laatste
  lijn gaat door naar de volgende map in menuvolgorde (`Trials.next_map`, signaal
  `TrialsRun.map_requested`). De dagelijkse uitdaging is één map+lijn per kalenderdag:
  `Trials.daily_pick(date)` loopt met stap 7 over alle paren, dus 15 dagen dekken alle 15 lijnen en
  dezelfde map komt nooit twee dagen achter elkaar. De beste tijd van vandaag staat los van het
  lijnrecord in `user://trials.cfg`, sectie `trials_daily`. Op het homescherm staat een DAILY TRIAL-kaart
  (`scripts/menu_daily_card.gd`) onder de NEW HERE-kaart, met focus-buren naar Tutorial en NEW HERE.
  `tools/check_trials_maps` controleert per map elke checkpoint (vloer onder de hint met dezelfde ray
  als `TrialsRun`, een pawn past, boven `fall_y`) en dat opeenvolgende checkpoints over het navmesh
  bereikbaar zijn. Solo, geen protocolwijziging. Online ranglijsten wachten op #425.

- Style-trial (#325, laatste slice): 30 s zoveel mogelijk style op de gekozen map (`scripts/style_trial.gd`,
  HUD `scripts/hud/style_trial_hud.gd`, START op de DAILY TRIAL-kaart, `--style-trial [--map id]`). De
  doelen zijn gewone bot-pawns zonder brein (`_bot_brain = null`): ze staan stil, schieten niet en hebben
  dezelfde hitboxen, trucs en punten als in een match. Hun plekken zijn de checkpoints van de Trials-lijnen
  van die map (`Trials.style_spots`, al gecontroleerd door `check_trials_maps`); een geraakt doel krijgt via
  `_spawn_xform` een nieuwe plek, nooit binnen 8 m van de speler. Doelen krijgen geen spawn-bescherming (`_spawn_protect = 0`, ook na
  respawn): anders zijn ze 1,8 s onraakbaar en tellen de eerste treffers niet. Alleen terwijl de klok loopt staat
  `Game._round_active` aan, want `ComboLedger.move` bouwt anders niets op; de trial zet het bij het einde
  en in `_exit_tree` weer uit, zodat een gewone Trials-run daarna geen combo's maakt. Een open combo bij
  nul telt niet, vallen kost de combo. Het record per map staat in `user://trials.cfg`, sectie
  `trials_style`. De HUD-matchklok is in Trials verborgen. Check: `tools/check_style_trial` (bewaart en
  herstelt de echte trials.cfg).

- Killcam-clips (#427): de save-toets (`save_clip`, standaard K, herbindbaar) bewaart de final killcam
  tijdens de replay en tot `Killcam.SAVE_AFTER` (15 s) erna; een tweede druk schrijft niets nieuws. Een clip
  is de slice die de killcam speelde (frames, events, meta, t_kill, info) plus map, modus, build en een
  `VERSION`, als één `store_var` zonder objecten in `user://clips/<datum-tijd>.gsclip` (~200 KB). Lezen
  (`KillcamClips.read`) geeft altijd een `error`: "" of old / map / broken; een clip van een andere VERSION
  wordt geweigerd, niet verkeerd afgespeeld. Verhoog `KillcamClips.VERSION` als de vorm van een snapshot of
  event zo verandert dat de afspeler een oude clip niet meer leest (velden achteraan toevoegen is géén breuk).
  Menu → kaart rechts → CAREER · OPEN → CLIPS (`scripts/clips_view.gd`; Back gaat terug naar Career): PLAY laadt de map van de clip en speelt hem met
  `Killcam.play_clip` (geen pawns, geen matchklok: `Main.clip_view`; Esc of het einde gaat terug naar Clips),
  VIDEO start een tweede proces van de game met `--write-movie <clip>.avi --fixed-fps 30 -- --play-clip
  <clip>` (Movie Maker zit ook in de release-templates) en zet die met ffmpeg om naar mp4 als ffmpeg op het
  PATH staat; anders blijft de AVI. In Movie Maker-modus past de game zijn venster niet aan
  (`GameSettings.apply_window`), anders wisselt de framemaat. De video is 1600×900 (de venster-override);
  op een scherm kleiner dan dat knipt de window manager het venster en vallen de balken half uit beeld
  (gezien op Xvfb 1280×800, op 1920×1080 klopt het). De toetshint bovenin is leeg in een export. DELETE vraagt één keer SURE?. Check:
  `tools/check_killcam_clips` (schrijft in `user://clips_check`, raakt echte clips niet).

- Career (#428): lokale stats en uitdagingen in `user://career.json` (`shared/career_stats.gd`, pure functies
  op een Dictionary met `VERSION`; een andere versie of een kapot bestand geeft een lege stand, geen crash).
  `CareerTracker` (een node in `main.gd`) telt uit bestaande signalen, zonder protocolwijziging: `kill_feed`
  (eigen kill of death, de tricks uit de tags via `CareerStats.trick_ids_from_label`), `trick_scored`
  (eigen style) en `combo_changed` "landed". Kills op bots staan apart (`b`) naast spelers (`p`) maar tellen
  mee voor uitdagingen, want offline speel je tegen bots. Niet geteld: Trials, de dedicated server en
  headless runs (de checks vervuilen zo geen echte stats; een check zet `CareerTracker.record_headless`).
  Schrijft hooguit elke 3 s en bij het einde van een ronde. Een voltooide uitdaging geeft één HUD-melding.
  Menu → kaart rechts → CAREER · OPEN: tabs STATS / CHALLENGES / CLIPS (`scripts/career_view.gd`); alle 12
  uitdagingen passen zonder scrollen, want een controller kan in die lijst niet scrollen. Een nieuwe uitdaging
  is één regel in `CareerStats.CHALLENGES` (kind trick / weapon / kills / combo / style). Check:
  `tools/check_career` (schrijft in `user://career_check.json`).

- Controller (#430): `shared/pad_input.gd` (`PadInput`). Pad-bindingen staan naast de toetsen in dezelfde
  acties (`PadInput.DEFAULTS`, Xbox-namen): LS lopen, RS kijken, A springen, B crouch/slide, X reload (tik)
  en plant/defuse (vasthouden), Y wapen wisselen en in de killcam clip bewaren, L3 sprint, R3 melee, LB
  grapple, RB granaat, LT richten, RT vuren, d-pad ↑/↓ streak kiezen, → streak gebruiken, ← mes, Back
  scorebord en in Trials herstart, Start pauze. A en B doen ook `ui_accept` / `ui_cancel` (Godot geeft die
  geen pad-knop). Toetsen herbinden laat de pad-knop staan (`PadInput.erase_keys`), en omgekeerd; een
  pad-binding wordt bewaard als `pad_<actie>` in de keys-sectie. Settings → Controls: een bind-knop toont
  "toets  ·  pad", neemt een toets of een pad-knop/trigger aan (Start annuleert), plus "Stick look".
  L3 is een latch: sprint blijft aan tot de stick los is (dive en wallrun zonder L3 in te houden). De
  linkerstick is ook `ui_up`/`ui_down`; de HUD negeert stick-events voor de streak-keuze. Prompts in HUD en
  tutorial gaan via `Game.prompt_text`: de pad-knop zodra de laatste invoer van een pad kwam. Check:
  `tools/check_pad` (stuurt echte joypad-events door `Input.parse_input_event`; bewaart en herstelt
  settings.cfg). `check_hud_layout` test ook 1280×800 (Steam Deck).

- Spawn-split (#317): het starten en terugvinden van de RC-XD (de server-`launch` met het drop-punt
  via raycasts, de client-`spawn_visual`, de `for_owner`/`by_id`/`authority_by_id`-opzoekingen, de
  aborts en `release_view`) is uit `scripts/rc_xd.gd` verplaatst naar `scripts/rc_xd_spawn.gd`, als
  pure verhuizing: `rc_xd.gd` houdt dezelfde statics als dunne wrappers, dus geen enkele aanroep
  verandert. `rc_xd.gd` 619 -> 519, ruim onder de grens. Nieuw bewijs: `tools/check_rcxd_pose.sh`
  schrijft per fysicatik de pose van de auto, het lijf en de bestuurderscamera weg en vergelijkt twee
  checkouts; die csv is byte-identiek met main én met 3735bc8 (vóór de camera- en blast-splits), dus
  ook die twee verhuizingen zijn zichtbaar onveranderd. `check_rcxd_pose` draait mee in `run_checks`
  en faalt als de camera niet meebeweegt. `NET_VERSION` blijft 0.5.24.

- View-split (#317): de camera van de RC-XD (op een pivot die de muis volgt terwijl de auto eronder
  draait) en de rij-HUD zijn uit `scripts/rc_xd.gd` verplaatst naar `scripts/rc_xd_view.gd`, als pure
  verhuizing: `_add_camera`/`_aim_camera`/`_drop_camera`/`_show_hud` zijn dunne wrappers en de
  cameranodes blijven op de auto, want `cut_view` en `release_view` ruimen ze daar op. `rc_xd.gd`
  659 -> 634. Geen gedragswijziging; `check_rcxd` en de replay dragen het bewijs. `NET_VERSION`
  blijft 0.5.24.

- Blast-split (#317): de detonatie van de RC-XD (de schadekegel over de radius, de zichtlijn per
  pawn zodat een muur een muur blijft, en de stuiter naar `Knockback`) is uit `scripts/rc_xd.gd`
  verplaatst naar `scripts/rc_xd_blast.gd`, als pure verhuizing met de auto als parameter;
  `rc_xd.gd` houdt `_blast`/`_blast_reaches` als dunne wrappers en `BLAST_RADIUS`/`BLAST_DAMAGE` als
  aliassen, want `grenade.gd` leest de radius. `rc_xd.gd` 634 -> 619. Geen gedragswijziging;
  `check_rcxd` OK en de rij-csv is byte-identiek met main. `NET_VERSION` blijft 0.5.24.

- Body-split (#317): het lijf van de RC-XD (het GLB op de hitbox geschaald, de dakbalk die de teams
  uit elkaar houdt, en de animatie die de auto laat hellen, rollen en na een landing laten stuiteren)
  is uit `scripts/rc_xd.gd` verplaatst naar `scripts/rc_xd_body.gd`, als pure verhuizing: de vier
  methodes staan daar met de auto als parameter en `rc_xd.gd` houdt `_build_body`/`_mesh_bounds`/
  `_add_team_mark`/`_animate_body` als dunne wrappers. De animatiestate blijft op de auto, want de
  rijstap schrijft erin. `rc_xd.gd` 739 -> 659, onder de grens. Geen gedragswijziging; `check_rcxd`
  en de replay dragen het bewijs. `NET_VERSION` blijft 0.5.24.

- Drive-split (#317): het rijden van de RC-XD (gas en sturen naar de wens, grijs, de wandkalf, de
  hellingsstok en de invoer) is uit `scripts/rc_xd.gd` verplaatst naar `scripts/rc_xd_drive.gd`, als
  pure verhuizing: de vier methodes staan daar met de auto als parameter, `rc_xd.gd` houdt de
  getallen als aliassen naar `RcXdDrive` en `_step`/`_bump`/`_keep_slope_speed`/`_read_controls` als
  dunne wrappers, zodat de tiks onveranderd blijven. `rc_xd.gd` 889 -> 739. Geen gedragswijziging;
  `check_rcxd` en de replay dragen het bewijs. `NET_VERSION` blijft 0.5.24.

- Eén claim, één correctie (#141): een geweigerde claim kost precies één correctie, ook als de client
  daarna twee seconden doorloopt. `tools/check_net_claim.gd` bewijst het met drie fasen (stilstand kost
  niets, één 40 m-sprong kost één glijdende correctie, twee sprongen binnen een seconde geven een knip)
  en `tools/net_claim.sh` vergelijkt wat de client zag met de correctieregels in server.log. Die regels
  zijn begrensd zoals #460 dat voor loadouts deed: `shared/correction_log.gd` logt de eerste correctie
  van een peer direct en daarna hooguit één samenvatting per 30 s (`count=K max_dist=..m window=30s`),
  met de rest bij leave. De teller telt alles - 200 claims in 10 s kosten 2 regels
  (`tools/check_correction_log.gd`) - zodat een valsspeler niet 4 regels per seconde per peer schrijft.
  Zonder de vaste vergelijking was een tweede correctie tijdens de glide onzichtbaar en sloeg elke
  zachte correctie alsnog om in een knip. `NET_VERSION` blijft 0.5.24.

- Motor-split (#317): de motorklink van de RC-XD (één loop per auto, toonhoogte en volume volgen
  snelheid en gas) is uit `scripts/rc_xd.gd` verplaatst naar `scripts/rc_xd_motor.gd`, als pure
  verhuizing: de state (de speler en de afgevlakte pitch/dB) staat daar, `rc_xd.gd` houdt de
  constanten als aliassen en `_add_motor`/`_stop_motor`/`_tick_motor` als dunne wrappers, zodat de
  levensloop van de auto onveranderd blijft. Geen gedragswijziging; `check_rcxd` en de replay dragen
  het bewijs. `NET_VERSION` blijft 0.5.24.

- Testvenster geklemd (#457): `GSP_IP_LIMIT_TEST_WINDOW` kan het telvenster alleen ruimer maken.
  `NetGuard.window_from` klemt de waarde op `WINDOW_S`, dus een leeg, ongeldig of kleiner getal laat de
  limiet op 60 s staan; alleen de twee-processencheck zet hem hoger. `check_ip_limit` bewijst alle vijf
  gevallen (leeg, ongeldig, 0, 5, 600). Geen protocolwijziging: `NET_VERSION` blijft 0.5.24.

- Netcheck timing (#457): `tools/net_ip_limit.sh` start de clients nu per batch bijna tegelijk en
  zet op de testserver een ruimer telvenster (`GSP_IP_LIMIT_TEST_WINDOW`, alleen via het script; een
  echte server houdt `WINDOW_S`). Voorheen startten veertien Godot-processen na elkaar, wat op een
  drukke machine langer dan 60 s duurt, waardoor de pogingenlimiet nooit werd gehaald. De check raakt
  nu beide weigeringen: `gelijktijdige verbindingen` in batch 1 en `te veel pogingen` in batch 2.
  Geen protocolwijziging: `NET_VERSION` blijft 0.5.24.

- Correctie glijdt (#141): een geweigerde positieclaim levert geen harde sprong meer op. De server
  blijft de waarheid, maar de client trekt de body in `CORRECTION_GLIDE_S` (0,2 s) naar de servercopy
  en de bewegingstik loopt door vanaf waar hij landt, dus een correctie bevriest de pawn niet. Een
  tweede correctie binnen `CORRECTION_SNAP_MS` (1 s) is wél een harde knip, zodat een client die
  onmogelijke posities blijft claimen direct terugspringt; die herhaalregel valt op de ontvangende
  machine en een aangepaste client kan hem negeren — de servercopy blijft de waarheid voor treffers,
  dus daar wint niemand iets mee. `tools/check_position_correction.gd` bewijst glijden, knip,
  hervenster, dode pawn en het exact landen op de copy; `tools/net_claim.sh` bewijst met twee
  processen dat stilstand nooit gecorrigeerd wordt en een 40 m-sprong twee keer geweigerd wordt.
  Geen protocolwijziging: `NET_VERSION` blijft 0.5.24.

- Bot-determinisme (#404): `tools/bot_parity.sh` is nu echt byte-identiek run-to-run. Twee oorzaken
  gevonden en weg: (1) `Game._match_rng` is een eigen generator en een verse
  `RandomNumberGenerator` krijgt een willekeurige seed, dus zonder `Game.set_rng_seed` verschilden
  bot-schoten per run — de probe seedt hem nu; (2) bots trokken uit de globale generator, die ook
  presentatie gebruikt (geweerpitch, camerashake, deeltjes, voetstappen) en waarvan het aantal
  trekkingen per run verschilt, waardoor elke latere gameplay-trekking verschoof. Alle gameplay-trekkingen
  in `bot_aim`, `bot_brain`, `bot_nav` en `bot_grenade` komen nu uit `BotBrain.rng` (per peer-id
  geseed). `tools/check_bot_rng.gd` faalt op een nieuwe globale `randf()` in een bot-script. De
  replay-baselines zijn één keer opnieuw gezet: de verdeling van de trekkingen is gelijk, de reeks is
  anders, dus de traces van vóór deze wijziging verschillen per definitie. Geen protocolwijziging:
  `NET_VERSION` blijft 0.5.24.

- Sway-split (#317): de viewmodel-sway (de veer die de gun achter de muis laat lopen en laat dippen bij
  een landing) is uit `scripts/weapon.gd` verplaatst naar `scripts/weapon_sway.gd`, als pure
  verhuizing: de state en de twee methodes staan daar, `weapon.gd` houdt de constanten als aliassen
  naar `WeaponSway` en `_tick_sway`/`_integrate_sway` als dunne wrappers, zodat de aanroepers en
  `check_sway` dezelfde namen houden. `VIEW_SWAY_K` is weg: die mapping staat nu één keer, in
  `WeaponSway.VIEW_K`. Geen gedragswijziging; `check_sway`, `check_weapon_kits` en de replay dragen
  het bewijs. `NET_VERSION` blijft 0.5.24.

- Weapon-split (#317): de reload-rig (de losse delen van een reload — magazijn, huls, LMG-feed-deksel —
  en de poses die ze aansturen) is uit `scripts/weapon.gd` verplaatst naar
  `scripts/weapon_reload_rig.gd`, als pure verhuizing: de functielichamen zijn de oude
  Weapon-methodes met de wapen-node als parameter, en `weapon.gd` houdt alleen dunne wrappers met de
  namen die de checks al gebruiken. Geen gedragswijziging; `check_weapon_kits` en de replay dragen het
  bewijs. `NET_VERSION` blijft 0.5.24.

- Weapon-split (#317), laatste snede: `scripts/weapon.gd` 1222 → 710 regels. Verhuisd, telkens met de
  wapen-node als parameter en de state op het wapen: het schotbeeld en de hit-confirm
  (`scripts/weapon_fx.gd`: vuurgeluid, FX-stralen, tracers, vonken, de #207-ladder), melee en mes-worp
  (`scripts/weapon_moves.gd`), de slots en de munitie per gun (`scripts/weapon_slots.gd`) en het model,
  ADS en het munitiepaneel (`scripts/weapon_view.gd`). `weapon.gd` houdt het schieten, de reload-timer
  en dunne wrappers voor elke naam die een ander script of een check gebruikt. Geen gedragswijziging;
  de suite en de replay dragen het bewijs. `NET_VERSION` blijft ongemoeid.

- RPC-validatie (#457 stap 3): elke `@rpc("any_peer")` in `shared/game.gd` controleert nu eerst zijn
  argumenten via `shared/rpc_guard.gd` — één module, geen tweede systeem naast de bestaande
  `_claim_backed`- en eigendomschecks in Combat/Throwables/Streaks/Lobby. Nieuw: NaN/INF in origin,
  richting en stuurwaarden wordt geweigerd (NaN glipte door elke clamp en elke vergelijking), een
  wapennaam en een killstreak-lijst krijgen een lengteplafond, `request_reload` weigert een index
  buiten de armory, en de RPC's die naar alle clients worden doorgegeven (chat, naam, team, streak,
  Defuse-hold) hebben een tokenbucket per peer: een flooder krijgt geen antwoord in plaats van een
  broadcast. `tools/check_rpc_validation.gd` bewijst per RPC normale argumenten tegenover een absurde
  waarde, test de teller met een eigen klok, en leest `game.gd` als tekst zodat een nieuwe
  any_peer-RPC zonder guard de check laat falen. Geen protocolwijziging: `NET_VERSION` blijft 0.5.24.
- IP-limiet (#457 stap 2): de dedicated server begrenst verbindingen per **publiek** adres —
  maximaal `NetGuard.MAX_PER_IP` (4) gelijktijdig en hooguit `MAX_ATTEMPTS` (12) pogingen per
  `WINDOW_S` (60 s), waarna het adres `COOLDOWN_S` (120 s) geweigerd blijft. LAN (10/8, 172.16/12,
  192.168/16), loopback, link-local en de Tailscale-range (100.64/10) worden nooit begrensd: vrienden
  in één huis of een groep in de loods achter één router moeten samen kunnen spelen. De boekhouding
  zit in `shared/net_guard.gd` (join legt het adres per peer vast, leave trekt alleen af voor een
  geaccepteerde join, zodat een geweigerde peer geen slot vrijmaakt) en `scripts/main.gd` roept die
  aan bij `peer_connected`/`peer_disconnected`; een weigering is een `reject`-regel in `server.log`.
  `tools/check_ip_limit.gd` bewijst de teller en het venster zonder netwerk, `tools/net_ip_limit.sh`
  doet hetzelfde met twee processen (clients komen binnen tot de limiet, daarna weigert de server).
  Geen protocolwijziging: `NET_VERSION` blijft 0.5.24.

- #161 Defuse: plant or defuse one bomb, rounds without respawn, first to `Defuse.ROUNDS_TO_WIN` (6)
  rounds, sides swap after 5. `shared/defuse.gd` (static on Game, like CTF) runs the rounds inside one
  Game round: `_round_active` stays on for the whole match, so the final killcam, the board and the
  intermission run once, at the end (`Defuse.end_round` calls `_end_round_team` on the deciding
  round). Phases FREEZE (3 s, `set_round_frozen`) → LIVE (90 s, the clock stops at the plant) → POST
  (4 s) → next round (`next_round` aborts RC/LOS/Overdrive, clears streaks and respawns everyone);
  `MatchFlow.end_freeze` calls `Defuse.go_live` for every round, the match's first included. The bomb
  goes to a human attacker if there is one (they take turns), else a bot; it drops where its carrier
  last stood on a floor and any attacker picks it up by touch. Interact (default X, rebindable, the
  new `interact` action) held on a site plants in `PLANT_TIME` 3 s; held at the bomb a defender
  defuses in `DEFUSE_TIME` 5 s; moving `HOLD_DRIFT` 0.8 m or (defuse) any damage starts it over. The
  fuse (35 s) is checked before the defuse, so a defuse that ends on the tick it blows is too late; the
  blast (lethal to `LETHAL_RADIUS` 14 m, nothing past `BLAST_RADIUS` 22 m, through walls) kills with
  the kill source `bomb`. A round ends on a wipe-out (all attackers dead only counts before the plant;
  a team that had nobody at the start is never wiped out, so a solo match can practise the plant), the
  blast, the defuse, or the clock before a plant. A death waits for the next round
  (`Defuse.blocks_respawn`), a joiner sits the round out (`on_join`), and a dead player watches a living
  teammate over the shoulder (`DefuseSpectate`, fire/jump for the next). Attackers always start in
  `team_spawns` side 0 (+Z) and defenders in side 1 (-Z) (`Defuse.spawn_side` / `spawn_xform`, used by
  main.gd), so the sites (`Maps.bomb_sites`, A and B) sit on the -Z half, A west where the attackers'
  flank surf comes down, B east: Quay A in the west side lane (-41, 0, -26), B at the east end of the
  dock head (17, 0, -24.5); Foundry A in the west lane by the shed (-28, 0, -24), B at the hall's
  north-east corner (14, 0, -15).
  Placed for fairness (site pass after #161): `tools/defuse_site_metrics.gd` measures a site (walk
  times from both yards at sprint, plant area, spawn sight, blast clearance, entrance arcs, cover) and
  holds the bounds, and `tools/check_defuse_sites` holds the maps to them: the defenders first by
  2..6 s on each site and by the same margin on A and B (1 s), the attackers' walk to A and to B
  within 1.5 s, a rotation of 3.5..9 s, plant areas within 80%, no spawn seeing a site's centre.
  The old sites failed it (Quay head start 2.3 s vs 4.3 s, Foundry's both seen from the defenders'
  spawn). Manual tools: `tools/probe_defuse_sites` (any point, a grid, a scored search of the -Z half)
  and `tools/shot_defuse_sites` (top-down picture with both sides' routes, xvfb). HUD: the CTF
  three-line block under the clock (`DefuseStatus`), the progress shard and the round banner
  (`DefuseHud`), the fuse as a red clock, sites and bomb on the minimap; world: `DefuseProps` (site
  rings, letters, the crystal charge with a beep that speeds up). Bots (`BotDefuse.goal` and `BotDefuse.tick`):
  the carrier takes the bomb to the round's target site and the others walk with it, defenders spread
  over the sites and all go for a planted bomb; a nearly done plant/defuse is finished under fire.
  Wire: `sync_defuse` (state, `Defuse.PACK_KEYS`), `sync_defuse_event`, `request_defuse_hold`;
  `NET_VERSION` 0.5.24. The round-end card (#324) covers the whole match: it only resets on the
  match's own freeze (`Defuse.between_rounds`). Checks: `tools/check_defuse` (every rule by hand),
  `check_defuse_bots` (bots plant within the round clock and the defenders go for the bomb),
  `check_defuse_sites`, and `tools/net_defuse.sh` (two processes, not in `run_checks`: a client plants
  through `request_defuse_hold` and sees the blast and the next round).
- Townhouses v3 (v0.6.6): `scripts/kadeblok_detail.gd` dresses the flat quay blocks and the canal
  banks as Amsterdam facades, plus the alley as rear facades with
  small windows, plain doors and drainpipes. Both draw three MultiMeshes only (stone with
  `shaders/brick_paint.gdshader`, trim, glass), so a row costs about +9 draw calls; stone and gables
  share one material with a per-instance colour. Relief stays inside 10 cm, and the walls of the surf
  roofs get nothing. The east canal-house row of v0.6.6 (`townhouses_row.gd`) is gone again: its
  houses stood under the east surf roof (RoofSurf_O, x 11-14.4) and their colliders rose 3-6 m
  through the upper half of the ramp (playtest), and moving it back would cut the wallrun route at
  x 15.1. `check_townhouses` now fails on anything solid sticking out of a surf roof. Shots in
  `gevechtspel2-art/townhouses-v3*`.
- #365 sender time on every pose: a remote pose now carries the time its sender stamped it with, so the
  buffer (see #361 below) orders and spaces poses by the sender's clock instead of by when they arrived.
  Bots: a seventh entry in `sync_bot_poses` (`LagComp.now_ms()`). Humans: the ALWAYS-replicated
  `net_sent_ms` next to `net_pos` in `$Sync`; the stamp's setter pushes the pair at once (the
  synchronizer sets net_pos first), because waiting for the next tick kept only the last pose of a
  burst. The client maps the sender's clock onto its own with the *average* `arrival - sent` of ~2 s of
  poses (`OFFSET_AVG_POSES`; the fastest pose ever seen put most poses 200+ ms late on a jittery link
  and froze the pawn), inserts a late pose on its own time, and drops one older than newest -
  `STALE_KEEP_MS`. The delay that sizes the buffer follows how late a pose is against its own stamp
  plus the stamp gap before it (`_note_late`; arrival gaps only without stamps), rises at
  `DELAY_UP_MS_S` and falls at `DELAY_DOWN_MS_S`, so the render time moves a few ms
  per frame. Extrapolation is horizontal only (`EXTRAP_MAX_MS` 80) so a jump ends on the last known
  height instead of hanging above its apex, and the stale branch holds still instead of drawing an old
  sample. The first pose of a stream (a join, after a cut) is drawn where it is, not slid over from the
  node's old spot; an unstamped `sync_pawns` roster copy never enters a stamped stream. `NET_VERSION` 0.5.21: a 0.5.20 peer neither sends nor reads the stamp. Checks:
  `tools/check_net_interp` (drawn vs. the sender's real position, bursts, a jump that must reach its
  apex, 15 s across offset drift, a 400 ms hole, out-of-order, a four-packet human burst in one frame,
  the unstamped roster copy, the first pose, no stamp from an old server)
  and `tools/check_lag_comp` (a shot stamped with the delayed world still rewinds far enough).
- #361 remote pose interpolation: remote humans ($Sync) and remote bots (sync_bot_poses) both land in
  `PawnNet`'s buffer (`push_remote_pose` / `tick_remote`) and are drawn `Game.net_delay_ms` behind the
  newest pose, which measures the gaps between arrivals and sits at 55 ms on a clean link (what the old
  glide cost) up to 150 ms on a lossy one. Lost or late poses no longer freeze a pawn; the buffer
  extrapolates for at most `EXTRAP_MAX_MS` and a per-frame limiter keeps a reordered pose from
  zig-zagging the path. A jump past the server's own travel budget (`claim_reachable_delta`) is a
  respawn or an LOS snap and is still drawn at once. Bots now interpolate like humans instead of
  snapping pose to pose. `LagComp.INTERP_MS` covers the delay and `LagComp.view_ms` subtracts it, so
  shots are rewound to what the client drew. No protocol change. Check: `tools/check_net_interp`; the
  end-to-end probe (`tools/net_jitter_probe` + `tools/netsim_proxy.py`) now reports per-frame steps and
  ignores respawn teleports.
- #358 MVP killcam: the round's best trick is chosen by combo payout first, whoever landed it; on an
  equal payout a human's kill outranks a bot's (`kbot`) and then a kill on a real player outranks one on
  a bot (#149). A bot's stray frag on the player no longer takes the killcam from the player who landed
  the biggest combo. `kbot` stays on the authority (`Tricks.is_best`, `ComboLedger.award_style`) and is
  stripped in `MatchFlow.killcam_pick`, so the replay payload on the wire is unchanged. Check:
  `tools/check_best_combo_cam` (the rule plus a bot kill on the player end to end). No protocol change.
- #356 build next to protocol: the release version is `Game.build_version()` (`shared/game.gd`), read
  from project.godot `application/config/version` - the release PR bumps it together with
  `export_presets.cfg`, and `tools/check_version_source` fails when the three drift. The info query
  (`GVQ1`) sends `"build"` next to `"v"`; the menu shows "v0.6.2 · protocol 0.5.21" top-right and the
  server's build in its list row. A join refused in the auth step now opens a dialog naming both
  protocols (and both builds when the info query knew the server's) and why that blocks a join; only
  `v` decides, so an older client keeps joining. Check: `tools/check_version_source`. No protocol change.
- #317 slice 1 (bot_brain.gd split): the movement tricks are `BotTricks` (`scripts/bot_tricks.gd`: `tick`,
  `tick_wall_trick`, `try_start_wall_trick`, `aim_into_wall`, `end_wall_trick`), the frag `BotGrenade`
  (`try_throw`, `pitches`, `throw_pitched`, `arc_clear`) and Hard's cover reload `BotCover` (`seeks_cover`,
  `should_reload`, `hold_last_round`, `tick_reload`, `pick`, `floor_ok`). Static on the brain (`b: BotBrain`)
  like Movement on the pawn: BotBrain keeps the state, the constants and every old name as a wrapper (the
  checks read both). bot_brain.gd 1550 -> 1300 lines. Parity: `tools/bot_parity.sh` (new) runs
  `tools/probe_bot_trace` (new) - a seeded 60 s TDM fight of 8 Hard bots, one line per bot per tick - on
  Quay, Foundry, Townhouses and Rooftops; this branch is byte-identical to main. It is deterministic only
  with navigation updates made synchronous (Godot threads them) and only for Hard in TDM on those maps:
  Easy/Medium hearing reads `Time.get_ticks_msec`, FFA spawns are spaced by wall-clock time, Skyline lands
  on one of two traces. It runs Godot with its own `XDG_DATA_HOME`, because the menu saves every match
  choice to `settings.cfg` (`run_checks.sh` does not isolate that yet). No behaviour or protocol change.
- #316 slice 8 (game.gd split): who fills which side is `BotRoster` (`shared/bot_roster.gd`, static and
  pure: `split_active`, `target`, `count`, `first_bot_on`, `smaller_team`, `larger_team`, `team_to_fill`,
  `bot_to_drop`). It takes `bot_split_active` / `bot_target` from Game (kept as wrappers; the numbers
  stay on Game) and the counting and choosing from main.gd, whose `_fill_bots` / `_trim_bots` now only
  ask, spawn or free, both bounded at `BOT_COUNT_MAX * 2` (the balanced fill and trim were `while`
  loops). main.gd's `_team_count`, `_human_count`, `_smaller_team`, `_larger_team`, `_bot_pawn_count`,
  `_bot_count_on`, `_first_bot_on`, `_team_short_of_bots` and `_team_over_bots` are gone. Check:
  `tools/check_bot_roster` (new, loose pawns, no match); `check_tdm_team_setup` unchanged. No behaviour
  or protocol change.
- Export deps: the muzzle flashes' `@tool` preview script lived in `tools/`, which `export_presets.cfg`
  leaves out, so the first export for v0.6.0 lost all eight flashes and the gun scenes holding them (fine in
  the editor and CI). It is `assets/vfx/play_muzzle_inspector_tool.gd` now. Check: `tools/check_export_deps`
  (no .tscn/.tres ext_resource or .gd preload into an excluded folder). No protocol change.
- Weapon kits: an artist adds or replaces a gun's art without code (`docs/art/wapens.md`, Dutch, the
  artist's side). `WeaponKit` (`scripts/weapon_kit.gd`) finds it by name: `assets/weapons/<id>/<id>.tscn`
  (or `<id>.glb`), then the flat files from before (`assets/weapons/<id>.glb|.tscn`), and the sounds in
  the folder by the start of their name (`fire*` - several are variations, picked per shot - `reload`,
  `draw`/`equip`, `dry`/`empty`; ogg/wav/mp3) over `WeaponDef.fire_sound`. `SHARED` maps the shank to the
  knife kit; `_`-folders (`_template`) are not guns. Loaded once, warmed in `Game._ready` like the old
  preload table (`Weapon.MODEL_SCENES` / `KNIFE_SCENE` are `Weapon.model_scene(id)` / `knife_scene()`).
  The scene contract is in `WeaponModel`: a non-mesh node named `Muzzle` (older `muzzle_flash`; the
  low-poly barrel-tip meshes named Muzzle are not it) is where tracers leave and everything under it is
  the flash - particles (GPU and CPU) burst per shot, meshes/sprites/lights show for `flash_time`
  (`show_flash`, also in the killcam), a light there replaces the shared muzzle light, and the flash is
  left out of the gun's size (`aabb_in_parent(..., skip)`); an optional `Sight` marker sets the ADS
  height (older `Front_Sight*` mesh); clips `fire` / `reload` / `draw` by name (library prefix or a
  `_fire` suffix, the SMG's). A reload clip is stretched to `reload_time` and replaces the code's gun
  tilt and loose mag (the hand keeps the style's curve); draw plays on a switch with the kit's draw
  sound. `WeaponKit.problems(id)` says what is wrong with a folder in the artist's words. The SMG moved
  to `smg/smg.tscn`; every other gun still uses its flat file, unchanged. Tools: `tools/weapon_lab`
  (F6 in the editor: every gun, no death, frozen clock, L rereads the files, problems on screen;
  `-- --shot DIR` renders each gun firing) and `assets/weapons/_template`. Check:
  `tools/check_weapon_kits`. No protocol change.
- #342 the frag is a crystal: `GrenadeLook` (`scripts/grenade_look.gd`) replaces the green sphere - a cut
  olive gem (`CrystalMesh.part(&"grenade")`, 0.22 m, the art guide's frag #26732E with a little emission), a
  fuse band round its belt (`grenade_seam`) and a pale cap (`grenade_pin`) that glows in the thrower's team
  colour in team modes (`set_team`; FFA keeps it pale). It tumbles along its flight and trails a thin
  streak above `TRAIL_FROM` 9 m/s, both from its own motion (sampled since it last moved, faster than
  `SNAP_SPEED` is a snap), and the band pulses from `PULSE_SLOW` to `PULSE_FAST` and turns from ice to
  `CrystalUi.DANGER` over the last `DANGER_TIME` 0.4 s of the fuse (`Grenade._age`, on every copy). One
  source: the flying grenade and the killcam's replay grenades build the same node (the killcam had its own
  sphere and now lerps them between snapshots). `LOOK_LIFT` keeps a resting frag on its point instead of in
  the floor. The boom bursts into `grenade_frag` splinters (ice, olive, fire) that end between 65% and 100%
  of the splash radius (`Grenade.spawn_shards`; the RC-XD uses its own radius) and a flat ice ring runs out
  to the radius (`spawn_shock_ring`); flash, light and sound are unchanged. Client copies get the thrower
  from the spawn RPC that already carried it (`Grenade.set_thrower`). Check: `tools/check_grenade_look`;
  `tools/shot_grenade` renders it in a studio lit like Townhouses (xvfb). No protocol change.
- #316 slice 7 (player.gd split): what a pawn carries is `PawnKit` (`scripts/pawn_kit.gd`: `weapon_ids`,
  `grenade_max`, `knife_max`, `apply_loadout`, `apply_bot_loadout`, `try_throw_grenade`, `try_throw_knife`,
  `notify_grenades`, `gun_speed_mult`, `start_lunge`, `consume_lunge`, `spread_multiplier`,
  `min_spread_multiplier`) and how it looks is `PawnBody` (`scripts/pawn_body.gd`: `set_display_name`,
  `arms_enabled`, `attach_arms`, `team_color`, `paint_body`, `update_stance`, `apply_stance`, `pose_figure`,
  `ceiling_blocked`, `play_pickup_flash`, `throw_amt`, `roll_flip`, `pose_body`, `draw_grapple`). Static
  on the pawn; `team_color`, `paint_body` and `pose_body` stay static on Player too (killcam, HUD, minimap).
  Player keeps the state, the input callbacks, the grapple press and pull, and every old name.
  player.gd ~1425 -> ~1270 lines. Checks: the suite (178), the movement trace byte-identical to main,
  `tools/net_grenade.sh` and `check_death_report -- --net` clean. No behaviour or protocol change.
- #338: the server's position corrections reach the client again. `Game.correct_position(peer_id, v)` was
  called with only the position (`PawnNet.accept_claim`, `PawnVitals.pull_out_of_void`), so every client
  dropped it ("Method expected 2 argument(s)") and a refused claim (#B1) or a remote void pull never put
  anyone back. Both pass the peer now; the signature is unchanged, so no `NET_VERSION` bump. Check:
  `tools/check_rpc_args` (new, a SceneTree script) reads every `@rpc func` and every `.rpc(` / `.rpc_id(`
  call in scripts/ and shared/ and fails on a wrong argument count (it found exactly these two of 116).
  `check_movement -- --net` flies the pawn to its test area under the claim limits (collision off on the
  way: its own floor slab is in the route) instead of teleporting, asserts a refused 40 m jump is pulled
  back, and online expects no wallrun moves along walls the server does not have (#B2's `wall_beside`);
  in that run the deliberate jump is the only claim the server refuses.
- #316 slice 6 (player.gd split): how a pawn lives on other machines is `PawnNet` (`scripts/pawn_net.gd`:
  `apply_network_pose`, `update_nametag`, `enemy_in_sight`, `receive_net_pos`, `accept_claim`,
  `claim_reachable`, `apply_snap`, `smooth_remote`, `apply_remote_visual`) and how it is set up is
  `PawnSetup` (`scripts/pawn_setup.gd`: `ready`, `tick_audio_bus`, `init_loadout`, `configure_control`,
  `dup_body_mat`, `apply_team_visual`). Static on the pawn; Player keeps the synced properties, the input
  callbacks and every old name. player.gd ~1620 -> ~1425 lines. Checks: the suite, the movement trace still
  byte-identical to main, `check_death_report -- --net` clean. `check_movement -- --net` fails "WALL TO WALL
  in the combo" on main as well: the server's `correct_position` RPC is called with one argument where it
  takes two, so no correction ever reached a client (#338, fixed since). No behaviour or protocol change here.
- #316 slice 5 (player.gd split): a pawn's life is `PawnVitals` (`scripts/pawn_vitals.gd`: `check_kill_y`,
  `pull_out_of_void`, `apply_hit`, `point_hits_head`, `apply_hurt_state`, `die`, `apply_respawn_state`) and how
  it feels and sounds while it moves is `PawnFeel` (`scripts/pawn_feel.gd`: `tick_feet`, `apply_carry_fov`,
  `tick_move_fx`, `tick_speed_fx`, `tick_speed_lines`, `tick_wind`). Both static on the pawn like `Movement`;
  Player keeps the state, the constants, the signals and every old name as a wrapper. player.gd ~1880 ->
  ~1620 lines. Checks: 19 checks on hits, deaths, pickups, killcam, speed FX and movement; the movement
  trace (`tools/probe_move_trace`) still matches main byte for byte; `check_death_report -- --net` against
  a local 8-bot server, no script errors on either side. No behaviour or protocol change.
- v0.7.0 (released): online - the master server with the online server list (#425 route 2) and the
  Trials world boards with the gold world ghost (#426), the daily world record on the home card;
  Trials on all five maps with a daily challenge (#513) and the style trial (#514); spectators (#431);
  the Dutch interface with a language choice (#432); controller support (#430), killcam clips (#427),
  local career stats and challenges (#428), the crystal body shattering on a kill (#321), bots that
  grapple (#323), own sounds plus LICENSES.txt and a credits screen (#135), the #317 splits (weapon,
  menu, main, settings) and the Settings list stopping above Back (#479). `NET_VERSION` moved from
  0.5.25 to 0.5.27: a 0.6.8 client is refused and everyone must update.
- v0.6.8 (released): the reskin - HUD corners (#483: HP, gem and grenade bottom-left, the held weapon
  big with chips bottom-right, speed meter centred), the home screen with four main choices and a
  Loadout row (#485) and the modes grouped as KILLS / STYLE / GOAL (#480), with explicit focus
  neighbours checked by real ui_* actions; style modes earn scorestreaks from style points (#494);
  design-critic fixes (#481, #482, #484, #486, #487, #488) and the NOT NOW focus fix (#498) and
  FreezeGrade null fix (#499). Server hardening (#457): RPC validation on every any_peer RPC, a
  per-IP limit with cooldown, join/leave/refusal logging; #141: `push_remote_pose` no longer moves a
  human's server copy (the position check could be bypassed on 0.6.7), corrections glide instead of
  snapping and come once per claim. Smarter bots that surf on every map (#150, #270, #404), UPnP port
  opening for hosts (#425), a calm end screen, and the #317 refactors (weapon, RC-XD, menu).
  `NET_VERSION` moved to 0.5.25: a 0.6.7 client is refused and everyone must update.
- v0.6.7 (released): Defuse (#435, #436, #441) - a new mode with a planted bomb, its own rounds and
  a bigger blast; the movement tutorial (#429, #439, #442, #443, #444) as a Trials line with one
  technique per step, real bindings in the prompt, surf ramps left and right, a short Defuse lesson
  and free roam at the end; the round card and lobby awards (#424); the Sqorchtech speed-lines
  shader (#422) with the HUD ice accent (#438); speed glow and trail on fast players (#433, #437);
  Trials line, clock and split fixes with rebindable R/N (#440); equal-cost killstreak picks that
  swap and show on the HUD, the round countdown above the crosshair, and the canal row taken out of
  the Townhouses surf roof (#442); the menu cleaned up (#447). `NET_VERSION` moved to 0.5.24: a 0.6.6
  client is refused and everyone must update.
- v0.6.6 (released): Townhouses v3 - the canal row of Amsterdam houses (#416) with its scene-node
  fix (#418), and the whole canal bank plus the alley dressed as facades in the same style (#419).
  A row is a single set of three MultiMeshes (stone, trim, glass), so it costs about +9 draw calls.
  `NET_VERSION` moved to 0.5.23: the row adds collision, so a 0.6.5 client is refused and everyone
  must update.
- v0.6.5 (released): the style-A art pass on all five maps - Townhouses (#408), Foundry (#410),
  Rooftops (#411, #412), Quay (#413) and Skyline (#414): warm low sun with a procedural sky, warm fog,
  self-generated CC0 textures per map, and a visual detail layer without colliders (windows, gables,
  pipes, fire escapes, bollards, parapet team bands) in MultiMeshes. Also the Trials ghost-size fix
  (#409) and mipmaps + anisotropic filtering on the map textures. `NET_VERSION` stays 0.5.22 - a 0.6.4
  peer still joins.
- v0.6.4 (released): Trials on Townhouses with three lines, checkpoints, a clock, best time and a
  ghost of the body only (#325) - solo, no protocol change; the wallrun light edge on the wall
  side (#320, #402), the HP gem with its seam (#319, #403), reliable wallrun-route loading (#311, #360,
  #400) and bot hearing in simulation time (#354, #401), and the Townhouses art pass: textures at a
  coarser scale, windows on free-facing facades, roof trims and quay lamps (#322, #405). `NET_VERSION`
  stays 0.5.22 - a 0.6.3 peer still joins.
- v0.6.3 (released): killstreak choice, up to three from a list in a tile grid (#387, #389, #395), LOS 2.0
  with chain, magnetism, coconut and one dash (#384, #392), Overdrive on the 7-kill step (#388, #393),
  ADS and grapple in the killcam (#381, #398), per-group loudness and per-weapon far layers (#370, #385,
  #386), Hard shank bots no longer idle (#390, #391), bot_brain and killcam split (#317). `NET_VERSION`
  0.5.22 - a 0.6.2 peer is refused.
- v0.6.2 (released): ADS per gun in the data (`WeaponDef.ads_mode`: rifle, pistol, revolver and slug get
  iron sights, shotgun and shank state NONE) with the sight point on the eye line (#362, #376), aiming tightens
  the spread of rifle, pistol, revolver and slug (#378), and the SMG looks through its sight instead of into
  its own stock (#377, #379). `NET_VERSION` stays 0.5.21 - nothing new on the wire; a 0.6.2 client aiming on
  a 0.6.1 host is clamped to that host's spread floor, nothing is refused.
- v0.6.1 (released): poses carry the sender's clock and interpolate over a jitter buffer (#361, #363, #365,
  #367), a bot's dive is closed again and its pose carries the slide (#371, #372), the shank picks its target
  before the lunge and hits along the whole step (#373, #374), the MVP killcam goes to the biggest combo
  (#358), plus the net stats HUD (#366), the killcam split (#317, #368) and the replay run (#250, #369).
  `NET_VERSION` 0.5.21 - the pose stamp and the slide in a bot's pose are new on the wire, so a 0.6.0 peer is
  refused.
- v0.6.0 (released): weapon kits and real gun models with fire clips and muzzle VFX (#344, #347, #348),
  the crystal frag (#342), the G2 boot splash and icon (#346), muzzle flashes that survive the export (#350), position corrections that arrive (#338) and
  the hud/game/player splits (#315, #316 slices 1-7). `NET_VERSION` stays 0.5.20 - nothing new on the wire.
- v0.5.20 (released): the grapple (#302), Foundry v2 as a foundry (#307), Townhouses v2 as a canal street
  (#309), the Shank class (#306), the crouch as a squat (#301), bots taking and running wallrun routes on
  every map (#299, #300) and "Reload" as the menu song (#308). Rooftops went out and came back unchanged
  (#304, #305). `NET_VERSION` 0.5.20 - the rope is synced, two maps have new collision and the shank is a
  new weapon id, so a 0.5.19 peer is refused.
- v0.5.19 (released): the UI crystal restyle (#292 theme, #293 HUD skin, #295 speed meter, #296 layout of
  menu, pause, settings and kill feed; `docs/ui-crystal/HANDOFF.md`, only the HP gem is left) and a saved
  resolution that survives a second, smaller monitor (#297). `NET_VERSION` stays 0.5.16 - nothing goes over
  the wire.
- v0.5.18 (released): bots have characters (#267 - aggressive, holder, flanker and chaos as `data/bots/*.tres`
  behind `BotStyle`, assigned per bot slot, so difficulty sets how sharp a bot is and the character how it
  fights), they find and run wallrun walls themselves (#278, raycast only, `trick` chance per difficulty) and
  they follow route hints generated from the map (#270 slice 1: `BotRoutes` + `data/bot_routes/*.json`,
  validated once at load). Bot state is one `State` enum with a separate `Route` axis (#268, no behaviour
  change), the pawn roster is built once per tick and each bot caches LOS for 6 ticks (#272). `NET_VERSION`
  stays 0.5.16 - bots are server pawns, so only the server has to update.
- v0.5.17 (released): bots only know what they notice (#266, #274) - below Hard a bot knows an enemy it
  saw, was shot by or heard (`omni`/`memory`/`hear` per profile), hunts the last known spot and patrols
  when it knows nobody, while Hard keeps the old omniscience. A reload of another player plays the gun
  they hold (#252 follow-up). No behaviour change from the further splits of game.gd, player.gd and
  hud.gd, and three headless checks that only passed on their retry are deterministic. `NET_VERSION`
  stays 0.5.16 - nothing new goes over the wire, so only the server has to update.

- v0.5.16 (released): a landing roll cannot be cut by a jump (#249), the carry is steered and hands over at
  sprint instead of stopping you (#251), every gun has its own reload style in first person and everyone
  else sees it (#252), and the final killcam is cut around the play with a VHS fast-forward and a landed
  sting (#258). `NET_VERSION` 0.5.16 - a 0.5.15 peer is refused.

- v0.5.15 (released): pickup pads on all five maps (same three types). `NET_VERSION` 0.5.15 - a 0.5.14 client knows no pads outside Townhouses.

- v0.5.14 (released): map pickups on Townhouses (#144) — Extra Messen, Schildplaat, Herstelkern, server-authoritative with a late-joiner state sync and vitals sync for remote pawns; armour absorbs damage before HP. `NET_VERSION` 0.5.14.

- v0.5.13 (released): character facelift (limbs, crouch, reload animation), knife-throw and roll visible to every client and in the killcam, hit-confirm layers + combo ladder + UI limiter, perf-overlay vsync/GPU hint, renderer choice, Skyline spawn sightlines. `NET_VERSION` 0.5.13 (Skyline collision changed).

- v0.5.12 (released): perf overlay modes + a renderer setting (Settings > HUD / Graphics; the renderer choice relaunches once with `--rendering-method`), and a movement pass on the other three maps — Rooftops skybridges, Foundry roof wallrun walls, Townhouses plaza alleys. `NET_VERSION` 0.5.12 (their collision changed).

- v0.5.2 (released): B1 crystal bodies and poses, crouch pose, CTF HUD fix, Gun Game, CTF, balance pass, and the stance (crouch + `move_fx`) of bots synced to clients.
- v0.5.11 (released): HUD layout pass, map/mode chips + rebuilt dropdown theme, bots per team (listen host), Skyline rebuilt (bigger roofs, spine, wallrun alley, wider surf street, catch ledges). `NET_VERSION` 0.5.11 — Skyline's collision changed, so 0.5.10 peers are refused.


Older entries are in `docs/ARCHIVE-recent-work.md`. The release lines below and `CHANGELOG.md` carry
the player-facing side.

## Release

1. Branch `chore/release-X.Y.Z` from `main`, bump `config/version` in `project.godot` and the three
   export paths plus `application/file_version` / `application/product_version` in
   `export_presets.cfg`. Add the `AGENTS.md` line and the Dutch `CHANGELOG.md` entry, and say in both
   whether `NET_VERSION` moved and whether a client of the previous version is refused.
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
