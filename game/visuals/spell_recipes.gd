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
	"bard": Color(0.91, 0.58, 0.77),
	# The roster classes each own one hue, so two players of different classes
	# never read as the same caster in a crowded fight.
	"knight": Color(0.66, 0.76, 0.90),
	"paladin": Color(1.0, 0.86, 0.50),
	"ranger": Color(0.86, 1.00, 0.62),
	"rogue": Color(0.60, 0.62, 0.86),
	"assassin": Color(0.92, 0.24, 0.34),
	"sorcerer": Color(0.34, 0.88, 1.0),
	"warlock": Color(1.0, 0.44, 0.16),
	"necromancer": Color(0.66, 0.38, 0.92),
}

## A near-white core: the one value that separates a shot from the meadow.
const CORE := Color(1.0, 1.0, 0.96)
const SHAFT_LENGTH := 2.3

const IDS := [
	"arcane_bolt", "arcane_blast", "mana_lance", "gravity_well", "blink",
	"ward", "sigil", "arcane_orbit", "time_warp", "meteor",
	"mace", "mend", "zeal", "swiftness", "warding_light",
	"hymn_of_renewal", "sanctuary", "consecration", "absolution", "rally",
]

## The eight roster classes share a shape grammar instead of a recipe function
## each: every row names a family and the numbers that family needs. A bow shot
## and a fan of knives differ by `arrows` and `fan`, not by code.
const ROSTER := {
	"pied_piper": {"family": "music", "color": "#f28aff", "piper": true},
	"battle_ballad": {"family": "music", "color": "#ffb45e", "piper": false},
	"quickstep_reel": {"family": "music", "color": "#96e9ff", "piper": false},
	"iron_chorus": {"family": "music", "color": "#d7dfea", "piper": false},
	"falcon_fanfare": {"family": "music", "color": "#ffdc73", "piper": false},
	"grand_crescendo": {"family": "music", "color": "#fda3d4", "piper": false},
	"warding_refrain": {"family": "music", "color": "#9ae2ef", "piper": false},
	"mending_melody": {"family": "music", "color": "#a0ffc7", "piper": false},
	"renewal_nocturne": {"family": "music", "color": "#a1e882", "piper": false},
	"cleansing_canticle": {"family": "music", "color": "#fff0b9", "piper": false},
	# --- knight ---
	"longsword": {"family": "blade", "slashes": 2},
	"shield_bash": {"family": "slam"},
	"whirl": {"family": "orbit"},
	"lunge": {"family": "dash"},
	"iron_guard": {"family": "barrier"},
	"warcry": {"family": "blessing"},
	"ground_slam": {"family": "slam"},
	"banner": {"family": "field"},
	"crushing_blow": {"family": "falling"},
	"hold_the_line": {"family": "field"},
	# --- paladin ---
	"warhammer": {"family": "blade", "slashes": 1},
	"hammerfall": {"family": "falling"},
	"charge": {"family": "dash"},
	"aegis": {"family": "barrier"},
	"hand_of_the_fallen": {"family": "nova"},
	"vow_of_vigour": {"family": "barrier"},
	"judgement": {"family": "nova", "rays": 8},
	"warding_ground": {"family": "field"},
	"unbroken_line": {"family": "field"},
	"martyrs_vow": {"family": "blessing"},
	# --- ranger ---
	"longbow": {"family": "bow", "arrows": 3, "fan": 26.0},
	"aimed_shot": {"family": "bow", "arrows": 1, "fan": 0.0},
	"volley": {"family": "bow", "arrows": 5, "fan": 40.0},
	"piercing_shot": {"family": "pierce"},
	"rain_of_arrows": {"family": "rain", "arrows": 6},
	"snare_trap": {"family": "field"},
	"barbed_net": {"family": "field"},
	"backstep": {"family": "dash"},
	"camouflage": {"family": "blessing"},
	"hunting_grounds": {"family": "field"},
	# --- rogue ---
	"twin_daggers": {"family": "blade", "slashes": 2},
	"fan_of_knives": {"family": "bow", "arrows": 4, "fan": 34.0},
	"ricochet": {"family": "bow", "arrows": 2, "fan": 12.0},
	"dash": {"family": "dash"},
	"shadowstep": {"family": "dash"},
	"caltrops": {"family": "field"},
	"smoke_bomb": {"family": "field"},
	"cutpurse": {"family": "blessing"},
	"evasion": {"family": "blessing"},
	"blade_dance": {"family": "orbit"},
	# --- assassin ---
	"dagger": {"family": "blade", "slashes": 1},
	"ghost_step": {"family": "dash"},
	"backstab": {"family": "dash"},
	"bladestorm": {"family": "orbit"},
	"assassinate": {"family": "falling"},
	"garrote": {"family": "beam"},
	"thousand_cuts": {"family": "nova", "rays": 12},
	"killers_focus": {"family": "blessing"},
	"deaths_ledger": {"family": "field"},
	"shadow_twin": {"family": "summon", "scale": 1.0},
	# --- sorcerer ---
	"arcane_dart": {"family": "bolt"},
	"discharge": {"family": "nova", "rays": 6},
	"force_lance": {"family": "beam"},
	"cataclysm": {"family": "falling"},
	"rift_step": {"family": "dash"},
	"double_vision": {"family": "blessing"},
	"orbiting_orbs": {"family": "orbit"},
	"charged_ground": {"family": "field"},
	"mana_font": {"family": "field"},
	"fracture": {"family": "pull"},
	# --- warlock ---
	"shadow_bolt": {"family": "bolt"},
	"imp_pack": {"family": "summon", "scale": 0.8},
	"hell_hound": {"family": "summon", "scale": 0.9},
	"hellcaster": {"family": "summon", "scale": 1.0},
	"bulwark": {"family": "summon", "scale": 1.2},
	"rupture_imp": {"family": "summon", "scale": 0.8},
	"soul_lance": {"family": "beam"},
	"hellgate": {"family": "pull"},
	"mark_of_the_abyss": {"family": "field"},
	"doom": {"family": "falling"},
	# --- necromancer ---
	"death_bolt": {"family": "bolt"},
	"raise_skeleton_warrior": {"family": "summon", "scale": 1.0},
	"raise_skeleton_archer": {"family": "summon", "scale": 1.0},
	"reanimate": {"family": "summon", "scale": 1.05},
	"risen_husk": {"family": "summon", "scale": 0.9},
	"bone_colossus": {"family": "summon", "scale": 1.45},
	"siphoning_beam": {"family": "beam"},
	"decay_field": {"family": "field"},
	"grasping_hands": {"family": "field"},
	"soul_burst": {"family": "nova", "rays": 8},
}

