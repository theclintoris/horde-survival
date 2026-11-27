extends RefCounted
class_name LobbyModel

## What the lobby shows after trying to open the co-op port.

const PORT := 7777

const MANUAL_FALLBACK := "Open UDP %d on your router, forwarded to %s."
const CGNAT_WARNING := "Your ISP may not allow this; if your friend cannot connect, port forwarding will not help and we will need the Steam relay."

var forwarded := false
var external_ip := ""
var reason := ""

func open_port(upnp: Object = null) -> String:
	var result := PortForwarder.open(PORT, upnp)
	forwarded = bool(result["ok"])
	external_ip = str(result["external_ip"])
	reason = str(result["reason"])
	return code()

func code() -> String:
	if not forwarded or PortForwarder.is_cgnat(external_ip):
		return ""
	return RoomCode.encode(external_ip, PORT)

func instructions() -> String:
	if PortForwarder.is_cgnat(external_ip):
		return CGNAT_WARNING
	var manual := MANUAL_FALLBACK % [PORT, PortForwarder.lan_address()]
	if forwarded:
		return "Port %d is open. %s" % [PORT, manual]
	return manual
