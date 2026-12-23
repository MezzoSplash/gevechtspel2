class_name Player
extends CharacterBody3D
## Human or bot pawn. Same scene, same guns, same movement.
## Bots: `is_bot`, negative `peer_id`, server authority. Humans: authority = peer_id.

signal health_changed(hp: float, max_hp: float)
signal armour_changed(armour: float)
signal died
signal respawned
signal damage_from(pos: Vector3) # local pawn took damage from there (HUD direction indicator)

const WALK_SPEED := 7.6
const SPRINT_SPEED := 11.4
## Movement spread ladder. One source: the server's floor, the client's own value and
## Game.SPREAD_MAX all read these, so a change cannot drift between client and server.
const SPREAD_WALK_K := 1.15
const SPREAD_SPRINT := 6.0
const SPREAD_SLIDE := 8.0
const CROUCH_SPEED := 3.5
const GROUND_ACCEL := 14.0
const GROUND_FRICTION := 10.0
const JUMP_SPEED := 7.6
# --- Air control, Source / CS:GO style (humans; bots keep BOT_AIR_ACCEL) ---
# In the air the wish speed is capped at AIR_WISH_CAP, so holding W adds almost nothing, but strafing
# (A/D) while turning the mouse the same way keeps bending the velocity and adds a little speed.
const AIR_ACCEL := 12.0 # sv_airaccelerate: how fast the capped wish speed is reached
const AIR_WISH_CAP := 1.25 # floaty pass: was 1.1; m/s (Source's 30 u/s, at our 1.6x movement scale)
const AIR_MAX_SPEED := 13.5 # strafing cannot push horizontal speed past this (sprint is 11.4)
# #152: light mid-air steering. Holding a direction turns the horizontal velocity toward it, at most
# AIR_STEER_RATE rad/s, without adding speed (not a jetpack). Beyond AIR_STEER_MAX_ANGLE (e.g. holding S)
# nothing happens, so you cannot flip around mid-air. 0.0 turns it off.
const AIR_STEER_RATE := 1.4 # rad/s at full input (~80 deg/s; floaty pass: was 1.2)
const AIR_STEER_MAX_ANGLE := deg_to_rad(100.0)
const BOT_AIR_ACCEL := 3.5 # bots never strafe-jump; they keep the old direct air control
const JUMP_BUFFER := 0.1 # seconds a jump press is kept, so a hop on landing is not eaten
const COYOTE_TIME := 0.1 # seconds after walking off an edge that a jump still works (#593)
# Surfing: a slope steeper than floor_max_angle (45°) is not floor. While touching one, the velocity is
# clipped along its plane (Source ClipVelocity): gravity turns into speed along the ramp, strafing steers.
const SURF_MIN_NORMAL_Y := 0.05 # flatter than a wall
const SURF_MAX_NORMAL_Y := 0.7 # steeper than walkable (cos 45° = 0.707)
const SURF_MEMORY := 0.1 # seconds a ramp contact is kept between frames
const SURF_PROBE := 0.12 # m: while surfing, look this far into the ramp so a clean glide keeps contact
const MOUSE_SENS := 0.00135
const MAX_PITCH := 1.5359
const STOP_SPEED := 1.5
const MAX_HP := 100.0
const RESPAWN_TIME := 2.0
const STAND_CAPSULE := 1.8
const CROUCH_CAPSULE := 1.0
const STAND_EYE := 1.6
const CROUCH_EYE := 0.88
# Drawn head sits on the movement capsule. The ray hits that shell, not the mesh.
const HEAD_STAND_Y := 1.52
const HEAD_CROUCH_Y := 0.78
const HEAD_HIT_R := 0.41
const CROUCH_BLEND := 12.0
const SPRINT_FOV := 6.0
const SPAWN_PROTECT := 1.8
const VOID_GRACE := 1.0 # s after a respawn: out of the map is a bad spawn, not a second death
const SLIDE_MIN := 0.35
## #592: a slide from sprint runs 0.9 s and 9 m on flat ground and ends at walking speed (Quake friction
## is exponential: ln(13.0 / 7.6) / 0.6). It was 2.4: 0.35 s, 2.7 m, ending slower than a walk.
const SLIDE_FRICTION := 0.6
const SLIDE_KICK := 1.6 # m/s on top at the start, only from sprint speed and never past sprint + this
const SLIDE_KICK_COOLDOWN := 2.0 # s between two kicks, so tapping crouch is no faster than sprinting
const SLIDE_TURN_RATE := 1.4 # rad/s: a lean, not a corner (a carry turns 7, a roll 3.5)
## Gravity along the slope, times this: a 15 degree ramp down gains speed, the same ramp up eats it.
const SLIDE_SLOPE := 1.6
const SLIDE_BUFFER := 0.1 # seconds a crouch press is kept, so a slide on landing is not eaten
## Carry: surf speed survives the landing. Ground friction is 10, so an exit at 16 m/s would be gone in
## a fraction of a second. While carry is up and a move key is held, friction is `CARRY_FRICTION`: 16
## m/s is still about 13.8 after `CARRY_TIME` (e^-0.15). Releasing move keys uses
## `CARRY_RELEASE_FRICTION`, so you can stop and shoot. The cap applies only when a boost is added, not
## every frame.
const CARRY_TIME := 2.5
const CARRY_ENTER_SPEED := 12.0 # just over sprint (11.4); a walk off a ramp does not start it
const CARRY_EXIT_BOOST := 2.0
const CARRY_FRICTION := 0.06
const CARRY_RELEASE_FRICTION := 6.0
## #251: a carry has to be steered, not drifted. `Movement.accelerate` only ever added speed along the
## wish direction, so at 15 m/s the old forward speed stayed put and a held key bent the path sideways
## (the "ice" feel). The horizontal velocity now turns toward the wish direction at this rate with its
## speed kept, so a carry corners like grip.
const CARRY_TURN_RATE := 7.0
## An input further away than this from the velocity (holding S, or the opposite way) is braking, not a
## 180 turn.
const CARRY_COUNTER_ANGLE := deg_to_rad(120.0)
## Friction while counter-steering: it scrubs the carry speed instead of turning.
const CARRY_COUNTER_FRICTION := 5.0
## The last seconds of a carry ramp the friction up to `GROUND_FRICTION`, so the carry ends on a slope
## instead of a hard cut.
const CARRY_FADE := 0.6
const CARRY_MAX := 18.0
const STRIP_SPEED := 13.5 # sprint cannot cash a strip; the exit boost or a real surf can
const STRIP_BOOST := 2.5
const STRIP_COOLDOWN := 8.0
const STRIP_TELEPORT_M := 8.0 # a respawn skips the segment; a long frame at carry speed does not
const CARRY_FOV_MIN := 4.0
const CARRY_FOV_MAX := 8.0
const FOV_EXTRA_CAP := 10.0 # sprint FOV plus carry FOV, together
# --- Speed FX (Game.speed_fx, local player only) ---
# Everything here scales with the player's own horizontal speed, so going fast is felt and not only
# seen. Only `extra_fov` and `camera.move_pitch` are touched: the hip FOV (Game.fov) and the ADS FOV
# stay where they are, so aiming is untouched. With the toggle off the old sprint + carry FOV stack
# runs instead (see _apply_carry_fov), and no dip, lines or wind.
const SPEED_FOV_REF := SPRINT_SPEED # 11.4 m/s: the kick starts here
const SPEED_FOV_EPS := 0.05 # m/s: float32 slack on the SPRINT_SPEED boundary
const SPEED_FOV_FULL := CARRY_MAX # 18.0 m/s: full kick
const SPEED_FOV_AT_SPRINT := 4.0 # degrees extra_fov at exactly SPEED_FOV_REF
const SPEED_FOV_MAX := 10.0 # degrees extra_fov at SPEED_FOV_FULL (FOV_EXTRA_CAP still caps it)
const SPEED_LINES_START := 12.0 # m/s: speed lines start showing
const SPEED_LINES_FULL := 16.5 # m/s: full intensity
const SPEED_LINES_SMOOTH := 8.0 # exp rate the overlay eases toward its target intensity
const LAND_CAM_MIN_SPEED := 5.0 # m/s falling: below this a landing is not worth a dip
const LAND_CAM_DIP_MAX := 0.08 # rad: deepest landing camera dip
const LAND_CAM_DIP_PER_MS := 0.012 # rad per m/s of fall speed above LAND_CAM_MIN_SPEED
const LAND_CAM_RECOVER := 10.0 # exp rate of the dip easing back to 0
const WIND_START := 11.4 # m/s: wind becomes audible
const WIND_FULL := 17.0 # m/s: full wind
const WIND_VOL_DB_MIN := -28.0
const WIND_VOL_DB_MAX := -8.0
const WIND_PITCH_MIN := 0.85
const WIND_PITCH_MAX := 1.25
const WHOOSH := preload("res://assets/sounds/whoosh.wav")
const WIND_LOOP := preload("res://assets/sounds/wind_loop.wav")
const REGEN_DELAY := 4.5 # seconds without damage before health comes back
const REGEN_RATE := 12.0 # HP per second, up to MAX_HP
const TAG_CHECK := 0.1 # seconds between nametag line-of-sight rays

