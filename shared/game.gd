class_name GameState
extends Node
## Autoload `Game`. Shared weapon stats, server-authoritative hits, scores, and LAN RPCs.
## Clients never decide damage, deaths, or bot actions.
##
## Game is the shared state and the network layer: every @rpc lives here, on the same node path on every
## machine, so the protocol (NET_VERSION) never depends on how the logic is organised. Most functions
## below are thin entry points that forward to a static helper (#106):
##   shared/combat.gd        damage, shot resolution, kills, deaths, respawns, regen, tracers
##   shared/match_rules.gd   modes, score limits, win checks, round clock, per-round reset
##   shared/match_flow.gd    round start/freeze/end, intermission, late join, roster, pings, LINE strips
##   shared/match_audio.gd   menu music, round sting, tension music
##   shared/tricks.gd        trickshot detection and history
##   shared/combo_ledger.gd  combos and style awarding
##   shared/streaks.gd       UAV / RC-XD scorestreaks and the radar
##   shared/throwables.gd    frag grenades and throwing knives
##   shared/lobby.gd         names, participants, lobby roster, join notices, chat
##   shared/game_settings.gd settings file, window, resolution, render, server list, menu choices
##   shared/bot_profiles.gd  bot difficulty table and parsing
##   shared/keybinds.gd      key and mouse bindings
## A helper takes the autoload as its first argument (`game: GameState`) and never declares RPCs.

signal hit_confirmed(killed: bool, headshot: bool, kind: int) # kind: HitSounds.BODY / PLATE / MELEE
signal local_player_ready(player: Player)
signal score_changed(peer_id: int, score: int, name: String)
signal round_ended(winner_peer_id: int, winner_name: String, scores: Dictionary)
## `tricks`: "" or the trickshot label for the feed tag ("360 NOSCOPE + AIRSHOT").
signal kill_feed(killer_name: String, victim_name: String, weapon_id: StringName, killer_team: int, victim_team: int, tricks: String)
## Every machine: a kill was a trickshot. `tricks` is Style.pack form; `total` the killer's style this round.
## #84: this machine's own combo changed. state: "build", "landed", "bailed".
signal combo_changed(points: int, multiplier: float, time_left: float, label: String, state: String, banked: int)
signal trick_scored(killer_peer_id: int, tricks: String, points: int, multiplier: float, total: int)
signal presence(player_name: String, joined: bool, team: int)
signal chat_message(player_name: String, team: int, text: String)
signal lobby_changed
signal match_starting
signal round_freeze_changed(frozen: bool)
signal intermission_started
## Fired when the saved profile name changes, so the menu fields stay in sync.
signal local_name_changed(n: String)
signal hud_settings_changed # crosshair, minimap, killfeed, colourblind palette

const DEFAULT_PORT := 7777
const SHOT_MASK := 1 | 2 | 4 # world | players | leftover dummy layer
const WIN_KILLS := 25
const TEAM_SIZE := 5 # shipped 5v5 size; live fill uses bot_count (default 9 bots + you)
const TEAM_A := 0
const TEAM_B := 1
const TEAM_NAMES := ["BLUE", "ORANGE"]
## #588: the winning "team" of a round that ended level. Only in team modes: in FFA -1 is a bot's peer id.
const TEAM_DRAW := -1
## Match modes. Team ids stay in FFA (bot fill/balancing), but nobody is a teammate: use is_enemy().
const MODE_TDM := 0
const MODE_FFA := 1
const MODE_STYLE_TDM := 2 # #82: same teams as TDM, but the team with the most style points wins
const MODE_STYLE_FFA := 3 # #82: FFA where the player with the most style points wins
const MODE_GUN_GAME := 4 # #148: FFA weapon ladder, see shared/gun_game.gd
const MODE_CTF := 5 # #160: Capture the Flag (teams), see shared/ctf.gd; only on maps with flag bases
const MODE_DEFUSE := 6 # #161: plant or defuse one bomb, rounds without respawn, see shared/defuse.gd; only on maps with bomb sites
const MODE_LAST := MODE_DEFUSE
const MODE_IDS := ["tdm", "ffa", "style-tdm", "style-ffa", "gungame", "ctf", "defuse"]
const MODE_NAMES := ["Team Deathmatch", "Free For All", "Style Team Deathmatch", "Style Free For All", "Gun Game", "Capture the Flag", "Defuse"]
## Menu chips: the same modes, short enough to read side by side. The tooltip carries the full name.
const MODE_SHORT_NAMES := ["TDM", "FFA", "Style TDM", "Style FFA", "Gun Game", "CTF", "Defuse"]
const MODE_HINTS := [
	"Team Deathmatch: first team to the kill limit wins.",
	"Free For All: first player to the kill limit wins.",
	"Style Team Deathmatch: most style wins. Style earns streaks too.",
	"Style Free For All: most style wins. Style earns streaks too.",
	"Gun Game: every kill gives the next gun. A knife kill sets them back.",
	"Capture the Flag: bring the enemy flag to your own base.",
	"Defuse: plant the bomb or stop it. One life per round.",
]
## Style modes reuse kill_limit as a style RATE: STYLE_UNIT points per minute of round time, so the limit
## grows with the round (FFA default 25 → 2500/min → 25 000 in 10 min). Measured: one landed combo is
## ~1 000–6 000 (moves 30–120 each, up to ×6), bots alone make ~300–500/min; the old flat 2 000/3 000 ended
## a match on the first big combo.
const STYLE_UNIT := 100
const STYLE_TDM_LIMIT := 40 # 4 000 style per minute for a team
const STYLE_FFA_LIMIT := 25 # 2 500 style per minute for one player
const FFA_WIN_KILLS := 20
const KILLS_MIN := 5
const KILLS_MAX := 50
const TIME_MIN_MINUTES := 1
const TIME_MAX_MINUTES := 20
const BOT_COUNT_DEFAULT := 9
const BOT_COUNT_MAX := 16
## Split default: 9 bots over two teams, the player's side one shorter (5v5 with you on Blue).
const BOT_ALLIES_DEFAULT := 4
const BOT_ENEMIES_DEFAULT := 5
const MOUSE_SENS_MIN := 0.1
const MOUSE_SENS_MAX := 4.0
const ADS_SENS_MIN := 0.1
const ADS_SENS_MAX := 1.5
const WINDOW_WINDOWED := 0
const WINDOW_BORDERLESS := 1 # DisplayServer borderless fullscreen (the monitor's own resolution)
const WINDOW_FULLSCREEN := 2 # exclusive fullscreen; the chosen resolution is the mode
const FOV_MIN := 70.0
const FOV_MAX := 110.0
const FPS_CAP_MAX := 360
## Presets the video menu offers, plus the monitor's own size when that is not in this list.
const RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(1920, 1200),
	Vector2i(2560, 1080),
	Vector2i(2560, 1440),
	Vector2i(3440, 1440),
	Vector2i(3840, 2160),
]
const ROUND_TIME := 600.0
const WARMUP_TIME := 5.0
const ROUND_END_TIME := 5.0
const INTERMISSION_TIME := 10.0
const FREEZE_TIME := 3.0
const NAME_MAX := 24
## Checked in the ENet auth step (main.gd). Bump with each release that changes RPCs or sync,
## when a new map id ships, and when map collision changes: each machine moves on its own mesh.
## Old clients get a clear "version mismatch" instead of a silent wrong map.
## 0.3.4 is the Quay rework (side lanes, offices, gantry, roof screens, new spawns).
## 0.3.6: RC-XD physics. rc_drive's yaw is now the aim, sync_rc_pose carries velocity, and the
## driver's prediction must match the server's handling. Blast knockback adds sync_knockback and
## sync_rc_kick. 0.3.5 and older cannot join.
## 0.3.7: the 3-kill streak is a 25 s UAV on the minimap, not the old 4 s radar.
## 0.3.6 and older cannot join.
const NET_VERSION := "0.5.30" # 0.5.30: notify_hit says what the shot landed on (body, armour, melee), for the hit sound (#628); a 0.5.29 peer has one argument fewer on that RPC and is refused. 0.5.29: four more killstreaks (#617-#620). The new charge bits, sync_shield (a pawn can carry 90 armour), sync_blackout and sync_meteor / sync_meteor_strike / sync_meteor_end / meteor_strike and sync_gravity_spawn / sync_gravity_land / sync_gravity_end: a 0.5.28 peer would clamp the shield to 40 and keep its minimap through a Blackout, so it is refused. 0.5.28: a team round that ends level is a draw (#588) - sync_round_end carries TEAM_DRAW (-1) instead of a team; a 0.5.27 peer reads that as team 0 and shows a blue WINNING TEAM card, so it is refused. 0.5.27: spectators (#431) - the auth step may carry "|spectate" after the version, and Main/Spectate adds request_follow, start_watching and watched_combo; a 0.5.26 peer knows none of them and is refused. 0.5.26: broadcast_hurt carries a headshot flag on a kill (#321: the crystal body breaks head first on every screen); a 0.5.25 peer has one argument fewer on that RPC and is refused. 0.5.25: style modes earn streaks from style points (#494), so sync_streak carries style progress there instead of kills; a 0.5.24 peer would draw the wrong counter. 0.5.24: Defuse (#161) - a new mode id (6) on sync_match_config, and sync_defuse / sync_defuse_event / request_defuse_hold for the rounds and the bomb; a 0.5.23 peer would get a mode it cannot show or play and is refused. 0.5.23: Townhouses v3 adds a row of canal houses along the east quay with collision (a bullet must hit what you see), so a 0.5.22 peer - client-authoritative movement - would walk through new walls and is refused. 0.5.22: a player picks up to three killstreaks (#387). The client sends its pick to the server (request_streak_choice) and the server echoes what it accepted (sync_streak_choice); the charges stay one bit per streak id, so an unchanged pick earns and fires exactly as before. A 0.5.21 peer sends no pick and would keep the old three whatever the server was told, so it is refused. 0.5.22 also carries LOS 2.0 (#384): los_input gains a flags byte (crouch held, one dash per LOS), and the bash, the chain, the timer and the coconut are decided by the server, so a 0.5.21 peer that only knows the old one-bash LOS is refused. 0.5.22 also carries Overdrive (#388): a new streak id and charge bit, and sync_overdrive / sync_overdrive_end, so a 0.5.21 peer would never see the glow and the enemy could not see the buff coming. 0.5.22 also carries the shooter's aim: Player replicates ads_amt (0..1, cosmetic) so another screen can show a human aiming and the killcam can replay it; a peer without the field simply shows hips. 0.5.21: every remote pose carries its sender's clock (#365) - bot poses as a seventh entry (server ms) and a human's as the ALWAYS-replicated net_sent_ms next to net_pos, because interpolating on arrival times made a burst look like poses a few ms apart and hung a pawn in the air. A 0.5.20 peer neither sends nor reads that stamp: refused. 0.5.21 also carries a bot's slide in its pose (crouch, move_fx, sliding) so another screen can tell a slide from a crouch walk (#371). 0.5.20: Townhouses v2 (new collision everywhere), the shank (#145: a new weapon id and LOADOUT index on the wire, and a shank loadout the server accepts), Foundry v2 (new collision everywhere) and the grapple (shared/grapple.gd) - Player syncs grappling / grapple_at and move_fx gains MOVE_GRAPPLE, so a 0.5.19 peer would draw no rope and could not be judged for GRAPPLE KILL: refused. 0.5.16: reloads are synced (#252) - sync_reload / request_reload carry a reload's start and duration on the cosmetic channel, so a 0.5.15 peer shows no reload on anyone else and is refused. 0.5.15: pads now exist on all five maps, so a 0.5.14 client knows none of them but Townhouses and cannot play four maps correctly - refused. 0.5.14: map pickups (#144) add sync_pickup_taken/sync_pickup_state and an armour field on broadcast_hurt, so a 0.5.13 peer is refused. 0.5.13: Skyline's spawn baffles and tower sign moved (#212), so a 0.5.12 client collides against different walls and is refused. 0.5.12: Rooftops, Foundry and Townhouses geometry changed (skybridges, roof wallrun walls, plaza alleys) - a 0.5.11 client collides against different walls, so 0.5.11 peers are refused. 0.5.11: new Skyline geometry (bigger roofs, spine, surf entry, wallrun alley) - a 0.5.10 client collides against different roofs, so 0.5.10 peers are refused. 0.5.10: the reliable RPCs are split over ENet channels (1 gameplay, 2 cosmetic, 0 state) so one lost packet for the HUD no longer holds back a shot; a 0.5.7 peer must be refused. 0.5.8: LOS polish (los_recall; Style.LOS_LONG for a snap from 25 m+, checked in check_los); a 0.5.7 peer must be refused. 0.5.7: LOS pays off (a bash from the hands is lethal and a hit snaps the body to the hands: sync_los_end carries the snap position); a 0.5.6 peer must be refused. 0.5.6: LOS, the hands scorestreak (sync_los_spawn, sync_los_pose, sync_los_end, los_input, los_melee); a 0.5.5 peer must be refused. 0.5.5: the server checks the position a client claims and corrects it (#B1); a 0.5.4 peer must be refused. 0.5.3: physical UAV drone (sync_uav_spawn/end); 0.5.2: playtest balance: damage falloff (#147), MVP killcam without bots (#149), style killstreak factor (#151); pose sync unreliable at 30 Hz (high-ping desync); shot view time + server clock stamp (#105, lag compensation); combo "frozen" state (#89) + RCXD trick (#87): a 0.4.1 peer must be refused
const REGEN_SYNC := 0.25 # seconds between sync_regen batches
## Server-side shot checks. Lenient on purpose: LAN jitter must never eat a legit shot.
const FIRE_RATE_SLACK := 1.15 # shot credit refills 15% faster than the gun fires
const FIRE_ORIGIN_TOLERANCE := 4.0 # metres between the client's eye and our copy of it
const SPREAD_MAX := Player.SPREAD_SLIDE # slide spread; clients cannot ask for more (or less than standing)
const WEAPON_DEFS := {
	&"rifle": preload("res://data/weapons/rifle.tres"),
	&"pistol": preload("res://data/weapons/pistol.tres"),
	&"shotgun": preload("res://data/weapons/shotgun.tres"),
	&"sniper": preload("res://data/weapons/sniper.tres"),
	&"smg": preload("res://data/weapons/smg.tres"),
	&"revolver": preload("res://data/weapons/revolver.tres"),
	&"lmg": preload("res://data/weapons/lmg.tres"),
	&"slug": preload("res://data/weapons/slug.tres"),
	&"shank": preload("res://data/weapons/shank.tres"),
}