static func has(id: String) -> bool:
	return IDS.has(id) or ROSTER.has(id)

static func ids() -> Array[String]:
	var out: Array[String] = []
	for id in IDS:
		out.append(str(id))
	for id in ROSTER:
		out.append(str(id))
	return out

static func build(id: String, ctx: Dictionary) -> Array:
	return _choreograph(_authored(id, ctx), ctx)

static func _authored(id: String, ctx: Dictionary) -> Array:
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
		"rally":
			return _rally(ctx)
	if ROSTER.has(id):
		return _by_family(str(ROSTER[id]["family"]), ctx, ROSTER[id])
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
	return _choreograph(beats, ctx)

## Give each authored shape a motion profile while keeping all radius, reach and
## timing from the recipe. The same beats are used for host and guest casts.
static func _choreograph(beats: Array, ctx: Dictionary) -> Array:
	for i in beats.size():
		var beat: Dictionary = beats[i]
		var shape := str(beat["shape"])
		var rise := float(beat.get("rise", 0.0))
		match shape:
			"slash":
				beat["dir"] = _aim(ctx)
			"rock":
				beat["spin"] = 475.0
				beat["land"] = rise < 0.0
			"shard":
				beat["spin"] = beat.get("spin", 185.0 if i % 2 == 0 else -220.0)
				if rise < 0.0:
					beat["land"] = true
				elif rise > 0.0 and not beat.has("orbital"):
					var angle := float(i) * 2.39996
					beat["travel"] = Vector3(cos(angle), 0.0, sin(angle)) * 0.38
					beat["arc"] = 0.27
			"dome":
				if beat.get("at", "") == "body" and float(beat.get("life", 0.0)) >= 0.8:
					beat["follow"] = true
			"ghost":
				beat["travel"] = _aim(ctx) * 0.58
				beat["grow"] = 0.69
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
			"size": 0.48,
			"travel": (target - _ring_point(target, radius, i, 6)) * 0.84,
			"rise": -radius * 0.30,
			"grow": 0.45,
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
	return _orbit(ctx)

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
				"alpha": 0.28, "land": true, "life": maxf(impact, 0.1)},
		{"shape": "ring", "at": "target", "size": 0.3, "grow": radius / 0.3,
				"alpha": 0.62, "land": true, "life": maxf(impact, 0.1)},
		# The rock falls the last 22 m in the last 0.45 s before impact.
		{"shape": "rock", "at": target + Vector3.UP * 22.0, "size": 2.1,
				"grow": 0.54, "rise": -22.0, "delay": rock_delay, "life": 0.45},
		{"shape": "streak", "at": target + Vector3.UP * 22.45, "dir": Vector3.UP,
				"size": 7.0, "width": 0.82, "rise": -22.0, "land": true,
				"delay": rock_delay, "life": 0.45},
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

