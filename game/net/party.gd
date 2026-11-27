extends RefCounted
class_name Party

## The player slots in one run and the rules for dying and being picked back
## up. `PartyMember` owns the state constants; mirroring them here keeps
## `Party.State` and `Party.MAX_DEATHS` readable without `party_member.gd`
## having to reference this script.

enum State { ALIVE = PartyMember.State.ALIVE, DOWNED = PartyMember.State.DOWNED, OUT = PartyMember.State.OUT }

const MAX_DEATHS := PartyMember.MAX_DEATHS
const REVIVE_SECONDS := PartyMember.REVIVE_SECONDS

var members: Array[PartyMember] = []

func add(member: PartyMember) -> void:
	members.append(member)

func member(id: int) -> PartyMember:
	for candidate in members:
		if candidate.id == id:
			return candidate
	return null

func living() -> Array[PartyMember]:
	var alive: Array[PartyMember] = []
	for candidate in members:
		if candidate.is_alive():
			alive.append(candidate)
	return alive

func alive_count() -> int:
	return living().size()

func all_dead() -> bool:
	return alive_count() == 0

## The mean of the living players, so a downed body does not drag the horde.
func centroid() -> Vector3:
	var total := Vector3.ZERO
	var count := 0
	for candidate in living():
		var body := _body(candidate)
		if body == null:
			continue
		total += body.position
		count += 1
	if count == 0:
		return Vector3.ZERO
	return total / float(count)

## The living player closest to `at` on the ground plane, or null if none.
func nearest_living(at: Vector3) -> PartyMember:
	var best: PartyMember = null
	var best_distance := INF
	for candidate in living():
		var body := _body(candidate)
		if body == null:
			continue
		var distance := Vector2(at.x, at.z).distance_to(Vector2(body.position.x, body.position.z))
		if distance < best_distance:
			best_distance = distance
			best = candidate
	return best

## The only place death state changes. Returns "downed", "out" or "run_end", or
## "" when no member has that id. The run-end check happens after the death
## applies and before the "out" result, so the last living player's third death
## ends the run instead of reporting a death nobody can revive.
func on_defeated(id: int) -> String:
	var target := member(id)
	if target == null:
		return ""
	target.down()
	if alive_count() == 0:
		return "run_end"
	if target.state == PartyMember.State.OUT:
		return "out"
	return "downed"

## Ticks every downed player's revive. `radius_of` is a `Callable(PartyMember)
## -> float` that supplies the downed body's pickup radius; any living player
## inside it contributes `delta`. A tick with nobody close resets the progress.
func tick_revives(delta: float, radius_of: Callable) -> Array:
	var revived: Array = []
	for downed in members:
		if downed.state != PartyMember.State.DOWNED:
			continue
		var downed_body := _body(downed)
		if downed_body == null:
			downed.revive_progress = 0.0
			continue
		var radius: float = radius_of.call(downed)
		if not _has_living_helper(downed_body, radius):
			downed.revive_progress = 0.0
			continue
		downed.revive_progress += delta
		# Timers accumulate in floating point: fifty 0.1 ticks sum to a hair
		# under 5.0, so reaching the target needs an explicit small epsilon
		# rather than exact equality or `is_equal_approx`.
		if downed.revive_progress >= REVIVE_SECONDS - 1e-4:
			downed.revive()
			revived.append(downed.id)
	return revived

func _has_living_helper(downed_body: Node3D, radius: float) -> bool:
	for candidate in members:
		if not candidate.is_alive():
			continue
		var body := _body(candidate)
		if body == null:
			continue
		var distance := Vector2(downed_body.position.x, downed_body.position.z).distance_to(
			Vector2(body.position.x, body.position.z)
		)
		if distance <= radius:
			return true
	return false

## The scene node a member is measured from: their wizard, or the test-only
## `meta` stand-in. A freed instance is treated as no position, and so is
## anything that is not a `Node3D`.
func _body(candidate: PartyMember) -> Node3D:
	if is_instance_valid(candidate.wizard):
		return candidate.wizard
	if is_instance_valid(candidate.meta) and candidate.meta is Node3D:
		return candidate.meta as Node3D
	return null
