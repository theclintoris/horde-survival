extends CharacterBody3D
class_name Enemy

signal died(position: Vector3)
signal status_damage(position: Vector3, amount: float, status: String)
signal projectile_launched(origin: Vector3, aim: Vector3, style: String)

enum Archetype {
	BONE_RAIDER, BRAMBLE_HOUND, BRIAR_GUARD,
	BONE_ARCHER, MIRE_SKITTER, BOG_TOAD, LANTERN_WISP, GRANITE_SENTINEL,
	ROOTBOUND_MENDER, SHARDBACK, CINDER_IMP, DUSK_STALKER,
}

## A surrounder's place in its cycle: walk to the ring, hold it, plant and let
## the boulder go. A raider never leaves CLOSE. A charger adds the crouch
## (WINDUP), the committed run (LUNGE) and the overshoot (SKID).
enum Phase { CLOSE, HOLD, RECOVER, WINDUP, LUNGE, SKID, THROW, DIVE }

const BASE_HEALTH := 30.0
const FOLLOW_THROUGH := 0.26
const DOT_DISPLAY_INTERVAL := 0.5
## How often a standing horde re-sorts itself. Looking twice a second is enough
## to follow a party swap without paying for a sort on every physics frame.
const RETARGET_SECONDS := 0.5
## The golden angle: consecutive spawns take bearings this far apart, so a batch
## spreads around the player instead of stacking in one lane.
const GOLDEN_ANGLE := 2.399963
## How close counts as standing on the ring: a body arrives within this radius,
## and HOLD keeps it arrived out to twice that, so the state does not flicker.
const ARRIVE_RADIUS := 0.4
const STATUS_COLORS := {
	"charmed": Color(0.89, 0.43, 0.89, 0.86),
	"burn": Color(0.95, 0.32, 0.08, 0.86),
	"poison": Color(0.28, 0.67, 0.29, 0.87),
	"soaked": Color(0.11, 0.55, 0.94, 0.87),
	"corroded": Color(0.62, 0.81, 0.18, 0.86),
	"chilled": Color(0.50, 0.95, 1.0, 0.83),
}

var archetype: int = Archetype.BONE_RAIDER
var map_id := ArenaCatalog.Map.MEADOW
var base_health := BASE_HEALTH
var max_health := BASE_HEALTH
## The share of its walk this body keeps while a ground field holds it: 1.0 is
## untouched. `SpellZones` writes the strongest overlapping field's cut here on
## every tick, so the value is always a plain product of the walk — nothing
## accumulates and a body that leaves is back at 1.0 on the next tick.
var speed_scale := 1.0
var rig: ActorVisual
var _facing := Vector3.BACK
var _move_speed := 3.15
var _damage := 7.0
var _strike_offset := 0.60
var _strike_radius := 0.43
var _windup := 0.32
var _cooldown := 0.85
var _surrounds := false
var _standoff := 0.0
var _retreat_scale := 1.0
var _phase := Phase.CLOSE
## The boulder a guard throws: the wind-up before the release, the cadence after
## one, the distance at which a ready guard plants instead of walking, and the
## clocks that drive them. Only a guard owns a throw.
var _throws := false
var _mode := ""
var remote_attack := -1.0
var remote_heading := Vector3.ZERO
var remote_warning := PackedFloat32Array()
var _attack_form := PackedFloat32Array()
var _pattern_time := 0.0
var _turn_sign := 1.0
var _special_reach := 0.0
var _support_scan := 0.0
var _support_anchor: Enemy
var _body_size := Vector2.ZERO
var _throw_windup := 0.0
var _throw_cd := 0.0
var _throw_cd_left := 0.0
var _throw_left := 0.0
var _throw_stop := 0.0
var _throw_ready := false
## The charge a hound owns: the range that starts it, the crouch, the sprint,
## the damage multiple, the skid it owes afterwards and the wait before the next.
var _charges := false
var _charge_range := 0.0
var _charge_windup := 0.0
var _charge_time := 0.0
var _charge_speed := 0.0
var _charge_scale := 1.0
var _skid_time := 0.0
var _charge_cd := 0.0
var _charge_left := 0.0
var _charge_cd_left := 0.0
var _skid_left := 0.0
var _charge_dir := Vector3.ZERO
## The bearing this body takes around its target, in radians.
var slot_angle := 0.0
var _attack_elapsed := -1.0
var _hurt_time := 0.0
var _healed_time := 0.0
var piper_leader: Node3D
var _piper_owner: Wizard
var _body: CollisionShape3D
var _attack_marker: MeshInstance3D
static var _marker_mesh: QuadMesh
static var _marker_material: ShaderMaterial
var health := BASE_HEALTH
var target: Node3D = null
var _status_ring: MeshInstance3D = null
## The bodies this enemy is allowed to choose from. The run refreshes it when a
## member's alive state changes; an enemy that was handed a target directly (a
## boss, or the single-target hit checks) keeps it because the list stays empty.
var targets: Array[Node3D] = []
var family := "undead"
var is_elite := false
var is_boss := false
var boss_name := ""
var element := ""
var statuses: Array[String] = []
var _pending_dot := {}
var _dot_display_clock := 0.0
var _effects: Dictionary = {}
var _contact_cooldown := 0.0
var _alive := true
var _retarget_time := 0.0

## The roster this enemy chases, copied so the run can rebuild its list without
## pulling the ground out from under a moving enemy. The first pick is immediate
## so a freshly spawned enemy is never targetless for a frame.
func set_targets(list: Array[Node3D]) -> void:
	targets.clear()
	for node in list:
		if node != null:
			targets.append(node)
	_retarget_time = 0.0
	_pick_target()

