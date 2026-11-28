extends RefCounted
class_name SpellRecipes

## The recipe table: every planned ability id maps to the beats SpellFx plays for
## that cast. Pure data plus arithmetic on the cast's context — no nodes, no tree,
## no randomness, so the same cast always draws the same picture.
##
## A beat is one primitive: which shape, when it appears, how long it lives,
## where it sits and how it moves. Point names resolve inside SpellFx against the
## caster (feet, body, muzzle, overhead), the aim line (aim_end) and ctx.target.
## A beat may instead carry a world Vector3 for the points a recipe has to
## compute: a ring of shards, a blink afterimage, the gravity well's rim.
##
## Sizes: orb/shard/rock/ghost/glyph are plain scale; ring/disc/dome/slash are
## radii in metres (their meshes are 1 m radius at scale 1); beam/streak are
## lengths along +Z, with SpellFx's own 0.35 m / 0.12 m thickness (a beat's
## `width` overrides that thickness in metres).
##
## Numbers come from the cast's context wherever the spell is area- or
## reach-shaped (`radius`, `reach`), so an aspect rank changes the picture, and
## `delay`/`duration` keep the timed spells honest.

const SHAPES := ["ring", "disc", "dome", "beam", "orb", "shard", "streak",
		"glyph", "rock", "ghost", "slash"]
const AT_NAMES := ["feet", "muzzle", "target", "aim_end", "body", "overhead"]
const CLASS_TINTS := {
	"wizard": Color(0.55, 0.47, 1.0),
	"cleric": Color(1.0, 0.86, 0.45),
}

const IDS := [
	"arcane_bolt", "arcane_blast", "mana_lance", "gravity_well", "blink",
	"ward", "sigil", "arcane_orbit", "time_warp", "meteor",
	"mace", "mend", "zeal", "swiftness", "warding_light",
	"hymn_of_renewal", "sanctuary", "consecration", "absolution",
]

static func has(id: String) -> bool:
	return IDS.has(id)

static func ids() -> Array[String]:
	var out: Array[String] = []
	for id in IDS:
		out.append(str(id))
	return out

static func build(id: String, ctx: Dictionary) -> Array:
	match id:
		"arcane_bolt":
			return _arcane_bolt(ctx)
		"arcane_blast":
			return _arcane_blast(ctx)
		"mana_lance":
			return _mana_lance(ctx)
		"gravity_well":
			return _gravity_well(ctx)
		"blink":
			return _blink(ctx)
		"ward":
			return _ward(ctx)
		"sigil":
			return _sigil(ctx)
		"arcane_orbit":
			return _arcane_orbit(ctx)
		"time_warp":
			return _time_warp(ctx)
		"meteor":
			return _meteor(ctx)
		"mace":
			return _mace(ctx)
		"mend":
			return _mend(ctx)
		"zeal":
			return _zeal(ctx)
		"swiftness":
			return _swiftness(ctx)
		"warding_light":
			return _warding_light(ctx)
		"hymn_of_renewal":
			return _hymn_of_renewal(ctx)
		"sanctuary":
			return _sanctuary(ctx)
		"consecration":
			return _consecration(ctx)
		"absolution":
			return _absolution(ctx)
	return []

## The spell's own colour, or the element's when the hit was imbued.
static func tint_for(ctx: Dictionary) -> Color:
	var element := str(ctx.get("element", ""))
	if ElementFx.COLORS.has(element):
		return ElementFx.COLORS[element]
	var tint: Color = ctx.get("base_tint", CLASS_TINTS["wizard"])
	return tint

