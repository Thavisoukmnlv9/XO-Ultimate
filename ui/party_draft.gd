class_name PartyDraft
extends RefCounted
## The party being set up (rules + seats). Kept for the whole session so going back and forth
## between the setup screen, the rules editor and a match never loses your choices.

static var rules: RuleSet = null
static var seats: Array = []


static func current() -> RuleSet:
	if rules == null:
		rules = RuleSet.builtin("CHAOS PARTY")
		rules.config.players = 4
		rules.config.board_size = GameConfig.recommended_size(4)
		rules.config.win_length = GameConfig.recommended_win(rules.config.board_size)
	return rules


## Seats 1..n, keeping names and choices of seats that already existed.
static func seats_for(n: int) -> Array:
	while seats.size() < n:
		var k := seats.size()
		seats.append({"name": "PLAYER 1" if k == 0 else "CPU %d" % (k + 1), "cpu": k > 0, "level": 1,
			"avatar": SeatStyle.AVATARS[k]})
	return seats.slice(0, n)


## First avatar not used by another seat (or the seat's own, when duplicates are allowed).
static func next_avatar(seat_index: int, from: int, allow_duplicates: bool) -> int:
	for k in range(1, CharacterRegistry.COUNT + 1):
		var a := (from + k) % CharacterRegistry.COUNT
		if allow_duplicates:
			return a
		var taken := false
		for j in seats.size():
			if j != seat_index and j < current().config.players and int(seats[j]["avatar"]) == a:
				taken = true
		if not taken:
			return a
	return from
