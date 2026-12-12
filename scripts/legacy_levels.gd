extends RefCounted
## Frozen generator for v0.1.8192 snapshots and their saved highlight moves.
## The original rules depend on RNG calls even when restoring generated data.
const NAMES := ["Garden", "Cartouche", "Pyramid", "Temple", "Lotus",
	"Hourglass", "Star", "Scarab", "Vase", "Sun Disk",
	"Ankh", "Falcon", "Barque", "Twin Gates", "Pool",
	"Crown", "River", "Sycamore", "Gateway", "Hall"]

const SHAPES := [
	# Garden, cartouche, stepped pyramid, temple, lotus
	["#######", "#######", "#######", "#######", "#######", "#######", "#######"],
	[".######.", "########", "########", "########", "########", "########", "########", ".######."],
	["..###..", "..###..", ".#####.", ".#####.", "#######", "#######", "#######"],
	["########", "########", "##.##.##", "##.##.##", "##.##.##", "########", "########", "########"],
	["..####..", "########", "########", "########", ".######.", "..####..", ".######.", "########"],
	# Hourglass, star, scarab, vase, sun disk
	["########", "########", ".######.", "..####..", "..####..", ".######.", "########", "########"],
	["..####..", "..####..", "########", "########", "########", "########", "..####..", "..####.."],
	[".##..##.", "########", "########", ".######.", "########", "########", "########", ".######.", "..####.."],
	[".#####.", "..###..", ".#####.", "#######", "#######", "#######", ".#####.", ".#####."],
	["..####..", ".######.", "########", "########", "########", "########", ".######.", "..####.."],
	# Ankh, falcon, barque, twin gates, pool
	["..####..", ".######.", ".##..##.", ".######.", "########", "########", "..####..", "..####..", "..####.."],
	["...##...", "########", "########", "###..###", ".######.", "..####..", "..####..", ".######."],
	["##....##", "###..###", "########", "########", "########", "########", ".######."],
	["###..###", "###..###", "########", "########", "###..###", "########", "########", "###..###", "###..###"],
	[".######.", "########", "########", "###..###", "###..###", "########", "########", ".######."],
	# Crown, river, sycamore, gateway, hall
	["##.##.##", "##.##.##", "########", "########", ".######.", ".######.", "########", "########"],
	["######..", "######..", "########", "..######", "..######", "########", "######..", "######.."],
	[".#####.", "#######", "#######", "#######", ".#####.", "..###..", "..###..", ".#####.", "#######"],
	["..####..", ".######.", "########", "########", "########", "###..###", "###..###", "###..###"],
	["########", "########", "########", "########", "########", "########", "########", "########", "########"],
]

# Shape index, colors, optional par, goals [kind, amount, optional color],
# powers to introduce near the center. The first ten boards introduce the
# activities singly, then combine them. No move counter ever ends play.
const OPENING := [
	[0, 4, 8, [["collect", 12, 0]], []],
	[1, 4, 9, [["fire", 1], ["clear", 60]], [2]],
	[2, 4, 10, [["sand", 6]], [4]],
	[9, 5, 12, [["make", 2], ["collect", 14, 1]], []],
	[4, 5, 12, [["fire", 4], ["collect", 16, 2]], [1, 3]],
	[3, 4, 12, [["cascade", 5], ["clear", 65]], []],
	[8, 5, 14, [["collect", 12, 3], ["collect", 12, 4]], [5]],
	[7, 5, 15, [["score", 2200], ["sand", 10]], [4]],
	[6, 5, 15, [["make", 3], ["fire", 3]], []],
	[10, 5, 18, [["collect", 16, 2], ["sand", 14], ["clear", 100]], [4, 3]],
]

const TASKS := ["collect", "sand", "clear", "make", "fire", "cascade", "score"]


