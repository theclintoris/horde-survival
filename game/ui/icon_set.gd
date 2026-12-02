extends RefCounted
class_name IconSet

## Art for spells, level-up cards, and actor debuffs.
##
## The icons are 256x256 transparent PNGs under res://ui/icons, drawn by
## tools/icon_forge/redraw.py. This file is the only place that knows their
## paths, so renaming a file is a one-line edit here.

const ABILITY_DIR := "res://ui/icons/abilities/"
const UPGRADE_DIR := "res://ui/icons/upgrades/"
const DEBUFFS := ["burn", "poison", "chilled", "corroded", "soaked", "charmed"]
const DEBUFF_BADGES := &"debuff_badges"
const DEBUFF_DIR := "res://ui/icons/debuffs/"

static func debuff_mask(statuses: Array) -> int:
	var mask := 0
	for i in DEBUFFS.size():
		if statuses.has(DEBUFFS[i]):
			mask |= 1 << i
	return mask

static func debuff_icon(status: String) -> Texture2D:
	return _texture(DEBUFF_DIR, status)

static var _cache: Dictionary = {}


## The spell or weapon art for any class kit row.
static func ability_icon(ability_id: String) -> Texture2D:
	return _texture(ABILITY_DIR, ability_id)


## A stat card's art: "Cast Speed" -> upgrades/cast_speed.png.
static func stat_icon(stat: String) -> Texture2D:
	return _texture(UPGRADE_DIR, slug(stat))


const META_STAT_ART := {
	"Ability Size": "arcane_blast",
	"Luck": "cutpurse",
	"Reroll": "time_warp",
	"Banish": "doom",
	"Lock": "hold_the_line",
	"Exp Gain": "mana_lance",
	"Bounty": "deaths_ledger",
	"Regen": "hymn_of_renewal",
	"Armour": "iron_guard",
	"Dodge": "backstep",
	"Pickup Range": "gravity_well",
	"Revive Speed": "reanimate",
	"Revive Charges": "rally",
	"Revive AoE": "absolution",
}

static func meta_stat_icon(stat: String) -> Texture2D:
	if META_STAT_ART.has(stat):
		return ability_icon(META_STAT_ART[stat])
	return stat_icon(stat)


## One art per aspect, shared by every spell that offers it.
static func aspect_icon(aspect: String) -> Texture2D:
	return _texture(UPGRADE_DIR, aspect)


## Imbue art: "Fire" -> upgrades/fire.png.
static func element_icon(element: String) -> Texture2D:
	return _texture(UPGRADE_DIR, slug(element))


## The icon for a level-up card dictionary, or null for a card that names art
## we do not ship. Learn and replace cards show the arriving spell. An aspect
## card shows the spell it upgrades and carries its own aspect badge on top —
## a feather alone would not say which spell got faster.
static func card_icon(card: Dictionary) -> Texture2D:
	match str(card.get("kind", "")):
		"stat":
			return stat_icon(str(card.get("stat", "")))
		"aspect":
			var spell := ability_icon(str(card.get("ability_id", "")))
			return spell if spell != null else aspect_icon(str(card.get("aspect", "")))
		"imbue":
			return element_icon(str(card.get("element", "")))
	return ability_icon(str(card.get("ability_id", "")))


## "Critical Damage" -> "critical_damage". Icon files are named after the slug.
static func slug(text: String) -> String:
	return text.strip_edges().to_lower().replace(" ", "_").replace("-", "_")


## Drops every cached texture. Only the test runner needs this: a static cache
## is still holding art when Godot tears the process down, and a headless run
## then reports those textures as leaked and fails its own verdict.
static func forget() -> void:
	_cache.clear()

static func _texture(dir: String, id: String) -> Texture2D:
	if id.is_empty():
		return null
	var key := dir + id
	if _cache.has(key):
		return _cache[key]
	var path := dir + id + ".png"
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	# A miss returns null and says nothing: the caller decides whether a card
	# without art is a bug (it always is) or a slot it should hide.
	_cache[key] = texture
	return texture