## Chooses the standing body closest to this enemy. Downed bodies stay in the
## roster (they can be revived) but health zero means they are not a legal
## target. An empty roster leaves a directly assigned target alone.
func _pick_target() -> void:
	if _retarget_time > 0.0:
		return
	if targets.is_empty():
		return
	_retarget_time = RETARGET_SECONDS
	var best: Node3D = null
	var best_gap := INF
	for candidate in targets:
		if not is_instance_valid(candidate):
			continue
		if not candidate is Wizard:
			continue
		var body := candidate as Wizard
		if body.health <= 0.0:
			continue
		var gap := _place(self).distance_squared_to(_place(body))
		if gap < best_gap:
			best_gap = gap
			best = body
	# No legal body (an empty or all-downed roster) keeps the current target,
	# which is how a directly assigned boss target survives a refresh.
	if best != null:
		target = best

## A body's place on the meadow. A test builds its nodes outside the tree, where
## `global_position` refuses to answer, so the local transform is the same value.
func _place(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position

## The spawner's ordinal becomes a bearing. The golden angle plus a small jitter
## keeps a batch spread around the circle without a table to keep in sync.
func set_slot(ordinal: int) -> void:
	slot_angle = fposmod(float(ordinal) * GOLDEN_ANGLE + randf_range(-0.12, 0.12), TAU)
	_turn_sign = 1.0 if ordinal % 2 == 0 else -1.0
	_pattern_time = fposmod(float(ordinal) * 0.193, 2.8)
	_support_scan = fposmod(float(ordinal) * 0.11, 0.85)

func configure(kind: int) -> void:
	archetype = kind if kind >= 0 and kind < Archetype.size() else Archetype.BONE_RAIDER
	family = "undead"
	base_health = BASE_HEALTH
	_move_speed = 3.15
	_damage = 7.0
	_strike_offset = 0.60
	_strike_radius = 0.43
	_windup = 0.32
	_cooldown = 0.85
	_surrounds = false
	_standoff = 0.0
	_retreat_scale = 1.0
	_mode = ""
	_attack_form.clear()
	_special_reach = 0.0
	_support_anchor = null
	_body_size = Vector2.ZERO
	# Reconfiguring a body clears its previous attack configuration.
	_charges = false
	_charge_range = 0.0
	_charge_windup = 0.0
	_charge_time = 0.0
	_charge_speed = 0.0
	_charge_scale = 1.0
	_skid_time = 0.0
	_charge_cd = 0.0
	_charge_left = 0.0
	_charge_cd_left = 0.0
	_skid_left = 0.0
	_charge_dir = Vector3.ZERO
	_throws = false
	_throw_windup = 0.0
	_throw_cd = 0.0
	_throw_cd_left = 0.0
	_throw_left = 0.0
	_throw_stop = 0.0
	_throw_ready = false
	match archetype:
		Archetype.BRAMBLE_HOUND:
			family = "beast"
			base_health = 21.0
			# The hound no longer owns a place on the ring: it hunts the target
			# at charger speed and commits to a lunge from just outside its bite.
			_move_speed = 5.4
			_damage = 5.5
			_strike_offset = 0.68
			_strike_radius = 0.42
			_windup = 0.25
			_cooldown = 0.64
			_surrounds = false
			_charges = true
			_charge_range = 5.5
			_charge_windup = 0.35
			_charge_time = 0.6
			_charge_speed = 12.0
			_charge_scale = 1.5
			_skid_time = 0.5
			_charge_cd = 1.2
		Archetype.BRIAR_GUARD:
			family = "construct"
			base_health = 53.0
			_move_speed = 2.25
			_damage = 12.0
			_strike_offset = 0.80
			_strike_radius = 0.61
			_windup = 0.55
			_cooldown = 1.15
			_surrounds = true
			_standoff = 5.0
			_retreat_scale = 0.70
			# The guard stops and throws from where it stands once it is within
			# six metres of the player, then walks again. The ring is only where
			# it waits between throws, never a place it must reach first.
			_throws = true
			_throw_windup = 0.55
			_throw_cd = 3.0
			_throw_stop = 6.0
			_throw_cd_left = 1.0
		_:
			var entry := EnemyRoster.info(archetype)
			if not entry.is_empty():
				_configure_specialist(entry)

func _configure_specialist(entry: Dictionary) -> void:
	family = entry["family"]
	base_health = entry["hp"]
	_move_speed = entry["speed"]
	_damage = entry["damage"]
	_mode = entry["mode"]
	_body_size = entry["capsule"]
	_windup = entry["windup"]
	_cooldown = entry["cadence"]
	_standoff = float(entry.get("ring", 0.0))
	_surrounds = _standoff > 0.0
	_throws = _mode in ["arrow", "glob", "heal", "ember"]
	if _throws:
		_throw_stop = entry["reach"]
		_throw_windup = _windup
		_throw_cd = _cooldown
		_throw_cd_left = 0.9
	if _mode == "flank":
		_strike_offset = 0.75
		_strike_radius = 0.58
		_retreat_scale = 1.25
	if _mode in ["wisp", "slam", "shard", "blink"]:
		_special_reach = entry["reach"]

func make_elite(element: String) -> void:
	is_elite = true
	self.element = element
	max_health = base_health * 1.6
	health = max_health
	_move_speed *= 1.25

func make_boss(boss_name: String, multiplier: float, element: String) -> void:
	# A boss is an enemy the run promotes: the same body, the same `died`
	# signal, but a health pool sized by the defs row and an element that
	# halves incoming damage of its own kind.
	is_boss = true
	self.boss_name = boss_name
	self.element = element
	base_health = BASE_HEALTH * multiplier
	max_health = base_health
	health = max_health
	# A promotion can land mid-cycle. A boss never runs the charge branch that
	# would tick a stale skid out, and the bite start is refused while SKID, so
	# none of the old body's transient cycle may carry in: the boss would stand
	# in a skid that never ends and never bite again. The bite cooldown and the
	# heading carry the same risk: a stale cooldown is up to 0.64 s of the boss
	# refusing to bite, and a stale heading is the rig fighting the wrong way
	# until the first frame retargets it.
	_phase = Phase.CLOSE
	_attack_form.clear()
	_special_reach = 0.0
	_mode = ""
	_attack_elapsed = -1.0
	_charge_left = 0.0
	_charge_cd_left = 0.0
	_skid_left = 0.0
	_charge_dir = Vector3.ZERO
	_contact_cooldown = 0.0
	_facing = Vector3.BACK
	# A promoted guard must never release an orphan rock, and the boss never owns
	# the ring cycle the throw belongs to.
	_throws = false
	_throw_left = 0.0
	_throw_ready = false
	_throw_cd_left = 0.0
	_throw_stop = 0.0

func move_speed() -> float:
	return _move_speed

## The speed this body actually walks at: its own walk scaled by whatever ground
## field is holding it. Movement reads this rather than `_move_speed`, so a field
## that writes `speed_scale` costs the horde ground without any emitter knowing
## how a body moves.
func effective_speed() -> float:
	return _move_speed * speed_scale

## The meadow is flat, so a body belongs at y = 0. `move_and_slide` resolves
## overlap between packed capsules by pushing one out along an arbitrary normal;
## a downward push leaves the body under the ground with only its head showing,
## and nothing lifts it back (no floor collider, no gravity).
func snap_to_ground() -> void:
	position.y = 0.0

func visual_model() -> ActorVisual.Model:
	return (int(ActorVisual.Model.BONE_RAIDER) + archetype) as ActorVisual.Model

func visual_scale() -> float:
	return 1.0

func attack_style() -> String:
	return ""

func _ready() -> void:
	rig = ActorVisual.new()
	rig.model = visual_model()
	rig.model_scale = visual_scale()
	_body = get_node_or_null("CollisionShape3D") as CollisionShape3D
	var capsule := _body.shape as CapsuleShape3D if _body != null else null
	match archetype:
		Archetype.BRAMBLE_HOUND:
			rig.model = ActorVisual.Model.BRAMBLE_HOUND
			if capsule != null:
				capsule.radius = 0.39
				capsule.height = 1.32
				_body.position.y = 0.57
				_body.rotation.x = PI * 0.5
		Archetype.BRIAR_GUARD:
			rig.model = ActorVisual.Model.BRIAR_GUARD
			if capsule != null:
				capsule.radius = 0.53
				capsule.height = 2.10
				_body.position.y = 1.04
		_:
			if capsule != null and _body_size.x > 0.0:
				capsule.radius = _body_size.x
				capsule.height = _body_size.y
				_body.position.y = _body_size.y * 0.5
	add_child(rig)

func _physics_process(delta: float) -> void:
	if not _alive:
		return
	var step := minf(delta, 0.10)
	tick_statuses(step)
	if health <= 0.0:
		_die()
		return
	var speed := effective_speed() * ArenaCatalog.movement_scale(map_id, position)
	var attack_rate := 1.0
	if _effects.has("chilled"):
		var chill: Dictionary = _effects["chilled"][0]
		speed *= 1.0 - float(chill["move_slow"])
		attack_rate -= float(chill["attack_slow"])
	if is_piped():
		_follow_piper(speed, step)
		_update_pose(step)
		snap_to_ground()
		return
	_pattern_time += step
	_retarget_time = maxf(0.0, _retarget_time - step)
	_pick_target()
	if _mode == "heal":
		_support_scan -= step
		if _support_scan <= 0.0:
			_support_scan = 0.85
			_find_wounded_ally()
	if is_instance_valid(target):
		_pursue(step, speed, attack_rate)
	_update_pose(step)
	snap_to_ground()

func is_piped() -> bool:
	return is_instance_valid(_piper_owner)

func begin_piper(caster: Wizard, leader: Node3D) -> void:
	_piper_owner = caster
	piper_leader = leader
	_cancel_piper_attack()
	if not statuses.has("charmed"):
		statuses.append("charmed")
		_update_status_tint()

func _cancel_piper_attack() -> void:
	_phase = Phase.CLOSE
	_attack_elapsed = -1.0
	_attack_form.clear()
	_charge_left = 0.0
	_charge_dir = Vector3.ZERO
	_skid_left = 0.0
	_throw_left = 0.0
	_throw_ready = false

func end_piper() -> void:
	_piper_owner = null
	piper_leader = null
	if statuses.has("charmed"):
		statuses.erase("charmed")
		_update_status_tint()
	_retarget_time = 0.0

func _follow_piper(speed: float, step: float) -> void:
	velocity = Vector3.ZERO
	if not is_instance_valid(piper_leader):
		return
	var mark := _place(piper_leader)
	var spacing := 1.30
	if piper_leader == _piper_owner:
		mark -= _piper_owner.facing * (1.55 * visual_scale())
		spacing = 0.12
	elif piper_leader is Enemy:
		spacing *= maxf(1.0, (visual_scale() + piper_leader.visual_scale()) * 0.5)
	var offset := Torus.wrap_point(mark - _place(self), ArenaCatalog.span_for(map_id))
	offset.y = 0.0
	if offset.length() <= spacing:
		return
	_facing = offset.normalized()
	var controlled_speed := minf(maxf(5.0, speed), (offset.length() - spacing) / maxf(step, 0.001))
	velocity = _facing * controlled_speed
	if is_inside_tree():
		move_and_slide()

func _pursue(step: float, speed: float, attack_rate: float) -> void:
	var offset := _place(target) - _place(self)
	offset.y = 0.0
	if _attack_elapsed >= 0.0:
		_advance_swing(offset, step, attack_rate)
		return

	_contact_cooldown = maxf(0.0, _contact_cooldown - step * attack_rate)
	if not offset.is_zero_approx():
		_facing = offset.normalized()
	# The lunge is committed: the body keeps the heading it locked at the end of
	# the wind-up even when the target steps aside, and the hit is tested along
	# that same line rather than against wherever the target is now.
	if _phase == Phase.LUNGE and not _charge_dir.is_zero_approx():
		_facing = _charge_dir
	if _land_charge(offset):
		velocity = Vector3.ZERO
		return
	# The club still wins inside its reach: a target that walks into the plant
	# cancels the throw, and a throw clock never freezes the swing.
	if _phase == Phase.THROW and strike_reaches(offset, _facing):
		_phase = Phase.HOLD
		_throw_left = 0.0
	var desired := steer_velocity(offset, step, speed)
	# A planted guard let its rock go this frame. A refused launch (the field is
	# full) retries after half a second instead of waiting out the whole cadence.
	if _throw_ready:
		_throw_ready = false
		if not _release_throw(offset):
			_throw_cd_left = 0.5
	# A target that walks into the crouch is bitten, not lunged at: the bite wins
	# inside its reach, so the wind-up is cancelled and reset. Not while skidding
	# though: a skid stands still by design, so "wants no velocity" would start a
	# bite beside any target in reach and the swing would freeze the skid clock.
	if _phase != Phase.SKID and desired == Vector3.ZERO and _contact_cooldown == 0.0 and _in_swing_range(offset):
		if _phase == Phase.WINDUP:
			_phase = Phase.CLOSE
		_begin_swing()
	if desired == Vector3.ZERO or _attack_elapsed >= 0.0:
		velocity = Vector3.ZERO
		return
	velocity = desired
	var start := global_position
	move_and_slide()
	velocity = (global_position - start) / step if step > 0.0 else Vector3.ZERO

func _in_swing_range(offset: Vector3) -> bool:
	if _special_reach > 0.0:
		return offset.length_squared() <= _special_reach * _special_reach
	return strike_reaches(offset, _facing)

func _begin_swing() -> void:
	_attack_elapsed = 0.0
	var at := _place(self)
	match _mode:
		"wisp":
			var diameter := EnemyFootprint.WISP_RADIUS * 2.0
			_attack_form = EnemyFootprint.make(at, _facing, diameter, diameter, EnemyFootprint.Shape.RING)
		"slam":
			var length := EnemyFootprint.SLAM_LENGTH
			_attack_form = EnemyFootprint.make(at + _facing * length * 0.5, _facing,
				EnemyFootprint.SLAM_WIDTH, length, EnemyFootprint.Shape.LANE)
		"blink":
			var diameter := EnemyFootprint.BLINK_RADIUS * 2.0
			var arrival := _place(target) + _facing * 0.92
			_attack_form = EnemyFootprint.make(arrival, _facing, diameter, diameter, EnemyFootprint.Shape.DISC)
		"shard":
			var length := 5.4
			_attack_form = EnemyFootprint.make(at + _facing * length * 0.5, _facing, 5.0, length, EnemyFootprint.Shape.FAN)

## The swing lands at its committed shape, or at the ordinary melee hitbox.
func _advance_swing(offset: Vector3, step: float, attack_rate: float) -> void:
	var previous := _attack_elapsed
	_attack_elapsed += step * attack_rate
	if previous < _windup and _attack_elapsed >= _windup:
		match _mode:
			"wisp", "slam":
				_hit_footprint()
			"blink":
				_hit_footprint()
				if is_inside_tree() and not _attack_form.is_empty():
					global_position = _nearby_point(Vector3(_attack_form[0], 0.0, _attack_form[1]))
			"shard":
				_release_attack_projectiles()
			"flank":
				_hit_target(offset, _damage * 0.62)
			_:
				_hit_target(offset, _damage)
	if _mode == "flank" and previous < _windup + 0.17 and _attack_elapsed >= _windup + 0.17:
		_hit_target(offset, _damage * 0.62)
	if _attack_elapsed >= _windup + FOLLOW_THROUGH:
		_attack_elapsed = -1.0
		_contact_cooldown = _cooldown
		_attack_form.clear()
		if _mode == "flank":
			slot_angle += _turn_sign * 1.65
			_turn_sign *= -1.0
		if _surrounds and not is_boss:
			_phase = Phase.RECOVER

func _hit_target(offset: Vector3, damage: float) -> void:
	if is_instance_valid(target) and strike_reaches(offset, _facing) and target.has_method("take_damage"):
		target.take_damage(damage)

func _hit_footprint() -> void:
	if _attack_form.is_empty():
		return
	var victims := targets if not targets.is_empty() else [target]
	for body in victims:
		var victim := body as Wizard
		if is_instance_valid(victim) and victim.health > 0.0 and EnemyFootprint.contains(_attack_form, _place(victim), Wizard.BODY_RADIUS, ArenaCatalog.span_for(map_id)):
			victim.take_damage(_damage)

## The velocity this body wants this frame. A body whose target is already in
## reach never walks: the strike wins over the ring. The one exception is backing
## out, which runs only while the swing is on cooldown and so cannot step away
## from a strike the body is allowed to take. Split out of `_pursue` so a test can
## ask without moving the body or owning a tree.
func steer_velocity(offset: Vector3, step: float, speed: float) -> Vector3:
	if offset.is_zero_approx():
		return Vector3.ZERO
	var to_target := offset.normalized()
	# A charging hound answers to the charge state machine instead of the ring.
	# A boss keeps the plain direct chase: its fight is not a hound's fight.
	if _charges and not is_boss:
		return _charge_velocity(offset, step, speed)
	if not _surrounds or is_boss:
		if _special_reach > 0.0:
			return _specialist_stride(offset, to_target, speed)
		if strike_reaches(offset, to_target):
			return Vector3.ZERO
		return to_target * speed
	if _phase == Phase.RECOVER and _contact_cooldown > 0.0:
		return _ring_velocity(step, speed)
	# Spacing archers and bombers keep moving even when a player closes in.
	if _mode not in ["arrow", "ember"] and strike_reaches(offset, to_target):
		return Vector3.ZERO
	return _ring_velocity(step, speed)

func _specialist_stride(offset: Vector3, inward: Vector3, speed: float) -> Vector3:
	var gap := offset.length()
	if _contact_cooldown == 0.0 and gap <= _special_reach:
		return Vector3.ZERO
	var across := Vector3.UP.cross(inward) * _turn_sign
	match _mode:
		"wisp":
			return (across * 0.84 + inward * clampf((gap - 1.65) * 0.57, -0.55, 1.0)).limit_length() * speed
		"slam":
			var stride := 0.38 + 0.62 * pow(absf(sin(_pattern_time * 3.35)), 1.8)
			return inward * speed * stride if gap > _special_reach else Vector3.ZERO
		"shard":
			return (inward * clampf((gap - 2.9) * 0.62, -0.65, 0.88) + across * 0.66).limit_length() * speed
		_:
			# The stalker slips across the player's flank between ambushes.
			var advance := clampf((gap - 4.4) * 0.40, -0.57, 0.84)
			return (inward * advance + across * 0.79).limit_length() * speed

## The charge cycle, driven instead of the ring. Out of range the hound hunts at
## charger speed; inside it crouches (WINDUP) but keeps running the target down,
## commits to a straight line (LUNGE) and then skids past (SKID) whether or not
## the lunge connected. The heading is locked when the crouch ends, so the target
## still has to move during the wind-up: the crouch is the dodge window, and the
## lunge is what closes it. Standing still through the crouch was the bug: it
## netted the player's 5.0 m/s run out of the cycle and the lunge never caught up.
## The bite still wins inside its own reach: a body that is allowed to bite never
## charges.
func _charge_velocity(offset: Vector3, step: float, speed: float) -> Vector3:
	_charge_cd_left = maxf(0.0, _charge_cd_left - step)
	var to_target := offset.normalized()
	# The bite wins inside its own reach, so a body that is allowed to bite never
	# starts a charge. Only when standing (or crouching) though: a lunge or a
	# skid runs to its end, and its clocks must keep ticking even beside a target.
	if _phase != Phase.LUNGE and _phase != Phase.SKID and _contact_cooldown == 0.0 and strike_reaches(offset, to_target):
		return Vector3.ZERO
	match _phase:
		Phase.WINDUP:
			_charge_left -= step
			if _charge_left <= 0.0:
				_charge_dir = to_target
				_charge_left = _charge_time
				_charge_cd_left = _charge_cd
				_phase = Phase.LUNGE
				# The commit frame already moves: the lunge starts on the frame
				# the crouch ends, so a 0.35 s wind-up is not followed by a stall.
				return _charge_dir * _charge_speed
			# The crouch keeps closing at the hunt speed. A crouch that stood
			# still let a player holding a run key net it out of the charge, so
			# the lunge began a crouch-length further away than it looked. The
			# heading is still unlocked until the commit frame, which is what
			# keeps the sidestep a real dodge.
			return to_target * speed
		Phase.LUNGE:
			_charge_left -= step
			if _charge_left <= 0.0:
				_enter_skid()
				return Vector3.ZERO
			return _charge_dir * _charge_speed
		Phase.SKID:
			_skid_left -= step
			if _skid_left <= 0.0:
				_phase = Phase.CLOSE
			return Vector3.ZERO
		_:
			if _contact_cooldown == 0.0 and _charge_cd_left == 0.0 and offset.length() <= _charge_range:
				_phase = Phase.WINDUP
				_charge_left = _charge_windup
				return Vector3.ZERO
			return to_target * speed

## A lunge lands only when the target is inside the bite measured along the
## locked heading, never where the target has moved to. The contact cooldown
## keeps one pass to one hit; landing or missing, the pass ends in the skid.
func _land_charge(offset: Vector3) -> bool:
	if not _charges or _phase != Phase.LUNGE or _contact_cooldown > 0.0:
		return false
	if not is_instance_valid(target) or not strike_reaches(offset, _charge_dir):
		return false
	if target.has_method("take_damage"):
		target.take_damage(_damage * _charge_scale)
	_contact_cooldown = _cooldown
	_enter_skid()
	return true

func _enter_skid() -> void:
	_phase = Phase.SKID
	_skid_left = _skid_time

## Where this body would stand to be on its ring: its bearing, its standoff,
## measured from whatever target it currently pursues.
func _slot_point() -> Vector3:
	return _place(target) + Vector3(cos(slot_angle), 0.0, sin(slot_angle)) * _standoff

## The surrounder's cycle. CLOSE walks to the ring, HOLD waits out the strike
## cooldown there, THROW plants for the wind-up, RECOVER backs out. The throw
## clock runs in every walking phase, and a ready guard within `_throw_stop` of
## its target plants where it stands: it does not have to reach its slot first,
## because a kiting player keeps sliding the slot away from it. Falling back is
## what keeps a surrounder off the pile; it is driven by the same cooldown that
## gates the next strike, so a unit that has just swung is always the one leaving.
func _ring_velocity(step: float, speed: float) -> Vector3:
	var to_slot := _slot_point() - _place(self)
	to_slot.y = 0.0
	# A skitter cuts inward only when its next strike is ready. On cooldown it
	# darts back to its bearing, opening space for the next flank.
	if _mode == "flank" and (_phase == Phase.DIVE or (to_slot.length() <= ARRIVE_RADIUS and _contact_cooldown == 0.0)):
		_phase = Phase.DIVE
		return (_place(target) - _place(self)).normalized() * speed
	if _phase == Phase.CLOSE or _phase == Phase.HOLD or _phase == Phase.RECOVER:
		_throw_cd_left = maxf(0.0, _throw_cd_left - step)
	if _throws and _throw_cd_left == 0.0 and (_phase == Phase.CLOSE or _phase == Phase.HOLD):
		if (_place(target) - _place(self)).length() <= _throw_stop:
			_phase = Phase.THROW
			_throw_left = _throw_windup
			return Vector3.ZERO
	if _phase != Phase.THROW:
		var offset := _place(target) - _place(self)
		offset.y = 0.0
		match _mode:
			"arrow":
				return offset.normalized() * clampf((offset.length() - _standoff) * 0.72, -1.0, 0.86) * speed
			"glob":
				var hop := fposmod(_pattern_time, 0.73)
				return to_slot.normalized() * speed * 1.85 if hop < 0.39 and to_slot.length() > ARRIVE_RADIUS else Vector3.ZERO
			"ember":
				var inward := offset.normalized()
				var across := Vector3.UP.cross(inward)
				var side_step := sin(_pattern_time * 6.2 + slot_angle) * 0.76
				return (inward * clampf((offset.length() - _standoff) * 0.52, -0.85, 0.95)
					+ across * side_step).limit_length() * speed
			"heal":
				if is_instance_valid(_support_anchor) and _support_anchor.health > 0.0:
					var to_ally := _place(_support_anchor) - _place(self)
					to_ally.y = 0.0
					if offset.length() < 2.1:
						return -offset.normalized() * speed
					return to_ally.normalized() * speed if to_ally.length() > 2.25 else Vector3.ZERO
	match _phase:
		Phase.HOLD:
			if to_slot.length() > ARRIVE_RADIUS * 2.0:
				_phase = Phase.CLOSE
			if _phase == Phase.CLOSE:
				return to_slot.normalized() * speed
			return Vector3.ZERO
		Phase.THROW:
			_throw_left = maxf(0.0, _throw_left - step)
			if _throw_left == 0.0:
				_throw_ready = true
				_phase = Phase.HOLD
			return Vector3.ZERO
		Phase.RECOVER:
			if to_slot.length() <= ARRIVE_RADIUS or _contact_cooldown == 0.0:
				_phase = Phase.HOLD
				return Vector3.ZERO
			return to_slot.normalized() * speed * _retreat_scale
		_:
			if to_slot.length() <= ARRIVE_RADIUS:
				_phase = Phase.HOLD
				return Vector3.ZERO
			return to_slot.normalized() * speed

## A guard's one rock. It is spawned under the target's parent, never under the
## spawner: the spawner counts its children as the living population, so a rock
## parented there would count as a body. A target with no parent falls back to
## the guard's own parent only while that is not the spawner; with no legal host
## the throw is refused and retried after 0.5 s. A refused launch (the field is
## full) returns false and leaves the caller to pick the same retry.
func _release_throw(_offset: Vector3) -> bool:
	if not _throws or is_boss or not is_inside_tree():
		return false
	if not is_instance_valid(target):
		return false
	var host := target.get_parent()
	if host == null:
		var fallback := get_parent()
		if fallback != null and not fallback is Spawner:
			host = fallback
	if host == null:
		# The spawner is never a legal host, and neither is no host at all.
		_throw_cd_left = 0.5
		return false
	# Capture the destination once. Every shot in the volley gets a fixed
	# origin and destination, and none of the bodies follows the player.
	var aim := _place(target)
	var launched := false
	match _mode:
		"heal":
			_mend_pack()
			_launch_projectile(host, aim, aim, "root", _damage)
			launched = true
		"ember":
			var across := Vector3.UP.cross((aim - _place(self)).normalized())
			var origin := _place(self) + Vector3.UP * 1.2
			for index: float in [0.0, -1.0, 1.0]:
				var point := aim + across * index * 1.52
				launched = _launch_projectile(host, origin, point, "ember", _damage * 0.44) or launched
		_:
			var lift := 0.72 if _mode == "glob" else 1.2
			var style := _mode if _mode in ["arrow", "glob"] else "rock"
			if style == "arrow":
				aim.y += 0.8
			launched = _launch_projectile(host, _place(self) + Vector3.UP * lift, aim, style, _damage)
	if launched:
		_throw_cd_left = _throw_cd
	return launched

func _release_attack_projectiles() -> void:
	if not is_instance_valid(target) or target.get_parent() == null or _attack_form.is_empty():
		return
	var host := target.get_parent()
	var origin := _place(self) + Vector3.UP * 0.78
	var bearing := Vector3(sin(_attack_form[2]), 0.0, cos(_attack_form[2]))
	for spread: float in [0.0, -0.39, 0.39]:
		var endpoint := origin + bearing.rotated(Vector3.UP, spread) * 5.8
		_launch_projectile(host, origin, endpoint, "shard", _damage * 0.46)

func _launch_projectile(host: Node, origin: Vector3, aim: Vector3, style: String, damage: float) -> bool:
	var shot := Boulder.new()
	shot.style = style
	shot.arena_span = ArenaCatalog.span_for(map_id)
	host.add_child(shot)
	if not shot.launch(origin, aim, damage):
		shot.free()
		return false
	projectile_launched.emit(origin, aim, style)
	return true

func _find_wounded_ally() -> void:
	_support_anchor = null
	if get_parent() == null:
		return
	var best := 121.0
	for node in get_parent().get_children():
		var ally := node as Enemy
		if ally == null or ally == self or ally.is_boss or ally.health <= 0.0 or ally.health >= ally.max_health - 4.0:
			continue
		var distance := _place(self).distance_squared_to(_place(ally))
		if distance < best:
			best = distance
			_support_anchor = ally

func _mend_pack() -> void:
	var pack := get_parent()
	if pack == null:
		return
	var healed := 0
	for node in pack.get_children():
		var ally := node as Enemy
		if ally == null or ally.health <= 0.0 or ally.is_boss or ally.health >= ally.max_health:
			continue
		if _place(ally).distance_squared_to(_place(self)) > 25.0:
			continue
		ally.health = minf(ally.max_health, ally.health + 10.0)
		ally._healed_time = 0.36
		healed += 1
		if healed >= 5:
			break
	_healed_time = 0.36

func strike_reaches(offset: Vector3, direction: Vector3) -> bool:
	var reach := _strike_radius + Wizard.BODY_RADIUS
	var relative := Vector2(offset.x - direction.x * _strike_offset, offset.z - direction.z * _strike_offset)
	return relative.length_squared() <= reach * reach

func attack_pose() -> float:
	var motion := -1.0
	# The crouch is a pose of its own: it deepens over the wind-up exactly the
	# way a bite's wind-up does, then snaps into the run.
	if _charges and _phase == Phase.WINDUP and _charge_windup > 0.0:
		motion = 0.5 * (1.0 - _charge_left / _charge_windup)
	# The throw plant is a pose of its own: it leans over the wind-up, then the
	# release snaps it back.
	if _phase == Phase.THROW and _throw_windup > 0.0:
		motion = 0.5 * (1.0 - _throw_left / _throw_windup)
	if _attack_elapsed >= 0.0:
		if _attack_elapsed < _windup:
			motion = 0.5 * _attack_elapsed / _windup
		else:
			motion = 0.5 + 0.5 * (_attack_elapsed - _windup) / FOLLOW_THROUGH
	return motion

func tick_remote_pose(delta: float, speed: float, heading: Vector3) -> void:
	if rig == null:
		return
	if remote_attack >= 0.0 and not remote_heading.is_zero_approx():
		_facing = remote_heading
	elif not heading.is_zero_approx():
		_facing = heading
	rig.pose(_facing, speed, delta, remote_attack, attack_style())
	var show_warning := remote_attack >= 0.0 and remote_attack < 0.5
	_draw_strike_marker(show_warning and (not remote_warning.is_empty() or not _throws),
		remote_attack * 2.0, remote_warning)

func _update_pose(delta: float) -> void:
	if rig == null:
		return
	var heading := pose_heading()
	rig.pose(heading, velocity.length(), delta, attack_pose(), attack_style())
	_hurt_time = maxf(0.0, _hurt_time - delta)
	rig.set_hit_flash(_hurt_time / 0.13)
	if _healed_time > 0.0:
		_healed_time = maxf(0.0, _healed_time - delta)
		rig.set_aura(0.85, _healed_time / 0.36)
	if archetype == Archetype.BRAMBLE_HOUND and _body != null:
		_body.rotation.y = atan2(heading.x, heading.z)
	_update_strike_marker()

## The heading the rig is drawn with. Strike geometry and the wind-up marker
## always use `_facing`; the retreat is the one state where the body moves
## opposite to its target, so the rig turns to face where it is actually going
## instead of sliding away backward.
func pose_heading() -> Vector3:
	if not _surrounds or is_boss or _phase != Phase.RECOVER:
		return _facing
	if not is_instance_valid(target):
		return _facing
	var outward := _slot_point() - _place(self)
	outward.y = 0.0
	if outward.length_squared() < 0.000001:
		return _facing
	return outward.normalized()

func _update_strike_marker() -> void:
	var telegraphing := _attack_elapsed >= 0.0 and _attack_elapsed < _windup
	var urgency := _attack_elapsed / _windup
	# A crouching hound telegraphs the lunge with the same marker: it fills over
	# the wind-up, so the player reads when to sidestep.
	if not telegraphing and _charges and _phase == Phase.WINDUP:
		telegraphing = true
		urgency = 1.0 - _charge_left / _charge_windup if _charge_windup > 0.0 else 1.0
	var form := attack_warning()
	if not form.is_empty() and _phase == Phase.THROW:
		telegraphing = true
		urgency = 1.0 - _throw_left / _throw_windup
	_draw_strike_marker(telegraphing, urgency, form)

func attack_warning() -> PackedFloat32Array:
	if _attack_elapsed >= 0.0 and _attack_elapsed < _windup and not _attack_form.is_empty():
		return _attack_form
	var at := _place(self)
	if _charges and _phase == Phase.WINDUP:
		var length := _charge_speed * _charge_time
		return EnemyFootprint.make(at + _facing * length * 0.5, _facing, 1.20, length, EnemyFootprint.Shape.LANE)
	if _mode == "arrow" and _phase == Phase.THROW and is_instance_valid(target):
		var length := maxf(0.6, at.distance_to(_place(target)))
		return EnemyFootprint.make(at + _facing * length * 0.5, _facing, 0.34, length, EnemyFootprint.Shape.LANE)
	return PackedFloat32Array()

func _nearby_point(point: Vector3) -> Vector3:
	var at := _place(self)
	return Torus.near(point, at, ArenaCatalog.span_for(map_id))

func rebase(shift: Vector3) -> void:
	position += shift
	if not _attack_form.is_empty():
		_attack_form[0] += shift.x
		_attack_form[1] += shift.z
	if not remote_warning.is_empty():
		remote_warning[0] += shift.x
		remote_warning[1] += shift.z
	if is_instance_valid(_attack_marker):
		_attack_marker.global_position += shift

func _draw_strike_marker(telegraphing: bool, urgency: float, form: PackedFloat32Array) -> void:
	if not telegraphing:
		if _attack_marker != null:
			_attack_marker.hide()
		return
	if _attack_marker == null:
		if _marker_mesh == null:
			_marker_mesh = QuadMesh.new()
			_marker_material = ShaderMaterial.new()
			_marker_material.shader = preload("res://shaders/strike_marker.gdshader")
		_attack_marker = MeshInstance3D.new()
		_attack_marker.mesh = _marker_mesh
		_attack_marker.material_override = _marker_material
		_attack_marker.top_level = true
		_attack_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_attack_marker)
	var at := _place(self)
	var diameter := _strike_radius * 2.0
	var area := form
	if area.is_empty():
		area = EnemyFootprint.make(at + _facing * _strike_offset, _facing, diameter, diameter, EnemyFootprint.Shape.DISC)
	_attack_marker.global_position = _nearby_point(Vector3(area[0], 0.036, area[1]))
	_attack_marker.rotation = Vector3(-PI * 0.5, area[2], 0.0)
	_attack_marker.scale = Vector3(area[3], area[4], 1.0)
	_attack_marker.set_instance_shader_parameter("footprint", int(area[5]))
	_attack_marker.set_instance_shader_parameter("warning_tint", warning_color())
	_attack_marker.set_instance_shader_parameter("urgency", clampf(urgency, 0.0, 1.0))
	_attack_marker.show()