## #250: one seeded generator for a replay. `rng_seed` 0 = normal play (randomised); the replay tool sets
## a seed, then the same match can be played again and diffed against a baseline in tools/replay_baseline.
## It lives on Game so gameplay code has one place to ask, instead of a fresh RandomNumberGenerator per
## call. Visual-only randomness (screen effects, tape noise) may keep its own generator: it never reaches
## the simulation, so it cannot break a replay.
var rng_seed := 0
var _match_rng := RandomNumberGenerator.new()


## The match-wide generator. Unseeded play gets a randomised one, so nothing changes for players.
func rng() -> RandomNumberGenerator:
	return _match_rng


func set_rng_seed(s: int) -> void:
	rng_seed = s
	if s != 0:
		_match_rng.seed = s
	else:
		_match_rng.randomize()


## The release (build) version of this binary, next to the protocol: NET_VERSION only moves when an
## older peer can no longer play, the build moves on every release (#356). One source:
## project.godot `application/config/version`, which the release PR bumps together with
## `export_presets.cfg`; `tools/check_version_source` fails when the three drift apart.
## Empty when the setting is missing (a bare script run without a project).
static func build_version() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	return v.trim_prefix("v")

var is_offline := true
var is_dedicated := false
var chat_open := false # T-chat: blocks move/look/fire until Enter/Esc
signal pause_open_changed(on: bool)
var pause_open := false: # the pause menu or the class picker is over the match
	set(on):
		var was := pause_open
		pause_open = on
		if on != was:
			pause_open_changed.emit(on)
var in_lobby := false
var round_frozen := false # look OK, no walk/shoot; bots idle
var killcam_active := false # final killcam: no walk/look/shoot/damage; bots idle (Killcam.sync_lock)
var rc_view := false # this machine is looking out of an RC-XD; the pawn stays put and cannot shoot
var los_view := false # this machine is looking through LOS hands; the body keeps its line and cannot shoot
## Test only (--test-los, #384): the server hands every human the LOS charge at spawn. It exists so a
## two-process check can reach the chain without grinding seven kills; the menu never sets it.
var trials := false # #325: Trials loopt solo, zonder matchklok of bots
var test_los := false
## Test only (--test-overdrive, #388): the same, for Overdrive.
var test_overdrive := false
## Test only (--test-streak <id>[,<id>], #617): the same, for the streaks with these catalog ids.
var test_streaks: PackedStringArray = []
var final_kill: Dictionary = {} # match authority: last real kill of this round, replayed by the killcam
var flags: Array = [] # #160 CTF: [blue, orange] Objective dicts (authority decides, all mirror)
var ctf_caps: Array = [0, 0] # #160 CTF: captures per team this round
var defuse: Dictionary = {} # #161 Defuse: the round, the bomb and the round wins (Defuse decides, all mirror)
var gun_level: Dictionary = {} # #148 Gun Game: peer_id → 0-based ladder step (authority decides, all mirror)
var best_trick: Dictionary = {} # match authority: this round's highest-scoring trickshot (same keys + tags/pts/trick_id)
var _lag_history: Dictionary = {} # server: LagComp samples per player instance id
var _shot_rewind: Array = [] # server, while a client shot resolves: LagComp.offsets_for
var _server_clock_offset := 0 # client: server ms minus local ms at the last sync_pings (LagComp.view_ms)
## #361: how far behind the newest pose remote pawns are drawn (ms). PawnNet measures the gaps between
## arriving poses in the sender's clock and raises it on a lossy link; on a LAN it stays at
## PawnNet.DELAY_MIN_MS. It rises quickly and falls slowly (#365), so the render time never jumps.
var net_delay_ms := 55
var _net_delay_f := 55.0 # float accumulator behind net_delay_ms (the ramp needs sub-ms steps)
var _net_delay_step_ms := 0 # last frame the ramp moved, so many pawns do not multiply the rate
var _net_pose_stamped := false # client: poses carry sender stamps, so the peak is lateness, not arrival gaps (#365)
var _net_pose_peak_ms := 0.0 # client: decaying peak of the gap between pose stamps, drives net_delay_ms
var _shot_ctx: Dictionary = {} # match authority, while a shot resolves: {shooter, origin, scoped}
var _style_chain: Dictionary = {} # peer_id -> [trick kills in a row, time of the last one]
var _line_cd: Dictionary = {} # peer_id -> {strip name: seconds left}. Points only; the shove is local.
var _line_chain: Dictionary = {} # peer_id -> [last strip name, seconds left in the carry window]
var _line_pos: Dictionary = {} # peer_id -> last physics position (speed is the delta, not _obs_speed)
var _line_ms: Dictionary = {} # peer_id -> ticks_msec of that position: the start of the speed window
var _bursts: Dictionary = {} # peer_id -> {seq, t, victims}: the rifle burst (held trigger) in progress
var _shotgun_kill_t: Dictionary = {} # peer_id -> time of their last shotgun kill (DOUBLE)
var _hs_streak: Dictionary = {} # peer_id -> rifle headshot kills in a row (HEADSHOT STREAK)
var _mags: Dictionary = {} # peer_id -> {weapon_id: {seq, shots, kills}}: the magazine in use (HOSE, SIX SHOOTER)
var _knife_visuals: Dictionary = {} # net_id -> client copy of a flying knife
var _trick_seq := 0
var killcam: Killcam
var melee: Melee
var impacts: ImpactMarks
var hit_chips: HitChips # #528: crystal chips where a local ray hits a pawn
var near_miss: NearMiss # #528 point 6: whizz when a round passes this machine's own head
var loadouts: Loadouts
var radar_left := 0.0 # this machine: own team's radar time left (enemy markers on)
var radar_team := -1 # team whose radar is running here; its enemies get markers
var radar_peer := 0 # FFA: who activated the radar running here (only that machine gets markers)
var blackouts: Dictionary = {} # #618, every machine: owner peer -> {team, left}
var mode := MODE_TDM # server-owned; clients get it with sync_match_config
var map_id: StringName = Maps.DEFAULT
var map_kill_y := -INF # scene metadata kill_y if set, else Maps.kill_y; pawns under it die (player.gd)
var mouse_sens := 1.0 # multiplier on Player.MOUSE_SENS (settings)
var ads_sens := 0.45 # extra multiplier while aiming down sights / scoped
var pad_rumble := true # #594: the pad shakes on a landing, a wall jump and the grapple
var pad_sens := 1.0 # #430: multiplier on PadInput.LOOK_SPEED (right-stick look)
var language := 0 # #432: Language.NAMES index (0 = system language)
var last_map: StringName = Maps.DEFAULT # menu's last pick (settings.cfg [match])
var last_mode := MODE_TDM
var last_kills := WIN_KILLS
var last_time_min := 10
var last_bots := BOT_COUNT_DEFAULT
## Menu: bots on your own side and bots on the other side (team modes). -1 = not chosen (FFA).
var last_bot_allies := BOT_ALLIES_DEFAULT
var last_bot_enemies := BOT_ENEMIES_DEFAULT
## #90 bot difficulty: the table is shared/bot_profiles.gd (one source); these names stay for callers.
const BOT_EASY := BotProfiles.EASY
const BOT_MEDIUM := BotProfiles.MEDIUM
const BOT_HARD := BotProfiles.HARD
const BOT_DIFFICULTY_IDS := BotProfiles.IDS
const BOT_DIFFICULTY_NAMES := BotProfiles.NAMES
const BOT_PROFILES := BotProfiles.PROFILES
var bot_difficulty := BOT_MEDIUM
var last_bot_difficulty := BOT_MEDIUM


func bot_profile() -> Dictionary:
	return BotProfiles.profile(bot_difficulty)


## "easy" / "e" / "0" → BOT_EASY ... Unknown → -1.
static func parse_bot_difficulty(raw: String) -> int:
	return BotProfiles.parse(raw)
var kill_limit := WIN_KILLS # this match: TDM team total, FFA personal
var round_time := ROUND_TIME # this match, seconds
var bot_count := BOT_COUNT_DEFAULT # this match: how many bot pawns to keep (FFA: the only number)
var bot_allies := -1 # team modes: bots on bot_team_base's side (-1 = fill by bot_count, balanced)
var bot_enemies := -1 # team modes: bots on the other side
var bot_team_base := TEAM_A # whose side "allies" are: the team the match owner starts on
## main.gd: Callable(Player) -> Transform3D. Every respawn asks it (FFA: spot farthest from enemies).
var spawn_picker: Callable
## main.gd: Callable(map_id, mode) -> void. Clients load the server's map before their pawn spawns.
var match_config_handler: Callable
var lobby: Dictionary = {} # peer_id → {name, team}
var master_vol := 1.0
var sfx_vol := 1.0
## Enemy shots, steps, slides, landings, reloads (#59). Routed through SFX, so Effects scales it too.
## Above 1.0 is a boost: the default makes enemies a bit louder than before.
const ENEMIES_VOL_DEFAULT := 1.4
const ENEMIES_VOL_MAX := 2.0
var enemies_vol := ENEMIES_VOL_DEFAULT
var player_name := "Player" # this launch. --name replaces it and must not be written back.
const RECENT_SERVERS_MAX := 5
var recent_servers: PackedStringArray = [] # "ip:port", newest first (settings.cfg [net] recent)
## Join tab: last server picked or joined (prefilled next time), and the saved server list
## ("label|host:port"). Default: the official EliteDesk server on its public address.
const DEFAULT_FAVORITES := ["EliteDesk|77.169.214.14:7777"]
const QUERY_PORT_OFFSET := 1 # server info answers on UDP game port + 1 (7778 for 7777)
var last_server := ""
var favorite_servers: PackedStringArray = PackedStringArray(DEFAULT_FAVORITES)
var server_query: ServerQuery
## #425 route 2: de master server (serverlijst, aanmelden). host_public: het vinkje "List online" van
## een host in het menu (settings.cfg [net] public); een dedicated server meldt zich standaard aan.
var master: MasterClient
var host_public := false
## #426: Trials-tijden naar de online ranglijst (settings.cfg [trials] online) en het token waarmee de
## master je herkent ([trials] online_id, één keer gemaakt; de master bewaart alleen een hash).
var trials_online := true
var trials_online_id := ""
var freeze_grade: FreezeGrade
## Speed lines overlay (Game.speed_fx). One instance for the whole process; the local pawn drives
## the intensity. Created in _ready like freeze_grade, hidden until someone is moving fast.
var speed_lines: SpeedLines
var hosted_port := 0 # set while this process is a server; ServerQuery answers on hosted_port + 1
var profile_name := "Player" # the name settings.cfg keeps across launches
var window_mode := WINDOW_WINDOWED
var window_size := Vector2i(1600, 900) # project.godot's window override; the first-run default
var vsync := true
var max_fps := 0 # 0 = no Engine cap. VSync, when on, still follows the monitor.
var fov := 90.0 # hip fire. Weapon ADS fov stays absolute so a scope does not scale with this.
var render_scale := 1.0 # 3D buffer only (Viewport.scaling_3d_scale). HUD stays at the window size.
var msaa := 2 # Viewport.MSAA: 0 off, 1 = 2x, 2 = 4x, 3 = 8x. Matches project.godot msaa_3d=2 (4x).
## Performance overlay in the HUD: 0 off, 1 fps, 2 fps + frame time, 3 everything (cpu, physics,
## draws, primitives, renderer, GPU). PERF_NAMES is the settings row.
const PERF_NAMES := ["Off", "FPS", "FPS + frame time", "Full"]
## Graphics > Renderer. Godot picks its renderer at startup and cannot switch it while running, so a
## change restarts this process once (see relaunch_with_renderer). Auto = whatever the build was
## exported with.
const RENDERER_NAMES := ["Auto (build default)", "Forward+", "Mobile", "Compatibility"]
const RENDERER_IDS := ["", "forward_plus", "mobile", "gl_compatibility"]
const RENDERER_MARKER := "--renderer-set" # travels in the user args of the relaunched process
var renderer_choice := 0
var perf_overlay := 0 # off until the player asks for it, also before there is a settings file (#596)

var show_fps: bool:
	get:
		return perf_overlay > 0
