class_name MemeDirector
extends RefCounted
## Meme Party: decides WHEN a character reacts and WHAT it says. Pure logic: no nodes, no audio, no
## clock of its own (every call is given `now` in seconds), and seedable, so it is easy to test.
## It never touches the rules: it only looks at events that already happened.
##
## The ten events:  collect_item  use_item  attack  attacked  lose_symbol  shield  trap
##                  invalid_move  win  lose
##
## What keeps it pleasant:
##   * frequency (0 off .. 3 often) scales each event's chance; win / lose always fire when memes are on
##   * a global gap between two memes, plus a cooldown per event, plus no line repeated too soon
##   * priority: when something more important happens while a meme is showing it takes over; less
##     important events wait in a small queue (and are dropped when they get stale or crowded out)
##   * several events in the same instant are sorted by priority, so one winner is shown, not a pile

const EVENTS := ["collect_item", "use_item", "attack", "attacked", "lose_symbol", "shield", "trap",
	"invalid_move", "win", "lose"]
const LANGS := ["en", "th", "mix"]
const LINES_PATH := "res://assets/data/memes.json"
const USER_LINES_PATH := "user://memes.json"
const FREQ_SCALE := [0.0, 0.4, 0.75, 1.0]          # multiplies an event's own chance
const GLOBAL_GAP := [0.0, 4.0, 2.5, 1.4]           # least seconds between two memes
const QUEUE_MAX := 2
const QUEUE_LIFE := 1.6                            # a waiting meme older than this is dropped
const REPEAT_MEMORY := 3                           # a line is not repeated within its last N uses of that event

var settings: Dictionary = {}                      # RuleSet.meme: enabled, language, frequency, popup_seconds, ...
var events: Dictionary = {}                        # event -> {priority, chance, cooldown, lines: {lang: [line]}}
var rng := RandomNumberGenerator.new()

var _last_event_time: Dictionary = {}              # event -> time it last fired
var _last_any: float = -1000.0
var _recent: Dictionary = {}                       # event -> [line ids]
var _playing_until: float = -1.0
var _playing_priority: int = -1
var _queue: Array = []                             # [{"meme": Dictionary, "t": float}]


func _init(p_settings: Dictionary = {}, seed_value: int = 0, p_events: Dictionary = {}) -> void:
	settings = p_settings.duplicate(true)
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	events = p_events if not p_events.is_empty() else load_events()


# ------------------------------------------------------------------ data
## The built-in lines, with the player's user://memes.json merged on top (an event listed there
## replaces that event's lines for the languages it names). Invalid data is ignored.
static func load_events() -> Dictionary:
	var base := validate_events(_read_json(LINES_PATH))
	var extra := validate_events(_read_json(USER_LINES_PATH))
	for ev in extra:
		if not base.has(ev):
			continue
		for lang in extra[ev]["lines"]:
			if not extra[ev]["lines"][lang].is_empty():
				base[ev]["lines"][lang] = extra[ev]["lines"][lang]
	return base


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Clean a parsed memes file into {event: {priority, chance, cooldown, lines: {lang: [line]}}}.
## Unknown events, languages or malformed lines are dropped; numbers are clamped.
static func validate_events(doc: Dictionary) -> Dictionary:
	var out := {}
	var src = doc.get("events", {})
	if typeof(src) != TYPE_DICTIONARY:
		return out
	for ev in EVENTS:
		if not src.has(ev) or typeof(src[ev]) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = src[ev]
		var entry := {"priority": clampi(int(e.get("priority", 1)), 0, 20),
			"chance": clampf(float(e.get("chance", 0.5)), 0.0, 1.0),
			"cooldown": clampf(float(e.get("cooldown", 4.0)), 0.0, 60.0), "lines": {"en": [], "th": []}}
		var lines = e.get("lines", {})
		if typeof(lines) == TYPE_DICTIONARY:
			for lang in ["en", "th"]:
				var arr = lines.get(lang, [])
				if typeof(arr) != TYPE_ARRAY:
					continue
				for l in arr:
					if typeof(l) != TYPE_DICTIONARY or typeof(l.get("text")) != TYPE_STRING or str(l["text"]).strip_edges() == "":
						continue
					if l.has("id") and str(l["id"]).strip_edges() == "":
						continue                       # an id that is present must not be blank
					entry["lines"][lang].append({
						"id": str(l.get("id", "%s_%s_%d" % [ev, lang, entry["lines"][lang].size() + 1])).left(40),
						"text": str(l["text"]).left(40),
						"emote": str(l.get("emote", "laugh")) if str(l.get("emote", "laugh")) in CharacterRegistry.EMOTES else "laugh",
						"sfx": str(l.get("sfx", "")).left(20),
						"contour": str(l.get("contour", "flat")) if str(l.get("contour", "flat")) in ["flat", "rise", "fall", "wave", "shout"] else "flat",
					})
		if not entry["lines"]["en"].is_empty() or not entry["lines"]["th"].is_empty():
			out[ev] = entry
	return out


