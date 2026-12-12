extends RefCounted
## Version two. Every puzzle has a silhouette, from broad wings and wide
## bases for line building to narrow corridors that favor seeking powers.
## Gaps interrupt swaps and matches. Gravity and rays cross them.

const SHAPES := {
	"Winged Scarab": [
		"##.###.##",
		"##.###.##",
		"###.#.###",
		"#########",
		".#######.",
		"..#####..",
		"..##.##..",
		"...###...",
	],
	"Ankh": [
		"...###...",
		"..#####..",
		".##...##.",
		".##...##.",
		"..#####..",
		"#########",
		"#########",
		"...###...",
		"...###...",
		"...###...",
	],
	"Great Pyramid": [
		"...###...",
		"...###...",
		"..#####..",
		"..#####..",
		".#######.",
		".#######.",
		"#########",
		"#########",
	],
	"Crescent Moon": [
		"...######",
		"..#####..",
		".####....",
		"####.....",
		"####.....",
		"####.....",
		"####.....",
		".####....",
		"..#####..",
		"...######",
	],
	"Bastet": [
		"##.....##",
		"###...###",
		"#########",
		"#########",
		".#######.",
		".#######.",
		"..#####..",
		"...###...",
	],
	"Eye of Horus": [
		"..#####..",
		".#######.",
		"###.#.###",
		"##.###.##",
		"###.#.###",
		".#######.",
		"..#####..",
		"..##.##..",
		".###.####",
		"###...###",
	],
	"Lotus": [
		"....#....",
		"#..###..#",
		"##.###.##",
		"#########",
		".#######.",
		"..#####..",
		"...###...",
		".#######.",
		"#########",
	],
	"Twin Obelisks": [
		".#.....#.",
		"###...###",
		"###...###",
		"###...###",
		"###...###",
		"###...###",
		"####.####",
		"#########",
		"#########",
	],
	"Hourglass": [
		"#########",
		"#########",
		".#######.",
		"..#####..",
		"...###...",
		"..#####..",
		".#######.",
		"#########",
		"#########",
	],
	"Sphinx": [
		".####....",
		"######...",
		"#####....",
		".###.....",
		".#######.",
		".########",
		"..#######",
		"#########",
		"####..###",
	],
	"Sun Falcon": [
		"....###..",
		"...#####.",
		"...###...",
		"#########",
		"#########",
		"###.#.###",
		"##.###.##",
		"...###...",
		"..#####..",
	],
	"Temple Gate": [
		"..#####..",
		".#######.",
		"#########",
		"#########",
		"###...###",
		"###...###",
		"###...###",
		"###...###",
		"###...###",
	],
	"Royal Throne": [
		"###......",
		"###......",
		"###......",
		"###...###",
		"#########",
		"#########",
		"#########",
		"###...###",
		"###...###",
	],
	"Nile Bend": [
		"######...",
		"#######..",
		".#######.",
		"...######",
		"....#####",
		"...######",
		".#######.",
		"#######..",
		"#####....",
	],
	"Cobra": [
		"..#####..",
		".#######.",
		".#######.",
		"..#####..",
		"...###...",
		"...###...",
		"...###.##",
		".########",
		"########.",
		"#######..",
	],
	"Solar Barge": [
		"....##...",
		"...###...",
		"..####...",
		".#####...",
		"....##...",
		"##..##.##",
		"#########",
		".#######.",
		"..#####..",
	],
	"Djed Pillar": [
		"#########",
		"..#####..",
		"#########",
		"..#####..",
		"#########",
		"...###...",
		"...###...",
		"...###...",
		"..#####..",
		".#######.",
	],
	"Chalice": [
		"#########",
		"#########",
		".#######.",
		".#######.",
		"..#####..",
		"...###...",
		"...###...",
		"...###...",
		".#######.",
	],
	"Triple Crown": [
		"....#....",
		"#..###..#",
		"##.###.##",
		"##.###.##",
		"#########",
		"#########",
		".#######.",
		".#######.",
	],
	"Shepherd’s Crook": [
		"..#####..",
		".#######.",
		"###...###",
		"###...###",
		"###...###",
		"......###",
		"......###",
		"......###",
		".....####",
		"....#####",
	],
	"Desert Star": [
		"....#....",
		"...###...",
		"...###...",
		"#########",
		".#######.",
		"..#####..",
		".#######.",
		".###.###.",
		"###...###",
	],
	"Date Palm": [
		"..#####..",
		".#######.",
		"#########",
		"##.###.##",
		"#..###..#",
		"...###...",
		"...###...",
		"...###...",
		".#######.",
		"#########",
	],
	"Amphora": [
		"..#####..",
		"...###...",
		".#######.",
		"##.###.##",
		"#########",
		".#######.",
		".#######.",
		"..#####..",
		"...###...",
		"..#####..",
	],
	"Scales of Ma’at": [
		"...###...",
		"#########",
		"#..###..#",
		"#..###..#",
		"##.###.##",
		"#########",
		"...###...",
		"..#####..",
		".#######.",
	],
	"Sacred Ibis": [
		"....####.",
		"..#######",
		".###..###",
		".....####",
		"...#####.",
		".######..",
		"######...",
		"..###....",
		"..###....",
		".#####...",
	],
	"Jackal": [
		"..##..##.",
		"..##..##.",
		"..######.",
		".#######.",
		"########.",
		"#####.##.",
		".....###.",
		"....####.",
		"....#####",
	],
	"River Crocodile": [
		".##..##..",
		".##..##..",
		"#######..",
		"#########",
		"#########",
		".######..",
		".##..##..",
		".##..##..",
	],
	"Ram’s Horns": [
		".##...##.",
		"####.####",
		"##.###.##",
		"##.###.##",
		"#########",
		".#######.",
		"...###...",
		"...###...",
		"...###...",
	],
	"Sun Ring": [
		"..#####..",
		".#######.",
		"#########",
		"###...###",
		"###...###",
		"###...###",
		"#########",
		".#######.",
		"..#####..",
	],
	"Desert Rose": [
		"...###...",
		"##.###.##",
		"#########",
		".#######.",
		"..#####..",
		".#######.",
		"#########",
		"##.###.##",
		"...###...",
	],
}