static func _rally(ctx: Dictionary) -> Array:
	var point := _target(ctx)
	var beats: Array = [
		_cast_tell(0.34, 0.27),
		{"shape": "beam", "at": point, "dir": Vector3.UP, "size": 3.8,
				"width": 0.56, "life": 0.74, "tint": CORE},
		{"shape": "glyph", "at": point, "size": 0.66, "grow": 2.5,
				"spin": -130.0, "life": 1.0},
		{"shape": "ring", "at": point, "size": 0.45, "grow": 3.4,
				"rise": 1.85, "life": 0.53},
	]
	for i in 4:
		beats.append({"shape": "shard", "at": _ring_point(point, 0.88, i, 4),
				"size": 0.42, "rise": 1.35, "life": 0.42, "delay": 0.04 * i})
	return beats

# --- roster classes -------------------------------------------------------
#
# One family per shape of spell, so a new class is a table row rather than a
# function. Every family opens with something at the caster: a cast with no
# tell at its own origin reads as though it came from nowhere.

static func _by_family(family: String, ctx: Dictionary, row: Dictionary) -> Array:
	match family:
		"music":
			return _music(ctx, Color(str(row["color"])), bool(row["piper"]))
		"bow":
			return _bow(ctx, int(row.get("arrows", 1)), float(row.get("fan", 0.0)))
		"rain":
			return _arrow_rain(ctx, int(row.get("arrows", 6)))
		"blade":
			return _blade(ctx, int(row.get("slashes", 1)))
		"slam":
			return _slam(ctx)
		"beam":
			return _beam(ctx)
		"pierce":
			return _pierce(ctx)
		"field":
			return _field(ctx)
		"dash":
			return _dash(ctx)
		"blessing":
			return _blessing(ctx)
		"barrier":
			return _barrier(ctx)
		"summon":
			return _summon(ctx, float(row.get("scale", 1.0)))
		"nova":
			return _nova(ctx, int(row.get("rays", 8)))
		"orbit":
			return _orbit(ctx)
		"bolt":
			return _bolt(ctx)
		"pull":
			return _pull(ctx)
		"falling":
			return _falling(ctx)
	return []

static func _music(ctx: Dictionary, tint: Color, piper: bool) -> Array:
	var origin := _origin(ctx)
	var target := _target(ctx)
	var radius := float(ctx.get("radius", 8.0))
	var beats: Array = []
	for i in range(3):
		beats.append({"shape": "ring", "at": "feet", "size": radius * (0.35 + i * 0.26),
				"delay": i * 0.13, "life": 0.72, "alpha": 0.59, "tint": tint})
	for i in range(7):
		var theta := TAU * float(i) / 7.0
		var toward := Vector3(cos(theta), 0.0, sin(theta))
		var start := origin + Vector3.UP * 1.55 + toward * 0.48
		beats.append({"shape": "orb", "at": start, "travel": toward * (2.6 if piper else 1.7), "rise": 1.6,
				"size": 0.11 + (i % 3) * 0.045, "delay": i * 0.065, "life": 0.88, "tint": tint})
	if not piper:
		beats.append({"shape": "ring", "at": target + Vector3.UP * 0.16,
				"size": 1.75, "delay": 0.18, "life": 1.05, "alpha": 0.82, "tint": tint})
	return beats