## For any weapon id that has no recipe row: one swing, and a longer reach gets
## a second streak so a big weapon reads as a bigger swing.
static func build_weapon(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var beats: Array = [
		{"shape": "slash", "at": "body", "size": radius, "life": 0.14, "alpha": 0.7},
	]
	if radius > 1.5:
		beats.append({"shape": "streak", "at": "muzzle", "dir": "aim",
				"size": radius, "life": 0.1})
	return beats

# --- wizard ---------------------------------------------------------------

static func _arcane_bolt(_ctx: Dictionary) -> Array:
	return [
		{"shape": "orb", "at": "muzzle", "size": 0.22, "grow": 2.27, "life": 0.16},
		{"shape": "streak", "at": "muzzle", "dir": "aim", "size": 1.6,
				"grow": 1.8, "life": 0.12},
		{"shape": "ring", "at": "feet", "size": 0.5, "grow": 2.8, "life": 0.26},
	]

static func _arcane_blast(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var beats: Array = [
		_cast_tell(),
		# The shockwave: a small ring opening to the blast's own radius. A nova
		# resolves on the point the cast named (`at`), so the picture stands
		# there too; otherwise a still shows the ring round the caster while the
		# damage lands on the body ahead.
		{"shape": "ring", "at": "target", "size": 0.6, "grow": radius / 0.6,
				"life": 0.32},
		# The hitbox itself, so the data states the radius the damage uses.
		{"shape": "ring", "at": "target", "size": radius, "alpha": 0.8,
				"delay": 0.1, "life": 0.24},
		{"shape": "disc", "at": "target", "size": radius, "alpha": 0.35, "life": 0.35},
		{"shape": "ring", "at": target + Vector3.UP * 1.1, "size": 0.4, "grow": 4.0,
				"rise": 1.2, "life": 0.3},
	]
	for i in 6:
		beats.append({"shape": "shard", "at": _ring_point(target, radius, i, 6),
				"size": 0.8, "grow": 1.3, "rise": 0.6, "life": 0.45,
				"delay": 0.05 * float(i)})
	return beats

static func _mana_lance(ctx: Dictionary) -> Array:
	var reach := _reach(ctx)
	var aim := _aim(ctx)
	var end := _origin(ctx) + aim * reach
	var beats: Array = [
		{"shape": "beam", "at": "muzzle", "dir": "aim", "size": reach, "life": 0.28},
	]
	for i in 2:
		# Two flanking streaks split off the lance's line a little.
		var skew := aim.rotated(Vector3.UP, deg_to_rad(6.0 if i == 0 else -6.0))
		beats.append({"shape": "streak", "at": "muzzle", "dir": skew,
				"size": reach * 0.8, "life": 0.22, "delay": 0.02 * float(i)})
	for i in 4:
		beats.append({"shape": "shard", "at": _ring_point(end, 1.1, i, 4),
				"size": 0.9, "grow": 0.5, "rise": 0.4, "life": 0.35})
	return beats

static func _gravity_well(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var beats: Array = [
		_cast_tell(),
		# The pull zone is recorded at the point the cast named (`at`), so the
		# rim the orbs ride is that point's rim, not the caster's.
		{"shape": "ring", "at": "target", "size": 0.5, "grow": radius / 0.5,
				"life": 0.4},
	]
	for i in 6:
		# Orbs around the field's rim, collapsing to a fist-sized spark. An orb's
		# size is a multiplier on a 0.5 m-radius mesh, so this starts near a
		# metre across; the row's field radius only places them.
		beats.append({
			"shape": "orb",
			"at": _ring_point(target, radius, i, 6) + Vector3.UP * radius * 0.35,
			"size": 0.9,
			"grow": 0.5,
			"life": 0.7,
			"delay": 0.05 * float(i),
		})
	return beats

static func _blink(ctx: Dictionary) -> Array:
	var origin := _origin(ctx)
	var aim := _aim(ctx)
	var target := _target(ctx)
	var distance := origin.distance_to(target)
	var beats: Array = [
		{"shape": "orb", "at": "feet", "size": 0.3, "grow": 3.0, "life": 0.25},
		{"shape": "ring", "at": "target", "size": 0.5, "grow": 6.0, "life": 0.3},
	]
	for i in 2:
		var step := 0.35 if i == 0 else 0.65
		beats.append({"shape": "ghost", "at": origin + aim * distance * step,
				"size": 1.0, "life": 0.3, "delay": 0.04 * float(i)})
	return beats

static func _ward(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var hold := _hold(ctx)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": radius / 0.4,
				"life": 0.35},
		# The bubble is the only visual the shield has, so it stays up for the
		# effect's duration rather than one flash.
		{"shape": "dome", "at": "body", "size": radius, "alpha": 0.12, "life": hold},
	]
	for i in 6:
		beats.append({"shape": "shard", "at": _ring_point(origin, 1.2, i, 6),
				"size": 0.8, "grow": 0.7, "rise": 1.6, "life": 0.5,
				"delay": 0.06 * float(i)})
	return beats

static func _sigil(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var beats: Array = [
		_cast_tell(),
		# A placed rune lands where the cast happened, so its sigil is drawn on
		# that same ground rather than on whatever body happened to arm the cast.
		{"shape": "glyph", "at": "feet", "size": 0.5, "grow": radius / 0.5,
				"spin": 180.0, "life": 0.4},
		{"shape": "ring", "at": "feet", "size": 0.6, "grow": radius / 0.6,
				"life": 0.4},
	]
	for i in 4:
		beats.append({"shape": "shard", "at": _ring_point(origin, radius, i, 4),
				"size": 0.8, "grow": 0.6, "rise": 0.5, "life": 0.4,
				"delay": 0.05 * float(i)})
	return beats

static func _arcane_orbit(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	return [
		{"shape": "orb", "at": "muzzle", "size": 0.2, "grow": 3.0, "life": 0.3},
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": radius / 0.4,
				"alpha": 0.3, "life": 0.4},
	]

static func _time_warp(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var beats: Array = [
		_cast_tell(),
		{"shape": "disc", "at": "target", "size": 0.7, "grow": radius / 0.7,
				"alpha": 0.3, "life": 0.45},
		# The field's rim collapses inward as time slows down.
		{"shape": "ring", "at": "target", "size": radius, "grow": 0.82, "life": 0.6},
	]
	for i in 8:
		var angle := TAU * float(i) / 8.0
		beats.append({"shape": "streak", "at": target + Vector3.UP * 0.5,
				"dir": Vector3(cos(angle), 0.0, sin(angle)),
				"size": 1.8, "life": 0.3, "delay": 0.02 * float(i)})
	return beats

static func _meteor(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var impact := _delay(ctx)
	var rock_delay := maxf(0.0, impact - 0.45)
	var impact_radius := radius * 1.75
	var start := maxf(radius * 0.06, 0.2)
	var beats: Array = [
		_cast_tell(0.3, 0.3),
		# The telegraph grows to the strike radius over the whole delay.
		{"shape": "disc", "at": "target", "size": start, "grow": radius / start,
				"alpha": 0.28, "life": maxf(impact, 0.1)},
		{"shape": "ring", "at": "target", "size": 0.3, "grow": radius / 0.3,
				"alpha": 0.5, "life": maxf(impact, 0.1)},
		# The rock falls the last 22 m in the last 0.45 s before impact.
		{"shape": "rock", "at": target + Vector3.UP * 22.0, "size": 2.4,
				"grow": 0.2, "rise": -22.0, "delay": rock_delay, "life": 0.45},
		{"shape": "ring", "at": "target", "size": 0.5,
				"grow": impact_radius / 0.5, "delay": impact, "life": 0.4},
		{"shape": "dome", "at": "target", "size": radius, "alpha": 0.18,
				"delay": impact, "life": 0.45},
	]
	for i in 12:
		beats.append({"shape": "shard", "at": _ring_point(target, 1.6, i, 12),
				"size": 1.0, "grow": 0.5, "rise": 0.7, "delay": impact,
				"life": 0.5})
	for i in 8:
		var angle := TAU * float(i) / 8.0
		beats.append({"shape": "streak", "at": target + Vector3.UP * 0.4,
				"dir": Vector3(cos(angle), 0.0, sin(angle)),
				"size": 4.0, "delay": impact, "life": 0.3})
	return beats

# --- cleric ---------------------------------------------------------------

static func _mace(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	return [
		{"shape": "slash", "at": "body", "size": radius, "life": 0.14, "alpha": 0.7},
		{"shape": "streak", "at": "muzzle", "dir": "aim", "size": radius,
				"life": 0.12},
		{"shape": "streak", "at": "muzzle", "dir": "aim", "size": radius,
				"life": 0.12, "delay": 0.03},
	]

static func _mend(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.5, "grow": radius / 0.5,
				"life": 0.4},
		{"shape": "disc", "at": "feet", "size": radius, "alpha": 0.3, "life": 0.4},
		{"shape": "ring", "at": "body", "size": 1.0, "rise": 1.4, "life": 0.4},
	]
	for i in 8:
		beats.append({"shape": "orb", "at": _ring_point(origin, radius * 0.5, i, 8),
				"size": 0.3, "grow": 1.6, "rise": 1.2, "life": 0.6,
				"delay": 0.04 * float(i)})
	return beats

static func _zeal(ctx: Dictionary) -> Array:
	var body := _body(ctx)
	var beats: Array = [
		{"shape": "glyph", "at": "overhead", "size": 0.4, "grow": 3.0,
				"spin": 240.0, "life": 0.5},
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": 4.0, "life": 0.3},
	]
	for offset in [-0.4, 0.4]:
		beats.append({"shape": "orb", "at": body + Vector3(offset, 0.0, 0.0),
				"size": 0.22, "grow": 1.8, "rise": 0.5, "life": 0.4})
	return beats

static func _swiftness(ctx: Dictionary) -> Array:
	var aim := _aim(ctx)
	var origin := _origin(ctx)
	# Swiftness owns the teal cue (it also lights the teal body halo): a teal
	# ground ring and ground speed lines, so it does not read as Zeal's gold.
	var fast := Color(0.45, 0.95, 0.85)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": 4.0, "life": 0.3,
				"tint": fast},
		{"shape": "orb", "at": "feet", "size": 0.3, "grow": 2.0, "life": 0.3,
				"tint": fast},
	]
	for i in 3:
		# Trails shed behind the body, laid on the ground so the run reads
		# without borrowing another overhead ring.
		var side := Vector3(0.9 * float(i - 1), 0.0, 0.0)
		beats.append({"shape": "streak", "at": origin - aim * 1.0 + side,
				"dir": -aim, "size": 2.4, "life": 0.2, "delay": 0.04 * float(i),
				"tint": fast, "alpha": 0.9})
	return beats

static func _warding_light(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.5, "grow": radius / 0.5,
				"life": 0.4},
		{"shape": "dome", "at": "body", "size": radius, "alpha": 0.14,
				"life": _hold(ctx)},
	]
	for i in 6:
		beats.append({"shape": "shard", "at": _ring_point(origin, radius, i, 6),
				"size": 0.8, "grow": 0.7, "rise": 1.4, "life": 0.5,
				"delay": 0.05 * float(i)})
	return beats

static func _hymn_of_renewal(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.5, "grow": radius / 0.5,
				"life": 0.4},
		{"shape": "dome", "at": "body", "size": radius, "alpha": 0.10, "life": 0.6},
	]
	for delay in [0.0, 0.25, 0.5]:
		beats.append({"shape": "ring", "at": "feet", "size": radius * 0.6,
				"grow": 1.25, "rise": 1.2, "delay": delay, "life": 0.5})
	return beats

static func _sanctuary(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	# Sanctuary is the cool warded circle, not Hymn's warm green wash: same
	# dome vocabulary, but a blue-white shell and a rune big enough to read.
	var cool := Color(0.62, 0.9, 1.0)
	return [
		{"shape": "ring", "at": "feet", "size": 0.6, "grow": radius / 0.6,
				"tint": cool, "alpha": 0.7, "life": 0.5},
		# A rune turns under the caster; a glyph's size is its ring radius, so it
		# stays a floor rune rather than growing into the dome's rim.
		{"shape": "glyph", "at": "feet", "size": 2.6, "spin": 55.0, "life": 0.6,
				"tint": Color(0.92, 0.98, 1.0), "alpha": 0.95},
		{"shape": "dome", "at": "body", "size": radius, "alpha": 0.26, "life": 0.6,
				"tint": cool},
	]

static func _consecration(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var beats: Array = [
		_cast_tell(),
		# Same rule as Sigil: the rune is placed at the cast's ground, so the
		# glyph and its shards stand on that ground.
		{"shape": "glyph", "at": "feet", "size": 0.5, "grow": radius / 0.5,
				"spin": 180.0, "life": 0.45},
		{"shape": "ring", "at": "feet", "size": 0.6, "grow": radius / 0.6,
				"life": 0.4},
	]
	for i in 4:
		beats.append({"shape": "shard", "at": _ring_point(origin, radius, i, 4),
				"size": 0.8, "grow": 0.6, "rise": 0.8, "life": 0.45,
				"delay": 0.04 * float(i)})
	return beats

static func _absolution(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.6, "grow": radius / 0.6,
				"life": 0.4},
		{"shape": "dome", "at": "body", "size": radius, "alpha": 0.12, "life": 0.7},
	]
	for i in 12:
		beats.append({"shape": "shard", "at": _ring_point(origin, radius, i, 12),
				"size": 0.9, "grow": 0.5, "rise": 0.8, "life": 0.6,
				"delay": 0.03 * float(i)})
	var sizes := [1.6, 1.2, 0.9]
	for i in 3:
		beats.append({"shape": "ring", "at": "body", "size": float(sizes[i]),
				"grow": 1.6, "rise": 2.0, "delay": 0.06 * float(i), "life": 0.5})
	return beats

# --- helpers --------------------------------------------------------------

## A short wand-tip flash for recipes whose beats all land away from the caster:
## every cast should start with something the eye can read at the caster.
static func _cast_tell(size := 0.24, life := 0.2) -> Dictionary:
	return {"shape": "orb", "at": "muzzle", "size": size, "grow": 2.0, "life": life}

## Barrier spells keep their bubble up for the effect's whole duration.
static func _hold(ctx: Dictionary) -> float:
	return maxf(_duration(ctx), 0.6)

static func _origin(ctx: Dictionary) -> Vector3:
	var origin: Vector3 = ctx.get("origin", Vector3.ZERO)
	return origin

static func _target(ctx: Dictionary) -> Vector3:
	var target: Vector3 = ctx.get("target", Vector3.ZERO)
	return target

static func _body(ctx: Dictionary) -> Vector3:
	return _origin(ctx) + Vector3.UP * SpellFx.BODY_HEIGHT

static func _aim(ctx: Dictionary) -> Vector3:
	var aim: Vector3 = ctx.get("aim", Vector3.FORWARD)
	if aim.length_squared() < 0.000001:
		return Vector3.FORWARD
	return aim.normalized()

static func _radius(ctx: Dictionary) -> float:
	return maxf(float(ctx.get("radius", 3.0)), 0.1)

static func _reach(ctx: Dictionary) -> float:
	return maxf(float(ctx.get("reach", 14.0)), 0.5)

static func _duration(ctx: Dictionary) -> float:
	return maxf(float(ctx.get("duration", 0.0)), 0.0)

static func _delay(ctx: Dictionary) -> float:
	return maxf(float(ctx.get("delay", 0.0)), 0.0)

## One point on a horizontal ring of `ring_radius` around `center`.
static func _ring_point(center: Vector3, ring_radius: float, index: int,
		count: int, phase := 0.0) -> Vector3:
	var angle := TAU * float(index) / float(count) + phase
	return center + Vector3(cos(angle), 0.0, sin(angle)) * ring_radius