@onready var head: Node3D = $Head
@onready var camera: CameraFeel = $Head/Camera3D
@onready var weapon: Weapon = $Head/Camera3D/WeaponRoot
@onready var body_mesh: Node3D = $BodyMesh
@onready var hurt_sfx: AudioStreamPlayer = $HurtSfx
@onready var pickup_sfx: AudioStreamPlayer = $PickupSfx
@onready var step_sfx: AudioStreamPlayer3D = $StepSfx
@onready var land_sfx: AudioStreamPlayer3D = $LandSfx
@onready var slide_sfx: AudioStreamPlayer3D = $SlideSfx
@onready var col_shape: CollisionShape3D = $CollisionShape3D
@onready var nametag: Label3D = $Nametag

const TEAM_COLORS := [Color(0.25, 0.55, 0.95), Color(0.92, 0.38, 0.22)]
const FFA_COLOR := Color(0.86, 0.24, 0.32) # FFA: everyone is an enemy, so one colour for all
const SELF_COLOR := Color(1.0, 0.82, 0.3) # FFA: your own name in feed/board
const Brain := preload("res://scripts/bot_brain.gd")
## Concrete footsteps (Kenney, CC0). A different one each step, never the same twice in a row.
const STEP_SOUNDS: Array[AudioStream] = [
	preload("res://assets/sounds/step.wav"),
	preload("res://assets/sounds/step_1.wav"),
	preload("res://assets/sounds/step_2.wav"),
	preload("res://assets/sounds/step_3.wav"),
	preload("res://assets/sounds/step_4.wav"),
]

const GRENADE_MAX := 2 # bots; humans get their class's count