## #364: the network line under the perf block (Settings > HUD > Network stats). Independent of
## `perf_overlay`, so the numbers are readable with the fps overlay off; it just shares the label.
var show_net := false


## Whether the bottom-right debug label shows at all (the perf block, the network line, or both).
func perf_label_visible() -> bool:
	return show_fps or show_net


func set_show_net(on: bool) -> void:
	show_net = on
	save_settings()
	hud_settings_changed.emit()


var music_vol := 1.0
var ui_vol := 1.0
var ambience_vol := 1.0 # #546: the "Ambience" bus (map beds, point sources, one-shots)
var shadow_quality := 0 # SHADOWS_AUTO follows Graphics; then Off/Low/Medium/High
var crosshair_color := 0 # index into CROSSHAIR_COLORS
var crosshair_style := 0 # CROSSHAIR_STYLES
var crosshair_size := 1.0 # 0.5 .. 2.0
var show_minimap := true
var show_killfeed := true
var colorblind := 0 # COLORBLIND_NAMES
var reduce_shake := false
## Local speed feel: FOV kick, speed lines, landing camera dip and wind, all scaled with the
## player's own horizontal speed. Visual only, off keeps the old sprint FOV. See Player.SPEED_*.
var speed_fx := true
var _saved_keys: Dictionary = {} # action -> "k:<physical keycode>" / "m:<mouse button>" from settings.cfg
var view_sway := 2 # viewmodel sway and landing dip: 0 off, 1 reduced, 2 full (visual only)
var gfx_quality := 2 # Gfx.LOW/MEDIUM/HIGH/ULTRA: sky stays, SSAO/glow/fog/world paint scale down
var invert_y := false
var preferred_team := 0 # 0 Blue, 1 Orange — chosen in the menu
var pending_names: Dictionary = {} # peer_id → name, filled before spawn if the client RPCs first
var pending_teams: Dictionary = {} # peer_id → team, from join RPC
var net_hp: Dictionary = {} # server copy of HP, keyed by peer_id (bots included)
var _regen_dirty: Dictionary = {} # peer_id -> hp changed by regen since the last sync_regen
var _regen_sync_t := 0.0
var _hitstopping := false
var _round_music: AudioStreamPlayer
## Tension cues (Music bus): one build-up when a round goes live, one loop for the final stretch.
## Every machine decides the final stretch itself from the synced clock and scores, so all hear it.
const TENSION_TIME_LEFT := 30.0 # seconds left on the round clock
const TENSION_KILLS_LEFT := 3 # leader (FFA player / TDM team) this close to kill_limit
const TENSION_FADE := 1.2
const TENSION_START_LEN := 5.0 # round seconds after which the start build-up fades out
var menu_match := true # main.gd: the menu's background bot match stays quiet; the game boots into the menu
var _tension: AudioStreamPlayer
var _tension_final := false # final cue already started this round
var _tension_start_stream: AudioStream
var _tension_final_stream: AudioStream
var _tension_fade: Tween
## Calm loop while the home menu is up (over its silent background bot match). Fades with the menu.
const MENU_MUSIC_DB := 0.0 # "Reload" averages 7.6 dB under the old synth loop and peaks at 0 dBFS: no headroom to go above 0
const MENU_FADE := 1.5 # fade out into a match / back in on return
const MENU_FADE_IN_BOOT := 0.35 # first show of the menu: audible at once
var _menu_music: AudioStreamPlayer
var _menu_music_on := false
var _menu_fade: Tween
var _tension_live := false # last tick: a round was being played
var _grenade_seq := 0
var _grenade_visuals: Dictionary = {}
var _grenade_pred_seq := 0
var _grenade_predicted: Dictionary = {} # client seq → predicted Grenade (thrower only), until the server spawn adopts it
var _grenade_done: Dictionary = {} # net_id → true once it exploded; late unreliable poses are ignored
var _rc_seq := 0
var _rc_done: Dictionary = {} # net_id → true once the car is gone; late poses must not move a ghost
var _fire_credit: Dictionary = {} # peer_id → {weapon_id: [credit_s, last_s]}

var scores: Dictionary = {}
var team_kills := [0, 0] # own counter, so leavers and trimmed bots do not take kills with them
var pings: Dictionary = {}
var _ping_accum := 0.0
var _round_timer := 0.0
var _round_active := false
var _match_state := 0
var _state_timer := 0.0


func is_networked() -> bool:
	return not is_offline


## Round-start freeze or final killcam: nobody moves, shoots, or throws.
func play_locked() -> bool:
	return round_frozen or killcam_active


## #457 step 3: per-peer budget for the client → server RPCs that cost every other client something
## (chat and name changes are relayed to all, streak and team input trigger state). One dictionary,
## RpcGuard does the counting.
var rpc_budget: Dictionary = {} # peer -> { budget name: [tokens, last time] }
var switch_late: Dictionary = {} # #576: peer -> true while a switch over budget waits to be told (Combat)


func rpc_allowed(name: StringName, per_sec: float, burst: float) -> bool:
	return RpcGuard.allow(rpc_budget, Lobby.sender(self), name, per_sec, burst, Time.get_ticks_msec() / 1000.0)


func rpc_forget(peer: int) -> void:
	RpcGuard.forget(rpc_budget, peer)


## Every pawn still in the tree - dead ones included, exactly like `get_nodes_in_group("player")`;
## each caller filters `is_dead` itself (#272). The group lookup allocates a fresh array on every call
## and with 16 bots it ran 16+ times per physics tick, so this one is built at most once per tick and
## invalidated the moment a pawn enters or leaves the tree. Callers must not write to the array.
var _roster: Array[Player] = []
var _roster_frame := -1
var _roster_dirty := true


func players() -> Array[Player]:
	if not _roster_dirty and _roster_frame == Engine.get_physics_frames():
		return _roster
	_roster_dirty = false
	_roster_frame = Engine.get_physics_frames()
	_roster.clear()
	for n in get_tree().get_nodes_in_group("player"):
		var p := n as Player
		if p != null and not p.is_queued_for_deletion():
			_roster.append(p)
	return _roster


## A pawn joined or left: the cached roster is stale even if it was built this tick.
func invalidate_roster() -> void:
	_roster_dirty = true


## Humans are named by peer id; bots are `bot1` with peer_id -1, etc.
func player_for_peer(peer_id: int) -> Player:
	if peer_id == 0:
		return null
	for p in players():
		if p.peer_id == peer_id or str(p.name) == str(peer_id):
			return p
		# Bot ids are negative only. A human id (host = 1) must never match `bot1`.
		if peer_id < 0 and p.is_bot and str(p.name) == "bot%d" % -peer_id:
			p.peer_id = peer_id
			return p
	return null


func is_ffa(m: int = -1) -> bool:
	var mm := mode if m < 0 else m
	return mm == MODE_FFA or mm == MODE_STYLE_FFA or mm == MODE_GUN_GAME


## True when this match fills bots per team instead of balancing one total (BotRoster.split_active).
func bot_split_active() -> bool:
	return BotRoster.split_active(self)


## Bots wanted on `team` (BotRoster.target): -1 when the match does not split.
func bot_target(team: int) -> int:
	return BotRoster.target(self, team)


## #160: Capture the Flag.
func is_ctf(m: int = -1) -> bool:
	return (mode if m < 0 else m) == MODE_CTF


## #161: Defuse.
func is_defuse(m: int = -1) -> bool:
	return (mode if m < 0 else m) == MODE_DEFUSE


## Modes whose limit is fixed by the rules (menu hides the Kills row): Gun Game, CTF, Defuse.
func has_fixed_limit(m: int = -1) -> bool:
	return is_gun_game(m) or is_ctf(m) or is_defuse(m)


## #148: Gun Game (FFA weapon ladder).
func is_gun_game(m: int = -1) -> bool:
	return (mode if m < 0 else m) == MODE_GUN_GAME


## #82: style points, not kills, decide the round.
func is_style_mode(m: int = -1) -> bool:
	var mm := mode if m < 0 else m
	return mm == MODE_STYLE_TDM or mm == MODE_STYLE_FFA


## Points needed to win: kills, or style points in style modes.
static func style_limit_for(rate: int, round_sec: float) -> int:
	return rate * STYLE_UNIT * maxi(roundi(round_sec / 60.0), 1)


func score_limit() -> int:
	if is_gun_game():
		return GunGame.LADDER.size()
	if is_ctf():
		return CTF.CAPTURES_TO_WIN
	if is_defuse():
		return Defuse.ROUNDS_TO_WIN
	if is_style_mode():
		return style_limit_for(kill_limit, round_time)
	return kill_limit


## "kills" or "style" (HUD, scoreboard, menu blurbs).
func score_word() -> String:
	if is_gun_game():
		return "level"
	if is_ctf():
		return "captures"
	if is_defuse():
		return "rounds"
	return "style" if is_style_mode() else "kills"


## What score_word() reads for someone who has done nothing yet: the Gun Game board counts steps from 1.
func score_start() -> int:
	return 1 if is_gun_game() else 0


## Scoring, win checks, round clock and round reset live in MatchRules (shared/match_rules.gd).
func team_score(team_id: int) -> int:
	return MatchRules.team_score(self, team_id)


func player_score(peer_id: int) -> int:
	return MatchRules.player_score(self, peer_id)


func mode_name(m: int = -1) -> String:
	return MODE_NAMES[clampi(mode if m < 0 else m, 0, MODE_NAMES.size() - 1)]


## "TDM" for the menu chips; mode_name() stays the full name for the HUD and the lobby.
func mode_short_name(m: int = -1) -> String:
	return MODE_SHORT_NAMES[clampi(mode if m < 0 else m, 0, MODE_SHORT_NAMES.size() - 1)]


## One-line explanation for a mode chip's tooltip.
func mode_hint(m: int = -1) -> String:
	return tr(MODE_HINTS[clampi(mode if m < 0 else m, 0, MODE_HINTS.size() - 1)]) # #432


## "ffa", "FFA", "free" or "2" → MODE_FFA. Unknown → -1.
static func parse_mode(raw: String) -> int:
	var s := raw.strip_edges().to_lower()
	if s in ["style-tdm", "style_tdm", "styletdm", "style", "style-team", "3"]:
		return MODE_STYLE_TDM
	if s in ["style-ffa", "style_ffa", "styleffa", "4"]:
		return MODE_STYLE_FFA
	if s in ["ctf", "capture-the-flag", "capture_the_flag", "flag", "6"]:
		return MODE_CTF
	if s in ["defuse", "bomb", "search", "search-and-destroy", "snd", "s&d", "7"]:
		return MODE_DEFUSE
	if s in ["gungame", "gun-game", "gun_game", "gg", "5"]:
		return MODE_GUN_GAME
	if s in ["tdm", "team", "teams", "team_deathmatch", "1"]:
		return MODE_TDM
	if s in ["ffa", "free", "freeforall", "free_for_all", "dm", "2"]:
		return MODE_FFA
	return -1


func win_kills() -> int:
	return kill_limit


func default_kills_for(m: int = -1) -> int:
	return MatchRules.default_kills_for(self, m)


## Hostility for damage, bots, tags, and colours. FFA: everyone but yourself.
func is_enemy(a: Player, b: Player) -> bool:
	if a == null or b == null or a == b:
		return false
	if is_ffa():
		return true
	return a.team_id != b.team_id


## Same, by team ids and peers (kill feed, killcam ghosts, scoreboard rows).
func is_enemy_ids(team_a: int, team_b: int, peer_a: int = 0, peer_b: int = 1) -> bool:
	if is_ffa():
		return peer_a != peer_b
	return team_a != team_b


## Server → one client (join) or everyone: which map, mode, kill limit and round length this server runs.
@rpc("authority", "call_remote", "reliable", 0)
func sync_match_config(new_map: String, new_mode: int, kills: int = 0, time_sec: float = 0.0) -> void:
	if multiplayer.is_server():
		return
	set_match_config(StringName(new_map), new_mode, kills, time_sec)


## Map, mode, limits and bot split: see MatchRules.set_config. Kept as a wrapper so every call site and
## the sync_match_config RPC keep their name.
func set_match_config(new_map: StringName, new_mode: int, kills: int = -1, time_sec: float = -1.0, bots: int = -1,
		allies: int = -1, enemies: int = -1) -> void:
	MatchRules.set_config(self, new_map, new_mode, kills, time_sec, bots, allies, enemies)


## Team of this machine's own pawn, -1 when there is none (menu, dedicated server).
func local_team() -> int:
	var me := player_for_peer(multiplayer.get_unique_id())
	return me.team_id if me else -1


func hp_of(p: Player) -> float:
	return Combat.hp_of(self, p)


## Authority: damage taken per life, by attacker (#64). victim -> attacker -> [damage, hits].
var _dmg_log: Dictionary = {}


func note_damage(attacker_peer: int, victim_peer: int, amount: float) -> void:
	Combat.note_damage(self, attacker_peer, victim_peer, amount)


func send_death_report(killer_peer: int, victim_peer: int, weapon_id: StringName = &"") -> void:
	Combat.send_death_report(self, killer_peer, victim_peer, weapon_id)


@rpc("authority", "call_remote", "reliable", 2)
func sync_death_report(args: Array) -> void:
	if args.size() >= 7:
		_show_death_report(args)


