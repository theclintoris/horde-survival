extends RefCounted
class_name CoopGuest

## The guest half of a co-op run. It owns no simulation: every position, every
## health bar and every enemy it shows arrived in a host state message. Its job
## is to turn those rows into bodies, keep the local hero responsive, and let
## every other body catch up to the newest row instead of teleporting.

## A body further than this from the host's position in one state is snapped:
## small differences are interpolated, a real disagreement is corrected.
const CORRECTION_DISTANCE := 0.75
## How hard a replicated body chases the newest position each second. The clamp
## covers a hitch frame; at twenty hertz this reads as motion, not a teleport.
const POSE_RATE := 10.0
## A body that vanished from the state stays hidden this long, so one dropped
## datagram does not pop it out of the world, and is then freed.
const MISSING_SECONDS := 2.0

var transport: Transport = null
var local_id := 0
var main: Main = null
## Enemy bodies by the host's enemy wire id.
var actors: Dictionary = {}
var last_state: Dictionary = {}
## Interpolation state per replicated body. Enemies are keyed `e<wire id>` and
## remote players `p<player id>` because the host numbers those two id spaces
## independently; one shared key would let a player pose overwrite an enemy.
var posers: Dictionary = {}
## Runes and the boss row are stored for the HUD; the guest does not resolve
## them. A boss is ignored until the HUD line learns to draw one.
var runes: Array = []
var boss: Dictionary = {}
var paused := false

var _missing_at: Dictionary = {}
var _remote_bodies: Dictionary = {}
var _actor_root: Node3D = null

func attach(main_node: Main, t: Transport) -> void:
	main = main_node
	transport = t
	if main == null or main.party == null or main.party.members.is_empty():
		return
	var mine: PartyMember = main.party.members[0]
	local_id = mine.id
	if t == null:
		return
	if t.local_id > 0:
		mine.id = t.local_id
		local_id = t.local_id
	if not t.received.is_connected(on_bytes):
		t.received.connect(on_bytes)

func on_bytes(bytes: PackedByteArray) -> void:
	var decoded := CoopProtocol.decode(bytes)
	if not bool(decoded.get("ok", false)):
		return
	var state: Dictionary = decoded.get("state", {})
	if CoopProtocol.kind_of(state) != CoopProtocol.KIND_STATE:
		return
	apply(state)

func apply(state: Dictionary) -> void:
	last_state = state
	if main == null:
		return
	_apply_players(state.get("players", []))
	_apply_enemies(state.get("enemies", []))
	_apply_gems(state.get("gems", []))
	var rune_rows: Variant = state.get("runes", [])
	runes = rune_rows if rune_rows is Array else []
	var boss_row: Variant = state.get("boss", {})
	boss = boss_row if boss_row is Dictionary else {}
	paused = bool(state.get("paused", false))
	_expire_missing()

## The local body is corrected against the host; every other body takes the row
## as an interpolation target. A body created by this state is placed at once so
## the first frame after a join is already in the right room.
func _apply_players(rows: Array) -> void:
	for row in rows:
		if not row is Array or row.size() < 13:
			continue
		var id := int(row[0])
		var member: PartyMember = main.party.member(id)
		var fresh := member == null
		if fresh:
			member = main.make_member(id, str(row[1]))
			if member == null:
				continue
			main.party.add(member)
		var body := member.wizard
		if body == null:
			continue
		if body.get_parent() == null:
			main.add_child(body)
		var at := Vector3(float(row[2]), 0.0, float(row[3]))
		if id == local_id:
			_set_place(body, correction_for(id, _place(body), at))
		else:
			_remote_bodies[id] = body
			if fresh:
				_set_place(body, at)
			_remember_pose("p%d" % id, body, at)
		body.max_health = float(row[5])
		body.health = float(row[4])
		body.shield = float(row[6])
		member.state = clampi(int(row[9]), PartyMember.State.ALIVE, PartyMember.State.OUT)
		member.deaths = int(row[10])
		member.revive_progress = float(row[11])
		body.visible = member.state == PartyMember.State.ALIVE