var hp := MAX_HP
var armour := 0.0 # Schildplaat (#144): damage comes off this before HP
var grenades := GRENADE_MAX
var knives := 0 # throwing knives (grenade slot, F); bots carry none
@export var peer_id := 0
@export var is_dead := false
@export var is_bot := false
@export var team_id := 0
@export var loadout_index := 0 # bots: armory index of their one gun
## Humans, on the authority and the owner: validated class loadout (PlayerClasses.parse_loadout).
## Empty = bot or a remote copy: full armory, GRENADE_MAX.
var loadout: Dictionary = {}
var is_sprinting := false
var _lunge_left := 0.0
var _lunge_dir := Vector3.ZERO
var _lunge_speed := 0.0
var los_coast := false # LOS: this pawn keeps the line it already had; the hands are the camera
@export var crouch := 0.0
@export var display_name := "Player"
var _yaw := 0.0
var _pitch := 0.0
var _spawn_xform := Transform3D.IDENTITY
var _capsule: CapsuleShape3D
var _spawn_protect := 0.0
var _bot_brain
var _body_mat: StandardMaterial3D
var last_shot_ms := -100000 # wall clock of this pawn's last shot seen here (minimap red dot; UI only)
## #354: the same shot in simulation time (physics frames), which is what a bot's hearing reads: a bot
## must not hear less because a frame took long, and a seeded match has to play out the same every run.
var last_shot_tick := -100000
var _sliding := false
var _slide_t := 0.0
var _slide_kick := 0.0 # m/s of the kick still in the speed; a dive out of the slide does not keep it
var _slide_kick_cd := 0.0 # SLIDE_KICK_COOLDOWN left
var _slide_buffer := 0.0 # SLIDE_BUFFER left
var _slide_dir := Vector3.FORWARD
var _step_t := 0.0
var _step_last := -1
var _feet_last := Vector3.ZERO
var _was_air := false
var since_hurt := 0.0 # match authority only: seconds since the last damage (regen gate)
var _tag_show := false # nametag allowed (teammate, or enemy in line of sight)
var _tag_check_t := 0.0
var _obs_speed := 0.0 # smoothed ground speed from position deltas (server's view of remote humans)
var _speed_tell: Node3D = null # #326: lokale gloed en trail voor een neerzet-kopie van een ander
var _jump_buffer := 0.0
var _coyote_t := 0.0 # COYOTE_TIME left
var _coyote_slide := false # the floor was left in a slide
var _surf_normal := Vector3.ZERO # last steep ramp touched (Vector3.ZERO: none)
var _surf_t := 0.0
var _kb_t := 0.0 # seconds of blast-push left: ground friction is low so the push carries
const KB_TIME := 0.45
const KB_FRICTION := 1.2 # ground friction while pushed (normal is Quake-style, much higher)
# --- Wallrun + wall jump (#80, Tony Hawk style) ---
# In the air, holding sprint and forward, touching a near-vertical wall while moving along it fast:
# glide along it for up to WALLRUN_TIME while slowly sinking. The same wall cannot be run again until
# you touch the ground or another wall; jump kicks you off it. At most WALLRUN_PER_AIR runs per jump.
const WALLRUN_TIME := 1.25
const WALLRUN_MIN_SPEED := 6.5 # m/s along the wall to start (sprint is 11.4, walk 7.6)
const WALLRUN_KEEP_SPEED := 3.5 # slower than this along the wall: drop off
const WALLRUN_SINK_START := 0.4 # m/s down at the start ...
const WALLRUN_SINK_END := 3.2 # ... and at the end of the run
const WALLRUN_RISE_DAMP := 18.0 # m/s² that bleeds a jump's upward speed into the run
const WALLRUN_MAX_NY := SURF_MIN_NORMAL_Y # flatter than this is a wall; surf ramps (0.05..0.7) never wallrun
const WALLRUN_PROBE := 0.75 # m from the body centre (capsule radius 0.4)
const WALLRUN_PER_AIR := 3
const WALLRUN_COYOTE := 0.15 # s after leaving the wall that a jump is still a wall jump
const WALLJUMP_PUSH := 6.5 # m/s away from the wall
const WALLJUMP_UP := 7.0
const WALLRUN_TILT := 0.16 # rad camera roll away from the wall
const SLIDE_TILT := 0.045 # rad camera roll in a slide (#594)
# --- Dive + roll (#81) ---
# Jump out of a slide (sprint + crouch, then jump) or press crouch in the air while holding sprint:
# a low forward dive. Landing from it rolls you forward without losing speed, then carry keeps it.
## Extra horizontal speed a dive adds (m/s). Floaty pass: was 2.5, an instant permanent bump.
const DIVE_BOOST := 1.9
## Part of DIVE_BOOST that fades out again after the dive start (0 keeps it all, 1 fades it all).
const DIVE_BOOST_FADE := 0.5
## Time constant (s) of that fade: smooth decay instead of a hard cut.
const DIVE_BOOST_FADE_TIME := 0.35
## After landing a dive, this long (s) before the next one: no slide-jump-dive spam.
const DIVE_COOLDOWN := 0.6
## After a slide ends, this long (s) before a new slide can start.
const SLIDE_COOLDOWN := 0.3
## Hang time: gravity is scaled by APEX_GRAVITY_SCALE while |vel.y| is under APEX_SPEED (m/s) in
## the air, so jumps float a little at the top. Not on wall runs (they set their own sink).
const APEX_SPEED := 2.2
const APEX_GRAVITY_SCALE := 0.6
const DIVE_MAX := 15.0 # horizontal cap at the dive start (AIR_MAX_SPEED is 13.5, CARRY_MAX 18)
const DIVE_UP_GROUND := 4.8
const DIVE_UP_AIR := 2.0
const DIVE_MIN_SPEED := 6.0
const ROLL_TIME := 0.55
## The first ROLL_JUMP_LOCK seconds of a landing roll cannot be cut short by a jump, and a jump out
## of the roll costs the dive speed: the horizontal velocity drops to SPRINT_SPEED (#249). Rolling it
## out still pays ROLL_CARRY, so finishing the roll is the reward. Without the lock, jumping on the
## landing frame (which runs before Movement.tick_dive_roll, so _diving is still true) carried the
## full DIVE_MAX into a hop, chainable every DIVE_COOLDOWN.
const ROLL_JUMP_LOCK := 0.3
const THROW_ANIM_TIME := 0.42 # s, the body's knife-throw flick (#25); the viewmodel uses its own
const ROLL_FRICTION := 0.25
## #251: a landing roll steers through the same turn as a carry, only slower, so the roll keeps its
## speed but the line is still yours.
const ROLL_TURN_RATE := 3.5
const ROLL_CARRY := 1.5 # s of surf-style carry after the roll, so the speed survives it
const MOVE_NONE := 0
const MOVE_WALLRUN := 1
const MOVE_DIVE := 2
const MOVE_ROLL := 3
const MOVE_GRAPPLE := 4 # the grapple pull (shared/grapple.gd); a wallrun or a dive outranks it
## Synced from the owner: what the pawn is doing (style tricks on the server, remote visuals).
@export var move_fx := MOVE_NONE
## Synced from the owner: +1 on every wall jump (the server sees the change: WALL JUMP KILL).
@export var walljumps := 0
var jumps := 0 # +1 on every jump off the ground, only where the pawn is simulated (MoveSound)
## Synced from the owner: the grapple's rope, so every client draws it and poses the body's reaching
## hand. `grapple_at` only means something while `grappling` is true.
@export var grappling := false
@export var grapple_at := Vector3.ZERO
## Synced from the owner: how far this pawn aims down the sights, 0..1 (#381). Cosmetic, so another
## screen can show a human's ADS and the killcam can replay it; bots never aim.
@export var ads_amt := 0.0
var _grapple := Grapple.new()
var _mantle := Mantle.new()
var _wallrunning := false
var _wall_n := Vector3.ZERO
var _wall_key := "" # collider id + face of the current / last wall
var _wallrun_t := 0.0
var _wall_off_t := 10.0 # s since the last wallrun frame (coyote wall jump)
var _wallruns_air := 0
var _diving := false
var _dive_used := false # one dive per air time
var _dive_cd := 0.0 # DIVE_COOLDOWN left
var _slide_cd := 0.0 # SLIDE_COOLDOWN left
var _dive_fade_left := 0.0 # m/s of the dive boost still to fade out
var _roll_t := 0.0
var _throw_t := 0.0
var _roll_dir := Vector3.FORWARD
var _carry_t := 0.0 # seconds of surf-speed retention left (local sim only)
var _was_surfing := false
var _fall_vy := 0.0 # fastest fall of the current air time (negative), for the landing camera dip
var _was_fall := false # last physics tick was airborne (landing edge, speed_fx only)
var _land_cam_pitch := 0.0 # rad: landing dip on top of camera.move_pitch, eases back to 0
## How much of that dip is currently sitting in camera.move_pitch. Taken out again at the start of the
## next _tick_move_fx, so the dip is a transient channel and never feeds back into the pitch decay.
var _land_dip_applied := 0.0
## This tick's movement keys, taken once. Movement reads these instead of the keyboard, which is what
## lets a bot (BotBrain fills them from its own intent) run the exact same slide, wallrun and dive code
## as a human. Set in _physics_process for a human, in BotBrain.physics_tick for a bot.
var _in_sprint := false
var _in_crouch := false
var _in_crouch_down := false # just pressed this tick
var _strip_cd: Dictionary = {} # strip name -> seconds until this pawn can take it again
var _strip_prev := Vector3.INF
var _whoosh: AudioStreamPlayer
var _los_sfx: AudioStreamPlayer # LOS only: the hands leaving and the body snapping back
var _wind: AudioStreamPlayer # speed FX wind loop (local only); volume/pitch follow the speed
## Style tracking, match authority only (Style / Game.register_kill): turn history, air time and the
## movement claims live in the track (shared/style_track.gd). `air_time` is mirrored here because
## tricks.gd and throwing_knife.gd read it off the pawn.
var air_time := 0.0 # seconds with free space under the feet (the track's number, for readers)
## The track is a plain object, not a node: it holds the turn history, the air time and the move
## claims, and it never touches the network. It is made in _ready, and `_reset_style_track()` makes one
## too when it is still null (a check that resets a pawn before its first tick). Deliberately NOT at
## declaration: a typed `StyleTrack.new()` there runs while player.gd is still compiling, and every
## script that preloads the pawn fails to compile with it (seen in check_movement, whose own `_style()`
## dance helper made this go wrong).
var _style: StyleTrack
var _air_steer_locked := false # #152: no air steering from a wall jump until the floor or the next wallrun
## Server-side check on the position a client claims (#B1). A client owns its own pawn, so it also
## tells us where it is — and a modified client could say "I am across the map" and shoot from there.
## A claim is only accepted if the pawn could have got there since the last accepted one at the
## fastest speed the game allows: CARRY_MAX sideways, a hard fall plus a dive vertically.
const NET_CLAIM_H_CAP := CARRY_MAX * 1.4 # m/s: surf exit boost and dive stay under this
## #388: Overdrive's 25% speed buff must pass the same check, or the server pulls the sprinter back.
const NET_CLAIM_V_CAP := 45.0 # m/s: free fall with a dive
const NET_CLAIM_SLACK := 0.6 # m: a step up, a landing, one late snapshot
const NET_CLAIM_MIN_DT := 0.05 # s: never judge against a window smaller than this
## s: the most travel one claim may buy, however long the link stalled.
## The trade-off, measured by net_claim phase 4: after 3.5 s of silence a hidden 10 m is accepted
## (0,5 s of window still covers it), and after 8 s of silence a hidden ~26 m is refused exactly once
## and pulled back with a glide, never a cut. Without the ceiling that 8 s silence would have accepted
## the same 26 m — and 40 m from a client that simply stops sending, which is a free teleport instead
## of a lag spike. The cap costs an honest player the distance he hid beyond it (a short glide back);
## no cap costs the match.
## Tolerance on the sender's clock: its spacing may be a little ahead of the real time between two
## judged packets (jitter, one frame), but never much. Anything more is a client inflating its stamps
## to buy a bigger budget per packet.
const NET_CLAIM_CLOCK_TOLERANCE := 0.03
const NET_CLAIM_MAX_DT := 0.5
## #141: a correction is followed by a quiet window. The client glides back to the server's copy, and
## that glide is itself a movement the claim rule would refuse (40 m in 0.2 s), so a correction sent
## inside the glide turns the soft pull into a hard cut. One correction per episode; the client's own
## catch-up is not a new violation.
const NET_CORRECTION_QUIET_MS := 600 # ms after a correction in which no second one is sent
## The quiet may not last forever: a client that is still gliding is left alone, but one that keeps
## drifting away from the copy must be pulled back even while it is closing in, or the deviation only
## grows. After this many ms the server corrects regardless.
const NET_CORRECTION_QUIET_MAX_MS := 2000
var _net_target := Vector3.ZERO # last pose applied as a cut (snap, correction); the drawn pose is _pose_buf
var _net_has := false # _net_target holds a real pose
var _pose_buf: Array = [] # #361: [[send_time_local_ms, pos], ...] for remote humans and bots, drawn in PawnNet
var _pose_off_ms := 0 # #365: this sender's clock minus ours, as applied to the stamps (PawnNet._note_offset)
var _pose_off_has := false # an offset has been measured for this sender
var _pose_off_f := 0.0 # the running average behind _pose_off_ms
var _pose_off_n := 0 # poses averaged so far (a plain mean until OFFSET_AVG_POSES)
var _pose_prev_sent := 0 # the newest sender stamp so far, for the stamp gap that sizes the buffer
var _pose_stamped := false # this pawn's poses carry a sender stamp, so an unstamped one is a side copy
var _pose_off_last := 0 # the last (arrival - sent); its spread tells if pose and stamp travel together
var _pose_last_arrival_ms := 0 # when the last pose landed, for the arrival gap that sizes the buffer
var _pose_rx_pos := Vector3.ZERO # last net_pos a client received, waiting for its stamp
var _pose_rx_sent := 0 # last net_sent_ms received
var _pose_rx_dirty := false # a packet landed: push it on the next tick, once both halves are in
var _net_sent := 0 # owner side: our clock at the last movement tick, sent with net_pos
## Testhaak (#141): alleen tools/check_net_claim.gd zet dit, om een client na te bootsen die zijn eigen
## klok opblaast. Een echte client kan zijn stempel niet vervalsen zonder de code te wijzigen, en dat is
## precies wat de regel moet afvangen.
var _clock_cheat_ms := 0
var _net_pos_ms := 0 # server: when we last accepted a position claim (#B1)
var _corr_ms := 0 # server: when we last sent a correction (rate limit)
var _claim_dist := 0.0 # server: distance of the last refused claim to our copy (is the client closing in?)
var _claim_rx := Vector3.ZERO # server: the pose a claim packet carried, waiting for its stamp
var _claim_rx_wait := false
var _claim_sent_ms := 0 # server: sender stamp of the last judged claim (#141)
## #141: na een respawn (dood, ronde-start) zijn er nog poses onderweg van de oude plek. Die mogen niet
## als sprong gelden: de pawn begint per definitie ergens anders. Korte adempauze, en de emmer vol.
var _claim_grace_until := 0
const NET_RESPAWN_GRACE_MS := 400
var _snap_from := Vector3.ZERO # where a LOS snap took the body away, see PawnNet._before_snap
var _snap_until := 0 # ms: how long poses from there are ignored; 0 = no snap pending
const NET_SNAP_WAIT_MS := 1000 # a round trip on a bad link
## #141: the claim budget, in metres, as a token bucket (see PawnNet.pump_budget). Horizontal and
## vertical apart, because a fall and a run have different caps.
var _claim_budget_h := 0.0
var _claim_budget_v := 0.0
var _claim_budget_ms := 0
## #141: a correction glides instead of cutting. A cut mid-run reads as a teleport on the player's own
## screen, while the server's copy is the truth either way. The body is pulled to the server's copy
## over CORRECTION_GLIDE_S; a second correction inside CORRECTION_SNAP_MS is a cut, so a client that
## keeps claiming impossible positions still gets snapped back at once. That repeat rule is decided on
## the receiving machine and a modified client can ignore it — the server's copy stays the truth for
## hits and every refused claim is judged against it, so ignoring the rule buys nothing.
const CORRECTION_GLIDE_S := 0.2 # s: how long the body takes to reach the server's copy
const CORRECTION_SNAP_MS := 1000 # ms: a second correction inside this window is a cut, not a glide
var corrections := 0 # checks: how many corrections this pawn has taken
var hard_corrections := 0 # of which a cut instead of a glide (a repeat inside CORRECTION_SNAP_MS)
var _corr_off := Vector3.ZERO # m: how far the body still has to move to reach the server's copy
var _corr_left := 0.0 # s of glide left; 0 = none
var _corr_last_ms := 0 # client: when the last correction landed (the repeat rule above)

