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
	def.instant = bool(row.get("instant", false))
	if row.has("cleanse"):
		def.cleanse.assign(row["cleanse"])
	def.cadence = float(row.get("cooldown", def.cadence))
	def.area = float(row.get("radius", def.area))
	def.arc_degrees = float(row.get("arc_degrees", def.arc_degrees))
	if def.emitter == "weapon":
		def.range_m = def.area
	def.aspects.assign(Aspects.list_for(row))
	return def
