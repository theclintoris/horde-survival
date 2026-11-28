extends SceneTree

## Answers "does my ISP give me a public IP" without the owner reading router
## pages: asks the router (UPnP) what address it holds on the WAN, asks the
## internet what address it sees, then compares the two.
##
##   godot --headless --path game --script res://tools/net_probe.gd

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var watchdog := create_timer(15.0)
	watchdog.timeout.connect(_on_timeout)
	var upnp := UPNP.new()
	var err := upnp.discover(3000, 2)
	print("discover_err=", err)
	if err != UPNP.UPNP_RESULT_SUCCESS:
		print("RESULT discover_failed err=", err)
		quit(2)
		return
	var gateway := upnp.get_gateway()
	if gateway == null:
		print("RESULT no_gateway")
		quit(2)
		return
	print("gateway=", gateway.get_description(), " valid=", gateway.is_valid_gateway())
	var external := gateway.query_external_address()
	if external == "":
		external = gateway.get_external_address()
	print("router_wan=", external if external != "" else "(blank)")
	var seen := _public_address()
	print("internet_sees=", seen if seen != "" else "(unreachable)")
	print("RESULT ", _verdict(external, seen))
	quit(0)

func _on_timeout() -> void:
	print("RESULT timeout")
	quit(3)

## What the internet thinks our address is. curl ships with Windows 10+.
func _public_address() -> String:
	var out: Array = []
	if OS.execute("curl.exe", ["-s", "--max-time", "6", "https://api.ipify.org"], out) != 0:
		return ""
	return (str(out[0]) if out.size() > 0 else "").strip_edges()

func _verdict(router: String, seen: String) -> String:
	if router == "":
		return "router_silent seen=%s" % seen
	if _is_cgnat(router):
		return "CGNAT router_wan=%s (your ISP NATs you; port forwarding cannot work)" % router
	if _is_private(router):
		return "DOUBLE_NAT router_wan=%s (a router behind a router)" % router
	if seen != "" and router == seen:
		return "PUBLIC router_wan=%s (port forwarding can work)" % router
	return "UNCLEAR router_wan=%s seen=%s" % [router, seen]

func _is_cgnat(address: String) -> bool:
	var parts := address.split(".")
	if parts.size() != 4:
		return false
	return parts[0] == "100" and int(parts[1]) >= 64 and int(parts[1]) <= 127

func _is_private(address: String) -> bool:
	var parts := address.split(".")
	if parts.size() != 4:
		return false
	if parts[0] == "10":
		return true
	if parts[0] == "192" and parts[1] == "168":
		return true
	if parts[0] == "172" and int(parts[1]) >= 16 and int(parts[1]) <= 31:
		return true
	return false