func _show_death_report(a: Array) -> void:
	var hud := get_tree().get_first_node_in_group("hud") as Hud
	if hud:
		hud.show_death_report(str(a[0]), int(a[1]), int(a[3]), int(a[5]), str(a[6]).left(32))


## #572: every HP change on the authority comes through here, so a regen value that still waits for its batch
## is dropped here too. Sent later it would overwrite the hit, heal or respawn on every client.
func set_hp(p: Player, value: float) -> void:
	p.hp = value
	_regen_dirty.erase(p.peer_id)
	if is_networked() and p.peer_id != 0:
		net_hp[p.peer_id] = value


func clear_peer_hp(peer_id: int) -> void:
	Combat.clear_peer_hp(self, peer_id)


## Removes a scoreboard row on every machine. Team totals live in team_kills and stay.
func drop_score(peer_id: int) -> void:
	scores.erase(peer_id)
	if is_networked() and multiplayer.is_server():
		sync_score_removed.rpc(peer_id)


@rpc("authority", "call_remote", "reliable", 0)
func sync_score_removed(peer_id: int) -> void:
	if multiplayer.is_server():
		return
	scores.erase(peer_id)
	pings.erase(peer_id)


func clean_name(n: String, fallback: String = "Player") -> String:
	return Lobby.clean_name(self, n, fallback)


func unique_name(peer_id: int, n: String) -> String:
	return Lobby.unique_name(self, peer_id, n)


func local_resolved_name() -> String:
	return Lobby.local_resolved_name(self)


func weapon_def(weapon_id: StringName) -> WeaponDef:
	return WEAPON_DEFS.get(weapon_id) as WeaponDef


const _KILL_SOURCE_NAMES := {
	&"grenade": "Frag", &"knife": "Throwing Knife", &"melee": "Knife", &"rcxd": RCXD_DISPLAY_NAME, &"fall": "Fall",
	&"bomb": "Bomb",
}


## Name for a kill source as players see it: a gun's display_name, else grenade/knife/RC-XD/streaks.
func weapon_display_name(weapon_id: StringName) -> String:
	return Combat.weapon_display_name(self, weapon_id)


## Client → server fire. Hits resolve here; tracers/sfx go back out via broadcast_shot_fx.
## The server checks: equipped gun, fire rate, freeze, and that the shot starts near our copy of the shooter.
## `shot_seed` makes the server's pellets the same as the client's tracers.
@rpc("any_peer", "call_remote", "reliable", 1)
func request_weapon_fire(
	origin: Vector3,
	look_dir: Vector3,
	weapon_id: StringName,
	muzzle_pos: Vector3 = Vector3.ZERO,
	spread_mult: float = 1.0,
	shot_seed: int = 0,
	scoped: bool = false,
	burst: int = 0,
	mag: int = 0,
	view_ms: int = 0
) -> void:
	# #457 step 3: a NaN or INF origin/direction passed every clamp and comparison downstream, so the
	# argument check happens here, before Combat looks at the gun or the fire rate.
	if not RpcGuard.finite_args([origin, look_dir, muzzle_pos, spread_mult]):
		return
	Combat.request_fire(self, origin, look_dir, weapon_id, muzzle_pos, spread_mult, shot_seed, scoped, burst, mag, view_ms)


func origin_plausible(shooter: Player, origin: Vector3) -> bool:
	return Combat.origin_plausible(self, shooter, origin)


func _take_fire_credit(peer: int, def: WeaponDef) -> bool:
	return Combat.take_fire_credit(self, peer, def)


func next_grenade_id() -> int:
	return Throwables.next_grenade_id(self)


func throw_grenade(thrower: Player, origin: Vector3, dir: Vector3, client_seq := 0) -> void:
	Throwables.throw_grenade(self, thrower, origin, dir, client_seq)


func predict_grenade(thrower: Player, origin: Vector3, dir: Vector3) -> int:
	return Throwables.predict_grenade(self, thrower, origin, dir)


## Client throw. Server re-checks ammo, death, and freeze.
@rpc("any_peer", "call_remote", "reliable", 1)
func request_grenade(origin: Vector3, dir: Vector3, client_seq: int = 0) -> void:
	if not RpcGuard.finite_args([origin, dir]):
		return
	Throwables.request_grenade(self, origin, dir, client_seq)


@rpc("authority", "call_local", "reliable", 0)
func sync_grenade_count(peer_id: int, n: int) -> void:
	Throwables.set_grenade_count(self, peer_id, n)


## Visual copy on clients, flying on its own from the spawn velocity. Damage stays on the server grenade.
## The thrower's own predicted copy is adopted instead of spawning a second one.
@rpc("authority", "call_remote", "reliable", 1)
func sync_grenade_spawn(net_id: int, pos: Vector3, vel: Vector3, thrower_peer: int, client_seq: int) -> void:
	Throwables.on_grenade_spawn(self, net_id, pos, vel, thrower_peer, client_seq)


@rpc("authority", "call_remote", "unreliable", 1)
func sync_grenade_pose(net_id: int, pos: Vector3) -> void:
	Throwables.on_grenade_pose(self, net_id, pos)


## Drop the flying mesh, then play the same boom the server already showed.
@rpc("authority", "call_remote", "reliable", 1)
func sync_grenade_boom(pos: Vector3, net_id: int) -> void:
	Throwables.on_grenade_boom(self, pos, net_id)


func _grenade_visual(net_id: int, pos: Vector3, vel: Vector3) -> Node3D:
	return Throwables.grenade_visual(self, net_id, pos, vel)


# --- Throwing knives (grenade slot, F). Same flow as grenades: authority decides, clients get copies. ---

func throw_knife(thrower: Player, origin: Vector3, dir: Vector3) -> void:
	Throwables.throw_knife(self, thrower, origin, dir)


@rpc("any_peer", "call_remote", "reliable", 1)
func request_knife(origin: Vector3, dir: Vector3) -> void:
	if not RpcGuard.finite_args([origin, dir]):
		return
	Throwables.request_knife(self, origin, dir)


## Map pickups (#144). Authority decides, clients draw.
signal pickup_state_changed


@rpc("authority", "call_local", "reliable", 0)
func sync_pickup_taken(pickup_id: int, peer_id: int, type_id: StringName) -> void:
	Pickups.on_taken(self, pickup_id, type_id)
	var p := player_for_peer(peer_id)
	if p and p.is_local():
		p.play_pickup_flash(StringName(type_id))


@rpc("authority", "call_local", "reliable", 0)
func sync_pickup_state(pickup_id: int, ready: bool, timer: float) -> void:
	Pickups.on_state(self, pickup_id, ready, timer)


@rpc("authority", "call_local", "reliable", 0)
func sync_knife_count(peer_id: int, n: int) -> void:
	Throwables.set_knife_count(self, peer_id, n)


## Clients fly a visual copy from the release; sync_knife_done ends it where the server says.
@rpc("authority", "call_remote", "reliable", 1)
func sync_knife_spawn(net_id: int, pos: Vector3, vel: Vector3) -> void:
	Throwables.on_knife_spawn(self, net_id, pos, vel)


## `end`: ThrowingKnife.END_* (stuck in the world at `pos` for a moment, hit a body, or flew off).
@rpc("authority", "call_remote", "reliable", 0)
func sync_knife_done(net_id: int, pos: Vector3, normal: Vector3, end: int) -> void:
	Throwables.on_knife_done(self, net_id, pos, normal, end)


func knife_hit(knife: ThrowingKnife, victim: Player, point: Vector3, normal: Vector3) -> void:
	Throwables.knife_hit(self, knife, victim, point, normal)


func fire_weapon_locally(
	shooter: Player,
	origin: Vector3,
	look_dir: Vector3,
	def: WeaponDef,
	spread_mult: float = 1.0,
	shot_seed: int = 0,
	scoped: bool = false,
	burst: int = 0,
	mag: int = 0
) -> Dictionary:
	return Combat.fire_weapon_locally(self, shooter, origin, look_dir, def, spread_mult, shot_seed, scoped, burst, mag)


func _resolve_weapon_fire(
	shooter: Player,
	origin: Vector3,
	look_dir: Vector3,
	def: WeaponDef,
	spread_mult: float,
	shot_seed: int = 0,
	scoped: bool = false,
	burst: int = 0,
	mag: int = 0,
	strict_mag: bool = false
) -> Dictionary:
	return Combat.resolve_weapon_fire(self, shooter, origin, look_dir, def, spread_mult, shot_seed, scoped, burst, mag, strict_mag)


func _resolve_shot_rays(
	shooter: Player, origin: Vector3, look_dir: Vector3, def: WeaponDef, spread_mult: float, shot_seed: int
) -> Dictionary:
	return Combat.resolve_shot_rays(self, shooter, origin, look_dir, def, spread_mult, shot_seed)


func _burst_for(shooter: Player, def: WeaponDef, seq: int) -> Dictionary:
	return Combat.burst_for(self, shooter, def, seq)


func _mag_for(shooter: Player, def: WeaponDef, seq: int) -> Dictionary:
	return Combat.mag_for(self, shooter, def, seq)


## Melee: the swing is the "shot" for the movement tricks (SURF / DROP KILL).
func begin_melee_ctx(attacker: Player, origin: Vector3) -> void:
	_shot_ctx = {"shooter": attacker, "origin": origin, "scoped": false, "burst": {}}


func end_melee_ctx() -> void:
	_shot_ctx = {}


func shot_exclude(shooter: Player) -> Array[RID]:
	return Combat.shot_exclude(self, shooter)


func _merge_hit_result(best: Dictionary, result: Dictionary) -> Dictionary:
	return Combat.merge_hit_result(self, best, result)


func spread_dir(forward: Vector3, deg: float, rng: RandomNumberGenerator) -> Vector3:
	return Combat.spread_dir(self, forward, deg, rng)


func _apply_shot_hit(shooter: Player, hit: Dictionary, damage: float, def: WeaponDef) -> Dictionary:
	return Combat.apply_shot_hit(self, shooter, hit, damage, def)


@rpc("authority", "call_remote", "reliable", 1)
func notify_hit(killed: bool, headshot: bool, kind: int) -> void:
	hit_confirmed.emit(killed, headshot, kind)


@rpc("any_peer", "call_remote", "reliable", 0)
func submit_display_name(n: String, team: int = -1) -> void:
	# #457 step 3: a rename is relayed to every client, so one peer can amplify: budget it. Length and
	# characters are Lobby.clean_name's job (NAME_MAX).
	if not rpc_allowed(&"name", RpcGuard.NAME_PER_SEC, RpcGuard.NAME_BURST):
		return
	Lobby.submit_name(self, n, team)


## Also writes the scoreboard name. Spawn often happens before the client's name RPC, but on a
## dedicated server the name can also win the race: then there is no pawn yet and the row would be
## made with team 0. The pawn's team wins when it exists, then the row's, then the joiner's pick;
## register_participant corrects the team again when the pawn spawns.
@rpc("authority", "call_local", "reliable", 0)
func apply_display_name(peer_id: int, n: String) -> void:
	Lobby.apply_name(self, peer_id, n)


## `from_pos`: where the damage came from (shooter, melee attacker, grenade blast) for the
## victim's damage direction indicator. Vector3.INF when unknown.
@rpc("authority", "call_local", "reliable", 1)
func broadcast_hurt(peer_id: int, new_hp: float, killed: bool, from_pos: Vector3 = Vector3.INF, armour := -1, headshot := false) -> void:
	var p := player_for_peer(peer_id)
	if p:
		p.apply_hurt_state(new_hp, killed, from_pos, armour, headshot)


## A pickup changed the victim's vitals without damage (#144): heal, armour. No hurt feedback.
## #572: on the channel of broadcast_hurt and sync_regen, so the newest value also arrives last.
@rpc("authority", "call_local", "reliable", 1)
func sync_vitals(peer_id: int, hp_now: float, armour_now: float) -> void:
	var p := player_for_peer(peer_id)
	if p:
		p.apply_vitals(hp_now, armour_now)


func respawn_pawn(p: Player) -> void:
	Combat.respawn_pawn(self, p)


func _reroll_bot_gun(p: Player) -> void:
	Combat.reroll_bot_gun(self, p)


## #141: een respawn die aankomt voordat de pawn bestaat (join, of een tweede match-start) werd stil
## weggegooid: de client bleef op zijn oude plek staan terwijl de servercopy al verhuisd was, en de
## eerstvolgende claim werd dan een "correctie". Onthoud hem en pas hem toe zodra de pawn er is.
## #141: the round really is live. The server sends this at the same moment it prints "Round started!",
## so a check (or a client) never has to infer the round state from the freeze flag alone.
var round_started_ms := 0


@rpc("authority", "call_local", "reliable", 0)
func notify_round_started() -> void:
	round_started_ms = Time.get_ticks_msec()


var _pending_respawn: Dictionary = {}


## `xform`: the spawn point the server picked (FFA picks a new one every time).
@rpc("authority", "call_local", "reliable", 0)
func broadcast_respawn(peer_id: int, xform: Transform3D) -> void:
	var p := player_for_peer(peer_id)
	if p == null:
		_pending_respawn[peer_id] = xform
		print("[net] respawn peer=%d at %s (pawn not here yet, kept)" % [peer_id, xform.origin])
		return
	_pending_respawn.erase(peer_id)
	p._spawn_xform = xform
	p.apply_respawn_state()
	print("[net] respawn peer=%d at %s applied" % [peer_id, xform.origin])


