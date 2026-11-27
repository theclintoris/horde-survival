extends Control
class_name Shop

## The between-runs shop: one row per stat the player can buy with gold.
##
## The sixteen live rows map straight onto `MetaProgress`. The four locked rows
## have nothing behind them yet (pickups and co-op revive), so they are shown
## with a reason, cost nothing and refuse purchase.
##
## `rows()` rebuilds the list on every call from `PURCHASABLE` + `LOCKED`
## instead of caching it: after a purchase the screen and the profile cannot
## drift apart, because there is only one copy of the state to read.

const PURCHASABLE: Array[String] = [
	"Damage",
	"Critical Chance",
	"Critical Damage",
	"Cast Speed",
	"Ability Size",
	"Max HP",
	"Move Speed",
	"Luck",
	"Reroll",
	"Banish",
	"Lock",
	"Exp Gain",
	"Bounty",
	"Regen",
	"Armour",
	"Dodge",
]

const LOCKED := {
	"Pickup Range": "No pickups yet",
	"Revive Speed": "Co-op only",
	"Revive Charges": "Co-op only",
	"Revive AoE": "Co-op only",
}

var meta: MetaProgress = null

func bind(new_meta: MetaProgress) -> void:
	meta = new_meta
	_build_rows()

## Twenty entries: the sixteen purchasable rows in display order, then the four
## locked ones. A live row carries the current level and next cost, and reads
## "MAX" once the stat is capped; a locked row costs 0 and carries its reason.
func rows() -> Array:
	var out: Array = []
	for stat in PURCHASABLE:
		var stat_level := 0
		var cost := 0
		var label := ""
		var purchasable := true
		if meta != null:
			stat_level = meta.level(stat)
			cost = meta.cost(stat)
			if stat_level >= MetaProgress.MAX_LEVEL:
				label = "MAX"
				purchasable = false
		out.append({
			"stat": stat,
			"level": stat_level,
			"cost": cost,
			"purchasable": purchasable,
			"label": label,
		})
	for stat in LOCKED:
		out.append({
			"stat": stat,
			"level": 0,
			"cost": 0,
			"purchasable": false,
			"label": LOCKED[stat],
		})
	return out

## Buys through the profile only when the row is live, then redraws every row
## so the next cost and the banked gold shown by the screen are the new ones.
func purchase(index: int) -> bool:
	var listing := rows()
	if index < 0 or index >= listing.size() or meta == null:
		return false
	var row: Dictionary = listing[index]
	if not bool(row["purchasable"]):
		return false
	var bought := meta.buy(str(row["stat"]))
	_build_rows()
	return bought

func _build_rows() -> void:
	# `get_node` after the scene is instantiated, never `@onready`: the headless
	# harness skips `_ready`, so an `@onready` field would still be null here.
	if not has_node("Scroll/Rows"):
		return
	var box: VBoxContainer = get_node("Scroll/Rows")
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var listing := rows()
	for i in listing.size():
		var row: Dictionary = listing[i]
		var button := Button.new()
		var label := str(row["label"])
		button.text = label if label != "" else "%s  Lv %d  %d gold" % [
			str(row["stat"]), int(row["level"]), int(row["cost"]),
		]
		button.disabled = not bool(row["purchasable"])
		button.pressed.connect(purchase.bind(i))
		box.add_child(button)