func warning_color() -> Color:
	if _mode == "wisp":
		return Color("#92c9ff")
	if _mode in ["blink", "shard"]:
		return Color("#e29cfc")
	return Color("#ff9650")

func take_damage(amount: float, element: String = "", credit := Callable()) -> void:
	if not _alive:
		return
	var dealt := amount
	# A shardback exposes its underside while winding up or recovering.
	if _mode == "shard" and _attack_elapsed < 0.0 and _contact_cooldown == 0.0:
		dealt *= 0.60
	# An imbued elite takes half from its own element, even when the blow is
	# lethal: resistance is even, so the halving is never skipped. The execute
	# path calls take_damage without an element and is therefore never halved.
	if element != "" and element == self.element:
		dealt *= 0.5
	var removed := minf(health, maxf(dealt, 0.0))
	health -= dealt
	if removed > 0.0 and credit.is_valid():
		credit.call(removed, health <= 0.0)
	_hurt_time = 0.13
	if health <= 0.0:
		_die()

func _die() -> void:
	if not _alive:
		return
	_alive = false
	collision_layer = 0
	collision_mask = 0
	health = 0.0
	_flush_status_damage()
	died.emit(global_position if is_inside_tree() else position)
	queue_free()

func apply_status(status: String, duration: float, damage_per_second: float, rule: Dictionary = {}, credit := Callable()) -> bool:
	# An imbued elite ignores its own element's status; plain enemies keep the
	# old behaviour, so an empty element never refuses anything.
	if element != "" and str(rule.get("element", "")) == element:
		return false
	var active: Array = _effects.get(status, [])
	if active.size() >= maxi(1, int(rule.get("stacks", 1))):
		active.pop_front()
	active.append({
		"time_left": duration, "dps": damage_per_second, "credit": credit,
		"move_slow": rule.get("move_slow", 0.0), "attack_slow": rule.get("attack_slow", 0.0),
	})
	_effects[status] = active
	if not statuses.has(status):
		statuses.append(status)
		_update_status_tint()
	return true