## Arrows: a short tracer off the bow plus one arrowhead per shot, fanned
## across the weapon's cone and landing where the cast was aimed. The bow keeps
## its cone hit; only the picture changed.
static func _bow(ctx: Dictionary, arrows: int, fan: float) -> Array:
	var aim := _aim(ctx)
	var reach := _reach(ctx)
	var origin := _origin(ctx)
	var target := _target(ctx)
	# Land on the aimed point, not at the end of the weapon's range: an arrow
	# that flies past its target reads as a tracer, not as a shot.
	var distance := clampf(origin.distance_to(target), 1.4, maxf(reach, 1.4))
	var count := clampi(arrows, 1, 5)
	var flight := clampf(distance / 80.0, 0.09, 0.20)
	var tint := tint_for(ctx)
	var edge := CORE.lerp(tint, 0.45)
	var beats: Array = [
		{"shape": "orb", "at": "muzzle", "size": 0.16, "grow": 2.4, "life": 0.14},
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": 3.0, "life": 0.22},
	]
	for i in count:
		var skew := 0.0
		if count > 1:
			skew = deg_to_rad(lerpf(-fan, fan, float(i) / float(count - 1)))
		var dir := aim.rotated(Vector3.UP, skew)
		var start := origin + Vector3.UP * SpellFx.MUZZLE_HEIGHT + dir * 0.45
		var travel := dir * maxf(0.0, distance - 0.45) - Vector3.UP * 0.45
		var tail := start - dir * SHAFT_LENGTH
		var delay := 0.025 * float(i)
		beats.append({"shape": "shard", "at": start, "size": 0.58, "grow": 0.74,
				"travel": travel, "arc": 0.32, "life": flight, "delay": delay, "tint": tint})
		beats.append({"shape": "streak", "at": tail, "dir": dir,
				"size": SHAFT_LENGTH, "width": 0.23, "arc": 0.32, "travel": travel,
				"life": flight, "delay": delay, "tint": edge})
		beats.append({"shape": "streak", "at": tail,
				"dir": (-dir).rotated(Vector3.UP, deg_to_rad(26.0)),
				"size": 0.56, "width": 0.13, "arc": 0.32, "travel": travel,
				"life": flight, "delay": delay, "tint": tint})
		beats.append({"shape": "streak", "at": tail,
				"dir": (-dir).rotated(Vector3.UP, deg_to_rad(-26.0)),
				"size": 0.56, "width": 0.13, "arc": 0.32, "travel": travel,
				"life": flight, "delay": delay, "tint": tint})
	return beats

## Arrows falling into a marked patch: the telegraph says where, the shafts say
## when, and the ring at the end is the moment the damage lands.
static func _arrow_rain(ctx: Dictionary, arrows: int) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var impact := maxf(_delay(ctx), 0.5)
	var count := clampi(arrows, 3, 8)
	var start := maxf(radius * 0.08, 0.2)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.5, "grow": 4.0, "life": 0.3},
		{"shape": "disc", "at": "target", "size": start, "grow": radius / start,
				"alpha": 0.25, "life": impact},
		{"shape": "ring", "at": "target", "size": radius, "alpha": 0.6, "life": impact},
	]
	for i in count:
		var point := _ring_point(target, radius * 0.7, i, count)
		beats.append({"shape": "shard", "at": point + Vector3.UP * 9.0, "size": 0.6,
				"grow": 1.1, "rise": -9.0, "delay": maxf(0.0, impact - 0.28 + 0.035 * float(i)),
				"life": 0.28})
	beats.append({"shape": "ring", "at": "target", "size": 0.5,
			"grow": radius * 1.3 / 0.5, "delay": impact, "life": 0.3})
	return beats

