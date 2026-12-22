extends Node
## #384, server half: a dedicated server whose bots stand still in the open around the client, so the
## client half (check_net_los) tests the LOS chain and not whether a bot happens to walk by, or shoots
## first. Launching, bashing, the chain and its clock all still run through the real server.
## Started by tools/net_los.sh; not a check on its own.
const DISTS := [7.0, 8.0, 6.0] # m from the client's body: inside check_net_los' 9 m, outside bash range
const DIRS := 24
const APART := 3.5 # m between two bots

var _spots: Array[Vector3] = []
var _watch: Node = (load("res://tools/_los_watch.gd") as GDScript).new() # its verdicts are read by net_los.sh


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	add_child(_watch)


func _physics_process(_delta: float) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.get_peers().is_empty():
		return
	_watch.peer = multiplayer.get_peers()[0]
	var me: Player = Game.player_for_peer(_watch.peer)
	if me == null or me.is_dead or Game.play_locked() or not Game._round_active:
		return
	var bots: Array = Game.players().filter(func(p: Player) -> bool: return p.is_bot)
	if _spots.is_empty():
		_spots = _open_spots(me, bots.size())
		print("NET LOS SERVER: %d open spots for %d bots" % [_spots.size(), bots.size()])
	for i in mini(bots.size(), _spots.size()):
		var b: Player = bots[i]
		b._bot_brain = null # no walking, no shooting
		b._spawn_protect = 0.0
		if not b.is_dead:
			b.global_position = _spots[i]
			b.velocity = Vector3.ZERO


## Spots with floor under them and nothing between them and the client's eyes, or between each other.
func _open_spots(me: Player, n: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var space := me.get_world_3d().direct_space_state
	var skip: Array[RID] = []
	for p in Game.players():
		skip.append(p.get_rid())
	for dist in DISTS:
		for i in DIRS:
			var a := TAU * float(i) / float(DIRS)
			var at := me.global_position + Vector3(cos(a), 0.0, sin(a)) * float(dist)
			var chest := at + Vector3.UP * 1.0
			var down := PhysicsRayQueryParameters3D.create(chest, at + Vector3.DOWN * 0.5, 0xFFFFFFFF, skip)
			var floor_hit := space.intersect_ray(down)
			if floor_hit.is_empty() or not _clear(space, me.global_position + Vector3.UP * 1.3, chest, skip):
				continue
			if out.any(func(o: Vector3) -> bool: return o.distance_to(at) < APART or not _clear(space, o + Vector3.UP, chest, skip)):
				continue
			out.append(floor_hit.position)
			if out.size() == n:
				return out
	return out


func _clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, skip: Array[RID]) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, skip)).is_empty()