## Enemy bodies are presentation only: no collision, no AI, no spawner. A body
## missing from the newest state is hidden and kept for two seconds so a single
## lost datagram does not make the horde flicker.
func _apply_enemies(rows: Array) -> void:
	var seen: Dictionary = {}
	for row in rows:
		if not row is Array or row.size() < 7:
			continue
		var id := int(row[0])
		seen[id] = true
		_missing_at.erase(id)
		var at := Vector3(float(row[2]), 0.0, float(row[3]))
		var body: Node3D = actors.get(id)
		if not is_instance_valid(body):
			body = _make_actor(id, row)
			if body == null:
				continue
			actors[id] = body
			_set_place(body, at)
		_remember_pose("e%d" % id, body, at)
		body.visible = true
		var enemy := body as Enemy
		if enemy != null:
			enemy.health = enemy.max_health * clampf(float(row[4]), 0.0, 1.0)
	for id in actors.keys():
		if seen.has(int(id)):
			continue
		var body: Node3D = actors[id]
		if not is_instance_valid(body):
			actors.erase(id)
			continue
		body.visible = false
		if not _missing_at.has(int(id)):
			_missing_at[int(id)] = Time.get_ticks_msec()

func _make_actor(id: int, row: Array) -> Enemy:
	var body := Main.ENEMY_SCENE.instantiate() as Enemy
	if body == null:
		return null
	body.name = "Enemy%d" % id
	body.configure(int(row[1]))
	body.set_physics_process(false)
	body.collision_layer = 0
	body.collision_mask = 0
	if bool(row[5]):
		var index := clampi(int(row[6]), 0, Spawner.ELEMENTS.size() - 1)
		body.make_elite(Spawner.ELEMENTS[index])
	else:
		body.max_health = body.base_health
		body.health = body.max_health
	_actor_root_node().add_child(body)
	return body

func _actor_root_node() -> Node3D:
	if is_instance_valid(_actor_root):
		return _actor_root
	_actor_root = Node3D.new()
	_actor_root.name = "GuestActors"
	main.add_child(_actor_root)
	return _actor_root

func _apply_gems(rows: Array) -> void:
	if main.gem_view == null:
		return
	var gems: Array = []
	for row in rows:
		if not row is Array or row.size() < 3:
			continue
		gems.append({
			"position": Vector3(float(row[0]), 0.0, float(row[1])),
			"value": float(row[2]),
		})
	main.gem_view.sync(gems)

## One frame of catch-up for every visible replicated body. The weight is the
## exponential approach the latency budget wants: at twenty hertz a body crosses
## roughly a third of its remaining gap per state, so 100 ms reads as motion.
func interpolate(delta: float) -> void:
	var weight := clampf(delta * POSE_RATE, 0.0, 1.0)
	if weight <= 0.0:
		return
	for key in posers.keys():
		var body := _posed_body(str(key))
		if body == null or not body.visible:
			continue
		var pose: Dictionary = posers[key]
		var to: Vector3 = pose.get("to", _place(body))
		pose["at"] = float(pose.get("at", 0.0)) + delta
		_set_place(body, _place(body).lerp(to, weight))

func correction_for(_id: int, local_position: Vector3, host_position: Vector3) -> Vector3:
	var flat := Vector2(host_position.x - local_position.x, host_position.z - local_position.z)
	return host_position if flat.length() > CORRECTION_DISTANCE else local_position

func _posed_body(key: String) -> Node3D:
	var id := int(key.substr(1))
	if key.begins_with("e"):
		var enemy: Node3D = actors.get(id)
		return enemy if is_instance_valid(enemy) else null
	if key.begins_with("p"):
		var player: Node3D = _remote_bodies.get(id)
		return player if is_instance_valid(player) else null
	return null

func _remember_pose(key: String, body: Node3D, at: Vector3) -> void:
	posers[key] = {"from": _place(body), "to": at, "at": 0.0}

func _place(body: Node3D) -> Vector3:
	return body.global_position if body.is_inside_tree() else body.position

func _set_place(body: Node3D, at: Vector3) -> void:
	if body.is_inside_tree():
		body.global_position = at
	else:
		body.position = at

func _expire_missing() -> void:
	var now := float(Time.get_ticks_msec())
	for id in _missing_at.keys():
		if now - float(_missing_at[id]) < MISSING_SECONDS * 1000.0:
			continue
		var body: Node3D = actors.get(id)
		if is_instance_valid(body):
			body.queue_free()
		actors.erase(id)
		posers.erase("e%d" % int(id))
		_missing_at.erase(id)
