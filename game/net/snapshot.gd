extends RefCounted
class_name Snapshot

# Wire format for host -> client state. `var_to_bytes` is Godot's tagged binary
# encoding and is stable within a build, which is all the slice needs. A shipped
# build must fence this codec behind a protocol version once players can run
# different builds: the encoding is not guaranteed stable across them.
const MAX_BYTES := 65536
# One state frame has to fit a single ENet datagram: the path MTU is 1392
# bytes, and an oversize unreliable packet is fragmented or warned about as
# loss. 1200 leaves room for the ENet header and the event rows.
const MAX_STATE_BYTES := 1200

static func encode(state: Dictionary) -> PackedByteArray:
	return var_to_bytes(state)

static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 8:
		return {"ok": false, "state": {}, "error": "Buffer too small."}
	# A peer must not be able to make the host allocate by sending a small,
	# plausible-looking header that claims a huge payload.
	if bytes.size() > MAX_BYTES:
		return {"ok": false, "state": {}, "error": "Buffer too large."}
	var state: Variant = bytes_to_var(bytes)
	# On 4.7.2 `bytes_to_var` decodes eight bytes of noise to `true` silently,
	# so this type guard - not the length guard above - is what rejects it.
	if typeof(state) != TYPE_DICTIONARY:
		return {"ok": false, "state": {}, "error": "Not a state dictionary."}
	if not state.has("tick"):
		return {"ok": false, "state": {}, "error": "State has no tick."}
	var tick: Variant = state["tick"]
	# A Dictionary that merely has a `tick` key is not a snapshot.
	if not (tick is int or tick is float):
		return {"ok": false, "state": {}, "error": "State tick is not a number."}
	return {"ok": true, "state": state, "error": ""}