## Replicated stand-in for `position` ($Sync, see _enter_tree). The owner reads its real position;
## a receiver buffers it (#361/#365) so lost or jittery snapshots do not stutter.
## The server applies it raw: hit tests and the lag-comp history must use the true pose.
var net_pos: Vector3:
	get:
		# #141: during the correction glide the client does not claim. Sending the old (pre-correction)
		# pose would be a claim the server must refuse, which is the second correction that turned a
		# glide into a cut; sending the server's own copy is a zero-distance claim, a no-op. The glide is
		# bounded by CORRECTION_GLIDE_S, and after it the body claims again from where it landed.
		if _corr_left > 0.0 and _net_has:
			return _net_target
		return position
	set(v):
		_receive_net_pos(v)


## #365: the sender's own clock when this pose was made, replicated ALWAYS next to `net_pos` so both
## ride in one packet. Without it a client can only stamp poses on arrival, and a burst then looks like
## four poses a couple of ms apart instead of the 130 ms of movement they describe.
var net_sent_ms: int:
	get:
		return _net_sent
	set(v):
		_net_sent = v
		if multiplayer.is_server():
			# #141: net_pos (0) lands before its stamp (8), so the claim is judged here, with both halves in.
			if _claim_rx_wait:
				_claim_rx_wait = false
				PawnNet.accept_claim(self, _claim_rx, v)
			return
		if is_local():
			return
		_on_pose_stamp(v)


## Bots are never "local" (no camera/input), even in offline 5v5.
## #326: elke pawn behalve de eigen speler laat zien hoe snel hij gaat - de naden van zijn kristallen
## lichaam lichten op en er hangt een korte trail achter. Ook bots op de host, want die gaan niet door
## de remote-visual. Op een dedicated/headless server bouwen we niets.
func _speed_tell_tick(delta: float) -> void:
	if is_local():
		return
	if Game.display_headless() or DisplayServer.get_name() == "headless":
		return
	if _speed_tell == null:
		_speed_tell = Node3D.new()
		_speed_tell.name = "SpeedTell"
		_speed_tell.set_script(load("res://scripts/speed_tell.gd"))
		add_child(_speed_tell)
	var spd: float = velocity.length() if is_multiplayer_authority() else _obs_speed
	_speed_tell.call("tick", spd, global_position, delta, _crystal())


func _crystal() -> CrystalBody:
	var c := body_mesh.get_node_or_null("Crystal")
	return c as CrystalBody


func is_local() -> bool:
	if is_bot:
		return false
	if Game.is_offline:
		return true
	var id := _owner_peer()
	return id != 0 and id == multiplayer.get_unique_id()


func _owner_peer() -> int:
	if peer_id != 0:
		return peer_id
	if str(name).is_valid_int():
		return int(str(name))
	return 0


## Must run before MultiplayerSynchronizer starts. Bots always belong to peer 1.
## $Sync sends net_pos/rotation/Head:rotation as ALWAYS (unreliable, 30 Hz): a lost pose is simply
## replaced by the next one. ON_CHANGE would make them reliable, and on a lossy link one lost packet
## then stalls every later pose and reliable RPC on the channel (head-of-line blocking, high-ping desync).
func _enter_tree() -> void:
	_restore_bot_identity()
	if Game.is_offline:
		return
	if peer_id == 0 and str(name).is_valid_int():
		peer_id = int(str(name))
	if is_bot or peer_id < 0:
		set_multiplayer_authority(1, true)
	elif peer_id > 0:
		set_multiplayer_authority(peer_id, true)


## Late-join copies may only have the node name `bot7`; recover peer_id from that.
func _restore_bot_identity() -> void:
	var n := str(name)
	if n.begins_with("bot") and n.substr(3).is_valid_int():
		is_bot = true
		if peer_id >= 0:
			peer_id = -int(n.substr(3))


func _exit_tree() -> void:
	# #272 review: a pawn that leaves the tree must leave the cached roster as well, inside the same
	# tick as a spawn does. Guarded, because `Game` can already be gone during shutdown.
	if is_instance_valid(Game):
		Game.invalidate_roster()


func _ready() -> void:
	PawnSetup.ready(self)


const ENEMY_SFX_NODES := [
	"Head/Camera3D/WeaponRoot/FireSfx", "Head/Camera3D/WeaponRoot/FarSfx", "Head/Camera3D/WeaponRoot/ReloadSfx",
	"StepSfx", "SlideSfx", "LandSfx", "MoveSound/Shot", "MoveSound/Wallrun", "MoveSound/Slide",
]
var _bus_check_t := 0.0


## Enemy pawns play their shots and movement on the "Enemies" bus (own slider, #59). Teams can change
## mid-match, so this is re-checked twice a second rather than once at spawn.
func _tick_audio_bus(delta: float) -> void:
	PawnSetup.tick_audio_bus(self, delta)


func _process(delta: float) -> void:
	_tick_audio_bus(delta)
	_update_nametag(delta)
	PadInput.look(self, delta) # #430: right stick; the mouse stays in _input
	if is_local():
		_view.frame(self) # #591: before the rope, the gun and the HUD read the camera
	_draw_grapple()


## Server: what this peer picked (or the default). Owner: what the server last confirmed.
func _init_loadout() -> void:
	PawnSetup.init_loadout(self)


func weapon_ids() -> Array[StringName]:
	return PawnKit.weapon_ids(self)


## Server fire/switch check. Remote copies (empty loadout) say yes; they never validate anything.
func has_weapon(id: StringName) -> bool:
	return weapon_ids().has(id)


## Per type in the class (frags on G, knives on F); the class shares PlayerClasses.MAX_GRENADES slots.
func grenade_max() -> int:
	return PawnKit.grenade_max(self)


func knife_max() -> int:
	return PawnKit.knife_max(self)


## Carry the class's guns (holding the primary), full ammo, class grenades.
func apply_loadout() -> void:
	PawnKit.apply_loadout(self)


func _apply_bot_loadout() -> void:
	PawnKit.apply_bot_loadout(self)


## Local: hide body, capture mouse. Remote/bot: show mesh, nametag, world gun.
func _configure_control() -> void:
	PawnSetup.configure_control(self)


func make_active_camera() -> void:
	var menu_cam := get_tree().get_first_node_in_group("menu_camera") as Camera3D
	if menu_cam:
		menu_cam.current = false
	camera.current = true