# ------------------------------------------------------------------ settings
func is_on() -> bool:
	return bool(settings.get("enabled", false)) and int(settings.get("frequency", 0)) > 0


func frequency() -> int:
	return clampi(int(settings.get("frequency", 0)), 0, 3)


func language() -> String:
	var l := str(settings.get("language", "mix"))
	return l if l in LANGS else "mix"


# ------------------------------------------------------------------ deciding
## An event happened for `seat` (played by `character`). Returns what to show now, or {} when
## nothing is shown right now: the meme may have been skipped, may be waiting in the queue, or
## the director is off. The result:
##   {event, seat, character, id, lang, text, emote, sfx, contour, priority, seconds, interrupt}
## `interrupt` is true when it takes over a meme that is still showing.
func trigger(event: String, seat: int, character: int, now: float) -> Dictionary:
	if not is_on() or not events.has(event):
		return {}
	var def: Dictionary = events[event]
	var priority := int(def["priority"])
	# win / lose always happen; everything else rolls against the room's frequency
	var always := event == "win" or event == "lose"
	var chance := float(def["chance"]) * float(FREQ_SCALE[frequency()])
	if not always and rng.randf() >= chance:
		return {}
	if now - float(_last_event_time.get(event, -1000.0)) < float(def["cooldown"]) and not always:
		return {}
	var meme := _compose(event, def, seat, character)
	if meme.is_empty():
		return {}
	var busy := now < _playing_until
	if busy and priority > _playing_priority:
		return _start(meme, now, true)
	if busy:
		_enqueue(meme, now)                  # something is showing: wait for it to finish
		return {}
	var gap_ok := now - _last_any >= float(GLOBAL_GAP[frequency()]) or priority >= 9
	if gap_ok:
		return _start(meme, now, false)
	return {}                                # too soon after the last meme: skip it, don't pile up


## Call regularly: returns the next queued meme once the current one is over, or {}.
func tick(now: float) -> Dictionary:
	_queue = _queue.filter(func(q): return now - float(q["t"]) <= QUEUE_LIFE)
	if _queue.is_empty() or now < _playing_until:
		return {}
	var best := 0
	for i in _queue.size():
		if int(_queue[i]["meme"]["priority"]) > int(_queue[best]["meme"]["priority"]):
			best = i
	var meme: Dictionary = _queue[best]["meme"]
	_queue.remove_at(best)
	return _start(meme, now, false)


func queued() -> int:
	return _queue.size()


func playing(now: float) -> bool:
	return now < _playing_until


func reset() -> void:
	_last_event_time.clear()
	_last_any = -1000.0
	_recent.clear()
	_playing_until = -1.0
	_playing_priority = -1
	_queue.clear()


func _start(meme: Dictionary, now: float, interrupt: bool) -> Dictionary:
	meme["interrupt"] = interrupt
	var ev := str(meme["event"])
	_last_event_time[ev] = now
	_last_any = now
	_playing_until = now + float(meme["seconds"])
	_playing_priority = int(meme["priority"])
	var rec: Array = _recent.get(ev, [])
	rec.append(meme["id"])
	while rec.size() > REPEAT_MEMORY:
		rec.pop_front()
	_recent[ev] = rec
	return meme


func _enqueue(meme: Dictionary, now: float) -> void:
	_queue.append({"meme": meme, "t": now})
	# keep only the most important few
	_queue.sort_custom(func(a, b): return int(a["meme"]["priority"]) > int(b["meme"]["priority"]))
	while _queue.size() > QUEUE_MAX:
		_queue.pop_back()


func _compose(event: String, def: Dictionary, seat: int, character: int) -> Dictionary:
	var langs: Array = []
	var pool: Dictionary = def["lines"]
	match language():
		"en":
			langs = ["en"]
		"th":
			langs = ["th"]
		_:
			langs = ["en", "th"]
	langs = langs.filter(func(l): return not pool[l].is_empty())
	if langs.is_empty():
		# the wanted language has no line for this event: fall back to the other one
		langs = ["en", "th"].filter(func(l): return not pool[l].is_empty())
	if langs.is_empty():
		return {}
	var lang: String = langs[rng.randi_range(0, langs.size() - 1)]
	var lines: Array = pool[lang]
	var recent: Array = _recent.get(event, [])
	# remember at most the last few lines, but always leave at least one to pick from
	var memory := mini(REPEAT_MEMORY, lines.size() - 1)
	recent = recent.slice(maxi(0, recent.size() - memory)) if memory > 0 else []
	var fresh: Array = lines.filter(func(l): return not recent.has(l["id"]))
	if fresh.is_empty():
		fresh = lines
	var line: Dictionary = fresh[rng.randi_range(0, fresh.size() - 1)]
	var secs := clampf(float(settings.get("popup_seconds", 2.0)), 0.5, 6.0)
	return {"event": event, "seat": seat, "character": character, "id": str(line["id"]), "lang": lang,
		"text": str(line["text"]), "emote": str(line["emote"]), "sfx": str(line["sfx"]),
		"contour": str(line["contour"]), "priority": int(def["priority"]), "seconds": secs, "interrupt": false}