static func _blade(ctx: Dictionary, slashes: int) -> Array:
	var radius := _radius(ctx)
	var aim := _aim(ctx)
	var count := clampi(slashes, 1, 3)
	var beats: Array = [
		{"shape": "slash", "at": "body", "size": radius * 0.8, "life": 0.14, "alpha": 0.75},
	]
	for i in count:
		beats.append({"shape": "slash", "at": "body", "size": radius * (0.8 + 0.2 * float(i)),
				"life": 0.12, "alpha": 0.5, "delay": 0.05 * float(i), "spin": 40.0})
	beats.append({"shape": "shard", "at": _origin(ctx) + aim * radius * 0.85,
			"size": 0.5, "grow": 1.2, "life": 0.22})
	return beats

static func _slam(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.5, "grow": radius / 0.5, "life": 0.28},
		{"shape": "disc", "at": "feet", "size": radius * 0.8, "alpha": 0.18, "life": 0.3},
	]
	for i in 6:
		beats.append({"shape": "shard", "at": _ring_point(origin, radius * 0.7, i, 6),
				"size": 0.6, "grow": 1.2, "rise": 0.8, "life": 0.4,
				"delay": 0.04 * float(i)})
	beats.append({"shape": "dome", "at": "body", "size": radius * 0.7,
			"alpha": 0.12, "life": 0.3})
	return beats

static func _beam(ctx: Dictionary) -> Array:
	var reach := _reach(ctx)
	var aim := _aim(ctx)
	var end := _origin(ctx) + aim * reach
	var beats: Array = [
		{"shape": "beam", "at": "muzzle", "dir": aim, "size": reach, "life": 0.24},
		{"shape": "streak", "at": "muzzle", "dir": aim.rotated(Vector3.UP, deg_to_rad(5.0)),
				"size": reach * 0.7, "life": 0.18},
		{"shape": "streak", "at": "muzzle", "dir": aim.rotated(Vector3.UP, deg_to_rad(-5.0)),
				"size": reach * 0.7, "life": 0.18, "delay": 0.02},
	]
	for i in 3:
		beats.append({"shape": "shard", "at": _ring_point(end, 0.9, i, 3), "size": 0.7,
				"grow": 0.6, "life": 0.3, "delay": 0.04 * float(i)})
	return beats

## One long arrow that goes through everything in the line: a bright shaft the
## length of the shot, a head at the far end, fletching at the near one.
static func _pierce(ctx: Dictionary) -> Array:
	var aim := _aim(ctx)
	var origin := _origin(ctx)
	var target := _target(ctx)
	var reach := _reach(ctx)
	var distance := clampf(origin.distance_to(target), 1.6, maxf(reach, 1.6))
	var tint := tint_for(ctx)
	var tail := origin + aim * 0.4
	return [
		{"shape": "orb", "at": "muzzle", "size": 0.18, "grow": 2.2, "life": 0.12,
				"tint": CORE},
		{"shape": "streak", "at": tail, "dir": aim, "size": maxf(distance - 0.4, 1.0),
				"width": 0.42, "alpha": 0.4, "life": 0.24, "tint": tint},
		{"shape": "streak", "at": tail, "dir": aim, "size": maxf(distance - 0.4, 1.0),
				"width": 0.18, "life": 0.24, "tint": CORE},
		{"shape": "streak", "at": tail, "dir": (-aim).rotated(Vector3.UP, deg_to_rad(24.0)),
				"size": 0.8, "width": 0.18, "life": 0.16, "tint": tint},
		{"shape": "streak", "at": tail, "dir": (-aim).rotated(Vector3.UP, deg_to_rad(-24.0)),
				"size": 0.8, "width": 0.18, "life": 0.16, "tint": tint},
		{"shape": "shard", "at": target, "size": 0.8, "grow": 1.0, "life": 0.3,
				"tint": tint},
		{"shape": "ring", "at": "target", "size": 0.4, "grow": 3.0, "life": 0.24,
				"delay": 0.04, "tint": tint},
	]

