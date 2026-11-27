class_name ScrollPool
extends RefCounted

## Picks the scrolls a level-up offers. The pool is built from the catalogue
## every time, because what is offerable depends on the run as it stands: the
## tier being offered, the element the player has imbued (an un-imbued player
## can only use element-free scrolls), and the ids already taken.
##
## The draw is a Fisher-Yates shuffle driven by the caller's
## `RandomNumberGenerator`, never the global one, so a seeded run replays the
## same offers. A thin tier returns what it has; it never pads from the other
## tier, because a tier-2 scroll is not a substitute for a tier-1 pick.

static func offers(catalogue: Dictionary, taken: Array, imbued: String, rng: RandomNumberGenerator, tier: int, count: int = 3) -> Array:
	var pool: Array = []
	for id in catalogue:
		var row: Variant = catalogue[id]
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = row
		if int(entry.get("tier", 0)) != tier:
			continue
		var element := str(entry.get("element", ""))
		# An element scroll only pays off for the element the player holds.
		# Offering it to an un-imbued player would ship a card that does nothing.
		if element != "" and element != imbued:
			continue
		if taken.has(id):
			continue
		pool.append(id)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = held
	var offered: Array = []
	for i in clampi(count, 0, pool.size()):
		offered.append(pool[i])
	return offered
