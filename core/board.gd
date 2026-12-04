class_name Board
extends RefCounted
## The grid. Pure data.
##   owner      0 = empty, 1..8 = the seat whose symbol stands there
##   shield     1 = this symbol absorbs the next destruction
##   frozen_by  seat that froze this empty cell (0 = free). Everyone ELSE is blocked from it until
##              that seat's next turn starts. (With two players this is "frozen against the foe".)
##   cell_kind  obstacle on the cell (Obstacles.Kind), 0 = none
##   cell_timer rounds left for temporary obstacles; turns left for a poisoned symbol
##   zone       rounds until a Destruction Zone covering this cell detonates (0 = no zone)

var size: int
var owner: PackedInt32Array
var shield: PackedInt32Array
var frozen_by: PackedInt32Array
var cell_kind: PackedInt32Array
var cell_timer: PackedInt32Array
var zone: PackedInt32Array


func _init(n: int = 3) -> void:
	size = n
	owner = PackedInt32Array()
	shield = PackedInt32Array()
	frozen_by = PackedInt32Array()
	cell_kind = PackedInt32Array()
	cell_timer = PackedInt32Array()
	zone = PackedInt32Array()
	owner.resize(n * n)
	shield.resize(n * n)
	frozen_by.resize(n * n)
	cell_kind.resize(n * n)
	cell_timer.resize(n * n)
	zone.resize(n * n)


func count() -> int:
	return size * size


func idx(x: int, y: int) -> int:
	return y * size + x


func x_of(i: int) -> int:
	return i % size


func y_of(i: int) -> int:
	return i / size


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < size and y < size


func is_empty(i: int) -> bool:
	return owner[i] == 0


## Empty and not covered by a blocking obstacle (Locked, Temporary Block, Black Hole).
func is_open(i: int) -> bool:
	return owner[i] == 0 and not Obstacles.blocks(cell_kind[i])


## May `player` place on cell i right now?
func can_place(i: int, player: int) -> bool:
	return is_open(i) and (frozen_by[i] == 0 or frozen_by[i] == player)


func place(i: int, player: int) -> void:
	owner[i] = player
	shield[i] = 0


## Remove whatever stands on the cell (symbol and its shield). Returns the old owner.
func clear(i: int) -> int:
	var o := owner[i]
	owner[i] = 0
	shield[i] = 0
	if cell_kind[i] == Obstacles.Kind.POISON:
		cell_timer[i] = 0   # the poison waits for the next symbol
	return o


## Exchange two occupied cells. Shields travel with their symbols; freezes and obstacles stay with
## the cell. A symbol swapped onto poison is not poisoned (poison bites on placement only).
func swap(a: int, b: int) -> void:
	var oa := owner[a]
	var sa := shield[a]
	owner[a] = owner[b]
	shield[a] = shield[b]
	owner[b] = oa
	shield[b] = sa


func neighbors8(i: int) -> Array:
	var out: Array = []
	var cx := x_of(i)
	var cy := y_of(i)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			if in_bounds(cx + dx, cy + dy):
				out.append(idx(cx + dx, cy + dy))
	return out


func neighbors4(i: int) -> Array:
	var out: Array = []
	var cx := x_of(i)
	var cy := y_of(i)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if in_bounds(cx + d.x, cy + d.y):
			out.append(idx(cx + d.x, cy + d.y))
	return out


## Cells with no symbol (obstacles included; use open_cells() for placeable ones).
func empty_cells() -> Array:
	var out: Array = []
	for i in count():
		if owner[i] == 0:
			out.append(i)
	return out


func open_cells() -> Array:
	var out: Array = []
	for i in count():
		if is_open(i):
			out.append(i)
	return out


func cells_of(player: int) -> Array:
	var out: Array = []
	for i in count():
		if owner[i] == player:
			out.append(i)
	return out


## No cell can ever be played again: every empty cell is permanently locked.
## (Temporary obstacles and freezes pass, so cells under them still count as playable.)
func is_full() -> bool:
	for i in count():
		if owner[i] == 0 and cell_kind[i] != Obstacles.Kind.LOCKED:
			return false
	return true


func copy() -> Board:
	var b := Board.new(size)
	b.owner = owner.duplicate()
	b.shield = shield.duplicate()
	b.frozen_by = frozen_by.duplicate()
	b.cell_kind = cell_kind.duplicate()
	b.cell_timer = cell_timer.duplicate()
	b.zone = zone.duplicate()
	return b


func to_dict() -> Dictionary:
	return {"size": size, "owner": Array(owner), "shield": Array(shield), "frozen_by": Array(frozen_by),
		"cell_kind": Array(cell_kind), "cell_timer": Array(cell_timer), "zone": Array(zone)}


static func from_dict(d: Dictionary) -> Board:
	var b := Board.new(int(d["size"]))
	var legacy_frozen = d.get("frozen_for", null)   # saves from before N players: "frozen AGAINST"
	for i in b.count():
		b.owner[i] = int(d["owner"][i])
		b.shield[i] = int(d["shield"][i])
		if d.has("frozen_by"):
			b.frozen_by[i] = int(d["frozen_by"][i])
		elif legacy_frozen != null and int(legacy_frozen[i]) != 0:
			b.frozen_by[i] = 3 - int(legacy_frozen[i])   # two-player saves only
	# (packed arrays are values: fill copies, then assign)
	for key in ["cell_kind", "cell_timer", "zone"]:
		if d.has(key):
			var arr := PackedInt32Array()
			arr.resize(b.count())
			for i in b.count():
				arr[i] = int(d[key][i])
			b.set(key, arr)
	return b
