extends Control
class_name Shop

## The between-runs shop reads and updates the saved profile through MetaProgress.
## Planned effects are visible so players can inspect them before they are available.

const PURCHASABLE: Array[String] = [
	"Damage",
	"Critical Chance",
	"Critical Damage",
	"Cast Speed",
	"Max HP",
	"Move Speed",
	"Luck",
	"Reroll",
	"Banish",
	"Lock",
	"Bounty",
	"Regen",
	"Armour",
	"Pickup Range",
]

const LOCKED := {
	"Ability Size": "Planned",
	"Exp Gain": "Planned",
	"Dodge": "Planned",
	"Revive Speed": "Planned · Co-op",
	"Revive Charges": "Planned · Co-op",
	"Revive AoE": "Planned · Co-op",
}

const DESCRIPTIONS := {
	"Damage": "Increases damage from weapons and abilities.",
	"Critical Chance": "Raises the chance for a hit to deal critical damage.",
	"Critical Damage": "Increases the extra damage dealt by critical hits.",
	"Cast Speed": "Makes abilities fire more often.",
	"Ability Size": "Increases the area covered by abilities.",
	"Max HP": "Increases maximum health.",
	"Move Speed": "Increases running speed.",
	"Luck": "Improves the chance of drawing higher-rarity cards.",
	"Reroll": "Replace the current level-up offers with a new draw.",
	"Banish": "Remove the last hovered card from future offers for this run, then draw new offers.",
	"Lock": "Save the current set of cards to reappear at the next level-up.",
	"Exp Gain": "Increases experience earned.",
	"Bounty": "Increases Gold earned from enemy kills.",
	"Regen": "Restores additional health each second.",
	"Armour": "Reduces incoming damage before it reaches health or shields.",
	"Dodge": "Planned chance to avoid incoming damage. This effect is pending.",
	"Pickup Range": "Increases the range at which you collect experience gems.",
	"Revive Speed": "Planned co-op upgrade to shorten the time needed to revive an ally.",
	"Revive Charges": "Planned co-op upgrade to grant additional revives.",
	"Revive AoE": "Planned co-op upgrade to increase revive range.",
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

## The purchasable rows come first, followed by the locked rows.
## A live row carries the current level and next cost, and reads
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
		_refresh_rows()
	return ok

func _build_rows() -> void:
	var grid := get_node_or_null("Scroll/Rows") as GridContainer
	if grid == null:
		return
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var entries := rows()
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var stat := str(entry["stat"])
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(220, 164)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.icon = IconSet.meta_stat_icon(stat)
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		tile.add_theme_constant_override("icon_max_width", 66)
		tile.add_theme_constant_override("outline_size", 1)
		tile.add_theme_font_size_override("font_size", 20)
		tile.pressed.connect(purchase.bind(i))
		grid.add_child(tile)
	_refresh_rows()

func _refresh_rows() -> void:
	var grid := get_node_or_null("Scroll/Rows") as GridContainer
	if grid == null:
		return
	var balance := meta.gold if meta != null else 0
	$Gold.text = "%d Gold" % balance
	var entries := rows()
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var tile := grid.get_child(i) as Button
		var stat := str(entry["stat"])
		var price := int(entry["cost"])
		var purchasable := bool(entry["purchasable"])
		var cost_text := "%d Gold" % price if purchasable else str(entry["label"])
		var rank := "Lv %d / %d  ·  " % [entry["level"], MetaProgress.MAX_LEVEL] if price > 0 else ""
		tile.text = "%s\n%s%s" % [stat, rank, cost_text]
		tile.disabled = not purchasable or balance < price
		tile.tooltip_text = "%s\n%s" % [DESCRIPTIONS[stat], _effect_text(stat)]
		if purchasable and balance < price:
			tile.tooltip_text += "\nNeed %d more Gold." % (price - balance)

func _effect_text(stat: String) -> String:
	if stat in LOCKED:
		return "Upgrade unavailable."
	var value := CardText.fmt(float(MetaProgress.BONUS[stat]))
	match stat:
		"Armour", "Luck": return "+%s points per rank." % value
		"Regen": return "+%s HP per second per rank." % value
		"Reroll", "Banish", "Lock": return "+%s use per run per rank." % value
	return "+%s%% per rank." % value