func _input(event: InputEvent) -> void:
	if not is_local():
		return
	if Game.chat_open or Game.pause_open or Game.killcam_active or Game.rc_view or Game.los_view:
		return # LOS look is the hands' camera; do not eat the mouse event or they never see it
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * Game.mouse_sens
		if weapon and weapon.is_ads():
			sens *= weapon.ads_sens_mult() # scope: Game.ads_sens (0.45); SMG iron sights: the zoom ratio
		# Invert Y flips the raw axis. No smoothing either way.
		var motion := event as InputEventMouseMotion
		var look_y := motion.relative.y
		if Game.invert_y:
			look_y = -look_y
		_yaw -= motion.relative.x * sens
		_pitch -= look_y * sens
		_pitch = clampf(_pitch, -MAX_PITCH, MAX_PITCH)
		rotation.y = _yaw
		head.rotation.x = _pitch
		get_viewport().set_input_as_handled()
		return


func _unhandled_input(event: InputEvent) -> void:
	if not is_local():
		return
	if Game.chat_open or Game.pause_open:
		return
	if event.is_action_pressed("grenade") and not is_dead and not Game.play_locked() and not Game.rc_view and not Game.los_view and not Meteor.riding_here():
		_try_throw_grenade()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("throw_knife") and not is_dead and not Game.play_locked() and not Game.rc_view and not Game.los_view and not Meteor.riding_here():
		_try_throw_knife()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func set_display_name(n: String) -> void:
	PawnBody.set_display_name(self, n)


## #164: the crystal body is visuals only; a dedicated server never builds it.
func _arms_enabled() -> bool:
	return PawnBody.arms_enabled(self)


## #164: B1 crystal body with floating hands that hold the gun (CrystalBody).
func _attach_arms() -> void:
	PawnBody.attach_arms(self)


func _dup_body_mat() -> void:
	PawnSetup.dup_body_mat(self)


func _apply_team_visual() -> void:
	PawnSetup.apply_team_visual(self)


## Body/tag/feed colour of a team. FFA has no teams: everyone gets FFA_COLOR.
static func team_color(team: int) -> Color:
	return PawnBody.team_color(team)


## Team colour on a body material. Also used for the killcam ghosts.
static func paint_body(mat: StandardMaterial3D, team: int) -> void:
	PawnBody.paint_body(mat, team)


## Blast push (Knockback). Runs on the machine that simulates this pawn.
func add_knockback(imp: Vector3) -> void:
	if is_dead:
		return
	velocity += imp
	_kb_t = KB_TIME
	_sliding = false
	_mantle.left = 0.0
	if is_local() and camera:
		camera.add_shake(1.4, randf_range(-0.8, 0.8), 3.0)


## Falling under the map's kill_y is a suicide, and the death respawns you on the map.
## During the first second after a respawn it is a bad spawn instead: the body goes back to that
## spawn, so the fall does not start another death. Spawn protection lasts longer than that second
## and would swallow the hit; a fall after the grace has to kill anyway.
func _check_kill_y() -> void:
	PawnVitals.check_kill_y(self)


## Authority copy only. A remote human also gets correct_position, which already exists for claims.
func _pull_out_of_void() -> void:
	PawnVitals.pull_out_of_void(self)


## Damage is applied on the server (or offline). Clients get HP via broadcast_hurt.
## `headshot_mult` comes from the gun's WeaponDef — never repeat the numbers here.
## Grenades pass allow_headshot false. The test uses the drawn head, not a height band.
func apply_hit(
	point: Vector3,
	_normal: Vector3,
	base_damage: float,
	allow_headshot: bool = true,
	killer_peer_id: int = 0,
	weapon_id: StringName = &"rifle",
	headshot_mult: float = 1.6,
	source_pos: Vector3 = Vector3.INF
) -> Dictionary:
	return PawnVitals.apply_hit(self, point, _normal, base_damage, allow_headshot, killer_peer_id, weapon_id, headshot_mult, source_pos)


## True when the capsule hit lands on the drawn head, including while crouched.
func _point_hits_head(point: Vector3) -> bool:
	return PawnVitals.point_hits_head(self, point)


## `from_pos`: damage source for the HUD direction indicator (Vector3.INF = unknown).
func apply_hurt_state(new_hp: float, killed: bool, from_pos: Vector3 = Vector3.INF, armour_now := -1, headshot := false) -> void:
	PawnVitals.apply_hurt_state(self, new_hp, killed, from_pos, armour_now, headshot)


func _die() -> void:
	PawnVitals.die(self)


func _server_respawn() -> void:
	if Game.is_networked() and not multiplayer.is_server():
		return
	if Defuse.blocks_respawn(Game):
		return # #161: a Defuse death sits out the round; the next round respawns everyone
	Game.respawn_pawn(self)


func apply_respawn_state() -> void:
	PawnVitals.apply_respawn_state(self)


## G. Offline/host throws here; a client only sends origin and look direction.
func _try_throw_grenade() -> void:
	PawnKit.try_throw_grenade(self)


## F. The knife leaves from the right hand, a little lower than the eye, along the crosshair.
func _try_throw_knife() -> void:
	PawnKit.try_throw_knife(self)


func _notify_grenades() -> void:
	PawnKit.notify_grenades(self)


## Held gun's movement speed factor (SMG 1.08, shank 1.23). Bots use it too.
func gun_speed_mult() -> float:
	return PawnKit.gun_speed_mult(self)


## Sprint key, or already moving at sprint speed (a remote pawn has no sprint key on the server).
## The shank lunge uses this so a fast slide or dive lunges too.
func at_sprint() -> bool:
	return is_sprinting or flat_speed() >= SPRINT_SPEED - 0.8


## Horizontal speed: the velocity on the machine that simulates this pawn, the observed speed on a
## server copy of a remote human (its velocity is not simulated there).
func flat_speed() -> float:
	var spd := Vector2(velocity.x, velocity.z).length()
	return spd if spd >= 1.0 else _obs_speed


func is_lunging() -> bool:
	return _lunge_left > 0.0


## Commit a shank lunge. The next movement tick spends it; walls stop it via move_and_slide.
func start_lunge(look_dir: Vector3, dist: float) -> void:
	PawnKit.start_lunge(self, look_dir, dist)


## One tick of an in-progress lunge. Sets the horizontal velocity and shortens the timer.
func consume_lunge(delta: float) -> void:
	PawnKit.consume_lunge(self, delta)


## This pawn fired: flash it on the minimap and let bots hear it. Called from Weapon._fire (every shot
## the weapon plays) and from the server's request_weapon_fire, so hearing does not depend on the fx path.
func mark_shot() -> void:
	last_shot_ms = Time.get_ticks_msec()
	last_shot_tick = Engine.get_physics_frames()


## Match authority: seconds this pawn has stayed above Style.RUN_GUN_SPEED (0 after any dip).
func run_time() -> float:
	return _style.run_t if _style != null else 0.0


## Server floor for a remote human's claimed spread: half the walk penalty at the speed we see them move.
## Lenient on purpose (sync lag), it only stops "always standing still" clients.
func min_spread_multiplier() -> float:
	return PawnKit.min_spread_multiplier(self)


## 1.0 is standing still. Walk, sprint, then slide stack on top of the gun's own spread.
func spread_multiplier() -> float:
	return PawnKit.spread_multiplier(self)


## Server simulates bots. Remote humans/bots on a client only apply visuals + footsteps.
func _physics_process(delta: float) -> void:
	_spawn_protect = maxf(_spawn_protect - delta, 0.0)
	_speed_tell_tick(delta)
	if Game._is_match_authority():
		if not Meteor.riding(self):
			_tick_style_track(delta)
		_check_kill_y()
	if is_bot:
		if Game.is_networked() and not multiplayer.is_server():
			_smooth_remote(delta) # #361: bots come from the same pose buffer as remote humans
			_tick_remote_anim(delta)
			_apply_remote_visual()
			_tick_feet(delta)
			return
		if _bot_brain:
			_bot_brain.physics_tick(delta)
		GravityBomb.drag(self, delta) # #620
		_tick_feet(delta)
		return
	if not is_local():
		_flush_remote_pose()
		_smooth_remote(delta)
		Meteor.drive(self, delta) # #619: up there every machine moves the body itself
		_tick_remote_anim(delta)
		_apply_remote_visual()
		_tick_feet(delta)
		return
	# The owner stamps its own clock with each pose, so every receiver has the send time (#365).
	_net_sent = Time.get_ticks_msec() + _clock_cheat_ms
	_view.tick_begin(self)
	# #141: a correction pulls the body toward the server's copy over a few frames; the movement tick
	# below runs from where it lands.
	if not Meteor.drive(self, delta):
		_tick_correction(delta)
		# The local human: one movement tick in phases (scripts/move_tick.gd).
		MoveTick.run(self, delta)
		GravityBomb.drag(self, delta) # #620
	_view.tick_end(self)
	_tick_interact()


## #161 Defuse: Interact held (plant / defuse). Only a change goes to the server; chat, pause and a
## dead body let go.
var _interact_held := false


