extends TestCase

func test_roundtrip() -> void:
	var code := RoomCode.encode("192.168.1.24", 8910)
	var result := RoomCode.decode(code)
	assert_true(result["ok"], "decode ok")
	assert_eq(result["ip"], "192.168.1.24", "ip")
	assert_eq(result["port"], 8910, "port")

func test_code_shape() -> void:
	var code := RoomCode.encode("10.0.0.5", 7777)
	assert_eq(code.length(), 11, "length with hyphen")
	assert_eq(code[5], "-", "grouping")

func test_case_and_spacing_are_forgiven() -> void:
	var code := RoomCode.encode("127.0.0.1", 9000)
	var messy := "  " + code.to_lower().replace("-", " ") + " "
	assert_true(RoomCode.decode(messy)["ok"], "messy code accepted")

func test_lookalikes_are_mapped() -> void:
	var canonical := RoomCode.decode("01234-56781")
	assert_true(canonical["ok"], "canonical decodes")
	assert_eq(RoomCode.decode("O1234-56781"), canonical, "O reads as zero")
	assert_eq(RoomCode.decode("01234-5678I"), canonical, "I reads as one")
	assert_eq(RoomCode.decode("01234-5678L"), canonical, "L reads as one")

func test_bad_inputs_fail_cleanly() -> void:
	for bad in ["", "ABC", "ABCDE-1234", "ABCDE-12345X", "!!!!!-12345", "ZZZZZ-ZZZZZ"]:
		var result := RoomCode.decode(bad)
		assert_eq(result["ok"], false, "rejected " + bad)
		assert_true(result["error"] != "", "error text for " + bad)

func test_out_of_range_port_is_refused_at_encode() -> void:
	assert_eq(RoomCode.encode("127.0.0.1", 70000), "", "port too large")
	assert_eq(RoomCode.encode("999.0.0.1", 9000), "", "bad octet")
	assert_eq(RoomCode.encode("192.168.1.x", 9000), "", "non-numeric octet")
	assert_eq(RoomCode.encode("192.168..1", 9000), "", "empty octet")