## A patch that stays put: runes, nets, auras. It holds for the spell's own
## duration so a long zone does not blink out while it is still working.
static func _field(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var hold := maxf(_duration(ctx), 0.9)
	var beats: Array = [
		_cast_tell(),
		{"shape": "glyph", "at": "target", "size": 0.5, "grow": radius / 0.5,
				"spin": 120.0, "life": 0.45},
		{"shape": "disc", "at": "target", "size": radius * 0.8, "alpha": 0.12, "life": hold},
		{"shape": "ring", "at": "target", "size": radius, "alpha": 0.8, "life": hold},
	]
	for i in 4:
		beats.append({"shape": "shard", "at": _ring_point(target, radius, i, 4),
				"size": 0.6, "grow": 0.6, "rise": 0.7, "life": 0.4,
				"delay": 0.05 * float(i)})
	return beats

static func _dash(ctx: Dictionary) -> Array:
	var aim := _aim(ctx)
	var origin := _origin(ctx)
	var distance := _target(ctx).distance_to(origin)
	var span := distance if distance > 0.1 else 2.7
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": 3.4, "life": 0.26},
		{"shape": "streak", "at": "muzzle", "dir": aim, "size": 1.6, "life": 0.14},
		{"shape": "ghost", "at": origin + aim * span * 0.27, "size": 1.0, "life": 0.24},
		{"shape": "ghost", "at": origin + aim * span * 0.64, "size": 1.0, "life": 0.24,
				"delay": 0.04},
		{"shape": "ring", "at": "target", "size": 0.4, "grow": 3.0, "life": 0.26,
				"delay": 0.06},
	]
	return beats

static func _blessing(ctx: Dictionary) -> Array:
	var body := _body(ctx)
	var beats: Array = [
		{"shape": "glyph", "at": "overhead", "size": 0.4, "grow": 2.6, "spin": 200.0,
				"life": 0.45},
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": 3.6, "life": 0.3},
		{"shape": "ring", "at": "body", "size": 0.9, "rise": 1.3, "life": 0.35,
				"delay": 0.06},
	]
	for i in 2:
		beats.append({"shape": "orb", "at": body + Vector3(0.4 - 0.8 * float(i), 0.0, 0.0),
				"size": 0.18, "grow": 1.8, "rise": 0.6, "life": 0.35})
	return beats

static func _barrier(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.5, "grow": radius / 0.5, "life": 0.3},
		{"shape": "dome", "at": "body", "size": radius, "alpha": 0.14, "life": _hold(ctx)},
	]
	for i in 5:
		beats.append({"shape": "shard", "at": _ring_point(origin, radius * 0.8, i, 5),
				"size": 0.7, "grow": 0.7, "rise": 1.2, "life": 0.4,
				"delay": 0.05 * float(i)})
	return beats

## Something is called up out of the ground: a glyph that opens, motes that rise
## out of it. None of the summons have gameplay yet, so the ground is the spell.
static func _summon(ctx: Dictionary, scale: float) -> Array:
	var radius := _radius(ctx) * maxf(scale, 0.5)
	var aim := _aim(ctx)
	var origin := _origin(ctx) + aim * 1.8
	var hold := maxf(_duration(ctx), 1.1)
	var beats: Array = [
		{"shape": "glyph", "at": "feet", "size": 0.5, "grow": radius / 0.5,
				"spin": 150.0, "life": 0.5},
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": radius / 0.4, "life": 0.45},
		{"shape": "dome", "at": "feet", "size": radius * 0.6, "alpha": 0.10, "life": hold},
	]
	for i in 6:
		beats.append({"shape": "orb", "at": _ring_point(origin, radius * 0.6, i, 6),
				"size": 0.16, "grow": 1.6, "rise": 1.5, "life": 0.6,
				"delay": 0.05 * float(i)})
	return beats

static func _nova(ctx: Dictionary, rays: int) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var count := clampi(rays, 4, 12)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": 0.6, "grow": radius / 0.6, "life": 0.3},
		{"shape": "disc", "at": "feet", "size": radius * 0.7, "alpha": 0.18, "life": 0.32},
	]
	for i in count:
		beats.append({"shape": "shard", "at": _ring_point(origin, radius * 0.6, i, count),
				"size": 0.5, "grow": 1.6, "life": 0.32, "delay": 0.02 * float(i)})
	beats.append({"shape": "ring", "at": "body", "size": 0.4, "grow": 3.2,
			"rise": 1.1, "life": 0.28})
	return beats