func _tick_interact() -> void:
	var on := Game.is_defuse() and not is_dead and not Game.chat_open and not Game.pause_open \
		and InputMap.has_action("interact") and Input.is_action_pressed("interact")
	if on == _interact_held:
		return
	_interact_held = on
	Defuse.local_hold(Game, peer_id if peer_id != 0 else _owner_peer(), on)


## A step-up moves the body up in one frame. The camera starts that much lower and catches up
## over a few frames, so a curb reads as a step and not a snap.
var _step_view := 0.0
var _view := PawnView.new() # #591: draws the camera between two ticks
const STEP_VIEW_RATE := 18.0


func _smooth_step(climb: float) -> void:
	if climb > 0.0 and camera:
		_step_view = clampf(_step_view - climb, -StepUp.MAX_HEIGHT, 0.0)


func _tick_step_view(delta: float) -> void:
	if camera == null:
		return
	if _step_view < 0.0:
		_step_view = minf(_step_view * exp(-STEP_VIEW_RATE * delta) + 0.0001, 0.0)
	camera.position = Vector3(0.0, _step_view, 0.0) # the tick's own eye; PawnView draws it per frame


## Uses velocity when we simulate, otherwise position delta (puppets have velocity zeroed).
func _tick_feet(delta: float) -> void:
	PawnFeel.tick_feet(self, delta)


## Client-side bot transform from Game.sync_bot_poses (Synchronizer is off for bots).
## `stance` (optional, newer servers): [crouch, move_fx], so remote bots crouch, dive and wall-run visibly.
## `sent_ms` (#365): the server clock when the pose was made; 0 from an older server.
func apply_network_pose(pos: Vector3, yaw: float, pitch: float, stance: Array = [], sent_ms: int = 0) -> void:
	PawnNet.apply_network_pose(self, pos, yaw, pitch, stance, sent_ms)


## Where bots aim: chest height of the current stance (crouch is 1.0 m tall, not 1.8).
func aim_point() -> Vector3:
	return global_position + Vector3(0.0, lerpf(1.05, 0.6, crouch), 0.0)


## Centre of the drawn head for this stance.
func head_point() -> Vector3:
	return global_position + Vector3(0.0, lerpf(HEAD_STAND_Y, HEAD_CROUCH_Y, crouch), 0.0)


## Regen tick from the match authority (Game._tick_regen / sync_regen). No hurt flash or sound.
func apply_regen_hp(new_hp: float) -> void:
	if is_dead:
		return
	hp = new_hp
	if is_local():
		health_changed.emit(hp, MAX_HP)


## Teammates keep their tag through walls (where is my team). Enemies only show it in line of sight,
## so the tag is no wallhack and the UAV streak (minimap) is still the way to find them.
func _update_nametag(delta: float, force: bool = false) -> void:
	PawnNet.update_nametag(self, delta, force)


## World-only rays (players do not block) from the active camera to the head and the chest.
func _enemy_in_sight() -> bool:
	return PawnNet.enemy_in_sight(self)


## Remote human pose from $Sync (`net_pos`) plus its sender stamp (`net_sent_ms`): both arrive in one
## replication packet, so the push waits one tick until both halves are in (#365). On the server this is
## the #B1 claim check, not a buffered pose.
func _receive_net_pos(v: Vector3) -> void:
	if multiplayer.is_server() and not is_bot:
		_claim_rx = v
		_claim_rx_wait = true # judged when its stamp lands (see net_sent_ms), or on the next tick
		return
	_pose_rx_pos = v
	_pose_rx_dirty = true


## The stamp of a received human pose. The synchronizer sets its ALWAYS properties in config order, so
## net_pos (0) is already in when net_sent_ms (8) lands: push the pair now. Waiting for the next physics
## tick lost every pose but the last when a burst delivered several packets in one frame (#365).
func _on_pose_stamp(v: int) -> void:
	_pose_rx_sent = v
	if not _pose_rx_dirty:
		return
	_pose_rx_dirty = false
	PawnNet.push_remote_pose(self, _pose_rx_pos, v)


## Fallback: a pose whose stamp did not come with it (should not happen), pushed on the next tick.
func _flush_remote_pose() -> void:
	if _claim_rx_wait:
		# #141: a claim from a peer that sends no stamp (an older build): judge it on this tick.
		_claim_rx_wait = false
		PawnNet.accept_claim(self, _claim_rx, 0)
	if not _pose_rx_dirty:
		return
	_pose_rx_dirty = false
	PawnNet.push_remote_pose(self, _pose_rx_pos, _pose_rx_sent)


## #B1: the horizontal cap a claim is judged against, raised while Overdrive runs or a Gravity Bomb pulls.
func claim_h_cap() -> float:
	return NET_CLAIM_H_CAP * Overdrive.claim_cap_mult(self) + GravityBomb.claim_extra(self)


## #B1 server authority over position. Accept a claim only if the pawn could have reached it since the
## last accepted one; otherwise keep our own copy and send a correction (rate limited). Without this a
## modified client could teleport anywhere and shoot from there — and origin_plausible would agree,
## because it compares the shot against the position that same client just claimed.
func _accept_claim(v: Vector3, sent_ms := 0) -> void:
	PawnNet.accept_claim(self, v, sent_ms)


## Could a pawn have gone from where we have it to `v` in `dt` seconds?
func _claim_reachable(v: Vector3, dt: float) -> bool:
	return PawnNet.claim_reachable(self, v, dt)


## The server refused our claim: take its copy. A single correction glides over CORRECTION_GLIDE_S
## (#141) so a real desync does not read as a teleport; a repeat inside CORRECTION_SNAP_MS cuts.
func apply_position_correction(v: Vector3) -> void:
	corrections += 1
	var now := Time.get_ticks_msec()
	var repeat := now - _corr_last_ms <= CORRECTION_SNAP_MS
	_corr_last_ms = now
	_net_target = v
	_net_has = true
	_pose_buf.clear() # #361: the server's copy wins at once, no glide from our own buffer
	if _corr_left > 0.0 and not is_dead:
		# #141: a correction that lands while the glide is still running restarts the glide. The client
		# does not claim during the glide, so this is not a repeat offence and it must not become a cut.
		_corr_off = position - v
		_corr_left = CORRECTION_GLIDE_S
		return
	if repeat or is_dead:
		hard_corrections += 1
		_corr_left = 0.0
		_corr_off = Vector3.ZERO
		position = v
		return
	_corr_off = position - v # the body is pulled back by exactly this much, over the glide
	_corr_left = CORRECTION_GLIDE_S


## One step of the correction glide: the body moves toward the server's copy and the local simulation
## keeps running from where it lands, so a correction does not freeze the pawn.
func _tick_correction(delta: float) -> void:
	if _corr_left <= 0.0:
		return
	var before := _corr_left
	_corr_left = maxf(_corr_left - delta, 0.0)
	position -= _corr_off * ((before - _corr_left) / CORRECTION_GLIDE_S)
	_net_target = position
	if _corr_left <= 0.0:
		_corr_off = Vector3.ZERO


## LOS: the hands landed a bash and the body snaps to them. Both the server's copy and the owner's
## move here, so the claim check does not read the jump as a teleport and pull the body back.
## Velocity is dropped: the snap is a cut, not a carry. INF-safe (the caller checks).
func apply_snap(v: Vector3) -> void:
	PawnNet.apply_snap(self, v)


## LOS hand sounds, local machine only: leaving the body (pitch > 1) and snapping back (< 1).
func play_los_sfx(pitch: float) -> void:
	if _los_sfx == null:
		return
	_los_sfx.pitch_scale = pitch
	_los_sfx.play()


## Client-side glide of a remote human toward _net_target (frame-rate independent).
## A local teleport of the pawn (e.g. a respawn RPC) re-bases the target instead of being pulled back.
func _smooth_remote(delta: float) -> void:
	PawnNet.smooth_remote(self, delta)


func _apply_remote_visual() -> void:
	PawnNet.apply_remote_visual(self)



func is_sliding() -> bool:
	return _sliding


func _try_start_slide(on_floor: bool, locked: bool) -> void:
	Movement.try_start_slide(self, on_floor, locked)


func _finish_slide() -> void:
	Movement.finish_slide(self)


func _update_stance(delta: float, _on_floor: bool) -> void:
	PawnBody.update_stance(self, delta, _on_floor)


func _apply_stance() -> void:
	PawnBody.apply_stance(self)


func _pose_figure() -> void:
	PawnBody.pose_figure(self)


## Schildplaat (#144) and Crystal Shield (#617): every change of armour comes through here, on every
## machine. It is gone when you die.
func set_armour(v: float) -> void:
	var before := armour
	armour = clampf(v, 0.0, CrystalShield.MAX_ARMOUR)
	CrystalShield.on_armour(self, before)
	armour_changed.emit(armour)


