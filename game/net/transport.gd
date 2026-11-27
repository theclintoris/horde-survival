extends RefCounted
class_name Transport

signal peer_joined(id: int)
signal peer_left(id: int)
signal failed(reason: String)

var _host := false

func host(_port: int) -> void:
	pass

func join(_ip: String, _port: int) -> void:
	pass

func close() -> void:
	pass

func is_host() -> bool:
	return _host
