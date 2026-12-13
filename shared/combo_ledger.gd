class_name ComboLedger
extends RefCounted
## Combo bookkeeping (#84) and style awarding, pulled out of Game (shared/game.gd).
## Static helpers only: Game keeps the state (_combos, _style_chain, best_trick, scores) and every
## @rpc (sync_combo, sync_trick), so node paths and the network protocol stay the same.


## Points (with the chain multiplier) onto the killer's style; tell everyone; remember the round's best
## trick for the final killcam.
static func award_style(game: Node, kill_info: Dictionary, tricks_in: Array[StringName]) -> void:
	var k := int(kill_info.k)
	var tricks: Array[StringName] = tricks_in.duplicate()
	var bank := 0
	var c: Dictionary = game._combos.get(k, {})
	if Combo.active(c):
		bank = Combo.value(c) # #84: the kill lands the combo
		tricks.append(Style.COMBO)
		end(game, k, "landed", bank)
	var now := Time.get_ticks_msec() / 1000.0
	var chain := Tricks.next_chain(game._style_chain, k, now)
	var pts := Style.award(tricks, chain) + bank # chain multiplier on the kill tricks only, never on the combo
	# #388: Overdrive makes every kill count double for style (the combo bank included: it is the kill).
	pts = Overdrive.style_points(game.player_for_peer(k), pts)
	var mult := Style.chain_multiplier(chain)
	var total := pts + (int(game.scores[k].get("style", 0)) if game.scores.has(k) else 0)
	game._trick_seq += 1
	# Best trickshot = the biggest single landed combo (its payout, points × multiplier) of the round, over
	# all players. Kills without a combo only count while nobody has landed one yet. Before this a plain
	# trick kill with a chain multiplier (e.g. a bot's HOSE + RUN & GUN ×2) could beat a bigger combo.
	var victim_is_bot := int(kill_info.v) < 0 # bots have negative peer ids
	var killer_is_bot := int(kill_info.k) < 0
	var is_best := Tricks.is_best(game.best_trick, game._round_active, bank, pts, victim_is_bot, killer_is_bot)
	if is_best:
		var bt: Dictionary = kill_info.duplicate()
		bt["pts"] = pts
		bt["bank"] = bank
		bt["tags"] = Style.label(tricks) # #88: with COMBO, so a combo-landing best does not look like a plain kill
		bt["trick_id"] = game._trick_seq
		bt["vbot"] = victim_is_bot # #149: player kills outrank bot kills at the same payout
		bt["kbot"] = killer_is_bot # #358: a human's kill outranks a bot's at the same payout
		game.best_trick = bt
	# #494: in a style mode the style just earned also feeds the streak counter.
	if game.is_style_mode():
		game._bump_style(k, pts)
	var packed := Style.pack(tricks)
	game._apply_trick(k, int(kill_info.v), packed, pts, mult, total, game._trick_seq, is_best)
	if game.is_networked():
		game.sync_trick.rpc(k, int(kill_info.v), packed, pts, mult, total, game._trick_seq, is_best)


## Match authority: a move (slide, surf, wallrun, ...) extends or starts the peer's combo.
static func move(game: Node, peer_id: int, move_id: StringName) -> void:
	if not game._is_match_authority() or not game._round_active or game.play_locked() or not game.scores.has(peer_id):
		return
	var c: Dictionary = game._combos.get(peer_id, {})
	if not Combo.active(c):
		c = Combo.fresh()
	if Combo.add_move(c, move_id) <= 0:
		return
	# #151: style modes pay more per move the longer you stay alive and keep killing (streak resets on death).
	if game.is_style_mode():
		# #494: in a style mode the factor reads its own kill counter (the streak counter counts style
		# there); everywhere else it reads streak_progress exactly as before, so TDM is unchanged.
		var kp := int(game.kill_progress.get(peer_id, 0)) if game.is_style_mode() else int(game.streak_progress.get(peer_id, 0))
		c["kf"] = Combo.streak_factor(kp)
	game._combos[peer_id] = c
	send(game, peer_id, c, "build", 0)


## Death, a timeout, a landing: the combo is over either way.
static func end(game: Node, peer_id: int, state: String, banked: int) -> void:
	var c: Dictionary = game._combos.get(peer_id, {})
	game._combos.erase(peer_id)
	if c.is_empty():
		return
	send(game, peer_id, c, state, banked)


## Match authority: drains every combo timer; surfing holds it (#89).
static func tick(game: Node, delta: float) -> void:
	if game._combos.is_empty() or not game._is_match_authority():
		return
	for id in game._combos.keys():
		var c: Dictionary = game._combos[id]
		# #89: surfing holds the clock (a long surf is the trick, not a pause). The HUD shows it frozen.
		var pawn: Player = game.player_for_peer(int(id))
		var surfing := pawn != null and not pawn.is_dead and pawn.style_surfing()
		if surfing != bool(c.get("frozen", false)):
			c["frozen"] = surfing
			send(game, int(id), c, "build", 0) # "frozen" while c.frozen, see send
		if surfing:
			continue
		c.t = float(c.t) - delta
		if float(c.t) <= 0.0:
			end(game, id, "bailed", 0)


## Sends a combo state to its owner (locally or by RPC), and to the spectators who follow it.
static func send(game: Node, peer_id: int, c: Dictionary, state: String, banked: int) -> void:
	if state == "build" and bool(c.get("frozen", false)):
		state = "frozen" # a move while surfing: new points, the timer is still held
	var args := [int(c.get("pts", 0)), Combo.total_mult(c), maxf(float(c.get("t", 0.0)), 0.0), Combo.label(c), state, banked]
	# Only the owner's own HUD ever needs this. Offline the server simulates every pawn, and this used
	# to fire for all of them, so the player watched the bots' combo counters on their own screen.
	if peer_id == game.multiplayer.get_unique_id():
		game._apply_combo(args)
	elif game.is_networked() and peer_id > 0 and peer_id in game.multiplayer.get_peers():
		game.sync_combo.rpc_id(peer_id, args)
	Spectator.forward_combo(game, peer_id, args) # #431: ook naar wie deze speler als kijker volgt
