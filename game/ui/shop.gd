extends Control
class_name Shop

## The between-runs shop: one row per stat the player can buy with gold.
##
## The seventeen live rows map straight onto `MetaProgress`. The three locked
## rows have nothing behind them yet (the co-op revive trio), so they are shown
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
	"Pickup Range",
]

const LOCKED := {
	"Revive Speed": "Co-op only",
	"Revive Charges": "Co-op only",
	"Revive AoE": "Co-op only",
}

signal bought(stat: String)
signal closed

var meta: MetaProgress = null

func bind(new_meta: MetaProgress) -> void:
	meta = new_meta
	var back := get_node_or_null("Back") as Button
	if back != null and not back.pressed.is_connected(_on_back_pressed):
		back.pressed.connect(_on_back_pressed)
	_build_rows()

func _on_back_pressed() -> void:
	closed.emit()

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
	var ok := meta.buy(str(row["stat"]))
	if ok:
		bought.emit(str(row["stat"]))
	_build_rows()
	return ok

func _build_rows() -> void:
	# `get_node` after the scene is instantiated, never `@onready`: the headless
	# harness skips `_ready`, so an `@onready` field would still be null here.
	if not has_node("Scroll/Rows"):
		return
	var box: VBoxContainer = get_node("Scroll/Rows")
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var gold := get_node_or_null("Gold") as Label
	if gold != null:
		gold.text = "%d gold" % (meta.gold if meta != null else 0)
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
