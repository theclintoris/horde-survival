extends RefCounted
class_name MovePerformance

## Caster performance: the short silhouette beat a spell makes with the body.
##
## Pure data plus a smoothstep sample; no nodes, no tree, no allocations beyond
## the returned Dictionary. Every value is a delta from the rest pose that
## `ActorVisual.pose` adds: rotations in radians and `root` in metres.
##
## `LENGTHS` is keyed by archetype, never by spell id. A length belongs to the
## silhouette, so several spells share one beat (all three healing gestures are
## `raise`) and a future spell can borrow a beat without touching the length
## table. `_ARCHETYPE_OF` is the single place an id meets the table; `length_for`
## goes id -> archetype -> length and an unknown id falls back to `point`.
##
## A curve is a list of keys `{t, left, right, body, head, root}`. A part that is
## absent from a key is zero, so each key states only what is moving. Positive X
## on an arm swings it forward/up (the rig's attack pose is the sign reference);
## positive Z sweeps the hand toward +X (outward for the right arm, across the
## body for the left). `weight` eases the whole delta in and out, and the curves
## themselves start and end at zero, so a cast never leaves the body twisted.

const ARCHETYPES := ["point", "thrust", "slam", "raise", "guard", "plant",
		"hold", "step", "heavy", "swing"]
const LENGTHS := {
	"point": 0.30,
	"thrust": 0.34,
	"slam": 0.42,
	"raise": 0.45,
	"guard": 0.40,
	"plant": 0.38,
	"hold": 0.50,
	"step": 0.22,
	"heavy": 0.55,
	"swing": 0.28,
}

## id -> archetype. The only id-to-archetype mapping in the file; `LENGTHS` and
## `_CURVES` stay keyed by the archetype names.
const _ARCHETYPE_OF := {
	# wizard
	"arcane_bolt": "point",
	"arcane_blast": "slam",
	"mana_lance": "thrust",
	"gravity_well": "hold",
	"blink": "step",
	"ward": "guard",
	"sigil": "plant",
	"arcane_orbit": "hold",
	"time_warp": "hold",
	"meteor": "heavy",
	# cleric
	"mace": "swing",
	"mend": "raise",
	"zeal": "raise",
	"swiftness": "step",
	"warding_light": "guard",
	"hymn_of_renewal": "raise",
	"sanctuary": "hold",
	"consecration": "plant",
	"absolution": "slam",
	"rally": "raise",
}