# Colors, three-star target, goals [kind, amount, optional color], gifts.
# The introduction teaches each activity and keeps combo opportunities high.
const OPENING := [
	[4, 7, [["collect", 12, 0]], []],
	[4, 9, [["fire", 1], ["clear", 60]], [2]],
	[4, 9, [["sand", 8]], [4]],
	[4, 10, [["make", 3], ["collect", 18, 1]], []],
	[5, 11, [["fire", 5], ["collect", 20, 2]], [1, 3]],
	[4, 12, [["cascade", 5], ["clear", 65]], []],
	[5, 13, [["collect", 12, 3], ["collect", 12, 4]], [5]],
	[4, 12, [["score", 2500], ["sand", 12]], [4]],
	[5, 12, [["make", 3], ["fire", 3]], []],
	[5, 14, [["collect", 16, 2], ["sand", 14], ["clear", 100]], [4, 3]],
]

const TASKS := ["collect", "sand", "clear", "make", "fire", "cascade", "score"]


static func difficulty_for(n: int) -> String:
	if n <= 4 or n % 10 in [1, 6]:
		return "Gentle"
	if n >= 14 and n % 10 in [5, 9]:
		return "Tricky"
	return "Steady"


# Return the three-star target and total turns. The first ten boards give
# space to experiment. Later relief boards are generous after tighter ones.
static func targets(n: int, original: int) -> Vector2i:
	if n <= 10:
		return Vector2i(original, original + 4)
	match difficulty_for(n):
		"Gentle":
			return Vector2i(original - 1, original + 5)
		"Tricky":
			return Vector2i(original - 5, original - 1)
		_:
			return Vector2i(original - 3, original + 3)


static func shape_for(n: int) -> String:
	# Every cycle visits every silhouette once. Rotate the five families of
	# six within themselves after each cycle, keeping repeats 25+ boards apart.
	var index := (n - 1) % SHAPES.size()
	var cycle := (n - 1) / SHAPES.size()
	var offset := (cycle % 6) * (1 if index / 6 % 2 == 0 else 5)
	return SHAPES.keys()[index - index % 6 + (index + offset) % 6]


static func prepare(board, rng: RandomNumberGenerator) -> Array:
	board.shape_name = shape_for(board.level)
	var rows: Array = SHAPES[board.shape_name]
	board.w = rows[0].length()
	board.h = rows.size()
	board.cells.clear()
	board.sand.clear()
	board.goals.clear()
	for row in rows:
		for x in board.w:
			board.cells.append(-1 if row[x] == "#" else -2)
			board.sand.append(0)
	var setup: Array = OPENING[board.level - 1] if board.level <= OPENING.size() else _journey(board, rng)
	board.colors = setup[0]
	board.par = setup[1]
	for task in setup[2]:
		board.goals.append({"kind": task[0], "need": task[1], "done": 0, "color": task[2] if task.size() == 3 else -1})
		if task[0] == "sand":
			_place_sand(board, rng, task[1])
	return setup[3]


