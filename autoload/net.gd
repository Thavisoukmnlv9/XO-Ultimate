extends Node
## LAN multiplayer entry point for the screens: one NetSession (the room we host or joined), one
## LanDiscovery browser for the join screen, and the local player's LAN profile.
## Screens only talk to `Net.session` / `Net.browser`; the networking code never touches the UI.

const REJOIN_WINDOW := 15 * 60   # seconds a "rejoin last room" offer stays valid

var session: NetSession
var browser: LanDiscovery


func _ready() -> void:
	session = NetSession.new()
	session.name = "Session"
	add_child(session)
	browser = LanDiscovery.new()
	browser.name = "Browser"
	add_child(browser)
	session.join_result.connect(func(ok: bool, _r: String):
		if ok:
			remember_room())
	session.link_restored.connect(remember_room)


## Browsers cannot open UDP / ENet sockets, so the web build has no LAN play.
func supported() -> bool:
	return not OS.has_feature("web")


func profile_name() -> String:
	var n := NetProtocol.clean_name(Settings.get_value("net_name"))
	return n if n != "" else "PLAYER"


func profile_avatar() -> int:
	return clampi(int(Settings.get_value("net_avatar")), 0, NetProtocol.AVATARS - 1)


func set_profile(name_: String, avatar: int) -> void:
	var n := NetProtocol.clean_name(name_)
	Settings.set_value("net_name", n if n != "" else "PLAYER")
	Settings.set_value("net_avatar", clampi(avatar, 0, NetProtocol.AVATARS - 1))


## Remember where we are so the LAN menu can offer REJOIN after a crash or restart.
func remember_room() -> void:
	if session.role != NetSession.Role.CLIENT:
		return
	Settings.set_value("net_last", {"ip": session.host_ip, "port": session.host_port, "token": session.token(),
		"room": session.room.name, "time": int(Time.get_unix_time_from_system())})


func forget_room() -> void:
	Settings.set_value("net_last", {})


func last_room() -> Dictionary:
	var d = Settings.get_value("net_last")
	if typeof(d) != TYPE_DICTIONARY or d.is_empty():
		return {}
	if int(Time.get_unix_time_from_system()) - int(d.get("time", 0)) > REJOIN_WINDOW:
		return {}
	return d


func saved_room() -> RoomSettings:
	var d = Settings.get_value("net_room")
	return RoomSettings.from_dict(d if typeof(d) == TYPE_DICTIONARY else {})


func save_room(r: RoomSettings) -> void:
	var d := r.to_private()
	d.erase("pw_hash")
	Settings.set_value("net_room", d)