static func _orbit(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var origin := _origin(ctx)
	var hold := maxf(_duration(ctx), 0.5)
	var beats: Array = [
		{"shape": "ring", "at": "feet", "size": radius, "alpha": 0.31,
				"follow": true, "life": hold},
		{"shape": "orb", "at": "body", "size": 0.2, "grow": 1.6, "life": 0.3},
	]
	for i in 3:
		var offset := _ring_point(Vector3.ZERO, radius * 0.8, i, 3)
		beats.append({"shape": "shard", "at": origin + offset + Vector3.UP * 0.75,
				"orbital": offset, "follow": true, "size": 0.52, "life": hold})
	return beats

## The bolt itself is a real node (combat/projectile.tscn); this is the muzzle
## flash and the recoil ring that go with it.
static func _bolt(ctx: Dictionary) -> Array:
	var aim := _aim(ctx)
	return [
		{"shape": "orb", "at": "muzzle", "size": 0.18, "grow": 2.0, "life": 0.14},
		{"shape": "streak", "at": "muzzle", "dir": aim, "size": 1.4, "grow": 1.6,
				"life": 0.12},
		{"shape": "ring", "at": "feet", "size": 0.4, "grow": 2.6, "life": 0.22},
	]

## A gate that drags things in: the rim shrinks and the streaks run inward.
static func _pull(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var beats: Array = [
		_cast_tell(),
		{"shape": "ring", "at": "target", "size": radius, "grow": 0.35, "alpha": 0.9,
				"life": 0.5},
		{"shape": "glyph", "at": "target", "size": radius * 0.6, "spin": -200.0,
				"life": 0.5},
		{"shape": "dome", "at": "target", "size": radius * 0.7, "alpha": 0.10, "life": 0.5},
	]
	for i in 4:
		var from := _ring_point(target, radius, i, 4)
		beats.append({"shape": "streak", "at": from, "dir": (target - from).normalized(),
				"size": radius * 0.56, "travel": (target - from) * 0.46,
				"life": 0.35, "delay": 0.03 * float(i)})
	return beats

## A delayed strike from above: a telegraph that grows, the thing itself falling
## the last stretch, then the ring that says the damage landed.
static func _falling(ctx: Dictionary) -> Array:
	var radius := _radius(ctx)
	var target := _target(ctx)
	var impact := maxf(_delay(ctx), 0.6)
	var start := maxf(radius * 0.08, 0.2)
	return [
		_cast_tell(0.24, 0.24),
		{"shape": "disc", "at": "target", "size": start, "grow": radius / start,
				"alpha": 0.20, "land": true, "life": impact},
		{"shape": "ring", "at": "target", "size": 0.4, "grow": radius / 0.4,
				"alpha": 0.56, "land": true, "life": impact},
		{"shape": "beam", "at": target + Vector3.UP * 14.0, "dir": Vector3.DOWN,
				"size": 14.0, "width": 0.55, "alpha": 0.16, "life": impact},
		{"shape": "ring", "at": "target", "size": radius * 0.6, "alpha": 0.7,
				"life": impact},
		{"shape": "rock", "at": target + Vector3.UP * 16.0, "size": 1.6, "grow": 0.52,
				"rise": -16.0, "delay": maxf(0.0, impact - 0.35), "life": 0.35},
		{"shape": "streak", "at": target + Vector3.UP * 16.36, "dir": Vector3.UP,
				"size": 5.3, "width": 0.62, "rise": -16.0, "land": true,
				"delay": maxf(0.0, impact - 0.35), "life": 0.35},
		{"shape": "ring", "at": "target", "size": 0.5, "grow": radius * 1.4 / 0.5,
				"delay": impact, "life": 0.3},
		{"shape": "dome", "at": "target", "size": radius, "alpha": 0.16,
				"delay": impact, "life": 0.35},
		{"shape": "shard", "at": target, "size": 0.7, "grow": 1.4, "rise": 1.0,
				"delay": impact, "life": 0.4},
	]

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
