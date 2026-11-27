extends RefCounted
class_name RoomCode

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

static func encode(ip: String, port: int) -> String:
	if port < 1 or port > 65535:
		return ""
	var octets := ip.split(".")
	if octets.size() != 4:
		return ""
	var value := 0
	for octet in octets:
		if octet == "" or not octet.is_valid_int():
			return ""
		var number := int(octet)
		if number < 0 or number > 255:
			return ""
		value = (value << 8) | number
	value = (value << 16) | port
	var chars := ""
	for i in 10:
		chars = ALPHABET[value & 31] + chars
		value >>= 5
	return chars.substr(0, 5) + "-" + chars.substr(5, 5)

static func decode(code: String) -> Dictionary:
	var cleaned := code.strip_edges().to_upper().replace(" ", "").replace("-", "")
	cleaned = cleaned.replace("O", "0").replace("I", "1").replace("L", "1")
	if cleaned.length() != 10:
		return {"ok": false, "ip": "", "port": 0, "error": "Code must be 10 characters."}
	var value := 0
	for i in 10:
		var index := ALPHABET.find(cleaned[i])
		if index < 0:
			return {"ok": false, "ip": "", "port": 0, "error": "Code contains an invalid character."}
		value = (value << 5) | index
	if value >= (1 << 48):
		return {"ok": false, "ip": "", "port": 0, "error": "Code is out of range."}
	var port := value & 0xFFFF
	value >>= 16
	if port == 0:
		return {"ok": false, "ip": "", "port": 0, "error": "Code has no port."}
	var ip := "%d.%d.%d.%d" % [(value >> 24) & 255, (value >> 16) & 255, (value >> 8) & 255, value & 255]
	return {"ok": true, "ip": ip, "port": port, "error": ""}