## Een pawn die net bestaat: krijgt hij een respawn die te vroeg kwam, dan nu.
func take_pending_respawn(peer_id: int, p: Player) -> bool:
	if not _pending_respawn.has(peer_id):
		return false
	var xf: Transform3D = _pending_respawn[peer_id]
	_pending_respawn.erase(peer_id)
	p._spawn_xform = xf
	# Nog niet klaar (een joiner bouwt hem net): PawnVitals wacht zelf op _ready, want `head` bestaat pas dan (#554).
	p.apply_respawn_state()
	print("[net] respawn peer=%d at %s applied late" % [peer_id, xf.origin])
	return true


func take_pending_name(peer_id: int, fallback: String) -> String:
	return Lobby.take_pending_name(self, peer_id, fallback)


func _is_match_authority() -> bool:
	return not is_networked() or multiplayer.is_server()


func _display_name_for(peer_id: int) -> String:
	return Lobby.display_name_for(self, peer_id)


func _apply_score(peer_id: int, kills: int, n: String, team: int = 0) -> void:
	if not scores.has(peer_id):
		scores[peer_id] = {"name": n, "kills": 0, "team": team, "style": 0, "deaths": 0}
	scores[peer_id].kills = kills
	scores[peer_id].name = n
	scores[peer_id].team = team
	score_changed.emit(peer_id, kills, n)


func register_participant(peer_id: int, n: String, team: int = 0) -> void:
	Lobby.register_participant(self, peer_id, n, team)


const CHAT_MAX := 120


func send_chat(text: String) -> void:
	Lobby.send_chat(self, text)


func _local_team() -> int:
	var p := player_for_peer(multiplayer.get_unique_id() if is_networked() else 1)
	return p.team_id if p else 0


func _relay_chat(peer_id: int, text: String) -> void:
	Lobby.relay_chat(self, peer_id, text)


## Client → server. Strip/cap here again in case of a bad peer.
@rpc("any_peer", "call_remote", "reliable", 2)
func submit_chat(text: String) -> void:
	# #457 step 3: chat goes to every client on the cosmetic channel; the length is capped in
	# Lobby.submit_chat, the rate here (a flood would be a bandwidth amplifier, not just noise).
	if not rpc_allowed(&"chat", RpcGuard.CHAT_PER_SEC, RpcGuard.CHAT_BURST):
		return
	Lobby.submit_chat(self, text)


## call_local so the listen-server HUD sees the line too.
@rpc("authority", "call_local", "reliable", 2)
func broadcast_chat(n: String, team: int, text: String) -> void:
	_deliver_chat(n, team, text)


func _deliver_chat(n: String, team: int, text: String) -> void:
	Lobby.deliver_chat(self, n, team, text)


func set_lobby_member(peer_id: int, n: String, team: int) -> void:
	Lobby.set_lobby_member(self, peer_id, n, team)


func remove_lobby_member(peer_id: int) -> void:
	Lobby.remove_lobby_member(self, peer_id)


func _push_lobby() -> void:
	Lobby.push_lobby(self)


@rpc("authority", "call_remote", "reliable", 0)
func sync_lobby(data: Dictionary) -> void:
	if multiplayer.is_server():
		return
	lobby = data
	lobby_changed.emit()


@rpc("any_peer", "call_remote", "reliable", 0)
func request_lobby_team(team: int) -> void:
	if not rpc_allowed(&"team", RpcGuard.TEAM_PER_SEC, RpcGuard.TEAM_BURST):
		return
	Lobby.request_team(self, team)


@rpc("authority", "call_local", "reliable", 0)
func begin_match() -> void:
	in_lobby = false
	match_starting.emit()


func announce_presence(player_name: String, joined: bool, team: int) -> void:
	Lobby.announce_presence(self, player_name, joined, team)


@rpc("authority", "call_remote", "reliable", 0)
func sync_presence(player_name: String, joined: bool, team: int) -> void:
	if multiplayer.is_server():
		return
	presence.emit(player_name, joined, team)


func register_kill(
	killer_peer_id: int, victim_peer_id: int, weapon_id: StringName = &"rifle", headshot: bool = false
) -> void:
	Combat.register_kill(self, killer_peer_id, victim_peer_id, weapon_id, headshot)


func _register_suicide(peer_id: int, weapon_id: StringName) -> void:
	Combat.register_suicide(self, peer_id, weapon_id)


func _add_team_kill(team_id: int) -> void:
	Combat.add_team_kill(self, team_id)


@rpc("authority", "call_remote", "reliable", 0)
func sync_team_kills(blue: int, orange: int) -> void:
	team_kills = [blue, orange]


const STREAK_AT := 3 # UAV
const RCXD_AT := 5
## Player-facing name of the RC-XD streak (#146). Internal ids (rcxd, CHARGE_RCXD) stay as they are.
## The name itself lives in StreakDefs (#529: one source); this alias keeps old callers working.
const RCXD_DISPLAY_NAME := StreakDefs.RCXD_NAME
const RADAR_TIME := 25.0 # UAV: enemies on the minimap this long (BO2 is ~30 s)
const CHARGE_RADAR := 1
const CHARGE_RCXD := 2
const LOS_AT := 7 # hands detach
const CHARGE_LOS := 4
## #388: Overdrive shares the 7-kill step with LOS: a player picks one of the two, never both.
const OVERDRIVE_AT := 7
const CHARGE_OVERDRIVE := 8
const CHARGE_SHIELD := 16 # #617
const CHARGE_BLACKOUT := 32 # #618
const CHARGE_METEOR := 64 # #619
const CHARGE_GRAVITY := 128 # #620

signal flags_changed # #160: flag state or capture score changed
signal flag_event(kind: String, team: int, by_name: String, peer: int) # #160: taken / dropped / returned / captured
signal defuse_changed # #161: the Defuse state changed (any sync or authority change)
signal defuse_event(kind: String, team: int, peer: int) # #161: see sync_defuse_event
signal streak_used(peer_id: int, slot: int) # authority: a UAV (0), RC-XD (1) or LOS (2) was spent
var streak_progress: Dictionary = {} # peer -> kills this life (death clears this); style modes use style_progress
## #494: style points this life, the streak counter in a style mode. Death and the round start clear it.
var style_progress: Dictionary = {}
## #151: kills this life for the style factor, kept apart from the streak counter so the two do not
## inflate each other (a style-mode streak no longer counts kills).
var kill_progress: Dictionary = {}
var streak_charges: Dictionary = {} # peer -> bitmask of streaks earned and not yet used
var streak_earned: Dictionary = {} # peer -> bitmask already passed this life (stops a second copy)
## #387: this machine's pick, up to three streak ids sorted by kill cost. Empty until settings load.
var streak_choice: Array = []
## #387: authority only, peer -> the pick the server accepted for that peer.
var streak_choices: Dictionary = {}


func _bump_streak(killer_peer_id: int, victim_peer_id: int) -> void:
	Streaks.bump_streak(self, killer_peer_id, victim_peer_id)


## #494: style points onto the life's streak counter (style modes only).
func _bump_style(peer_id: int, points: int) -> void:
	Streaks.bump_style(self, peer_id, points)


func _push_streak(peer_id: int) -> void:
	Streaks.push_streak(self, peer_id)


@rpc("authority", "call_remote", "reliable", 0)
func sync_streak(n: int, charges: int, earned: int) -> void:
	_apply_streak_local(n, charges, earned)


func _apply_streak_local(n: int, charges: int, earned: int) -> void:
	Streaks.apply_streak_local(self, n, charges, earned)


func try_activate_streak(peer_id: int, slot: int, dir := Vector3.ZERO) -> void:
	Streaks.try_activate_streak(self, peer_id, slot, dir)


## HUD calls this. Clients cannot grant their own UAV.
func request_use_streak(slot: int) -> void:
	Streaks.request_use(self, slot)


@rpc("any_peer", "call_remote", "reliable", 1)
func request_streak(slot: int) -> void:
	if not rpc_allowed(&"streak", RpcGuard.STREAK_PER_SEC, RpcGuard.STREAK_BURST):
		return
	if multiplayer.is_server():
		var peer := Lobby.sender(self)
		# Test only (--test-los, #384): the charge is granted right here, because a round start
		# clears whatever a spawn-time grant put down.
		if test_los and peer > 0:
			streak_charges[peer] = int(streak_charges.get(peer, 0)) | CHARGE_LOS
		if test_overdrive and peer > 0:
			streak_charges[peer] = int(streak_charges.get(peer, 0)) | CHARGE_OVERDRIVE
		for id in test_streaks:
			if peer > 0:
				streak_charges[peer] = int(streak_charges.get(peer, 0)) | StreakDefs.bit(StringName(id))
		try_activate_streak(peer, slot)


## #387: a client sends its killstreak pick; the server validates it and echoes what it accepted.
## The menu and the join both call this. An invalid pick becomes the default, never a free streak.
@rpc("any_peer", "call_remote", "reliable")
func request_streak_choice(ids: Array) -> void:
	# #457 step 3: a huge list would be walked by StreakDefs.sanitize before it could be refused.
	if not RpcGuard.sane_list(ids) or not rpc_allowed(&"pick", RpcGuard.PICK_PER_SEC, RpcGuard.PICK_BURST):
		return
	if multiplayer.is_server():
		StreakSelect.server_submit(self, Lobby.sender(self), ids)


## A pick changes between rounds at most, never per shot: state order, not the gameplay channel.
@rpc("authority", "call_remote", "reliable")
func sync_streak_choice(ids: Array) -> void:
	StreakSelect.on_sync(self, ids)


func next_rc_id() -> int:
	_rc_seq += 1
	return _rc_seq


func mark_rc_done(net_id: int) -> void:
	_rc_done[net_id] = true


## Driver's aim (where the car should head; it turns toward it) and throttle. The server car is the one that explodes.
@rpc("any_peer", "call_remote", "unreliable", 1)
func rc_drive(net_id: int, yaw_in: float, throttle_in: float) -> void:
	if not RpcGuard.finite_args([yaw_in, throttle_in]):
		return
	Streaks.rc_drive(self, net_id, yaw_in, throttle_in)


@rpc("any_peer", "call_remote", "reliable", 1)
func rc_detonate(net_id: int) -> void:
	Streaks.rc_detonate(self, net_id)


## Blast push for one player, sent to the machine that simulates that pawn.
@rpc("authority", "call_remote", "reliable", 1)
func sync_knockback(peer_id: int, impulse: Vector3) -> void:
	var p := player_for_peer(peer_id)
	if p and p.is_local():
		p.add_knockback(impulse)


## Blast push for the driver's predicted RC-XD copy (the server car got it already).
@rpc("authority", "call_remote", "reliable", 1)
func sync_rc_kick(net_id: int, impulse: Vector3) -> void:
	var car := RcXd.by_id(net_id)
	if car and car.predict:
		car.add_kick(impulse)


## Visual copy on clients. The driver's copy simulates; the rest follow poses.
@rpc("authority", "call_remote", "reliable", 1)
func sync_rc_spawn(net_id: int, peer: int, team: int, pos: Vector3, yaw_in: float) -> void:
	if multiplayer.is_server() or _rc_done.has(net_id):
		return
	RcXd.spawn_visual(net_id, peer, team, pos, yaw_in)


@rpc("authority", "call_remote", "unreliable", 1)
func sync_rc_pose(net_id: int, pos: Vector3, yaw_in: float, life_in: float, vel_in: Vector3) -> void:
	Streaks.on_rc_pose(self, net_id, pos, yaw_in, life_in, vel_in)


@rpc("authority", "call_remote", "reliable", 1)
func sync_rc_end(net_id: int, pos: Vector3, exploded: bool) -> void:
	Streaks.on_rc_end(self, net_id, pos, exploded)


@rpc("authority", "call_remote", "reliable", 1)
func sync_rc_hp(net_id: int, value: float) -> void:
	Streaks.on_rc_hp(self, net_id, value)


## LOS hands. The server spawns them; everyone else builds a visual. Poses are unreliable on purpose:
## a lost packet must not stall the channel. The bash is reliable and only the server resolves it.
@rpc("authority", "call_remote", "reliable", 1)
func sync_los_spawn(peer: int, pos: Vector3, yaw_in: float, pitch_in: float) -> void:
	if multiplayer.is_server():
		return
	LosHands.spawn_remote(peer, pos, yaw_in, pitch_in)


@rpc("authority", "call_remote", "unreliable", 1)
func sync_los_pose(peer: int, pos: Vector3, vel: Vector3, yaw_in: float, pitch_in: float) -> void:
	if multiplayer.is_server():
		return
	LosHands.apply_pose(peer, pos, vel, yaw_in, pitch_in)


@rpc("authority", "call_remote", "reliable", 1)
func sync_los_end(peer: int, snap_to: Vector3 = Vector3.INF) -> void:
	if multiplayer.is_server():
		return
	LosHands.abort_for(peer, snap_to)


## Server → everyone. #384: a chain kill is a shared fact, not a server detail. Without it a joined
## client counted its own 8 s down and closed the view while the server kept going, its body never
## visibly moved, and "Ketting 2/3" only existed on the host. Reliable: losing one would desync the
## two clocks for the rest of the streak.
@rpc("authority", "call_remote", "reliable", 1)
func sync_los_chain(peer: int, kills_in: int, time_in: float, snap_to: Vector3 = Vector3.INF) -> void:
	if multiplayer.is_server():
		return
	LosHands.apply_chain(peer, kills_in, time_in, snap_to)


