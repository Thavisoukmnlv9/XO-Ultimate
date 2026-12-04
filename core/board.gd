class_name Board
extends RefCounted
## The grid. Owner 0 = empty, 1 = X (Daruma), 2 = O (Mochi). Pure data.

var size: int
var owner: PackedInt32Array
var shield: PackedInt32Array      # 1 = this symbol absorbs the next destruction
var frozen_for: PackedInt32Array  # player id that may NOT place here, 0 = free


func _init(n: int = 3) -> void:
	size = n
	owner = PackedInt32Array()
	shield = PackedInt32Array()
	frozen_for = PackedInt32Array()
	owner.resize(n * n)
	shield.resize(n * n)
	frozen_for.resize(n * n)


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


func place(i: int, player: int) -> void:
	owner[i] = player
	shield[i] = 0


## Remove whatever stands on the cell (symbol and its shield). Returns the old owner.
func clear(i: int) -> int:
	var o := owner[i]
	owner[i] = 0
	shield[i] = 0
	return o


## Exchange two occupied cells. Shields travel with their symbols; freezes stay with the cell.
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


func empty_cells() -> Array:
	var out: Array = []
	for i in count():
		if owner[i] == 0:
			out.append(i)
	return out


func cells_of(player: int) -> Array:
	var out: Array = []
	for i in count():
		if owner[i] == player:
			out.append(i)
	return out


func is_full() -> bool:
	for i in count():
		if owner[i] == 0:
			return false
	return true


func copy() -> Board:
	var b := Board.new(size)
	b.owner = owner.duplicate()
	b.shield = shield.duplicate()
	b.frozen_for = frozen_for.duplicate()
	return b


func to_dict() -> Dictionary:
	return {"size": size, "owner": Array(owner), "shield": Array(shield), "frozen_for": Array(frozen_for)}


static func from_dict(d: Dictionary) -> Board:
	var b := Board.new(int(d["size"]))
	for i in b.count():
		b.owner[i] = int(d["owner"][i])
		b.shield[i] = int(d["shield"][i])
		b.frozen_for[i] = int(d["frozen_for"][i])
	return b
