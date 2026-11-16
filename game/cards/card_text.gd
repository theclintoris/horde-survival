extends RefCounted
class_name CardText

static func fmt(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return String.num(value, 1)

static func face(card: Dictionary) -> String:
	match card.get("kind", "stat"):
		"ability":
			return "%s +%d levels" % [_ability_name(card), Rarity.ability_levels(card.get("rarity", 0))]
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
	if card.get("kind") != "stat":
		return "%s · %s" % [face(card), scope]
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

static func _ability_name(card: Dictionary) -> String:
	return {"arcane_bolt": "Arcane Bolt"}.get(card.get("ability_id"), str(card.get("ability_id", "Ability")))
