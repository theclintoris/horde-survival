extends RefCounted
class_name PortForwarder

## Opens the co-op UDP port on the router and reports what the router said.
## The UPNP object is injectable so the decision table can be tested without a
## router; the real UPNP object has no add_port_mapping/query_external_address,
## those live on the gateway device it returns.

const DISCOVERY_TIMEOUT_MS := 2000
const DISCOVERY_TTL := 2
const DESCRIPTION := "Horde Survival"
const PROTOCOL := "UDP"

static func open(port: int, upnp: Object = null) -> Dictionary:
	var device: Object = upnp if upnp != null else UPNP.new()
	if device.discover(DISCOVERY_TIMEOUT_MS, DISCOVERY_TTL) != UPNP.UPNP_RESULT_SUCCESS:
		return _no_gateway(port)
	var gateway: Object = device.get_gateway()
	if gateway == null:
		return _no_gateway(port)
	if gateway.add_port_mapping(port, port, DESCRIPTION, PROTOCOL, 0) != UPNP.UPNP_RESULT_SUCCESS:
		return {
			"ok": false,
			"external_ip": "",
			"reason": "The router refused the port mapping; open UDP %d manually." % port,
		}
	return {"ok": true, "external_ip": gateway.query_external_address(), "reason": ""}

static func close(port: int, upnp: Object = null) -> void:
	var device: Object = upnp if upnp != null else UPNP.new()
	var gateway: Object = device.get_gateway()
	if gateway == null and device is UPNP:
		# A fresh UPNP object only learns the gateway by discovering again.
		if device.discover(DISCOVERY_TIMEOUT_MS, DISCOVERY_TTL) == UPNP.UPNP_RESULT_SUCCESS:
			gateway = device.get_gateway()
	if gateway == null:
		return
	# A refused delete leaves the mapping behind, which is better than crashing
	# from _exit_tree; duration 0 keeps it until the lobby deletes it.
	gateway.delete_port_mapping(port, PROTOCOL)

static func is_cgnat(ip: String) -> bool:
	var octets := ip.split(".")
	if octets.size() != 4:
		return false
	var numbers: Array[int] = []
	for octet in octets:
		if not octet.is_valid_int():
			return false
		var number := int(octet)
		if number < 0 or number > 255:
			return false
		numbers.append(number)
	# 100.64.0.0/10 is the carrier-grade NAT block.
	return numbers[0] == 100 and numbers[1] >= 64 and numbers[1] <= 127

static func lan_address() -> String:
	for address in IP.get_local_addresses():
		if address.contains(":"):
			continue
		if address.begins_with("127.") or address == "0.0.0.0":
			continue
		return address
	return "127.0.0.1"

static func _no_gateway(port: int) -> Dictionary:
	return {
		"ok": false,
		"external_ip": "",
		"reason": "No UPnP gateway answered; open UDP %d on your router." % port,
	}