## archetype -> keyed curve. One block per archetype, with the silhouette it is
## aiming for; the ends are rest and the authored peak is that silhouette.
## `sample` returns these values as-is; `weight` is the caller's blend envelope.
## Arm X signs are pending Task 4's visual calibration; do not tune them here.
const _CURVES := {
	# point: the free hand punches forward while the staff stays planted; a short lean in.
	"point": [
		{"t": 0.0},
		{"t": 0.24, "left": Vector3(0.12, 0.0, 0.0), "right": Vector3(1.10, 0.0, 0.0),
				"body": Vector3(0.10, 0.0, 0.0), "head": Vector3(-0.05, 0.0, 0.0),
				"root": Vector3(0.0, 0.0, 0.04)},
		{"t": 0.50, "left": Vector3(0.10, 0.0, 0.0), "right": Vector3(0.95, 0.0, 0.0),
				"body": Vector3(0.08, 0.0, 0.0), "head": Vector3(-0.04, 0.0, 0.0),
				"root": Vector3(0.0, 0.0, 0.05)},
		{"t": 0.78, "right": Vector3(0.40, 0.0, 0.0), "body": Vector3(0.03, 0.0, 0.0),
				"root": Vector3(0.0, 0.0, 0.02)},
		{"t": 1.0},
	],
	# thrust: both hands drive forward with the body and a 0.10 m step.
	"thrust": [
		{"t": 0.0},
		{"t": 0.26, "left": Vector3(1.12, 0.0, 0.0), "right": Vector3(1.12, 0.0, 0.0),
				"body": Vector3(0.18, 0.0, 0.0), "head": Vector3(-0.06, 0.0, 0.0),
				"root": Vector3(0.0, 0.0, 0.06)},
		{"t": 0.50, "left": Vector3(1.00, 0.0, 0.0), "right": Vector3(1.00, 0.0, 0.0),
				"body": Vector3(0.15, 0.0, 0.0), "head": Vector3(-0.05, 0.0, 0.0),
				"root": Vector3(0.0, 0.0, 0.10)},
		{"t": 0.74, "left": Vector3(0.45, 0.0, 0.0), "right": Vector3(0.45, 0.0, 0.0),
				"body": Vector3(0.06, 0.0, 0.0), "root": Vector3(0.0, 0.0, 0.05)},
		{"t": 1.0},
	],
	# slam: both arms rise overhead in the first third, then chop down and forward as the body dips.
	"slam": [
		{"t": 0.0},
		{"t": 0.30, "left": Vector3(1.90, 0.0, 0.0), "right": Vector3(1.90, 0.0, 0.0),
				"body": Vector3(-0.10, 0.0, 0.0), "head": Vector3(-0.12, 0.0, 0.0),
				"root": Vector3(0.0, 0.02, 0.0)},
		{"t": 0.50, "left": Vector3(1.30, 0.0, 0.0), "right": Vector3(1.30, 0.0, 0.0),
				"body": Vector3(0.10, 0.0, 0.0), "head": Vector3(0.02, 0.0, 0.0),
				"root": Vector3(0.0, -0.04, 0.0)},
		{"t": 0.68, "left": Vector3(0.35, 0.0, 0.0), "right": Vector3(0.35, 0.0, 0.0),
				"body": Vector3(0.30, 0.0, 0.0), "head": Vector3(0.16, 0.0, 0.0),
				"root": Vector3(0.0, -0.12, 0.02)},
		{"t": 0.86, "body": Vector3(0.10, 0.0, 0.0), "head": Vector3(0.05, 0.0, 0.0),
				"root": Vector3(0.0, -0.04, 0.0)},
		{"t": 1.0},
	],
	# raise: both arms open up and out, the head tips back and the spine straightens.
	"raise": [
		{"t": 0.0},
		{"t": 0.28, "left": Vector3(1.20, 0.0, -0.55), "right": Vector3(1.20, 0.0, 0.55),
				"body": Vector3(-0.10, 0.0, 0.0), "head": Vector3(-0.18, 0.0, 0.0),
				"root": Vector3(0.0, 0.02, 0.0)},
		{"t": 0.50, "left": Vector3(1.45, 0.0, -0.75), "right": Vector3(1.45, 0.0, 0.75),
				"body": Vector3(-0.14, 0.0, 0.0), "head": Vector3(-0.24, 0.0, 0.0),
				"root": Vector3(0.0, 0.04, 0.0)},
		{"t": 0.74, "left": Vector3(1.05, 0.0, -0.55), "right": Vector3(1.05, 0.0, 0.55),
				"body": Vector3(-0.08, 0.0, 0.0), "head": Vector3(-0.14, 0.0, 0.0),
				"root": Vector3(0.0, 0.02, 0.0)},
		{"t": 1.0},
	],
	# guard: both forearms cross in front, the body crouches 0.08 m and the torso leans back.
	"guard": [
		{"t": 0.0},
		{"t": 0.24, "left": Vector3(0.95, 0.0, 0.45), "right": Vector3(0.95, 0.0, -0.45),
				"body": Vector3(-0.14, 0.0, 0.0), "head": Vector3(0.06, 0.0, 0.0),
				"root": Vector3(0.0, -0.08, 0.0)},
		{"t": 0.50, "left": Vector3(1.05, 0.0, 0.62), "right": Vector3(1.05, 0.0, -0.62),
				"body": Vector3(-0.16, 0.0, 0.0), "head": Vector3(0.08, 0.0, 0.0),
				"root": Vector3(0.0, -0.09, 0.0)},
		{"t": 0.76, "left": Vector3(0.60, 0.0, 0.30), "right": Vector3(0.60, 0.0, -0.30),
				"body": Vector3(-0.06, 0.0, 0.0), "root": Vector3(0.0, -0.03, 0.0)},
		{"t": 1.0},
	],
	# plant: the free hand reaches forward-down while the body bows 20 degrees and drops 0.10 m.
	"plant": [
		{"t": 0.0},
		{"t": 0.26, "left": Vector3(0.15, 0.0, -0.10), "right": Vector3(0.55, 0.0, 0.10),
				"body": Vector3(0.25, 0.0, 0.0), "head": Vector3(0.15, 0.0, 0.0),
				"root": Vector3(0.0, -0.06, 0.03)},
		{"t": 0.50, "left": Vector3(0.20, 0.0, -0.15), "right": Vector3(0.80, 0.0, 0.12),
				"body": Vector3(0.36, 0.0, 0.0), "head": Vector3(0.22, 0.0, 0.0),
				"root": Vector3(0.0, -0.10, 0.05)},
		{"t": 0.74, "left": Vector3(0.12, 0.0, -0.08), "right": Vector3(0.45, 0.0, 0.08),
				"body": Vector3(0.20, 0.0, 0.0), "head": Vector3(0.12, 0.0, 0.0),
				"root": Vector3(0.0, -0.05, 0.03)},
		{"t": 1.0},
	],
	# hold: a two-handed channel, arms out wide, spine arched 10 degrees back, with a slow sway.
	"hold": [
		{"t": 0.0},
		{"t": 0.28, "left": Vector3(0.45, 0.0, -0.95), "right": Vector3(0.45, 0.0, 0.95),
				"body": Vector3(-0.16, 0.0, 0.0), "head": Vector3(-0.05, 0.0, 0.0),
				"root": Vector3(0.0, 0.03, 0.0)},
		{"t": 0.50, "left": Vector3(0.55, 0.0, -1.10), "right": Vector3(0.55, 0.0, 1.10),
				"body": Vector3(-0.18, 0.0, 0.0), "head": Vector3(-0.07, 0.0, 0.0),
				"root": Vector3(0.0, 0.04, 0.0)},
		{"t": 0.72, "left": Vector3(0.48, 0.0, -0.98), "right": Vector3(0.48, 0.0, 0.98),
				"body": Vector3(-0.15, 0.0, 0.0), "head": Vector3(-0.05, 0.0, 0.0),
				"root": Vector3(0.0, 0.03, 0.0)},
		{"t": 1.0},
	],
	# step: a 25-degree torso twist with the arms trailing and a 0.05 m hop.
	"step": [
		{"t": 0.0},
		{"t": 0.22, "left": Vector3(-0.30, 0.0, 0.15), "right": Vector3(-0.55, 0.0, -0.25),
				"body": Vector3(0.12, -0.35, 0.0), "head": Vector3(0.0, 0.12, 0.0),
				"root": Vector3(0.0, 0.05, 0.02)},
		{"t": 0.50, "left": Vector3(-0.35, 0.0, 0.18), "right": Vector3(-0.62, 0.0, -0.28),
				"body": Vector3(0.15, -0.44, 0.0), "head": Vector3(0.0, 0.14, 0.0),
				"root": Vector3(0.0, 0.04, 0.04)},
		{"t": 0.78, "left": Vector3(-0.15, 0.0, 0.08), "right": Vector3(-0.30, 0.0, -0.12),
				"body": Vector3(0.07, -0.20, 0.0), "head": Vector3(0.0, 0.06, 0.0),
				"root": Vector3(0.0, 0.02, 0.02)},
		{"t": 1.0},
	],
	# heavy: a long crouching windup for half the beat, then a release up and forward.
	"heavy": [
		{"t": 0.0},
		{"t": 0.26, "left": Vector3(-1.30, 0.0, 0.0), "right": Vector3(-1.30, 0.0, 0.0),
				"body": Vector3(-0.22, 0.0, 0.0), "head": Vector3(-0.10, 0.0, 0.0),
				"root": Vector3(0.0, -0.10, 0.0)},
		{"t": 0.50, "left": Vector3(-1.55, 0.0, 0.0), "right": Vector3(-1.55, 0.0, 0.0),
				"body": Vector3(-0.26, 0.0, 0.0), "head": Vector3(-0.12, 0.0, 0.0),
				"root": Vector3(0.0, -0.12, 0.0)},
		{"t": 0.68, "left": Vector3(0.60, 0.0, 0.0), "right": Vector3(0.60, 0.0, 0.0),
				"body": Vector3(0.10, 0.0, 0.0), "head": Vector3(0.02, 0.0, 0.0),
				"root": Vector3(0.0, -0.02, 0.06)},
		{"t": 0.82, "left": Vector3(1.15, 0.0, 0.0), "right": Vector3(1.15, 0.0, 0.0),
				"body": Vector3(0.28, 0.0, 0.0), "head": Vector3(0.08, 0.0, 0.0),
				"root": Vector3(0.0, 0.03, 0.12)},
		{"t": 1.0},
	],
	# swing: a fast horizontal sweep; the right arm crosses the body as the torso twists 20 degrees.
	"swing": [
		{"t": 0.0},
		{"t": 0.20, "left": Vector3(0.10, 0.0, 0.25), "right": Vector3(0.35, 0.0, -0.95),
				"body": Vector3(0.0, -0.22, 0.10), "head": Vector3(0.0, 0.10, 0.0),
				"root": Vector3(0.02, 0.0, 0.03)},
		{"t": 0.48, "left": Vector3(0.08, 0.0, 0.30), "right": Vector3(0.30, 0.0, -1.20),
				"body": Vector3(0.0, -0.34, 0.14), "head": Vector3(0.0, 0.14, 0.0),
				"root": Vector3(0.04, 0.0, 0.05)},
		{"t": 0.72, "left": Vector3(0.0, 0.0, 0.10), "right": Vector3(0.10, 0.0, -0.60),
				"body": Vector3(0.0, -0.16, 0.06), "head": Vector3(0.0, 0.06, 0.0),
				"root": Vector3(0.02, 0.0, 0.02)},
		{"t": 1.0},
	],
}