## Server → everyone. #388: Overdrive is running for `peer` with `seconds` left. Clients build the
## glow and the trail from this and tick their own countdown; the server's clock is the truth.
@rpc("authority", "call_remote", "reliable", 1)
func sync_overdrive(peer: int, seconds: float) -> void:
	if multiplayer.is_server():
		return
	var o := Overdrive.for_owner(peer)
	if o:
		Overdrive.sync_time(peer, seconds)
	else:
		Overdrive.spawn_remote(peer, seconds)


@rpc("authority", "call_remote", "reliable", 1)
func sync_overdrive_end(peer: int) -> void:
	if multiplayer.is_server():
		return
	Overdrive.abort_for(peer, false)


## Server → everyone (and a late joiner). #617: `peer` carries a Crystal Shield with `left` of its 50,
## `armour_now` in total. On the gameplay channel, in order with the hurt events that wear it down.
@rpc("authority", "call_remote", "reliable", 1)
func sync_shield(peer: int, left: float, armour_now: float) -> void:
	if not multiplayer.is_server():
		CrystalShield.on_sync(peer, left, armour_now)


## Server → everyone (and a late joiner, without a name). #618: a Blackout of `team` (FFA: of `peer`).
@rpc("authority", "call_remote", "reliable", 2)
func sync_blackout(team: int, peer: int, seconds: float, by_name: String) -> void:
	if not multiplayer.is_server():
		Blackout.apply(self, team, peer, seconds, by_name)


## Owner → server, every physics tick. Wish is world space and follows the look, including up.
## #384 flags: bit 0 = crouch held, bit 1 = a dash request in this tick.
@rpc("any_peer", "call_remote", "unreliable", 1)
func los_input(wish: Vector3, yaw_in: float, pitch_in: float, flags: int = 0) -> void:
	if not multiplayer.is_server():
		return
	if not RpcGuard.finite_args([wish, yaw_in, pitch_in]):
		return
	LosHands.server_input(multiplayer.get_remote_sender_id(), wish, yaw_in, pitch_in, flags & 3)


## Owner → server. The origin has to be the hands, not the body's eye (that check would reject it).
@rpc("any_peer", "call_remote", "reliable", 1)
func los_melee(origin: Vector3, dir: Vector3) -> void:
	if not multiplayer.is_server():
		return
	LosHands.server_swing(multiplayer.get_remote_sender_id(), origin, dir)


## Owner → server. Stop the hands now, without a snap (the streak key again). Reliable: a lost
## recall would leave the client standing with no hands for the rest of the window.
@rpc("any_peer", "call_remote", "reliable", 1)
func los_recall() -> void:
	if not multiplayer.is_server():
		return
	LosHands.server_recall(multiplayer.get_remote_sender_id())


## Server → everyone. #620: a Gravity Bomb of `peer` leaves the hand; every machine flies it itself.
@rpc("authority", "call_remote", "reliable", 1)
func sync_gravity_spawn(id: int, peer: int, team: int, from: Vector3, vel: Vector3) -> void:
	if not multiplayer.is_server():
		GravityBomb.begin(id, peer, team, from, vel)


## It is down at `at` and pulls for `seconds`. Also what a late joiner gets.
@rpc("authority", "call_remote", "reliable", 1)
func sync_gravity_land(id: int, peer: int, team: int, at: Vector3, seconds: float) -> void:
	if not multiplayer.is_server():
		GravityBomb.on_land(id, peer, team, at, seconds)


## `hit` false: gone without a blast.
@rpc("authority", "call_remote", "reliable", 1)
func sync_gravity_end(id: int, at: Vector3, hit: bool) -> void:
	if not multiplayer.is_server():
		GravityBomb.on_end(id, at, hit)


## Server → everyone. #619: `peer` goes up from the floor at `home` to `apex`. Every machine moves the body
## along the same line; the claims in between do not count.
@rpc("authority", "call_remote", "reliable", 1)
func sync_meteor(peer: int, home: Vector3, apex: Vector3) -> void:
	if not multiplayer.is_server():
		Meteor.begin(peer, home, apex)


@rpc("authority", "call_remote", "reliable", 1)
func sync_meteor_strike(peer: int, target: Vector3) -> void:
	if not multiplayer.is_server():
		Meteor.on_strike(peer, target)


## `hit` false: called off, no blast.
@rpc("authority", "call_remote", "reliable", 1)
func sync_meteor_end(peer: int, at: Vector3, hit: bool) -> void:
	if not multiplayer.is_server():
		Meteor.on_end(peer, at, hit)


## Rider → server: down now, along this look. The server works out where that is; without a Meteor in the
## air it means nothing.
@rpc("any_peer", "call_remote", "reliable", 1)
func meteor_strike(yaw_in: float, pitch_in: float) -> void:
	if not multiplayer.is_server():
		return
	if not RpcGuard.finite_args([yaw_in, pitch_in]):
		return
	Meteor.server_strike(multiplayer.get_remote_sender_id(), yaw_in, pitch_in)


## Same popup split as the radar: your team sees RC-XD, the other team sees ENEMY RC-XD.
func announce_rc(peer_id: int, team: int) -> void:
	Streaks.announce_rc(self, peer_id, team)


@rpc("authority", "call_remote", "reliable", 2)
func sync_rc_announce(team: int, by_name: String, by_peer: int) -> void:
	if multiplayer.is_server():
		return
	_apply_rc_announce(team, by_name, by_peer)


func _apply_rc_announce(team: int, by_name: String, by_peer: int) -> void:
	Streaks.show_rc_announce(self, team, by_name, by_peer)


func _grant_radar(peer_id: int) -> void:
	Streaks.grant_radar(self, peer_id)


@rpc("authority", "call_remote", "reliable", 2)
func sync_uav_spawn(id: int, team: int, peer: int, c: Vector3, r: float, h: float, phase: float, seconds: float) -> void:
	if multiplayer.is_server():
		return
	UavDrone.spawn(self, id, team, peer, c, r, h, phase, clampf(seconds, 0.0, RADAR_TIME), false)


## Authority: drone `d` reached 0 HP from `shooter_peer`. Kill feed, notice, early radar end everywhere.
func uav_shot_down(d: UavDrone, shooter_peer: int, shooter_team: int, weapon_id: StringName) -> void:
	Streaks.uav_shot_down(self, d, shooter_peer, shooter_team, weapon_id)


@rpc("authority", "call_remote", "reliable", 2)
func sync_uav_end(id: int, team: int, owner_peer: int, shooter_peer: int) -> void:
	if multiplayer.is_server():
		return
	_uav_end(id, team, owner_peer, shooter_peer)


func _uav_end(id: int, team: int, owner_peer: int, shooter_peer: int) -> void:
	Streaks.uav_end(self, id, team, owner_peer, shooter_peer)


@rpc("authority", "call_remote", "reliable", 2)
func sync_radar(team: int, by_name: String, seconds: float, by_peer: int) -> void:
	if multiplayer.is_server():
		return
	_apply_radar(team, by_name, clampf(seconds, 0.0, RADAR_TIME), by_peer)


func _apply_radar(team: int, by_name: String, seconds: float, by_peer: int) -> void:
	Streaks.apply_radar(self, team, by_name, seconds, by_peer)


func clear_radar() -> void:
	Streaks.clear_radar(self)


func _emit_kill_feed(
	killer_name: String, victim_name: String, weapon_id: StringName, killer_team: int, victim_team: int, tricks: String
) -> void:
	kill_feed.emit(killer_name, victim_name, weapon_id, killer_team, victim_team, tricks)


@rpc("authority", "call_remote", "reliable", 2)
func sync_kill_feed(
	killer_name: String, victim_name: String, weapon_id: String, killer_team: int, victim_team: int, tricks: String = ""
) -> void:
	if multiplayer.is_server():
		return
	kill_feed.emit(killer_name, victim_name, StringName(weapon_id), killer_team, victim_team, tricks.left(80))


# --- Trickshots / style (see Style). Match authority decides, everyone shows it. ---

## Trick detection lives in Tricks (shared/tricks.gd); these wrappers keep the old entry points.
func _detect_tricks(
	killer_peer_id: int, victim_peer_id: int, weapon_id: StringName, headshot: bool = false
) -> Array[StringName]:
	return Tricks.detect(self, killer_peer_id, victim_peer_id, weapon_id, headshot)


func _note_trick_history(killer_peer_id: int, victim_peer_id: int, weapon_id: StringName, headshot: bool) -> void:
	Tricks.note_history(_hs_streak, _shotgun_kill_t, _shot_ctx, killer_peer_id, victim_peer_id, weapon_id, headshot)


## Style awarding lives in ComboLedger (shared/combo_ledger.gd); wrapper keeps the old entry point.
func _award_style(kill_info: Dictionary, tricks_in: Array[StringName]) -> void:
	ComboLedger.award_style(self, kill_info, tricks_in)


@rpc("authority", "call_remote", "reliable", 2)
func sync_trick(
	killer_peer_id: int, victim_peer_id: int, tricks: String, points: int, multiplier: float, total: int,
	trick_id: int, is_best: bool
) -> void:
	if multiplayer.is_server():
		return
	_apply_trick(killer_peer_id, victim_peer_id, tricks, points, multiplier, total, trick_id, is_best)


## `is_best`: the round's new best trick, so every machine keeps its replay for the final killcam.
func _apply_trick(
	killer_peer_id: int, victim_peer_id: int, tricks: String, points: int, multiplier: float, total: int,
	trick_id: int, is_best: bool
) -> void:
	Tricks.apply(self, killer_peer_id, victim_peer_id, tricks, points, multiplier, total, trick_id, is_best)


## What the final killcam replays: the round's best trickshot if there was one (with the last kill as
## fallback for machines that have no replay of it), else the last kill.
func killcam_pick() -> Dictionary:
	return MatchFlow.killcam_pick(self)


func style_king() -> Dictionary:
	return MatchRules.style_king(scores)


# ---------------------------------------------------------------------------------------------
# #84 combos (match authority). Players report moves through Game.combo_move from their style track.

var _combos: Dictionary = {} # peer -> Combo state


## Combo logic lives in ComboLedger; these wrappers keep the old entry points (and RPCs stay here).
func combo_move(peer_id: int, move: StringName) -> void:
	ComboLedger.move(self, peer_id, move)


func combo_of(peer_id: int) -> Dictionary:
	return _combos.get(peer_id, {})


func _combo_end(peer_id: int, state: String, banked: int) -> void:
	ComboLedger.end(self, peer_id, state, banked)


## #160: authority runs the flags; clients only count the dropped-flag timer down for the HUD.
func _tick_ctf(delta: float) -> void:
	CTF.tick_any(self, delta)


func _tick_combos(delta: float) -> void:
	ComboLedger.tick(self, delta)


func _send_combo(peer_id: int, c: Dictionary, state: String, banked: int) -> void:
	ComboLedger.send(self, peer_id, c, state, banked)


@rpc("authority", "call_remote", "reliable", 2)
func sync_combo(args: Array) -> void:
	if args.size() >= 6:
		_apply_combo(args)


func _apply_combo(a: Array) -> void:
	combo_changed.emit(int(a[0]), float(a[1]), float(a[2]), str(a[3]).left(120), str(a[4]), int(a[5]))


func _add_death(peer_id: int) -> void:
	Combat.add_death(self, peer_id)


## #B1: the server's copy of a remote pawn is the truth. A claim it refused puts the client back on it.
@rpc("authority", "call_remote", "reliable", 1)
func correct_position(peer_id: int, v: Vector3) -> void:
	var p := player_for_peer(peer_id)
	if p != null:
		p.apply_position_correction(v)


@rpc("authority", "call_remote", "reliable", 0)
func sync_deaths(peer_id: int, deaths: int) -> void:
	if scores.has(peer_id):
		scores[peer_id].deaths = maxi(deaths, 0)


## `style` -1 keeps the row's style (only the round reset sends 0).
@rpc("authority", "call_remote", "reliable", 0)
func sync_score(peer_id: int, score: int, n: String, team: int = 0, style: int = -1) -> void:
	_apply_score(peer_id, score, n, team)
	if style >= 0 and scores.has(peer_id):
		scores[peer_id].style = style


@rpc("authority", "call_remote", "reliable", 0)
func sync_round_end(winner_peer_id: int, winner_name: String, round_scores: Dictionary) -> void:
	_round_active = false # hides the HUD clock on clients too
	clear_radar()
	round_ended.emit(winner_peer_id, winner_name, round_scores)


@rpc("authority", "call_remote", "reliable", 2)
func sync_round_time(time_left: float) -> void:
	_round_timer = round_time - time_left
	_round_active = time_left > 0.0


@rpc("authority", "call_remote", "reliable", 0)
func sync_all_scores(scores_data: Array) -> void:
	MatchFlow.apply_all_scores(self, scores_data)


func _check_win_team(team_id: int) -> void:
	MatchRules.check_win_team(self, team_id)


func _check_style_win(peer_id: int) -> void:
	MatchRules.check_style_win(self, peer_id)


func _check_win_player(peer_id: int) -> void:
	MatchRules.check_win_player(self, peer_id)


func _end_round_player(peer_id: int) -> void:
	MatchFlow.end_round_player(self, peer_id)


