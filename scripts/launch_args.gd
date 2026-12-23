class_name LaunchArgs
extends RefCounted
## Command line after `--` (#106): --server, --port, --connect host[:port], --name, --map, --mode, --kills,
## --style, --time, --bots, --bot-difficulty, --bots-allies, --bots-enemies, --spectate (#431: watch
## instead of play), --spectators N (spectator slots on a server), #425: --master (run the master server
## instead of the game), --master-port N, --public-ip A.B.C.D (the master lists LAN announcers under this
## address), --master-server host:port ("none" = no master), --private (a dedicated server stays off the
## online list). Unknown values print a hint and keep
## the default. --bots-allies/--bots-enemies are stored for the menu and a listen host; a dedicated
## server always fills by balance, so they change nothing there.


## Parses the user args after `--` into a Dictionary with defaults for anything missing.
static func parse(args: PackedStringArray) -> Dictionary:
	var out := {"trials": -1, "style_trial": false, "play_clip": "", "tutorial": -1, "server": false, "port": Game.DEFAULT_PORT, "connect": "", "name": "", "map": &"", "mode": -1, "kills": -1, "style": -1, "time_min": -1, "bots": -1, "bot_difficulty": -1, "bots_allies": -1, "bots_enemies": -1, "spectate": false, "spectators": -1, "master": false, "master_port": MasterLink.DEFAULT_PORT, "public_ip": "", "master_server": "", "private": false}
	var i := 0
	while i < args.size():
		var a := args[i]
		match a:
			"--server":
				out.server = true
			"--spectate":
				out.spectate = true # #431: met --connect komen kijken in plaats van spelen
			"--master":
				out.master = true
			"--master-port":
				i += 1
				if i < args.size():
					out.master_port = int(args[i])
			"--public-ip":
				i += 1
				if i < args.size():
					out.public_ip = args[i]
			"--master-server":
				i += 1
				if i < args.size():
					out.master_server = args[i]
			"--private":
				out.private = true
			"--spectators":
				i += 1
				if i < args.size():
					out.spectators = int(args[i]) # #431: kijkerplaatsen op de server (standaard 2)
			"--port":
				i += 1
				if i < args.size():
					out.port = int(args[i])
			"--connect":
				i += 1
				if i < args.size():
					var raw := args[i]
					if raw.contains(":"):
						var parts := raw.split(":")
						out.connect = parts[0]
						out.port = int(parts[1])
					else:
						out.connect = raw
			"--name":
				i += 1
				if i < args.size():
					out.name = args[i]
			"--map":
				i += 1
				if i < args.size():
					out.map = Maps.parse(args[i])
					if out.map == &"":
						printerr("Unknown --map '%s'. Maps: %s" % [args[i], ", ".join(Maps.ORDER)])
			"--mode":
				i += 1
				if i < args.size():
					out.mode = Game.parse_mode(args[i])
					if out.mode < 0:
						printerr("Unknown --mode '%s'. Use tdm, ffa, style-tdm or style-ffa." % args[i])
			"--kills":
				i += 1
				if i < args.size():
					out.kills = int(args[i])
			"--style":
				i += 1
				if i < args.size():
					out.style = int(args[i])
			"--time":
				i += 1
				if i < args.size():
					out.time_min = int(args[i])
			"--bots":
				i += 1
				if i < args.size():
					out.bots = int(args[i])
			"--bots-allies":
				i += 1
				if i < args.size():
					out.bots_allies = int(args[i])
			"--bots-enemies":
				i += 1
				if i < args.size():
					out.bots_enemies = int(args[i])
			"--bot-difficulty":
				i += 1
				if i < args.size():
					out.bot_difficulty = Game.parse_bot_difficulty(args[i])
					if out.bot_difficulty < 0:
						push_warning("--bot-difficulty: use easy, medium or hard (got %s)" % args[i])
			"--tutorial":
				out.tutorial = 0
				if i + 1 < args.size() and not String(args[i + 1]).begins_with("--"):
					out.tutorial = int(args[i + 1])
			"--trials":
				# #325: start direct in Trials op de gegeven lijn (zonder waarde: lijn 0).
				out.trials = 0
				if i + 1 < args.size() and args[i + 1].is_valid_int():
					i += 1
					out.trials = int(args[i])
			"--style-trial":
				# #325: start direct in de style-trial (op --map).
				out.style_trial = true
			"--play-clip":
				# #427: speel een bewaarde clip af en sluit daarna af. Met --write-movie ervoor (een
				# engine-argument) wordt het een video; zo doet de VIDEO-knop in Clips het ook.
				if i + 1 < args.size():
					i += 1
					out.play_clip = str(args[i])
			"--test-overdrive":
				# Test only (#388): a server that charges every human with Overdrive, so the
				# two-process check can start the buff without grinding seven kills.
				out.test_overdrive = true
			"--test-streak":
				# Test only (#617): the same for any streak, by catalog id, with commas between them.
				if i + 1 < args.size():
					i += 1
					out.test_streaks = args[i].split(",", false)
			"--test-los":
				# Test only (#384): a server that hands every human the LOS charge at spawn, so the
				# two-process net check can chain kills without grinding seven first.
				out.test_los = true
		i += 1
	return out
