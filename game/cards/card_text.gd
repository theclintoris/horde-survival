extends RefCounted
class_name CardText

const IMBUE_DETAILS := {
	"Acid": "Marks enemies with corrosion.",
	"Death": "Executes enemies left below 10% health.",
	"Fire": "Burns enemies for damage over time.",
	"Ice": "Slows enemy movement and attacks.",
	"Light": "Deals 50% more damage to undead.",
	"Lightning": "Chains to up to two nearby enemies.",
	"Poison": "Applies stacking damage over time.",
	"Water": "Soaks enemies hit by the bolt.",
}

static func fmt(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return String.num(value, 1)

static func face(card: Dictionary) -> String:
	match str(card.get("kind", "stat")):
		"aspect":
			return "%s · %s +%d" % [_ability_name(card), Aspects.label(str(card.get("aspect", ""))), int(card.get("ranks", 0))]
		"learn":
			return "Learn " + _ability_name(card)
		"replace":
			return "Replace %s with %s" % [_leaving_name(card), _ability_name(card)]
		"imbue":
			var element := str(card.get("element", ""))
			return "Imbue: " + (element if element != "" else "Unknown")
		_:
			var amount := Rarity.value_for(card)
			if card.get("stat", "") in Rarity.DISCRETE_STATS:
				return "%s +%d" % [card.get("stat", ""), int(amount)]
			return "%s +%s%%" % [card.get("stat", ""), fmt(amount)]

static func detail(card: Dictionary, context: Dictionary) -> String:
	var scope := "party-wide" if card.get("scope", "self") == "party" else "applies to you"
	var kind := str(card.get("kind", "stat"))
	if kind == "imbue":
		return IMBUE_DETAILS.get(card.get("element", ""), "%s · %s" % [face(card), scope])
	if kind == "aspect":
		var field := str(card.get("field", ""))
		return "%s %s → %s · %s" % [field,
				_aspect_amount(field, float(card.get("before", 0.0))),
				_aspect_amount(field, float(card.get("after", 0.0))), scope]
	var is_rally := str(card.get("ability_id", "")) == "rally"
	if kind == "learn":
		var ranks := int(card.get("ranks", 0))
		var effect := "Instantly revives a nearby downed ally" if is_rally else "New spell"
		return effect if ranks <= 0 else "%s · %d ranks" % [effect, ranks]
	if kind == "replace":
		var level := int(card.get("new_level", 1))
		var result := "Keeps %d ranks · arrives at level %d · 80%% of the leaving spell" % [level - 1, level]
		return "Instantly revives a nearby downed ally · " + result if is_rally else result
	var before: float = context.get("stat_total", 0.0)
	# `totals` is the whole map, so an absent stat means the build holds none of it -
	# not that it holds whatever `stat_total` (one hardcoded stat) happens to be.
	# Without this default, a Max HP card on a wizard holding one Damage card read
	# "7.5% -> 13.5%" instead of "0% -> 6%", and Luck read "7.5 -> 8.5".
	if context.has("totals"):
		before = float(context["totals"].get(card.get("stat", ""), 0.0))
	var after := before + Rarity.value_for(card)
	if card.get("stat", "") in Rarity.DISCRETE_STATS:
		return "%s · %s → %s · %s" % [face(card), fmt(before), fmt(after), scope]
	return "%s · %s%% → %s%% · %s" % [face(card), fmt(before), fmt(after), scope]

static func _aspect_amount(field: String, value: float) -> String:
	if field == "reduction":
		return "%d%%" % int(roundf(value * 100.0))
	if field in ["duration", "cooldown"]:
		return "%.1f" % value
	return fmt(value)

static func _ability_name(card: Dictionary) -> String:
	var named := str(card.get("ability_name", ""))
	if named != "":
		return named
	return {"arcane_bolt": "Arcane Bolt"}.get(str(card.get("ability_id", "")), str(card.get("ability_id", "Ability")))

static func _leaving_name(card: Dictionary) -> String:
	var named := str(card.get("replaces_name", ""))
	if named != "":
		return named
	var id := str(card.get("replaces", ""))
	if id == "":
		return "Ability"
	return {"arcane_bolt": "Arcane Bolt"}.get(id, id)