func _end_round_team(team_id: int) -> void:
	MatchFlow.end_round_team(self, team_id)


func notify_intermission() -> void:
	MatchFlow.notify_intermission(self)


@rpc("authority", "call_remote", "reliable", 0)
func sync_intermission() -> void:
	if multiplayer.is_server():
		return
	intermission_started.emit()


func set_round_frozen(on: bool) -> void:
	MatchFlow.apply_freeze(self, on)
	if is_networked() and multiplayer.is_server():
		sync_round_frozen.rpc(on)


@rpc("authority", "call_remote", "reliable", 0)
func sync_round_frozen(on: bool) -> void:
	if multiplayer.is_server():
		return
	if on:
		_round_active = false
	MatchFlow.apply_freeze(self, on)


func play_round_sting() -> void:
	MatchAudio.play_round_sting(self)


func stop_round_sting() -> void:
	MatchAudio.stop_round_sting(self)


func _setup_tension_music() -> void:
	MatchAudio.setup_tension_music(self)


static func _cli_is_server() -> bool:
	return OS.get_cmdline_user_args().has("--server")


func _tick_menu_music(boot := false) -> void:
	MatchAudio.tick_menu_music(self, boot)


func play_tension(final: bool) -> void:
	MatchAudio.play_tension(self, final)


func stop_tension() -> void:
	MatchAudio.stop_tension(self)


func leader_kills() -> int:
	return MatchAudio.leader_kills(self)


func _tick_tension() -> void:
	MatchAudio.tick_tension(self)


func start_round() -> void:
	MatchFlow.start_round(self)


func _clear_round_streaks() -> void:
	Streaks.clear_round_streaks(self)


func end_freeze() -> void:
	MatchFlow.end_freeze(self)


func send_match_state(peer_id: int) -> void:
	MatchFlow.send_match_state(self, peer_id)


func reset_session() -> void:
	MatchFlow.reset_session(self)


func update_round_timer(delta: float) -> bool:
	return MatchRules.update_round_timer(self, delta)


## #588: this round_ended winner is a draw. In FFA the winner is a peer id, and -1 is a bot there.
func is_draw(winner: int) -> bool:
	return winner == TEAM_DRAW and not is_ffa()


func _get_leader() -> int:
	return MatchFlow.get_leader(self)


func top_player() -> int:
	return MatchFlow.top_player(self)


func get_team_kills(team_id: int) -> int:
	return int(team_kills[clampi(team_id, TEAM_A, TEAM_B)])


func get_scores() -> Array[Dictionary]:
	return MatchFlow.get_scores(self)


func _sort_scores(a: Dictionary, b: Dictionary) -> bool:
	return MatchRules.sort_scores(self, a, b)


## Defuse (#161): the round's own clock, the fuse once the bomb is down.
func get_round_time_left() -> float:
	if is_defuse() and not defuse.is_empty():
		return maxf(float(defuse.fuse if int(defuse.bomb) == Defuse.PLANTED else defuse.time_left), 0.0)
	return maxf(round_time - _round_timer, 0.0)


func broadcast_shot_fx(from: Vector3, to: Vector3, shooter_peer_id: int) -> void:
	Combat.broadcast_shot_fx(self, from, to, shooter_peer_id)


## Skip the shooter: they already spawned tracers locally in Weapon._fire.
@rpc("authority", "call_remote", "unreliable", 2)
func sync_shot_fx(from: Vector3, to: Vector3, shooter_peer_id: int = 0) -> void:
	Combat.on_shot_fx(self, from, to, shooter_peer_id)


func _note_net_shot(from: Vector3, to: Vector3, shooter: Player) -> void:
	Combat.note_net_shot(self, from, to, shooter)


func _spawn_net_tracer(from: Vector3, to: Vector3) -> void:
	Combat.spawn_net_tracer(self, from, to)


func _sample_pings() -> void:
	MatchFlow.sample_pings(self)


@rpc("authority", "call_remote", "unreliable", 2)
## `server_ms` is the server clock when sent, for LagComp.view_ms (lag compensation, #105).
func sync_pings(data: Dictionary, server_ms: int = 0) -> void:
	if multiplayer.is_server():
		return
	pings = data
	LagComp.note_server_time(self, server_ms)


func _tick_lines(delta: float) -> void:
	MatchFlow.tick_lines(self, delta)


func _decay_line_clocks(delta: float) -> void:
	MatchFlow.decay_line_clocks(self, delta)


func award_move_trick(peer_id: int, trick: StringName) -> void:
	MatchFlow.award_move_trick(self, peer_id, trick)


func _award_line(peer_id: int, strip_name: String) -> void:
	MatchFlow.award_line(self, peer_id, strip_name)


## Listen-server: bots have MultiplayerSynchronizer off, so we push poses ourselves.
func _physics_process(delta: float) -> void:
	Pickups.tick(self, delta)
	_tick_regen(delta)
	_tick_tension()
	_tick_lines(delta)
	_tick_combos(delta)
	_tick_ctf(delta)
	Defuse.tick_any(self, delta) # #161
	if radar_left > 0.0:
		radar_left = maxf(radar_left - delta, 0.0)
	Blackout.tick(self, delta)
	if not is_networked() or not multiplayer.is_server():
		return
	LagComp.record(self)
	_ping_accum += delta
	if _ping_accum >= 0.45:
		_ping_accum = 0.0
		_sample_pings()
	MatchFlow.push_bot_poses(self)


func _tick_regen(delta: float) -> void:
	Combat.tick_regen(self, delta)


@rpc("authority", "call_remote", "reliable", 1)
func sync_regen(batch: Array) -> void:
	if not multiplayer.is_server():
		MatchFlow.apply_regen(self, batch)


@rpc("authority", "call_remote", "unreliable", 2)
func sync_bot_poses(poses: Array) -> void:
	if not multiplayer.is_server():
		MatchFlow.apply_bot_poses(self, poses)


## Local human switched guns. Everyone needs the same def: sound, viewmodel, kill feed, server checks.
## By weapon id: slot numbers differ per class.
func announce_weapon(p: Player, weapon_id: StringName) -> void:
	Combat.announce_weapon(self, p, weapon_id)


## Reliable and on the same channel as request_weapon_fire, so the server sees the switch before the shot.
## A gun outside the sender's class is refused (the server copy keeps the old one, so its shots fail too).
@rpc("any_peer", "call_remote", "reliable", 1)
func request_weapon_switch(weapon_id: String) -> void:
	# #457 step 3: an id is compared against the loadout, so rubbish is refused in Combat; the length
	# cap stops a megabyte string from becoming a StringName first.
	if not RpcGuard.sane_id(weapon_id):
		return
	Combat.request_switch(self, weapon_id)


## #160: both flags and the capture score (authority → everyone, on every change and to late joiners).
@rpc("authority", "call_remote", "reliable", 0)
func sync_flags(packed: Array, caps_a: int, caps_b: int) -> void:
	if multiplayer.is_server():
		return
	_apply_flags(packed, caps_a, caps_b)


func _apply_flags(packed: Array, caps_a: int, caps_b: int) -> void:
	CTF.apply_flags(self, packed, caps_a, caps_b)


## #160: a flag event for the HUD/killfeed: kind is taken / dropped / returned / captured.
@rpc("authority", "call_remote", "reliable", 0)
func sync_flag_event(kind: String, team: int, peer: int) -> void:
	if multiplayer.is_server():
		return
	if kind == "captured":
		CTF.credit(self, peer) # #574
	_apply_flag_event(kind, team, peer)


func _apply_flag_event(kind: String, team: int, peer: int) -> void:
	flag_event.emit(kind, team, _display_name_for(peer) if peer != 0 else "", peer)


## #161: the Defuse round, bomb and round wins (authority → everyone, on every change, once a second
## while a round runs, and to late joiners). Defuse.PACK_KEYS is the order.
@rpc("authority", "call_remote", "reliable", 0)
func sync_defuse(packed: Array) -> void:
	if multiplayer.is_server():
		return
	Defuse.apply(self, packed)


## #161: a Defuse event for the HUD and the world (carrier / picked / dropped / planted / defused /
## exploded / round / swap). `team` is the team it is about, `peer` who did it (0: nobody).
@rpc("authority", "call_remote", "reliable", 0)
func sync_defuse_event(kind: String, team: int, peer: int) -> void:
	if multiplayer.is_server():
		return
	_apply_defuse_event(kind, team, peer)


func _apply_defuse_event(kind: String, team: int, peer: int) -> void:
	defuse_event.emit(kind, team, peer)


## #161: client → server, Interact pressed (true) or let go (false). The server decides whether that
## starts a plant or a defuse; the sender is the only pawn it can be about.
@rpc("any_peer", "call_remote", "reliable", 1)
func request_defuse_hold(on: bool) -> void:
	if not multiplayer.is_server():
		return
	# #457 step 3: a hold flag is cheap, but a client can spam it; Defuse does the match checks.
	if not rpc_allowed(&"defuse", RpcGuard.STREAK_PER_SEC, RpcGuard.STREAK_BURST):
		return
	Defuse.set_hold(self, multiplayer.get_remote_sender_id(), on)


## #148: a peer's Gun Game step changed (authority → everyone).
@rpc("authority", "call_remote", "reliable", 0)
func sync_gun_level(peer_id: int, level: int) -> void:
	if multiplayer.is_server():
		return
	_apply_gun_level(peer_id, level)


## #148: mirror a step and arm the pawn with its gun (GunGame.arm decides who may).
func _apply_gun_level(peer_id: int, level: int) -> void:
	gun_level[peer_id] = level
	GunGame.arm(self, peer_id)
	if scores.has(peer_id):
		score_changed.emit(peer_id, int(scores[peer_id].kills), str(scores[peer_id].name))


@rpc("authority", "call_remote", "reliable", 1)
func sync_weapon(peer_id: int, weapon_id: String) -> void:
	Combat.on_weapon_sync(self, peer_id, weapon_id)


## #252: a reload started. The owner tells the server, the server tells everyone else, and every client
## plays the reloading gun's own style (mag / shells / cylinder / bolt) on that pawn's body. Cosmetic
## channel 2 and unreliable: it drives an animation only, so a lost one costs one body animation.
## `wire_index` is Weapon.reload_wire_index(): an ARMORY index (-1 when the gun is not in the armory),
## never a slot index. The receiver maps it back through Weapon.LOADOUT, and a human's `slots` is only
## their class's two guns.
func notify_reload(p: Player, wire_index: int, reload_time: float) -> void:
	Combat.notify_reload(self, p, wire_index, reload_time)


## Client → server. The server clamps the time so a client cannot animate a pawn reloading for an hour.
@rpc("any_peer", "call_remote", "reliable", 1)
func request_reload(wire_index: int, reload_time: float) -> void:
	# #457 step 3: the time was already clamped in Combat; a NaN slipped through clampf, and an index
	# outside the armory only needs a fallback, not a walk through the weapon table.
	if not RpcGuard.finite(reload_time) or wire_index < -1 or wire_index >= Weapon.LOADOUT.size():
		return
	if not rpc_allowed(&"reload", RpcGuard.RELOAD_PER_SEC, RpcGuard.RELOAD_BURST):
		return # everyone gets a sync_reload; losing one is only an animation
	Combat.request_reload(self, wire_index, reload_time)


@rpc("authority", "call_local", "unreliable", 2)
func sync_reload(peer_id: int, wire_index: int, reload_time: float) -> void:
	var p := player_for_peer(peer_id)
	if p == null or p.weapon == null or p.is_local():
		return
	p.weapon.play_remote_reload(wire_index, reload_time)


func live_peer_ids() -> Array:
	return MatchFlow.live_peer_ids(self)


func broadcast_roster() -> void:
	MatchFlow.broadcast_roster(self)


## Client deletes pawns the server no longer has (ghost bots after join-replace).
@rpc("authority", "call_remote", "reliable", 0)
func sync_roster(ids: Array) -> void:
	if not multiplayer.is_server():
		MatchFlow.apply_roster(self, ids)


func _ready() -> void:
	CrystalTheme.install() # before main.tscn loads the menu: the patched theme is the cached one
	WeaponKit.warm(Weapon.LOADOUT) # every gun scene and sound loaded once at boot, as the preloads were
	killcam = Killcam.new()
	killcam.name = "Killcam" # same path on every peer: its RPCs need that
	add_child(killcam)
	melee = Melee.new()
	melee.name = "Melee"
	add_child(melee)
	impacts = ImpactMarks.new()
	impacts.name = "ImpactMarks"
	add_child(impacts)
	hit_chips = HitChips.new()
	hit_chips.name = "HitChips"
	add_child(hit_chips)
	near_miss = NearMiss.new()
	near_miss.name = "NearMiss"
	add_child(near_miss)
	loadouts = Loadouts.new()
	loadouts.name = "Loadouts"
	add_child(loadouts)
	freeze_grade = FreezeGrade.new()
	freeze_grade.name = "FreezeGrade"
	add_child(freeze_grade)
	speed_lines = SpeedLines.new()
	speed_lines.name = "SpeedLines"
	add_child(speed_lines)
	server_query = ServerQuery.new()
	server_query.name = "ServerQuery"
	add_child(server_query)
	master = MasterClient.new()
	master.name = "MasterClient"
	add_child(master)
	_ensure_sfx_bus()
	load_settings()
	_bind_inputs()
	_round_music = AudioStreamPlayer.new()
	_round_music.bus = "Music"
	_round_music.stream = load("res://assets/sounds/round_start.wav")
	add_child(_round_music)
	_setup_tension_music()


