extends RefCounted
class_name PortForwarder

## Opens the co-op UDP port on the router and reports what the router said.
## The UPNP object is injectable so the decision table can be tested without a
## router; the real UPNP object has no add_port_mapping/query_external_address,
## those live on the gateway device it returns.
##
## open() caches the discovered device and gateway so close() can remove the
## mapping from _exit_tree without discovering the router a second time.

const DISCOVERY_TIMEOUT_MS := 2000
const DISCOVERY_TTL := 2
const DESCRIPTION := "Horde Survival"
const PROTOCOL := "UDP"

static var _cached_device: Object = null
static var _cached_gateway: Object = null

static func open(port: int, upnp: Object = null) -> Dictionary:
	var device: Object = upnp if upnp != null else UPNP.new()
	if device.discover(DISCOVERY_TIMEOUT_MS, DISCOVERY_TTL) != UPNP.UPNP_RESULT_SUCCESS:
		return _no_gateway(port)
	var gateway: Object = device.get_gateway()
	if gateway == null:
		return _no_gateway(port)
	_cached_device = device
	_cached_gateway = gateway
	if gateway.add_port_mapping(port, port, DESCRIPTION, PROTOCOL, 0) != UPNP.UPNP_RESULT_SUCCESS:
		return {
			"ok": false,
			"external_ip": "",
			"reason": "The router refused the port mapping; open UDP %d manually." % port,
		}
	var external := str(gateway.query_external_address())
	if external == "":
		# The mapping exists but no friend can be told where it points.
		return {
			"ok": false,
			"external_ip": "",
			"reason": "The router answered but would not report its public address; open UDP %d manually." % port,
		}
	return {"ok": true, "external_ip": external, "reason": ""}

static func close(port: int, upnp: Object = null) -> void:
	var device: Object = upnp
	var gateway: Object = null
	if device == null:
		device = _cached_device
		gateway = _cached_gateway
	if device == null:
		device = UPNP.new()
	if gateway == null:
		gateway = device.get_gateway()
	if gateway == null and device is UPNP:
		# A fresh UPNP object only learns the gateway by discovering again; a
		# gateway cached by open() skips this second discovery.
		if device.discover(DISCOVERY_TIMEOUT_MS, DISCOVERY_TTL) == UPNP.UPNP_RESULT_SUCCESS:
			gateway = device.get_gateway()
	if gateway == null:
		return
	_cached_device = device
	_cached_gateway = gateway
	# A refused delete leaves the mapping behind, which is better than crashing
	# from _exit_tree; duration 0 keeps it until the lobby deletes it.
	gateway.delete_port_mapping(port, PROTOCOL)

static func is_cgnat(ip: String) -> bool:
	var numbers := _ipv4_octets(ip)
	if numbers.size() != 4:
		return false
	# 100.64.0.0/10 is the carrier-grade NAT block.
	return numbers[0] == 100 and numbers[1] >= 64 and numbers[1] <= 127

## Picks the address a friend on the same LAN can reach. Link-local, loopback,
## wildcard, broadcast and multicast addresses are never reachable; a private
## address wins over anything else, in the order routers hand out.
static func usable_lan(addresses: PackedStringArray) -> String:
	var preferred_192 := ""
	var preferred_10 := ""
	var preferred_172 := ""
	var fallback := ""
	for address in addresses:
		if address.contains(":"):
			continue
		var numbers := _ipv4_octets(address)
		if numbers.size() != 4:
			continue
		if _is_unusable(numbers):
			continue
		if numbers[0] == 192 and numbers[1] == 168:
			if preferred_192 == "":
				preferred_192 = address
		elif numbers[0] == 10:
			if preferred_10 == "":
				preferred_10 = address
		elif numbers[0] == 172 and numbers[1] >= 16 and numbers[1] <= 31:
			if preferred_172 == "":
				preferred_172 = address
		elif fallback == "":
			fallback = address
	if preferred_192 != "":
		return preferred_192
	if preferred_10 != "":
		return preferred_10
	if preferred_172 != "":
		return preferred_172
	return fallback

static func lan_address() -> String:
	return usable_lan(IP.get_local_addresses())

static func _ipv4_octets(address: String) -> Array[int]:
	var octets := address.split(".")
	if octets.size() != 4:
		return []
	var numbers: Array[int] = []
	for octet in octets:
		# Reject padding and signs; " 100" and "1 " are not octets.
		if not octet.is_valid_int() or str(int(octet)) != octet:
			return []
		var number := int(octet)
		if number < 0 or number > 255:
			return []
		numbers.append(number)
	return numbers

static func _is_unusable(numbers: Array[int]) -> bool:
	if numbers[0] == 127:
		return true
	if numbers[0] == 169 and numbers[1] == 254:
		return true
	if numbers[0] == 0 and numbers[1] == 0 and numbers[2] == 0 and numbers[3] == 0:
		return true
	if numbers[0] == 255 and numbers[1] == 255 and numbers[2] == 255 and numbers[3] == 255:
		return true
	if numbers[0] >= 224 and numbers[0] <= 239:
		return true
	return false

static func _no_gateway(port: int) -> Dictionary:
	return {
		"ok": false,
		"external_ip": "",
		"reason": "No UPnP gateway answered; open UDP %d on your router." % port,
	}
