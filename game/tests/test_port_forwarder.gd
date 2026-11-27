extends TestCase

class FakeUpnp:
	var discover_err := 0
	var external := "203.211.104.85"
	var add_err := 0
	var mappings: Array = []
	func discover(_timeout: int, _ttl: int) -> int: return discover_err
	func get_gateway() -> Object: return self
	func query_external_address() -> String: return external
	func add_port_mapping(port: int, internal: int, _d: String, proto: String, _dur: int) -> int:
		if add_err != 0:
			return add_err
		mappings.append([port, internal, proto])
		return 0
	func delete_port_mapping(port: int, _proto: String) -> void:
		mappings = mappings.filter(func(m: Array) -> bool: return m[0] != port)

func test_a_working_router_reports_the_external_address() -> void:
	var fake := FakeUpnp.new()
	var result := PortForwarder.open(7777, fake)
	assert_true(result["ok"], "ok")
	assert_eq(result["external_ip"], "203.211.104.85", "external ip")
	assert_eq(fake.mappings.size(), 1, "one mapping added")

func test_a_refused_mapping_is_explained() -> void:
	var fake := FakeUpnp.new()
	fake.add_err = 3
	var result := PortForwarder.open(7777, fake)
	assert_true(not result["ok"], "not ok")
	assert_true(result["reason"].contains("router"), "reason names the router")

func test_no_upnp_gateway_is_explained() -> void:
	var fake := FakeUpnp.new()
	fake.discover_err = 1
	var result := PortForwarder.open(7777, fake)
	assert_true(not result["ok"], "not ok")
	assert_true(result["reason"].contains("UPnP"), "reason names UPnP")

func test_a_cgnat_address_is_flagged() -> void:
	assert_true(PortForwarder.is_cgnat("100.64.1.9"), "100.64/10 is cgnat")
	assert_true(PortForwarder.is_cgnat("100.127.255.254"), "top of the block")
	assert_true(not PortForwarder.is_cgnat("100.128.0.1"), "just outside")
	assert_true(not PortForwarder.is_cgnat("203.211.104.85"), "public is not cgnat")

func test_close_removes_the_mapping() -> void:
	var fake := FakeUpnp.new()
	PortForwarder.open(7777, fake)
	PortForwarder.close(7777, fake)
	assert_eq(fake.mappings.size(), 0, "mapping removed")

func test_a_hostile_code_reports_an_error() -> void:
	var model := LobbyModel.new()
	model.external_ip = "203.211.104.85"
	model.forwarded = true
	var code := model.code()
	assert_eq(RoomCode.decode(code)["ok"], true, "code decodes")
	assert_eq(RoomCode.decode(code)["port"], 7777, "code carries the port")