static func archetype_for(id: String) -> String:
	var archetype: String = _ARCHETYPE_OF.get(id, "point")
	return archetype

static func length_for(id: String) -> float:
	return float(LENGTHS[archetype_for(id)])

static func has(id: String) -> bool:
	return _ARCHETYPE_OF.has(id)

## The delta for one spell at `t` (0..1 progress through its archetype's beat).
## Interpolates each part with smoothstep between the surrounding keys and
## returns the authored pose. The caller blends it with `weight(t)`, so the
## curves keep the amplitudes written in the table.
static func sample(id: String, t: float) -> Dictionary:
	var clamped := clampf(t, 0.0, 1.0)
	var keys: Array = _CURVES[archetype_for(id)]
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	var body := Vector3.ZERO
	var head := Vector3.ZERO
	var root := Vector3.ZERO
	for i in keys.size() - 1:
		var a: Dictionary = keys[i]
		var b: Dictionary = keys[i + 1]
		var t0 := float(a["t"])
		var t1 := float(b["t"])
		if clamped > t1 and i < keys.size() - 2:
			continue
		var u := 1.0 if t1 <= t0 else smoothstep(t0, t1, clamped)
		left = _part(a, "left").lerp(_part(b, "left"), u)
		right = _part(a, "right").lerp(_part(b, "right"), u)
		body = _part(a, "body").lerp(_part(b, "body"), u)
		head = _part(a, "head").lerp(_part(b, "head"), u)
		root = _part(a, "root").lerp(_part(b, "root"), u)
		break
	return {
		"arm_left": left,
		"arm_right": right,
		"body": body,
		"head": head,
		"root": root,
	}

## 0 at the ends, 1 at the midpoint: a smoothstep ramp up over the first half
## and a smoothstep fade out over the second, so the blend never snaps.
static func weight(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return smoothstep(0.0, 0.5, x) * (1.0 - smoothstep(0.5, 1.0, x))

static func _part(key: Dictionary, part: String) -> Vector3:
	var value: Vector3 = key.get(part, Vector3.ZERO)
	return value