static func prepare(board, rng: RandomNumberGenerator) -> Array:
	var setup: Array = OPENING[board.level - 1] if board.level <= OPENING.size() else _journey(board.level, rng)
	var rows: Array = SHAPES[setup[0]]
	board.shape_name = NAMES[setup[0]]
	board.w = rows[0].length()
	board.h = rows.size()
	board.colors = setup[1]
	board.par = setup[2]
	board.cells.clear()
	board.sand.clear()
	board.goals.clear()
	for row in rows:
		for x in board.w:
			board.cells.append(-1 if row[x] == "#" else -2)
			board.sand.append(0)
	for task in setup[3]:
		board.goals.append({"kind": task[0], "need": task[1], "done": 0, "color": task[2] if task.size() == 3 else -1})
		if task[0] == "sand":
			_place_sand(board, rng, task[1])
	return setup[4]


static func _journey(n: int, rng: RandomNumberGenerator) -> Array:
	# Alternate expansive, easy cascade boards with denser goal puzzles.
	# Difficulty plateaus. Every tenth level is a festival of paired powers.
	var phase := n % 10
	var festival := phase == 0
	var easy := phase in [1, 6]
	var shape := rng.randi_range(0, SHAPES.size() - 1)
	var colors := 5
	if easy or phase == 8:
		colors = 4
	elif n >= 15 and phase in [5, 9]:
		colors = 6
		shape = [1, 7, 9, 13, 14, 19][rng.randi_range(0, 5)]
	var gifts := []
	if festival:
		gifts = [rng.randi_range(1, 5), rng.randi_range(1, 5)]
	elif rng.randf() < 0.3:
		gifts = [rng.randi_range(1, 5)]

	var count := 3 if festival or phase in [4, 8, 9] else 2
	if easy and rng.randf() < 0.5:
		count = 1
	var options := TASKS.duplicate()
	var palette := range(colors)
	var tasks := []
	var par := 11 if easy else 15
	var scale := 1.0
	if colors == 4:
		scale = 1.25
	if colors == 6:
		scale = 0.78
	if festival:
		scale *= 1.25
	if n < 25 or easy:
		scale *= 0.8
	for i in count:
		var kind: String = options.pop_at(rng.randi_range(0, options.size() - 1))
		# Complementary goals, including paired colors without duplicates.
		if kind == "collect" and palette.size() == colors:
			options.append("collect")
		if kind == "score":
			options.erase("clear")
		elif kind == "clear":
			options.erase("score")
		var task := [kind, 0]
		match kind:
			"collect":
				task[1] = roundi(rng.randi_range(20, 28) * scale)
				task.append(palette.pop_at(rng.randi_range(0, palette.size() - 1)))
			"clear":
				task[1] = 5 * roundi(rng.randi_range(22, 29) * scale)
			"score":
				task[1] = 100 * roundi(rng.randi_range(32, 44) * scale)
			"fire", "make":
				task[1] = roundi(rng.randi_range(4, 6) * scale)
				if colors == 6:
					task[1] = mini(task[1], 3)
				par += 1
			"cascade":
				task[1] = roundi(rng.randi_range(6, 9) * scale)
				par += 1
			"sand":
				task[1] = roundi(rng.randi_range(12, 18) * scale)
		tasks.append(task)
	return [shape, colors, par, tasks, gifts]


static func _place_sand(board, rng: RandomNumberGenerator, layers: int) -> void:
	# Mirror pairs across the board. No sand on nonexistent cells.
	var pairs := []
	var centers := []
	for i in board.cells.size():
		if board.cells[i] == -2:
			continue
		var offset: int = board.w - 1 - 2 * (i % board.w)
		if offset > 0 and board.cells[i + offset] != -2:
			pairs.append([i, i + offset])
		elif offset == 0:
			centers.append(i)
	while layers >= 2 and not pairs.is_empty():
		var pair: Array = pairs.pop_at(rng.randi_range(0, pairs.size() - 1))
		var depth := 2 if layers >= 4 and board.level >= 8 and rng.randf() < 0.4 else 1
		for i in pair:
			board.sand[i] = depth
		layers -= 2 * depth
	if layers > 0:
		var i: int = centers[rng.randi_range(0, centers.size() - 1)] if not centers.is_empty() else pairs[0][0]
		board.sand[i] = 1
