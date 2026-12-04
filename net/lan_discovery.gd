class_name LanDiscovery
extends Node
## UDP room discovery on the local network, query / reply style:
##  * a HOST binds its discovery port and answers queries (unicast) with the room's public info;
##  * a BROWSER binds a random port and, every second, broadcasts a query to the whole LAN
##    (255.255.255.255 and each interface's /24 broadcast address) and to 127.0.0.1.
## Because browsers never bind a fixed port, any number of game instances can browse on one machine,
## and phones do not need to receive broadcasts (they only receive unicast replies).

signal rooms_changed

const QUERY_INTERVAL := 1.0
const EXPIRE_AFTER := 4.0

enum Mode { IDLE, HOST, BROWSE }

var mode: int = Mode.IDLE
var slot: int = -1
var rooms: Dictionary = {}      # room id -> entry (see NetProtocol.parse_reply + ip, code, seen)

var _udp: PacketPeerUDP = null
var _info: Callable
var _timer: float = 0.0
var _probes: Array = []


func _ready() -> void:
	set_process(false)


func _exit_tree() -> void:
	stop()


## Answer queries for a hosted room. `info` returns NetSession's public room summary.
func start_host(slot_: int, info: Callable) -> bool:
	stop()
	var u := PacketPeerUDP.new()
	if u.bind(NetProtocol.DISCOVERY_PORTS[slot_], "*") != OK:
		return false
	_udp = u
	slot = slot_
	_info = info
	mode = Mode.HOST
	set_process(true)
	return true


func start_browse() -> bool:
	stop()
	var u := PacketPeerUDP.new()
	u.set_broadcast_enabled(true)
	if u.bind(0, "*") != OK:
		return false
	_udp = u
	mode = Mode.BROWSE
	_timer = QUERY_INTERVAL   # query right away
	set_process(true)
	return true


## Also ask one specific address (room code / manual IP) on every discovery port.
func probe(ip: String) -> void:
	if not ip in _probes:
		_probes.append(ip)
	if mode == Mode.BROWSE:
		_send_queries([ip])


func stop() -> void:
	if _udp != null:
		_udp.close()
	_udp = null
	mode = Mode.IDLE
	slot = -1
	_probes.clear()
	if not rooms.is_empty():
		rooms.clear()
		rooms_changed.emit()
	set_process(false)


func sorted_rooms() -> Array:
	var out: Array = rooms.values()
	out.sort_custom(func(a, b): return str(a["name"]) < str(b["name"]))
	return out


func _process(delta: float) -> void:
	if _udp == null:
		return
	var changed := false
	var guard := 0
	while _udp.get_available_packet_count() > 0 and guard < 64:
		guard += 1
		var pkt := _udp.get_packet()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		if mode == Mode.HOST:
			if NetProtocol.is_query(pkt) and _info.is_valid():
				var info: Dictionary = _info.call()
				info["slot"] = slot
				_udp.set_dest_address(ip, port)
				_udp.put_packet(NetProtocol.discovery_reply(info))
		elif mode == Mode.BROWSE:
			changed = _on_reply(pkt, ip) or changed
	if mode == Mode.BROWSE:
		_timer += delta
		if _timer >= QUERY_INTERVAL:
			_timer = 0.0
			_send_queries(broadcast_targets() + _probes)
			changed = _expire() or changed
	if changed:
		rooms_changed.emit()


func _on_reply(pkt: PackedByteArray, ip: String) -> bool:
	var r := NetProtocol.parse_reply(pkt)
	if r.is_empty() or r["id"] == "":
		return false
	var id: String = r["id"]
	var old: Dictionary = rooms.get(id, {})
	# The same host answers on loopback and on the LAN: keep the LAN address (others can use it).
	if not old.is_empty() and not str(old["ip"]).begins_with("127.") and ip.begins_with("127."):
		ip = old["ip"]
	r["ip"] = ip
	r["code"] = RoomCode.encode(ip, int(r["slot"]))
	r["seen"] = Time.get_ticks_msec() / 1000.0
	var before := old.duplicate()
	before.erase("seen")
	rooms[id] = r
	var now := r.duplicate()
	now.erase("seen")
	return before != now


func _expire() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var gone: Array = []
	for id in rooms:
		if now - float(rooms[id]["seen"]) > EXPIRE_AFTER:
			gone.append(id)
	for id in gone:
		rooms.erase(id)
	return not gone.is_empty()


func _send_queries(targets: Array) -> void:
	var q := NetProtocol.discovery_query()
	for t in targets:
		for p in NetProtocol.DISCOVERY_PORTS:
			_udp.set_dest_address(str(t), int(p))
			_udp.put_packet(q)


## Where to send queries: the limited broadcast, each interface's /24 broadcast, and loopback.
static func broadcast_targets() -> Array:
	var out: Array = ["255.255.255.255", "127.0.0.1"]
	for a in local_ipv4s():
		var parts: PackedStringArray = a.split(".")
		var b := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
		if not b in out:
			out.append(b)
	return out


## Non-loopback IPv4 addresses of this machine, private LAN ranges first.
static func local_ipv4s() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s := str(a)
		if s.contains(":") or s.begins_with("127.") or s.begins_with("169.254.") or s.count(".") != 3:
			continue
		out.append(s)
	out.sort_custom(func(x, y): return _rank(x) < _rank(y))
	return out


static func _rank(ip: String) -> int:
	if ip.begins_with("192.168."):
		return 0
	if ip.begins_with("10."):
		return 1
	if ip.begins_with("172."):
		return 2
	return 3


## The address other devices should use to reach this one.
static func best_local_ip() -> String:
	var all := local_ipv4s()
	return all[0] if not all.is_empty() else "127.0.0.1"
