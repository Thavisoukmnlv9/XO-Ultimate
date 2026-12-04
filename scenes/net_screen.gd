class_name NetScreen
extends ScreenBase
## Base for screens that live inside a LAN room (lobby, bracket). It follows the room's phase,
## shows notices as toasts, and handles losing the host or being removed.

var session: NetSession
var _links: Array = []
var _toast: Label
var _toast_tw: Tween
var _dialog: NetDialog = null
var _conn: ConnIndicator
var _refresh_queued: bool = false


func _ready() -> void:
	session = Net.session
	super()
	_link(session.changed, _on_changed)
	_link(session.notice, toast)
	_link(session.ended, _on_ended)
	_link(session.match_started, func(): Router.go(game_screen_name()))
	_link(session.link_lost, _on_link_lost)
	_link(session.link_restored, _close_dialog)
	if not session.is_active():
		call_deferred("_go_menu", "")


func _exit_tree() -> void:
	for l in _links:
		if l[0].is_connected(l[1]):
			l[0].disconnect(l[1])
	_links.clear()


func _link(sig: Signal, cb: Callable) -> void:
	sig.connect(cb)
	_links.append([sig, cb])


## 1v1 matches and tournaments play in net_game_screen, parties in net_party_screen.
func game_screen_name() -> String:
	return "net_party_screen" if bool(session.match_info.get("party", false)) else "net_game_screen"


## Build the common bits (call from build_content after the screen's own nodes).
func add_net_chrome(v: Vector2i) -> void:
	_conn = ConnIndicator.new(func(): return 0 if session.is_host() else session.ping_ms())
	_conn.position = Vector2(v.x - 60, v.y - 18)
	content.add_child(_conn)
	_toast = UIKit.label("", "light", HORIZONTAL_ALIGNMENT_CENTER)
	_toast.size = Vector2(v.x, 10)
	_toast.position = Vector2(0, v.y - 30)
	_toast.modulate.a = 0.0
	content.add_child(_toast)


func toast(text: String) -> void:
	if _toast == null or not is_instance_valid(_toast):
		return
	_toast.text = text
	if _toast_tw:
		_toast_tw.kill()
	_toast.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(2.2)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.5)


## Where the room is now. Subclasses call this and rebuild if they are still the right screen.
func _on_changed() -> void:
	match session.phase:
		NetSession.PHASE_LOBBY:
			if Router.current_name != "lan_lobby":
				Router.go("lan_lobby")
				return
		NetSession.PHASE_BRACKET:
			if Router.current_name != "lan_bracket":
				Router.go("lan_bracket")
				return
		NetSession.PHASE_MATCH, NetSession.PHASE_RESULT:
			if Router.current_name != game_screen_name() and not session.match_info.get("snapshot", {}).is_empty():
				Router.go(game_screen_name())
				return
	refresh()


## Rebuild only the content layer (the room background keeps animating). Deferred and coalesced:
## a button press can trigger a roster update while that button is still handling its click.
func refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		call_deferred("_rebuild")


func _rebuild() -> void:
	_refresh_queued = false
	if content == null or not is_inside_tree():
		return
	for c in content.get_children():
		c.free()
	build_content(vp)


func _on_ended(reason: String) -> void:
	_go_menu(reason)


func _go_menu(reason: String) -> void:
	Router.go("lan_menu", {"message": reason})


func _on_link_lost() -> void:
	_close_dialog()
	_dialog = NetDialog.new(vp, "LOST THE HOST. RECONNECTING...", session.reconnect_seconds, ["LEAVE"])
	_dialog.chosen.connect(func(_i): leave_room())
	add_child(_dialog)


func _close_dialog() -> void:
	if _dialog != null and is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null


func leave_room() -> void:
	session.leave()
	Router.go("lan_menu")


func confirm_leave() -> void:
	var dlg := ConfirmDialog.new(vp, "CLOSE THE ROOM FOR EVERYONE?" if session.is_host() else "LEAVE THE ROOM?")
	add_child(dlg)
	if await dlg.ask():
		leave_room()


func on_back() -> void:
	confirm_leave()
