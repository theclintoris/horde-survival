extends RefCounted
class_name ClassKit

## Turns a row from `res://classes/<class>.json` into the `AbilityDef` the run
## casts with.
##
## The kits describe every number a class needs in JSON; this is the one place
## that projection happens, so `Main` never has to know a field name.

static func definition_for(class_id: String, ability_id: String) -> AbilityDef:
	return _def_from_row(row(class_id, ability_id))

static func rows_for(class_id: String) -> Array:
	# The whole kit, in the order the JSON lists it: the opener is row zero, so
	# a caller can read the class's own order without a second lookup.
	var file := FileAccess.open("res://classes/%s.json" % class_id, FileAccess.READ)
	if file == null:
		return []
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return []
	var parsed: Variant = json.data
	if not parsed is Array:
		return []
	var rows: Array = parsed
	return rows

static func row(class_id: String, ability_id: String) -> Dictionary:
	for entry in rows_for(class_id):
		if entry is Dictionary and str(entry.get("id", "")) == ability_id:
			return entry
	return {}

## Every shipped kit, indexed by ability id.
##
## The help panel knows a spell only by the id its build holds, not by the class
## that teaches it, so it needs this one cross-class lookup. Ids are unique
## across the shipped kits today; a collision keeps the first class's row, which
## is a name to change rather than a lookup to make clever.
static var _kit_index: Dictionary = {}

static func any_row(ability_id: String) -> Dictionary:
	return _kit_rows().get(ability_id, {})

static func any_definition(ability_id: String) -> AbilityDef:
	var entry := any_row(ability_id)
	if entry.is_empty():
		return null
	return _def_from_row(entry)

static func _kit_rows() -> Dictionary:
	if not _kit_index.is_empty():
		return _kit_index
	var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://classes/classes.json"))
	if not parsed is Array:
		return _kit_index
	for entry in parsed:
		if not entry is Dictionary:
			continue
		for row in rows_for(str((entry as Dictionary).get("id", ""))):
			if not row is Dictionary:
				continue
			var id := str((row as Dictionary).get("id", ""))
			if id != "" and not _kit_index.has(id):
				_kit_index[id] = row
	return _kit_index

static func _def_from_row(row: Dictionary) -> AbilityDef:
	var def := AbilityDef.new()
	def.id = str(row.get("id", "arcane_bolt"))
	def.display_name = str(row.get("name", "Arcane Bolt"))
	def.emitter = str(row.get("emitter", "projectile"))
	def.base_1 = float(row["base"]) if row.has("base") else 0.0
	def.base_heal = float(row.get("base_heal", 0.0))
	def.duration = float(row.get("duration", 0.0))
	def.delay = float(row.get("delay", 0.0))
	def.shield = float(row.get("shield", 0.0))
	def.reduction = float(row.get("reduction", 0.0))
	def.song_stat = str(row.get("song_stat", ""))
	def.song_amount = float(row.get("song_amount", 0.0))
	if row.has("event_kinds"):
		def.event_kinds.assign(row["event_kinds"])
	def.instant = bool(row.get("instant", false))
	if row.has("cleanse"):
		def.cleanse.assign(row["cleanse"])
	def.cadence = float(row.get("cooldown", def.cadence))
	def.area = float(row.get("radius", def.area))
	# A line spell's radius is the corridor's width, not a burst radius. Reach
	# lengthens the corridor, so this stays un-grown.
	def.line_width = float(row.get("radius", def.line_width))
	# Only a mobility row carries a distance; every other row keeps the 0.0
	# default, which is what tells the emitter there is nowhere to travel.
	def.distance = float(row.get("distance", def.distance))
	# Only a pull-zone row carries a pull strength; the default keeps every
	# other spell's field inert.
	def.pull = float(row.get("pull_strength", def.pull))
	# Only a slow-field row carries a slow; the default keeps every other
	# field's visitors at full speed.
	def.slow = float(row.get("slow", def.slow))
	def.arc_degrees = float(row.get("arc_degrees", def.arc_degrees))
	if def.emitter == "weapon":
		def.range_m = def.area
	def.aspects.assign(Aspects.list_for(row))
	return def