static func _lanes(board) -> int:
	# Count all potential triples and squares before colors are dealt.
	# A wide, hollow mask can have fewer routes than a compact one.
	var count := 0
	var w: int = board.w
	var cells: Array = board.cells
	for i in cells.size():
		if cells[i] == -2:
			continue
		if i % w + 2 < w and cells[i + 1] != -2 and cells[i + 2] != -2:
			count += 1
		if i + 2 * w < cells.size() and cells[i + w] != -2 and cells[i + 2 * w] != -2:
			count += 1
		if i % w + 1 < w and i + w < cells.size() and cells[i + 1] != -2 and cells[i + w] != -2 and cells[i + w + 1] != -2:
			count += 1
	return count


static func _journey(board, rng: RandomNumberGenerator) -> Array:
	var n: int = board.level
	var phase := n % 10
	var ramp := clampf((n - 10) / 120.0, 0.0, 1.0)
	var rest := phase in [1, 6]
	var festival := phase == 0
	var lanes := _lanes(board)
	var tight := lanes < 78
	var colors := 5
	if rest or (tight and n < 32) or (phase == 8 and n < 90):
		colors = 4
	elif n >= 40 and lanes >= 85 and (phase == 9 or (phase == 5 and n >= 75)):
		colors = 6
	var gifts := []
	if festival:
		gifts = [rng.randi_range(1, 5), rng.randi_range(1, 5)]
	elif rng.randf() < (0.45 if rest else 0.25):
		gifts = [rng.randi_range(1, 5)]
	elif colors == 6:
		gifts = [4]

	var count := 3 if festival or phase == 9 or (n >= 32 and phase in [4, 8]) or (n >= 80 and not rest) else 2
	var options := TASKS.duplicate()
	var palette := range(colors)
	var tasks := []
	var turns := 9.0 + ramp * 11.0
	if rest:
		turns *= 0.72
	elif phase in [5, 9]:
		turns *= 1.08
	var par := roundi(turns + 3.0 - ramp * 6.0) + (2 if rest else 0)
	# More colors and fewer free lanes slow creation. Scale the work per
	# goal to keep each activity on a similar curve across the silhouettes.
	var pace: float = [1.52, 1.0, 0.68][colors - 4]
	if tight:
		pace *= 0.86
	var workload := turns * pace + (3.0 if festival else 0.0)
	for i in count:
		var kind: String = options.pop_at(rng.randi_range(0, options.size() - 1))
		if kind == "collect" and palette.size() == colors and colors < 6:
			options.append("collect")
		# A six-color board already rewards finding rarer patterns. Avoid
		# stacking multiple objectives that depend on those same patterns.
		if colors == 6 and kind in ["fire", "make", "cascade"]:
			options.erase("fire")
			options.erase("make")
			options.erase("cascade")
		if kind == "score":
			options.erase("clear")
		elif kind == "clear":
			options.erase("score")
		var task := [kind, 0]
		match kind:
			"collect":
				task[1] = roundi(rng.randf_range(1.45, 1.95) * workload)
				task.append(palette.pop_at(rng.randi_range(0, palette.size() - 1)))
			"clear":
				task[1] = 5 * roundi(rng.randf_range(1.30, 1.65) * workload)
			"score":
				task[1] = 100 * roundi(rng.randf_range(2.0, 2.6) * workload)
			"fire", "make":
				var limit := 3 if colors == 6 else (6 if colors == 5 else 10)
				task[1] = clampi(roundi(rng.randf_range(0.26, 0.38) * workload), 2, limit)
				if kind == "fire" and not gifts.is_empty():
					task[1] += 1
			"cascade":
				task[1] = roundi(rng.randf_range(0.34, 0.48) * workload)
				if colors == 6:
					task[1] = mini(task[1], 5)
			"sand":
				task[1] = roundi(rng.randf_range(0.90, 1.28) * workload)
		tasks.append(task)
	return [colors, par, tasks, gifts]


static func _place_sand(board, rng: RandomNumberGenerator, layers: int) -> void:
	# Favor the interior, leaving a narrow tip free if it can only be hit
	# from a single direction. Every mark can be cleared from a neighbor.
	var sites := []
	for i in board.cells.size():
		if board.cells[i] == -2:
			continue
		var x: int = i % board.w
		var neighbors := 0
		for j in [i - board.w, i + board.w, i - 1 if x > 0 else -1, i + 1 if x + 1 < board.w else -1]:
			if j >= 0 and j < board.cells.size() and board.cells[j] != -2:
				neighbors += 1
		if neighbors >= (2 if board.level < 10 else 3):
			sites.append(i)
	while layers > 0:
		var i: int = sites.pop_at(rng.randi_range(0, sites.size() - 1))
		var depth := 2 if layers > sites.size() + 1 or (layers >= 2 and board.level >= 8 and rng.randf() < 0.35) else 1
		board.sand[i] = depth
		layers -= depth
