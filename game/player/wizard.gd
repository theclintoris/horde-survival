extends CharacterBody3D
class_name Wizard

signal defeated
## Emitted after a hit lands: `lost` is the health it took, `absorbed` the share
## a shield ate. A fully soaked hit emits (0.0, hit).
signal damaged(lost: float, absorbed: float)
signal healed(restored: float, source_id: int)

const SPEED := 5.0
const BODY_RADIUS := 0.38
const BASE_HEALTH := 100.0
const GROUND_Y := 0.0

var health := BASE_HEALTH
var max_health := BASE_HEALTH
## Damage the hero can absorb before health is touched. A barrier grants it;
## nothing here ticks it down, because `Main` owns its duration.
var shield := 0.0
## The multiplier every hit on this body passes through before the shield soaks
## it. `Main` refreshes it each tick from the auras the body stands in, so an
## enemy can call `take_damage` directly and still have Sanctuary apply once.
var damage_scale := 1.0
var armour := 0.0
var speed_multiplier := 1.0
var arena_limit := 0.0
## Debuffs the hero is carrying, as ids a cleanse can answer ("burn", "poison",
## "chilled"). The rig shows each supported id as a badge.
var statuses: Array[String] = []
var facing := Vector3.BACK
var rig: ActorVisual
## The body this player wears. `Main._build_member` sets it from the class row
## before the node enters the tree, because `_ready` is where the rig is built;
## without it every class renders the wizard.
var body_model := ActorVisual.Model.WIZARD
var _cast_time := 0.0
## The current cast's performance: how long its envelope lasts and which
## archetype it is playing. A generic cast resets both, so a short swing cannot
## leave its envelope (or its curve) behind for the next weapon cast.
var _cast_length := 0.34
var _cast_move := ""
var _hurt_time := 0.0

func _ready() -> void:
	rig = ActorVisual.new()
	rig.model = body_model
	add_child(rig)
	sync_debuff_icons()

## The meadow is flat, so a body belongs at y = 0. A collision resolve can push
## a body out along a downward normal, and with no floor collider and no gravity
## nothing would ever lift it back out of the ground.
func snap_to_ground() -> void:
	position.y = GROUND_Y

func move(direction: Vector2, delta: float) -> void:
	var planar := Vector3(direction.x, 0.0, direction.y)
	velocity = planar.limit_length() * SPEED * speed_multiplier
	var motion := velocity * delta
	if arena_limit > 0.0:
		var next := Vector2(position.x + motion.x, position.z + motion.z).limit_length(arena_limit)
		motion = Vector3(next.x - position.x, 0.0, next.y - position.z)
	var start := position
	if not motion.is_zero_approx():
		if is_inside_tree():
			var collision := move_and_collide(motion)
			if collision != null:
				var slide := collision.get_remainder().slide(collision.get_normal())
				if not slide.is_zero_approx():
					move_and_collide(slide)
		else:
			position += motion
	velocity = (position - start) / delta if delta > 0.0 else Vector3.ZERO
	position.y = GROUND_Y
	if not planar.is_zero_approx():
		facing = planar.normalized()
	_cast_time = maxf(0.0, _cast_time - delta)
	_hurt_time = maxf(0.0, _hurt_time - delta)
	if rig != null:
		var attack := 1.0 - _cast_time / _cast_length if _cast_time > 0.0 else -1.0
		rig.pose(facing, velocity.length(), delta, attack, _cast_move)
		rig.set_hit_flash(_hurt_time / 0.18)

## Poses a body this machine does not simulate. `move` walks the hero and poses it;
## a replicated body only knows the step its place just took, so the caller hands
## that in and this runs the performance and the halo clock without touching the
## body's position. A casting body does not turn: the host owns that heading.
func tick_remote(delta: float, speed := 0.0, heading := Vector3.ZERO) -> void:
	if delta <= 0.0 or rig == null:
		return
	_cast_time = maxf(0.0, _cast_time - delta)
	_hurt_time = maxf(0.0, _hurt_time - delta)
	if heading != Vector3.ZERO and _cast_time <= 0.0:
		facing = heading
	var attack := 1.0 - _cast_time / _cast_length if _cast_time > 0.0 else -1.0
	rig.pose(facing, speed, delta, attack, _cast_move)
	rig.set_hit_flash(_hurt_time / 0.18)

func cast_at(direction: Vector3, move: String = "") -> void:
	_cast_move = move
	_cast_length = MovePerformance.length_for(move) if move != "" else 0.34
	_cast_time = _cast_length
	if velocity.length_squared() < 0.02:
		var flat := Vector3(direction.x, 0.0, direction.z)
		if not flat.is_zero_approx():
			facing = flat.normalized()

func set_max_health(value: float) -> void:
	health = clampf(health + value - max_health, 0.0, value)
	max_health = value

## Damage spends the shield before it reaches health, so a fully absorbed hit
## leaves the hero untouched. Armour and aura reduction multiply before the
## shield soaks the hit.
func take_damage(amount: float) -> void:
	if health <= 0.0:
		return
	var hit := amount * damage_scale * DamageModel.armour_multiplier(armour)
	var soak := minf(shield, hit)
	shield -= soak
	var before := health
	health = maxf(0.0, health - (hit - soak))
	_hurt_time = 0.18
	# What the hit cost the body and what the shield took for it, so the run can
	# float the two numbers without the body knowing a HUD exists.
	damaged.emit(maxf(0.0, before - health), soak)
	if health == 0.0:
		defeated.emit()

## Restores health without ever passing the maximum. Callers hand in the amount
## `HealMath.landing` already capped at the missing health; the clamp here is
## the last word so a heal can never be a revive or an overheal.
func heal(amount: float, source_id := 0) -> void:
	var before := health
	health = clampf(health + amount, 0.0, max_health)
	if health > before:
		healed.emit(health - before, source_id)

## Adds a debuff by id. Statuses are a set, so the same id twice is one entry.
func apply_status(id: String) -> void:
	if not statuses.has(id):
		statuses.append(id)
		sync_debuff_icons()

func sync_debuff_icons() -> void:
	if rig != null:
		rig.set_debuff_mask(IconSet.debuff_mask(statuses))