## A pickup did something to this pawn: a short HUD flash in its colour plus a chime.
func play_pickup_flash(t: StringName) -> void:
	PawnBody.play_pickup_flash(self, t)


## Herstelkern / Schildplaat on a remote pawn (#144): HP and armour without any hurt feedback.
func apply_vitals(hp_now: float, armour_now: float) -> void:
	hp = hp_now
	set_armour(armour_now)
	if is_local():
		health_changed.emit(hp, MAX_HP)


## Herstelkern (#144): HP went up without damage, so only the HUD needs telling.
func apply_heal_visual(hp_now: float) -> void:
	apply_vitals(hp_now, armour)


## 0..1 through the current reload, 0 when the weapon is not reloading (#164).
func reload_amt() -> float:
	return weapon.reload_anim() if weapon else 0.0


## #252: which reload style the body's left hand should play. Remote pawns take the style from the
## synced reload, so their body matches the shooter's gun.
func reload_style() -> StringName:
	return weapon.reload_style_now() if weapon else &"mag"


## A knife leaves the hand: the body does the overhand flick too, so other players (and the killcam)
## see a throw instead of a standing figure (#25). Local view: Weapon.play_throw().
func play_throw_anim() -> void:
	_throw_t = THROW_ANIM_TIME


## 0..1 through the throw: wind up, then snap forward. Visual only.
func throw_amt() -> float:
	return PawnBody.throw_amt(self)


## The landing roll as a rotation for the body, the same forward flip the local camera does (#205).
## 0 outside a roll, so a body that is not tumbling reads as flat.
func roll_flip() -> float:
	return PawnBody.roll_flip(self)


## Puts the head marker (the hit target) on the stance's head height and hands the synced state to
## the crystal body (CrystalBody/BodyPose), which poses itself every frame. Static so the killcam
## ghosts (a copy of BodyMesh) use it too; they only know `crouch`.
static func pose_body(body: Node3D, crouch_amt: float, fx := MOVE_NONE, flip := 0.0, throw_amt := 0.0, reload := 0.0, reload_kind: StringName = &"mag") -> void:
	PawnBody.pose_body(body, crouch_amt, fx, flip, throw_amt, reload, reload_kind)


func _ceiling_blocked() -> bool:
	return PawnBody.ceiling_blocked(self)


func _friction(vel: Vector3, delta: float) -> Vector3:
	return Movement.friction(vel, delta)


func _friction_amount(vel: Vector3, delta: float, friction: float) -> Vector3:
	return Movement.friction_amount(vel, delta, friction)


func _air_accelerate(vel: Vector3, wish: Vector3, wish_speed: float, delta: float) -> Vector3:
	return Movement.air_accelerate(vel, wish, wish_speed, delta)


## Source ClipVelocity: drop the part of `vel` that goes into the plane.
static func clip_to_plane(vel: Vector3, normal: Vector3) -> Vector3:
	var into := vel.dot(normal)
	if into >= 0.0:
		return vel
	return vel - normal * into


func _note_surf_contact() -> void:
	Movement.note_surf_contact(self)


func is_surfing() -> bool:
	return _surf_t > 0.0 and not is_on_floor()


func _begin_carry() -> void:
	Movement.begin_carry(self)


func _boost_through_strips() -> void:
	Movement.boost_through_strips(self)


func _tick_strip_cd(delta: float) -> void:
	Movement.tick_strip_cd(self, delta)


## Hip FOV while running. Speed FX on: the extra FOV scales with horizontal speed from sprint on
## (speed_fov_extra), so a surf or a dive widens the view and walking does not. Speed FX off: the old
## plain sprint flag plus the carry stack. ADS clears it either way; Game.fov stays the hip base.
func _apply_carry_fov() -> void:
	PawnFeel.apply_carry_fov(self)


## Horizontal speed the FOV kick, the wind and the speed lines all scale with.
func _hspeed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Speed FX: extra hip FOV for a horizontal speed. 0 below sprint, SPEED_FOV_AT_SPRINT at sprint
## itself, SPEED_FOV_MAX at CARRY_MAX. Pure, so the headless check can call it without a pawn.
## SPEED_FOV_EPS keeps a real sprint at the kick: the velocity vector is float32, so 11.4 m/s
## measures a hair under SPRINT_SPEED and an exact compare would leave sprinting without the kick.
static func speed_fov_extra(hspeed: float) -> float:
	if hspeed < SPEED_FOV_REF - SPEED_FOV_EPS:
		return 0.0
	var t := clampf((hspeed - SPEED_FOV_REF) / (SPEED_FOV_FULL - SPEED_FOV_REF), 0.0, 1.0)
	return minf(lerpf(SPEED_FOV_AT_SPRINT, SPEED_FOV_MAX, t), FOV_EXTRA_CAP)


## Speed FX: 0..1 speed-line intensity for a horizontal speed.
static func speed_lines_intensity(hspeed: float) -> float:
	return clampf((hspeed - SPEED_LINES_START) / (SPEED_LINES_FULL - SPEED_LINES_START), 0.0, 1.0)


## Speed FX: 0..1 wind level for a horizontal speed.
static func speed_wind_level(hspeed: float) -> float:
	return clampf((hspeed - WIND_START) / (WIND_FULL - WIND_START), 0.0, 1.0)


## Speed FX: how far the camera dips for a landing at `fall_speed` m/s (positive, rad, negative =
## looking down). 0 below LAND_CAM_MIN_SPEED, capped at LAND_CAM_DIP_MAX. Pure.
static func speed_land_dip(fall_speed: float) -> float:
	if fall_speed < LAND_CAM_MIN_SPEED:
		return 0.0
	return -minf((fall_speed - LAND_CAM_MIN_SPEED) * LAND_CAM_DIP_PER_MS, LAND_CAM_DIP_MAX)


## Strip boxes are scaled Node3Ds (group speed_strip). Local space is the unit cube around the origin.
static func segment_hits_strip(strip: Node3D, a: Vector3, b: Vector3) -> bool:
	if strip == null:
		return false
	var inv := strip.global_transform.affine_inverse()
	var la := inv * a
	var lb := inv * b
	var t0 := 0.0
	var t1 := 1.0
	var delta := lb - la
	for axis in 3:
		var p := la[axis]
		var dir := delta[axis]
		if absf(dir) < 0.00001:
			if p < -0.5 or p > 0.5:
				return false
			continue
		var ta := (-0.5 - p) / dir
		var tb := (0.5 - p) / dir
		if ta > tb:
			var swap := ta
			ta = tb
			tb = swap
		t0 = maxf(t0, ta)
		t1 = minf(t1, tb)
		if t0 > t1:
			return false
	return true


# ---------------------------------------------------------------------------------------------
# Style tracking (shared/style_track.gd). The track owns the turn history, the air time and the
# movement claims; these wrappers keep the names the rest of the game and the checks call, and keep
# `air_time` readable here (tricks.gd and throwing_knife.gd ask the pawn for it).


## Match authority, once per tick: turn history, air time and the move claims.
func _tick_style_track(delta: float) -> void:
	if _style == null:
		return
	_style.tick(delta)
	air_time = _style.air_time


## Is a claimed movement trick backed by what the authority can see for itself (#B2)?
func _claim_backed(fx: int) -> bool:
	return _style != null and _style.claim_backed(fx)


## Match authority (#80/#81): movement the server saw on this pawn just now (synced move_fx/walljumps).
func style_wallrun() -> bool:
	return _style != null and _style.wallrun()


## A wall jump within WALLJUMP_RECENT, still in the air from it.
func style_walljump() -> bool:
	return _style != null and _style.walljump()


func style_dive() -> bool:
	return _style != null and _style.dive()


func style_roll() -> bool:
	return _style != null and _style.roll()


func style_grapple() -> bool:
	return _style != null and _style.grapple()


## Match authority: surfing right now (or within Style.SURF_RECENT).
func style_surfing() -> bool:
	return _style != null and _style.surfing()


## Match authority: how far we fell, while falling or just after landing (0 otherwise).
func style_drop() -> float:
	return _style.drop() if _style != null else 0.0


## Largest one-way turn in degrees during the last `window` seconds (match authority).
func spin_degrees(window: float = Style.SPIN_WINDOW) -> float:
	return _style.spin_degrees(window) if _style != null else 0.0


func _accelerate(vel: Vector3, wish: Vector3, wish_speed: float, accel: float, delta: float) -> Vector3:
	return Movement.accelerate(vel, wish, wish_speed, accel, delta)


# ---------------------------------------------------------------------------------------------
# Wallrun + wall jump (#80)


