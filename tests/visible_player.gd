extends RefCounted
## A separate balance policy. It uses only patterns on the current board.
## No hints, peek at refills, whole-move simulation, or undo. The player
## sometimes takes the first good swap and sometimes compares more choices.

const Board := preload("res://scripts/board.gd")
var rng := RandomNumberGenerator.new()
var wanted := {}
var prizes := []
var likes_powers := false
var likes_sand := false


func choose(b: Board) -> Array:
	wanted.clear()
	prizes.clear()
	likes_powers = false
	likes_sand = false
	for goal in b.goals:
		if goal.done >= goal.need:
			continue
		if goal.kind == "collect":
			wanted[goal.color] = true
		if goal.kind in ["make", "fire"]:
			likes_powers = true
		if goal.kind == "sand":
			likes_sand = true
	for i in b.cells.size():
		var close := false
		if likes_sand:
			for j in [i - 1, i + 1, i - b.w, i + b.w]:
				if j >= 0 and j < b.cells.size() and absi(i % b.w - j % b.w) <= 1 and b.sand[j] > 0:
					close = true
		prizes.append(3 if b.sand[i] else (2 if close else 0))

	var best := []
	var highest := -1.0
	var glance := rng.randf() < 0.2
	var offset := rng.randi_range(0, b.cells.size() - 1)
	for step in b.cells.size():
		var a := (step + offset) % b.cells.size()
		if b.cells[a] < 0:
			continue
		for z in [a, a + 1, a + b.w]:
			if not b._valid(a, z):
				continue
			var value := 0.0
			if b.cells[a] >= 10 or b.cells[z] >= 10:
				value = _power(b, a, z)
			else:
				b._swap(a, z)
				for group in b._groups():
					if group.power:
						value += 15 if likes_powers else 10
						if group.power == Board.SUN:
							value += 10
					for i in group.members:
						value += 1 + prizes[i] + 3 * int(wanted.has(b.cells[i] % 10))
						if b.cells[i] >= 10:
							value += 7
				b._swap(a, z)
			if glance and value >= 8:
				return [a, z]
			# Similar-looking choices are deliberately not ranked perfectly.
			value += rng.randf_range(0, 8)
			if value > highest:
				highest = value
				best = [a, z]
	return best


func _power(b: Board, a: int, z: int) -> int:
	if a != z and b.cells[a] >= 10 and b.cells[z] >= 10:
		return 1000
	var origin := a if b.cells[a] >= 10 else z
	var at := a + z - origin
	var power := b.cells[origin] / 10
	var value := 3 if a == z else 0
	if likes_powers:
		value += 4
	if power == Board.SEEKER and (likes_sand or not wanted.is_empty()):
		value += 8
	# Look down the two rays or around a nova and notice a second power
	# or a jewel we need. For a prism prefer a visible matching neighbor.
	if power == Board.SUN:
		return value + (26 if wanted.has(b.cells[at] % 10) and a != z else 16)
	for i in b.cells.size():
		if b.cells[i] < 0:
			continue
		var dx := absi(i % b.w - at % b.w)
		var dy := absi(i / b.w - at / b.w)
		if (power == Board.ROW and dy != 0) or (power == Board.COLUMN and dx != 0):
			continue
		if (power == Board.BURST and maxi(dx, dy) > 1) or (power == Board.SEEKER and dx + dy > 1):
			continue
		var code := b.cells[at] if i == origin else b.cells[origin] if i == at else b.cells[i]
		value += 1 + prizes[i] + 2 * int(wanted.has(code % 10))
		if code >= 10 and i != at:
			value += 8
	return value
