extends SceneTree
## Standalone and deterministic. Use -- --balance for the larger survey.

const Board := preload("res://scripts/board.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_opening_and_invalid_moves()
	_creation_shapes()
	_tap_and_swipe()
	_combinations()
	_chain_and_sand()
	_persistence()
	_generation()
	_survey(480 if "--balance" in OS.get_cmdline_user_args() else 120)
	print("%d rules checks, %d failures" % [checks, failures])
	if failures == 0:
		print("CHECKS PASSED")
	quit(int(failures > 0))


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		if failures < 12:
			push_error(label)
		failures += 1


func _opening_and_invalid_moves() -> void:
	var b := Board.new()
	b.start(1)
	var before := b.save_state()
	_check(b.hint() == [31, 24], "Opening suggestion")
	for m in [[0, 0], [0, 1], [0, 8], [6, 7], [2, 49], [-1, 6], [1, 3]]:
		_check(b.play(m[0], m[1]).is_empty(), "Rejected illegal move %s" % [m])
	_check(before == b.save_state(), "Hints and invalid moves must leave progress and RNG alone")
	var waves := b.play(31, 24)
	_check(waves[0].created == {24: 10} and waves[0].goals[0].done == 4, "Four earns a row and collects all four")
	_check(waves[0].before[31] == before.cells[24] and before.cells[31] == waves[0].before[24], "Pre-clear snapshot follows swap")
	_check(b.moves == 1, "One move for swap plus all cascades")
	b.start(3)
	b.cells[2] += 10
	_check(b.play(2, 1).is_empty(), "Even a power cannot swap into a hole")


func _fixture() -> Board:
	var b := Board.new()
	b.start(1)
	b.colors = 5
	for i in 49:
		b.cells[i] = 1 + (i % 7 + 2 * (i / 7)) % 4
	b.goals = [{"kind": "clear", "color": -1, "need": 10000, "done": 0}]
	return b


func _creation_shapes() -> void:
	# Layouts after the swap, swap endpoints and expected power.
	for example in [
		[[23, 24, 25], 31, 24, Board.NONE],
		[[22, 23, 24, 25], 31, 24, Board.ROW],
		[[10, 17, 24, 31], 25, 24, Board.COLUMN],
		[[17, 18, 24, 25], 31, 24, Board.SEEKER],
		[[22, 23, 24, 25, 26], 31, 24, Board.SUN],
		[[10, 17, 24, 31, 38], 25, 24, Board.SUN],
		[[23, 24, 25, 31, 38], 17, 24, Board.BURST],
		[[24, 25, 26, 31, 38], 17, 24, Board.BURST],
		[[10, 17, 24, 25, 26], 31, 24, Board.BURST],
	]:
		var b := _fixture()
		for i in example[0]:
			b.cells[i] = 0
		b._swap(example[1], example[2])
		_check(b._groups().is_empty(), "Fixture starts stable")
		var wave: Dictionary = b.play(example[1], example[2])[0]
		_check(wave.hits.size() == example[0].size(), "All and only the matched cells count")
		if example[3] == Board.NONE:
			_check(wave.created.is_empty(), "A three does not make a power")
		else:
			_check(wave.created == {24: 10 * example[3]}, "Creation at destination for %s" % [example])
	# Two horizontal triples bridged by a third run must merge transitively.
	var b := _fixture()
	for i in [8, 9, 10, 17, 24, 25, 26]:
		b.cells[i] = 0
	var groups := b._groups()
	_check(groups.size() == 1 and groups[0].members.size() == 7 and groups[0].power == Board.BURST, "Joined T and L")


func _tap_and_swipe() -> void:
	for power in range(Board.ROW, Board.SUN + 1):
		for m in [[24, 24], [24, 25], [25, 24]]:
			var b := _fixture()
			b.cells[24] += power * 10
			b.sand[0] = 1
			var target_color := b._most_common() if m[0] == m[1] else b.cells[25] % 10
			var at := 24 if m[0] == m[1] else 25
			b._swap(m[0], m[1])
			_check(b._groups().is_empty(), "Tap/swipe fixture must not form an ordinary match")
			b._swap(m[0], m[1])
			var wave: Dictionary = b.play(m[0], m[1])[0]
			_check(wave.fired.size() == 1 and wave.fired[0][0] == at and wave.fired[0][1] == power, "Tap or move then fire")
			_check(wave.combo.is_empty() and at in wave.hits, "Single activation")
			for i in 49:
				var dx := absi(i % 7 - at % 7)
				var dy := absi(i / 7 - at / 7)
				var expected := false
				match power:
					Board.ROW: expected = dy == 0
					Board.COLUMN: expected = dx == 0
					Board.BURST: expected = maxi(dx, dy) <= 1
					Board.SEEKER: expected = dx + dy <= 1 or i == 0
					Board.SUN: expected = i == at or wave.before[i] % 10 == target_color
				_check(expected == (i in wave.hits), "Exact power %d footprint at %d" % [power, i])


func _combinations() -> void:
	for first in range(Board.ROW, Board.SUN + 1):
		for second in range(Board.ROW, Board.SUN + 1):
			var b := _fixture()
			b.cells[23] += 10 * first
			b.cells[24] += 10 * second
			b.sand[0] = 1
			b.goals = [{"kind": "fire", "need": 100, "color": -1, "done": 0}]
			var wave: Dictionary = b.play(23, 24)[0]
			var lo := mini(first, second)
			var hi := maxi(first, second)
			_check(wave.combo == "%d+%d" % [lo, hi], "Sorted combination")
			_check(23 in wave.hits and 24 in wave.hits and wave.fired.size() >= 2, "Both partners activate unconditionally")
			_check(wave.goals[0].done >= 2, "Fire goal counts both partners")
			if lo == Board.SUN:
				_check(wave.hits.size() == 49, "Two suns clear every tile")
			elif hi == Board.SUN:
				var color: int = wave.before[24 if first == lo else 23] % 10
				for i in 49:
					if wave.before[i] % 10 == color:
						_check(i in wave.hits, "Sun reflects partner color")
				_check(wave.fired.size() >= 10, "Color conversion activates many powers")
			elif lo == Board.SEEKER:
				_check(wave.fired.size() == 5 and 0 in wave.hits, "Five seeking flights")
			elif hi == Board.SEEKER:
				_check(wave.fired[0][2] == 0 and wave.fired[1][0] == 0, "Carry partner to a goal")
			elif lo == Board.BURST:
				_check(wave.hits.size() == 25, "Double burst makes a 5 by 5")
			elif hi == Board.BURST:
				_check(wave.hits.size() == 33 and wave.fired.size() == 6, "Three lanes in both directions")
			else:
				_check(wave.hits.size() == 13, "Cross of rays")


func _chain_and_sand() -> void:
	var b := _fixture()
	b.cells[24] += 10 * Board.ROW
	b.cells[26] += 10 * Board.COLUMN
	b.cells[5] += 10 * Board.BURST
	b.sand[24] = 2
	b.sand[31] = 1
	b.sand[38] = 1
	b.goals = [{"kind": "sand", "color": -1, "done": 0, "need": 4}]
	var wave: Dictionary = b.play(24, 24)[0]
	_check(wave.fired.size() == 3 and 4 in wave.hits and wave.combo == "", "Trigger chain without fusing")
	_check(wave.sand[24] == 1 and wave.sand[31] == 0 and wave.sand[38] == 1, "One layer per wave on and adjacent to hits")
	_check(wave.goals[0].done == 2, "Count layers, not cells or overlapping blasts")
	# A Latin pattern has no matches or possible moves.
	b = _fixture()
	_check(not b._has_move(), "Recognize deadlocks")
	b._deal()
	_check(b._has_move() and b._groups().is_empty(), "A fresh deal is stable and playable")


func _persistence() -> void:
	for n in [1, 6, 12, 19, 121, 9000000000001]:
		var a := Board.new()
		var b := Board.new()
		a.start(n)
		var m := a.hint()
		a.play(m[0], m[1])
		var state := a.save_state()
		_check(b.restore(JSON.parse_string(JSON.stringify(state))), "JSON save restores")
		_check(state == b.save_state(), "Exact save round trip including RNG")
		if not a.won():
			m = a.hint()
			_check(a.play(m[0], m[1]) == b.play(m[0], m[1]), "Reload preserves next move and all refills")
		state.cells[0] = 67
		_check(not b.restore(state), "Reject invalid tile code")
		_check(not b.restore({"level": n}), "Reject truncated save")


func _generation() -> void:
	var b := Board.new()
	var shapes := {}
	var kinds := {}
	for n in range(1, 1001):
		b.start(n)
		var shape := ""
		var layers := 0
		for i in b.cells.size():
			shape += "." if b.cells[i] < 0 else "#"
			layers += b.sand[i]
		shapes[shape] = true
		for goal in b.goals:
			kinds[goal.kind] = true
			_check(goal.need > 0 and goal.color < b.colors, "Goal validity")
			if goal.kind == "sand":
				_check(goal.need == layers, "Sand goal matches layers")
		_check(b._groups().is_empty() and b._has_move(), "Opening is settled and playable")
	_check(shapes.size() == 20 and kinds.size() == 7, "Survey reaches all shapes and objectives")


func _survey(count: int) -> void:
	# Compare hint-following and more casual play, including legal moves
	# chosen uniformly without tactical knowledge. All styles must progress.
	var b := Board.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 82
	for random_rate in [0.0, 0.60, 1.0]:
		var total_moves := 0
		var at_par := 0
		var chains := 0
		var max_depth := 0
		for n in range(1, count + 1):
			b.start(n)
			while not b.won() and b.moves < 120:
				var m := b.hint()
				if random_rate >= rng.randf():
					var legal := []
					for i in b.cells.size():
						for j in [i, i + 1, i + b.w]:
							if b._valid(i, j):
								legal.append([i, j])
					m = legal[rng.randi_range(0, legal.size() - 1)]
				if m.is_empty():
					_check(false, "No legal move at level %d" % n)
					return
				var waves := b.play(m[0], m[1])
				if waves.is_empty():
					_check(false, "Illegal suggestion at level %d" % n)
					return
				_check(waves.back().after == b.cells and waves.back().goals == b.goals, "Snapshots finish at committed state")
				_check(b._groups().is_empty(), "Settled after every move")
				chains += int(waves.size() >= 4)
				max_depth = maxi(max_depth, waves.size())
			_check(b.won(), "Can finish level %d" % n)
			at_par += int(b.moves <= b.par)
			total_moves += b.moves
		if random_rate == 0.0:
			_check(at_par * 100 / count >= 70, "Par attainable on most levels by following hints")
		_check(total_moves >= count * 6 and total_moves <= count * 24, "Reasonable length")
		_check(chains * 100 / total_moves >= 4, "Frequent spectacular cascades")
		print("%d levels, %d%% random, %.2f moves on average, %d%% at par, %d%% chains of 4+, longest %d" % [
			count, roundi(100 * random_rate), float(total_moves) / count, at_par * 100 / count, chains * 100 / total_moves, max_depth])