func is_wallrunning() -> bool:
	return _wallrunning


func _wallrun_horiz(horiz: Vector3, wish: Vector3, delta: float) -> Vector3:
	return Movement.wallrun_horiz(self, horiz, wish, delta)


func _find_wall() -> Dictionary:
	return Movement.find_wall(self)


func _tick_wallrun(delta: float, input_vec: Vector2, locked: bool) -> void:
	Movement.tick_wallrun(self, delta, input_vec, locked)


func _end_wallrun() -> void:
	Movement.end_wallrun(self)


func _wall_jump() -> void:
	Movement.wall_jump(self)


# ---------------------------------------------------------------------------------------------
# Grapple (shared/grapple.gd): press to anchor, hold to be pulled, let go to fly on.


## m the first-person left hand leaves the gun toward the anchor (the view hands are 0.6 scale).
const GRAPPLE_VIEW_ARM := 0.22


func is_grappling() -> bool:
	return _grapple.active


func grapple_cooldown() -> float:
	return _grapple.cd


## The chest: where the rope pulls and where its line of sight is traced.
func _grapple_chest() -> Vector3:
	return global_position + Vector3.UP * Grapple.CHEST


## Anchor at `at` and start pulling (the press, and the checks).
func start_grapple(at: Vector3, on_floor := false) -> void:
	_grapple.begin(at)
	_after_grapple_start(on_floor)


func _after_grapple_start(on_floor: bool) -> void:
	if is_local():
		PadInput.rumble(0.5, 0.25, 0.14)
	if on_floor:
		velocity.y = maxf(velocity.y, Grapple.GROUND_LIFT) # off the floor, or friction eats the pull
	if _wallrunning:
		_end_wallrun() # a grapple off a wall leaves the wall


## The key, once per tick: a press fires the anchor ray from the eye along the aim.
func _tick_grapple_input(on_floor: bool, locked: bool, delta: float) -> void:
	_grapple.tick_cooldown(delta)
	if is_dead or locked or not Input.is_action_just_pressed("grapple"):
		return
	var eye := camera.global_position if camera else global_position + Vector3.UP * STAND_EYE
	var aim := -camera.global_transform.basis.z if camera else -transform.basis.z
	var ex: Array[RID] = [get_rid()]
	if _grapple.try_start(get_world_3d().direct_space_state, eye, aim, ex):
		_after_grapple_start(on_floor)


## After the tick's own movement: end the pull if it is over, else pull. A wallrun or a dive that
## started this tick takes over (the grapple carried you into it), the key comes off, the line is cut.
func _apply_grapple_pull(delta: float) -> void:
	tick_grapple_pull(delta, (not is_dead) and Input.is_action_pressed("grapple"))
	# #381: the owner publishes its aim so other screens (and the killcam) can see it; a remote copy
	# keeps what the wire delivered.
	if is_local() and weapon != null:
		ads_amt = weapon.ads_amt()


## One tick of the pull with the key state given: the human's comes from Input, a bot's from its
## brain (#323: on a server, Input is whoever sits at that keyboard). Publishes grappling/grapple_at.
func tick_grapple_pull(delta: float, held: bool) -> void:
	if _grapple.active:
		var ex: Array[RID] = [get_rid()]
		if is_dead or _wallrunning or _diving or _grapple.should_end(global_position, held, get_world_3d().direct_space_state, ex):
			_grapple.release()
		else:
			_grapple.t += delta
			velocity = Grapple.pull(velocity, _grapple_chest(), _grapple.anchor, delta)
	grappling = _grapple.active
	if grappling:
		grapple_at = _grapple.anchor


## Every machine, every frame: the rope from the reaching hand to the anchor, and the hand itself.
func _draw_grapple() -> void:
	PawnBody.draw_grapple(self)


# ---------------------------------------------------------------------------------------------
# Dive + roll (#81)


func is_diving() -> bool:
	return _diving


func is_rolling() -> bool:
	return _roll_t > 0.0


## True while a landing roll may not be cut short by a jump (#249): the landing frame itself, where
## the roll timer has not started yet because _tick_dive_roll runs later in the same tick (_diving is
## still true), and the first ROLL_JUMP_LOCK seconds of the roll. Only the grounded jump branch asks;
## the wall-jump path in the air is untouched, so it ignores the lock by construction.
func _roll_jump_locked() -> bool:
	if _diving:
		return true
	return _roll_t > ROLL_TIME - ROLL_JUMP_LOCK


## Jumping out of a landing roll keeps the direction but not the dive speed (#249): rolling the roll
## out is what pays ROLL_CARRY. The jump tick counts as air (no ground friction), so without this the
## whole DIVE_MAX carried into the hop.
func _cap_roll_jump_speed() -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z)
	var sp := h.length()
	if sp <= SPRINT_SPEED:
		return
	var k := SPRINT_SPEED / sp
	velocity.x = h.x * k
	velocity.z = h.z * k


func _try_air_dive(on_floor: bool, locked: bool) -> void:
	Movement.try_air_dive(self, on_floor, locked)


func _start_dive(from_ground: bool) -> void:
	Movement.start_dive(self, from_ground)


func _tick_dive_roll(delta: float) -> void:
	Movement.tick_dive_roll(self, delta)


## Synced state + the camera: tilt away from the wall, a forward flip while rolling.
## Remote pawns never run the local movement tick, so nothing would ever expire their roll and throw
## timers: the body would stay flipped after the synced move_fx has moved on (#236). They are also
## shorter than a snapshot interval, so they run here at full tick rate instead.
func _tick_remote_anim(delta: float) -> void:
	_roll_t = maxf(_roll_t - delta, 0.0)
	_throw_t = maxf(_throw_t - delta, 0.0)


func _tick_move_fx(delta: float) -> void:
	PawnFeel.tick_move_fx(self, delta)


## Speed FX, local player only (Game.speed_fx): the landing camera dip and its easing back to 0.
## Runs right after _tick_move_fx, so the dip is added on top of whatever pitch the dive or the roll
## asked for and never fights it. A dive roll already pitches the camera, so it skips the dip.
## The FOV kick lives in _apply_carry_fov; the speed lines and the wind latch onto this tick too.
func _tick_speed_fx(delta: float) -> void:
	PawnFeel.tick_speed_fx(self, delta)


## Speed FX: eases the speed-lines overlay toward `target` (0..1). A missing overlay (headless,
## dedicated server) is not an error: there is simply nothing on screen to draw on.
func _tick_speed_lines(target: float, delta: float) -> void:
	PawnFeel.tick_speed_lines(self, target, delta)


## The wind wav has no loop point of its own (the wav importer's loop params do not survive the
## import here), so the copy the local pawn plays is looped in code: forward, whole file.
static func looped_wind() -> AudioStreamWAV:
	var s := (WIND_LOOP as AudioStreamWAV).duplicate() as AudioStreamWAV
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	# Frames, not bytes: 16-bit mono is 2 bytes a frame, 8-bit mono 1, and either is doubled in stereo.
	var per_frame := 2 if s.format == AudioStreamWAV.FORMAT_16_BITS else 1
	if s.stereo:
		per_frame *= 2
	s.loop_end = s.data.size() / maxi(per_frame, 1)
	return s


## Speed FX wind: one looped player, louder and a little higher with speed, stopped when slow.
## Local pawn only, so it is on the SFX bus (the Effects slider) and never on the Enemies bus.
func _tick_wind(level: float) -> void:
	PawnFeel.tick_wind(self, level)


## A fresh life: the style track (turn history, air time, move claims) and the movement state that
## belongs with it. Not just the track — respawn uses this, and a wallrun counter or a jump buffer left
## over from the death would carry into the new life. The name is historical; the checks call it too.
func _reset_style_track() -> void:
	if _style == null:
		_style = StyleTrack.new(self)
	else:
		_style.reset()
	air_time = 0.0
	_jump_buffer = 0.0
	_coyote_t = 0.0
	_wallrunning = false
	_wall_key = ""
	_wall_off_t = 10.0
	_wallruns_air = 0
	_diving = false
	_dive_used = false
	_dive_cd = 0.0
	_slide_cd = 0.0
	_slide_kick = 0.0
	_slide_kick_cd = 0.0
	_slide_buffer = 0.0
	_dive_fade_left = 0.0
	_roll_t = 0.0
	_carry_t = 0.0
	_surf_t = 0.0
	_was_surfing = false
	_grapple.reset()
	_mantle.reset()
	grappling = false
	_strip_cd.clear()
	_strip_prev = Vector3.INF
	move_fx = MOVE_NONE
	if camera:
		camera.move_pitch = 0.0
		camera.move_roll = 0.0