func tick_statuses(delta: float) -> void:
	if _effects.is_empty():
		return
	_dot_display_clock += delta
	for status in _effects.keys():
		var active: Array = _effects[status]
		var total := 0.0
		for i in range(active.size() - 1, -1, -1):
			var effect: Dictionary = active[i]
			var step := minf(delta, float(effect["time_left"]))
			var removed := clampf(float(effect["dps"]) * step, 0.0, maxf(0.0, health))
			health -= removed
			total += removed
			var credit: Callable = effect.get("credit", Callable())
			if removed > 0.0 and credit.is_valid():
				credit.call(removed, health <= 0.0)
			effect["time_left"] -= delta
			if float(effect["time_left"]) <= 0.0:
				active.remove_at(i)
		if total > 0.0:
			_pending_dot[status] = float(_pending_dot.get(status, 0.0)) + total
		if active.is_empty():
			_effects.erase(status)
			statuses.erase(status)
			_update_status_tint()
			_flush_status_damage_kind(status)
	if _dot_display_clock >= DOT_DISPLAY_INTERVAL or health <= 0.0 or _pending_dot.is_empty():
		_flush_status_damage()

func _flush_status_damage_kind(status: String) -> void:
	if not _pending_dot.has(status):
		return
	var at := global_position if is_inside_tree() else position
	status_damage.emit(at, _pending_dot[status], status)
	_pending_dot.erase(status)

