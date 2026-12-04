class_name RoomCode
extends RefCounted
## Room codes for LAN play without a server: the host's IPv4 address and port slot packed into
## 34 bits and written as 7 Crockford base-32 characters ("ABCD-EFG"). Typing the code is the same
## as typing the address, it is just shorter and harder to get wrong. I/L read as 1, O reads as 0.

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const LENGTH := 7


static func ip_to_int(ip: String) -> int:
	var parts := ip.split(".")
	if parts.size() != 4:
		return -1
	var v := 0
	for p in parts:
		if not p.is_valid_int():
			return -1
		var o := int(p)
		if o < 0 or o > 255:
			return -1
		v = (v << 8) | o
	return v


static func int_to_ip(v: int) -> String:
	return "%d.%d.%d.%d" % [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]


## "" if the address is not IPv4 or the slot is out of range.
static func encode(ip: String, slot: int) -> String:
	var n := ip_to_int(ip)
	if n < 0 or slot < 0 or slot > 3:
		return ""
	var v := (n << 2) | slot
	var out := ""
	for i in LENGTH:
		out = ALPHABET[v & 31] + out
		v >>= 5
	return out


static func pretty(code: String) -> String:
	return code.substr(0, 4) + "-" + code.substr(4) if code.length() == LENGTH else code


## {"ok": true, "ip": "...", "slot": k} or {"ok": false}
static func decode(text: String) -> Dictionary:
	var t := text.to_upper().replace("-", "").replace(" ", "")
	t = t.replace("I", "1").replace("L", "1").replace("O", "0")
	if t.length() != LENGTH:
		return {"ok": false}
	var v := 0
	for ch in t:
		var d := ALPHABET.find(ch)
		if d < 0:
			return {"ok": false}
		v = (v << 5) | d
	if v >> 34 != 0:
		return {"ok": false}
	return {"ok": true, "ip": int_to_ip(v >> 2), "slot": v & 3}