func _ensure_sfx_bus() -> void:
	MatchAudio.ensure_buses()


const SHADOW_NAMES := ["Auto (Graphics)", "Off", "Low", "Medium", "High"]
const CROSSHAIR_COLOR_NAMES := ["White", "Green", "Yellow", "Cyan", "Magenta", "Red"]
const CROSSHAIR_COLORS := [
	Color(0.95, 0.95, 0.95), Color(0.3, 1.0, 0.35), Color(1.0, 0.92, 0.25),
	Color(0.3, 0.95, 1.0), Color(1.0, 0.35, 0.95), Color(1.0, 0.3, 0.25),
]
const CROSSHAIR_STYLES := ["Cross + dot", "Cross", "Dot", "Circle"]
const COLORBLIND_NAMES := ["Off", "Red/green (blue vs yellow)", "Blue/yellow (teal vs red)"]
## Team A, team B per colourblind mode. Mode 0 is Player.TEAM_COLORS.
const COLORBLIND_TEAMS := [
	[Color(0.25, 0.55, 0.95), Color(0.92, 0.38, 0.22)],
	[Color(0.2, 0.45, 1.0), Color(1.0, 0.85, 0.1)],
	[Color(0.1, 0.8, 0.75), Color(0.95, 0.15, 0.3)],
]
## Rebindable gameplay actions, in menu order. toggle_mouse (Esc / pause) stays fixed.
const REBIND_ACTIONS := [
	["move_forward", "Forward"], ["move_back", "Backward"], ["move_left", "Left"], ["move_right", "Right"],
	["jump", "Jump"], ["sprint", "Sprint"], ["crouch", "Crouch / slide"], ["grapple", "Grapple"],
	["fire", "Fire"], ["zoom", "Aim"], ["reload", "Reload"], ["switch_weapon", "Switch weapon"],
	["weapon_1", "Weapon 1"], ["weapon_2", "Weapon 2"],
	["melee", "Melee"], ["grenade", "Grenade"], ["throw_knife", "Throwing knife"],
	["streak_1", "Streak 1"], ["streak_2", "Streak 2"], ["streak_3", "Streak 3"], ["use_streak", "Use streak"],
	["interact", "Plant / defuse"], ["chat", "Chat"],
	["trials_restart", "Trials: restart"], ["trials_next_line", "Trials: next line"],
	["style_restart", "Style Trial: restart (hold)"],
	["save_clip", "Save killcam clip"],
]


func load_settings() -> void:
	GameSettings.load_settings(self)


func save_settings() -> void:
	GameSettings.save_settings(self)


## Profile name. Saves, tells the other name fields, and pushes a live pawn / lobby row when one exists.
## A trailing space is stripped here but the focused field keeps it until blur, so "Bob Smith" can be typed.
## `--name` must assign `player_name` directly so a one-off launch does not overwrite the file.
func set_player_name(n: String) -> void:
	Lobby.set_player_name(self, n)


## Scoreboard and lobby follow the profile name: see Lobby.push_live_name.
func _push_live_name() -> void:
	Lobby.push_live_name(self)


func _retitle() -> void:
	if display_headless():
		return
	DisplayServer.window_set_title("Gevechtspel — %s" % player_name)


func set_mouse_sens(v: float) -> void:
	mouse_sens = clampf(v, MOUSE_SENS_MIN, MOUSE_SENS_MAX)
	save_settings()


func set_ads_sens(v: float) -> void:
	ads_sens = clampf(v, ADS_SENS_MIN, ADS_SENS_MAX)
	save_settings()


func set_pad_sens(v: float) -> void:
	pad_sens = clampf(v, PadInput.SENS_MIN, PadInput.SENS_MAX)
	save_settings()


func set_pad_rumble(on: bool) -> void:
	pad_rumble = on
	save_settings()


## #432: interface language. Applies at once: Controls re-translate their own text.
func set_language(v: int) -> void:
	language = clampi(v, 0, Language.NAMES.size() - 1)
	Language.apply(language)
	save_settings()


## #430: a key name in a HUD or tutorial prompt; the pad button while a pad is in use.
func prompt_text(action: String) -> String:
	return PadInput.prompt(self, action)


## The same for a tight spot in the HUD: only the first of its keys, in capitals ("ENTER", "RT").
func prompt_key(action: String) -> String:
	return prompt_text(action).get_slice(" / ", 0).to_upper()


func set_invert_y(on: bool) -> void:
	invert_y = on
	save_settings()


## Menu choice for solo/host, remembered for next time.
func remember_match_choice(m: StringName, md: int, kills: int = -1, time_min: int = -1, bots: int = -1, skill: int = -1,
		allies: int = -1, enemies: int = -1) -> void:
	GameSettings.remember_match_choice(self, m, md, kills, time_min, bots, skill, allies, enemies)


func set_master_vol(v: float) -> void:
	master_vol = clampf(v, 0.0, 1.0)
	apply_audio()
	save_settings()


func set_sfx_vol(v: float) -> void:
	sfx_vol = clampf(v, 0.0, 1.0)
	apply_audio()
	save_settings()


func apply_audio() -> void:
	_set_bus_linear("Master", master_vol)
	_set_bus_linear("SFX", sfx_vol)
	_set_bus_linear("Enemies", enemies_vol)
	_set_bus_linear("Music", music_vol)
	_set_bus_linear("UI", ui_vol)
	_set_bus_linear("Ambience", ambience_vol)


func set_music_vol(v: float) -> void:
	music_vol = clampf(v, 0.0, 1.0)
	apply_audio()
	save_settings()


func set_ui_vol(v: float) -> void:
	ui_vol = clampf(v, 0.0, 1.0)
	apply_audio()
	save_settings()


func set_ambience_vol(v: float) -> void:
	ambience_vol = clampf(v, 0.0, 1.0)
	apply_audio()
	save_settings()


func set_shadow_quality(v: int) -> void:
	shadow_quality = clampi(v, 0, SHADOW_NAMES.size() - 1)
	apply_render()
	save_settings()


func set_crosshair(color_i: int, style_i: int, size_v: float) -> void:
	crosshair_color = clampi(color_i, 0, CROSSHAIR_COLORS.size() - 1)
	crosshair_style = clampi(style_i, 0, CROSSHAIR_STYLES.size() - 1)
	crosshair_size = clampf(size_v, 0.5, 2.0)
	save_settings()
	hud_settings_changed.emit()


func set_show_minimap(on: bool) -> void:
	show_minimap = on
	save_settings()
	hud_settings_changed.emit()


func set_show_killfeed(on: bool) -> void:
	show_killfeed = on
	save_settings()
	hud_settings_changed.emit()


## Repaints every pawn so the new palette shows at once.
func set_colorblind(v: int) -> void:
	GameSettings.set_colorblind(self, v)


func set_reduce_shake(on: bool) -> void:
	reduce_shake = on
	save_settings()


## Speed effects (FOV kick, speed lines, landing dip, wind). Local player only; no display-apply.
func set_speed_fx(on: bool) -> void:
	speed_fx = on
	save_settings()


## Camera shake and FOV punch multiplier. Recoil that moves the aim is not scaled.
func shake_scale() -> float:
	return 0.25 if reduce_shake else 1.0


func crosshair_rgb() -> Color:
	return CROSSHAIR_COLORS[crosshair_color]


func apply_shadows(map: Node) -> void:
	GameSettings.apply_shadows(self, map)


## True when the game has to restart to honour `choice`. Never for a dedicated server (systemd would
## restart it in a loop), never headless, never from the editor, and never twice: the relaunched
## process carries RENDERER_MARKER in its user args.
static func should_relaunch(choice: int, user_args: PackedStringArray, is_server: bool, headless: bool, editor: bool, current_method := "") -> bool:
	return GameSettings.should_relaunch(choice, user_args, is_server, headless, editor, current_method)


## Restarts the game with --rendering-method <method>, keeping every other user argument.
## False when the executable cannot be started (the caller then just keeps running).
func relaunch_with_renderer(method: String) -> bool:
	return GameSettings.relaunch_with_renderer(method)


func set_renderer_choice(v: int) -> void:
	renderer_choice = clampi(v, 0, RENDERER_NAMES.size() - 1)
	save_settings()


func set_perf_overlay(v: int) -> void:
	GameSettings.set_perf_overlay(self, v)


func set_fov(v: float) -> void:
	fov = clampf(roundf(v), FOV_MIN, FOV_MAX)
	save_settings()
	_apply_fov_now()


## The live camera picks the new hip FOV immediately. ADS (absolute, ~38 for the sniper) is left alone.
## The menu camera has no ads_fov and is not a CameraFeel, so it stays on its own fov.
func _apply_fov_now() -> void:
	GameSettings.apply_fov_now(self)


func set_window_mode(mode: int) -> void:
	window_mode = clampi(mode, WINDOW_WINDOWED, WINDOW_FULLSCREEN)
	apply_display()
	save_settings()


func set_resolution(size: Vector2i) -> void:
	window_size = size
	apply_display()
	save_settings()


func set_vsync(on: bool) -> void:
	vsync = on
	_apply_vsync_and_fps()
	save_settings()


func set_max_fps(v: int) -> void:
	max_fps = _snap_fps(v)
	_apply_vsync_and_fps()
	save_settings()


func set_render_scale(v: float) -> void:
	render_scale = _snap_scale(v)
	apply_render()
	save_settings()


func set_view_sway(v: int) -> void:
	view_sway = clampi(v, 0, 2)
	save_settings()


func set_gfx_quality(v: int) -> void:
	gfx_quality = clampi(v, 0, Gfx.ULTRA)
	apply_render()
	save_settings()


func set_msaa(v: int) -> void:
	msaa = clampi(v, 0, 3)
	apply_render()
	save_settings()


## True for `./run.sh --headless` and the dedicated server. Video settings must not touch the window.
func display_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func resolution_choices() -> Array:
	return GameSettings.resolution_choices(self)


func _resolutions_fitting(screen: Vector2i) -> Array:
	return GameSettings.resolutions_fitting(self, screen)


func apply_display() -> void:
	GameSettings.apply_display(self)


func _apply_vsync_and_fps() -> void:
	GameSettings.apply_vsync_and_fps(self)


func _apply_window() -> void:
	GameSettings.apply_window(self)


func _clamp_window_size(size: Vector2i, screen: Vector2i) -> Vector2i:
	return GameSettings.clamp_window_size(self, size, screen)


func apply_render() -> void:
	GameSettings.apply_render(self)


func _snap_fps(v: int) -> int:
	return GameSettings.snap_fps(self, v)


func _snap_scale(v: float) -> float:
	return GameSettings.snap_scale(self, v)


func set_enemies_vol(v: float) -> void:
	enemies_vol = clampf(v, 0.0, ENEMIES_VOL_MAX)
	_set_bus_linear("Enemies", enemies_vol)
	save_settings()


func _set_bus_linear(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	if linear <= 0.001:
		AudioServer.set_bus_mute(idx, true)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(linear))


func _bind_inputs() -> void:
	Keybinds.bind_inputs(self)


func _event_code(ev: InputEvent) -> String:
	return Keybinds.event_code(self, ev)


func _event_from_code(code: String) -> InputEvent:
	return Keybinds.event_from_code(self, code)


func binding_text(action: String) -> String:
	return Keybinds.binding_text(self, action)


func rebind(action: String, ev: InputEvent) -> String:
	return Keybinds.rebind(self, action, ev)


func _first_code(action: String) -> String:
	return Keybinds.first_code(self, action)


func reset_bindings() -> void:
	Keybinds.reset_bindings(self)


func _key(action: String, keycode: Key) -> void:
	Keybinds.key(self, action, keycode)


func _mouse(action: String, button: MouseButton) -> void:
	Keybinds.mouse(self, action, button)


func _has_key(action: String, keycode: Key) -> bool:
	return Keybinds.has_key(self, action, keycode)


func _has_mouse(action: String, button: MouseButton) -> bool:
	return Keybinds.has_mouse(self, action, button)


## Engine.time_scale is global: on a listen server it would slow bots, timers, and physics for everyone.
func hitstop(seconds: float = 0.05, scale: float = 0.22) -> void:
	if _hitstopping or (is_networked() and multiplayer.is_server()):
		return
	_hitstopping = true
	Engine.time_scale = scale
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstopping = false


## A successful connect puts "ip:port" on top of the recent list (deduped, capped) and saves.
func remember_server(ip: String, port: int) -> void:
	GameSettings.remember_server(self, ip, port)


func set_last_server(key: String) -> void:
	last_server = key.strip_edges()
	save_settings()


## "label|host:port" entries; label may be empty. Same address twice is ignored.
func add_favorite(label: String, address: String) -> bool:
	return GameSettings.add_favorite(self, label, address)


func remove_favorite(address: String) -> void:
	GameSettings.remove_favorite(self, address)


## Every frame, not per physics tick: the menu fade must not wait for the first physics step (#62).
func _process(_delta: float) -> void:
	_tick_menu_music()


## Quit while a loop plays: stop it so the stream is not leaked at exit.
func _exit_tree() -> void:
	for pl in [_menu_music, _tension, _round_music]:
		if pl:
			pl.stop()
			pl.stream = null