func _flush_status_damage() -> void:
	for status: String in _pending_dot.keys():
		_flush_status_damage_kind(status)
	_dot_display_clock = 0.0

func _update_status_tint() -> void:
	if rig == null:
		return
	var tint := Color.TRANSPARENT
	if not statuses.is_empty():
		tint = STATUS_COLORS.get(statuses.back(), Color.TRANSPARENT)
	rig.set_status_tint(tint)
	rig.set_debuff_mask(IconSet.debuff_mask(statuses))
	_show_status_ring(tint)

## A ring of the element's colour at the feet while a status is on. The body
## tint is subtle at this camera height; the ring is what tells you at a glance
## that a raider is burning, soaked, poisoned, corroded or chilled.
func _show_status_ring(tint: Color) -> void:
	if _status_ring == null:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.48
		mesh.bottom_radius = 0.48
		mesh.height = 0.04
		mesh.radial_segments = 18
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.emission_enabled = true
		material.emission_energy_multiplier = 1.6
		_status_ring = MeshInstance3D.new()
		_status_ring.mesh = mesh
		_status_ring.material_override = material
		_status_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_status_ring.position = Vector3(0.0, 0.03, 0.0)
		add_child(_status_ring)
	_status_ring.visible = tint.a > 0.0
	var material := _status_ring.material_override as StandardMaterial3D
	material.albedo_color = Color(tint.r, tint.g, tint.b, 0.85)
	material.emission = tint

func status_ring_visible() -> bool:
	return _status_ring != null and _status_ring.visible
