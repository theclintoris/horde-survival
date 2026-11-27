extends RefCounted
class_name LobbyModel

## What the lobby shows after trying to open the co-op port.

const PORT := 7777

const MANUAL_FALLBACK := "Open UDP %d on your router, forwarded to %s."
const MANUAL_NO_LAN := "Open UDP %d on your router."
const CGNAT_WARNING := "Your ISP may not allow this; if your friend cannot connect, port forwarding will not help and we will need the Steam relay."

## The port this lobby forwards. It defaults to the co-op convention, and the
## session sets it when it binds a non-default socket so the text it prints and
## the code it encodes both name the port the friend must reach.
var port := PORT
var forwarded := false
var external_ip := ""
var reason := ""

func open_port(upnp: Object = null) -> String:
	var result := PortForwarder.open(port, upnp)
	external_ip = str(result["external_ip"])
	# A CGNAT address maps fine but cannot be reached from the internet, so it
	# is not a usable forward even when the router accepted the mapping.
	forwarded = bool(result["ok"]) and not PortForwarder.is_cgnat(external_ip)
	reason = str(result["reason"])
	return code()

func code() -> String:
	if not forwarded or PortForwarder.is_cgnat(external_ip):
		return ""
	return RoomCode.encode(external_ip, port)

func instructions() -> String:
	if PortForwarder.is_cgnat(external_ip):
		return CGNAT_WARNING
	var lan := PortForwarder.lan_address()
	var manual := MANUAL_NO_LAN % port
	if lan != "":
		manual = MANUAL_FALLBACK % [port, lan]
	if forwarded:
		return "Port %d is open. %s" % [port, manual]
	return manual
