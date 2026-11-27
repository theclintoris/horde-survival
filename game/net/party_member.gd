extends RefCounted
class_name PartyMember

## One player's slot in a co-op run: their body, their build and how many times
## they have gone down. The state constants live here rather than on `Party`
## because `party_member.gd` must not reference `Party`: a two-way `class_name`
## dependency with a constant initializer is a cyclic-reference parse error.
## `Party` mirrors these constants so call sites can still read `Party.State`.

enum State { ALIVE, DOWNED, OUT }

const MAX_DEATHS := 3
const REVIVE_SECONDS := 5.0

var id := 0
var class_id := ""
var wizard: Wizard = null
var build: BuildState = null
var draft: DraftActions = null
var abilities: Array = []
var heal_mult := 1.0
var deaths := 0
var state: int = State.ALIVE
var revive_progress := 0.0
## The health fraction `revive()` asked for; `Main` applies it to the body so
## the host and the guest agree on the number.
var revive_fraction := 0.0
var base_health := 100.0
var damage := 100.0
## Test-only stand-in for the body when no `Wizard` is in the scene. Production
## sets `wizard`, and `Party` treats anything that is not a `Node3D` as absent.
var meta: Node = null

func is_alive() -> bool:
	return state == State.ALIVE

func is_out() -> bool:
	return state == State.OUT

## Records one defeat. Only sets the fields; `Party.on_defeated` owns the
## transition rules and the run-end check. An OUT player is left untouched so a
## duplicate defeat cannot inflate the replicated `deaths` count.
func down() -> void:
	if state == State.OUT:
		return
	deaths += 1
	if deaths >= MAX_DEATHS:
		state = State.OUT
		return
	state = State.DOWNED
	revive_progress = 0.0

## Clears the death state; the caller applies `revive_fraction` to the body.
func revive() -> void:
	state = State.ALIVE
	revive_progress = 0.0
	revive_fraction = 0.5
