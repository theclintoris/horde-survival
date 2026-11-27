extends RefCounted
class_name Transport

signal peer_joined(id: int)
signal peer_left(id: int)
signal failed(reason: String)
signal received(peer_id: int, bytes: PackedByteArray)

var _host := false
var local_id := 0

func host(_port: int) -> void:
	pass

func join(_ip: String, _port: int) -> void:
	pass

func close() -> void:
	pass

func is_host() -> bool:
	return _host

func send(_peer_id: int, _bytes: PackedByteArray) -> void:
	pass

## Snapshots ride the unreliable channel: a late state is worse than a lost one.
## A plain transport just falls back to its reliable send.
func send_unreliable(peer_id: int, bytes: PackedByteArray) -> void:
	send(peer_id, bytes)

func poll() -> void:
	pass

func get_peer_count() -> int:
	return 0

func has_peer() -> bool:
	return false
