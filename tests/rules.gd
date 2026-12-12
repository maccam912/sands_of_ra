extends SceneTree
## Standalone and deterministic. Use -- --balance for the larger survey.

const Board := preload("res://scripts/board.gd")
const VisiblePlayer := preload("res://tests/visible_player.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_opening_and_invalid_moves()
	_creation_shapes()
	_tap_and_swipe()
	_combinations()
	_chain_and_sand()
	_persistence()
	_legacy()
	_stars()
	_move_limits()
	_clear_fallback()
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
	_check(b.hint() == [40, 31], "Opening suggestion")
	for m in [[0, 0], [0, 1], [0, 8], [8, 9], [2, 72], [-1, 6], [1, 3]]:
		_check(b.play(m[0], m[1]).is_empty(), "Rejected illegal move %s" % [m])
	_check(before == b.save_state(), "Hints and invalid moves must leave progress and RNG alone")
	var waves := b.play(40, 31)
	_check(waves[0].created == {31: 10} and waves[0].goals[0].done == 4, "Four earns a row and collects all four")
	_check(waves[0].before[40] == before.cells[31] and before.cells[40] == waves[0].before[31], "Pre-clear snapshot follows swap")
	_check(b.moves == 1, "One move for swap plus all cascades")
	_check(b.cells[31] == 10 and b.goals[0].done == 4, "Opening ray stays available for tap")
	b.start(3)
	b.cells[3] += 10
	_check(b.play(3, 2).is_empty(), "Even a power cannot swap into a hole")


func _fixture() -> Board:
	var b := Board.new()
	b.start(1, 1)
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
			_check(wave.created.is_empty() and wave.forge.is_empty(), "A three does not make a power")
		else:
			_check(wave.created == {24: 10 * example[3]}, "Creation at destination for %s" % [example])
			_check(wave.forge.size() == wave.hits.size(), "Every matched tile animates into the power")
			for i in wave.hits:
				_check(wave.forge.get(i) == 24, "Forge destination before gravity")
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
			_check(wave.combo.is_empty() and at in wave.hits and wave.forge.is_empty(), "Single activation")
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


func _legacy() -> void:
	# The previous release used a different silhouette, deal and objective
	# stream. Undo, replay highlights and continued moves retain version 1.
	var before := Board.new()
	var resumed := Board.new()
	for n in [1, 2, 3, 7, 9, 10, 11, 23, 54, 129, 10248, 9007199254740993]:
		before.start(n, 1)
		var gesture := before.hint()
		var snapshot := before.save_state()
		_check(resumed.restore(snapshot), "Can restore a legacy highlight")
		var waves := before.play(gesture[0], gesture[1])
		_check(waves == resumed.play(gesture[0], gesture[1]), "Exact legacy highlight playback")
		if n == 1:
			_check(before.w == 7 and before.h == 7 and gesture == [31, 24], "Old opening geometry and hint")
			_check(before.score == 130 and before.cells[24] == 10 and before.par == 8, "Old opening reward")
		snapshot = before.save_state()
		_check(snapshot.version == 1 and resumed.restore(snapshot), "Legacy remains resumable after a turn")
		_check(resumed.save_state() == snapshot, "Legacy state persisted exactly")
	resumed.start(1)
	_check(resumed.version == Board.VERSION and resumed.shape_name == "Winged Scarab", "New starts use the new campaign")


func _stars() -> void:
	var b := Board.new()
	b.start(1)
	_check(b.stars() == 0, "Stars require finishing every goal")
	for n in range(1, 41):
		_check(Board.star_count(n, n) == 3, "Par earns three stars")
		_check(Board.star_count(n + 1, n) == 2, "An extra move earns two stars")
		var upper := ceili(n * 7.0 / 5.0)
		_check(Board.star_count(upper, n) == 2, "Last two-star turn counts")
		_check(Board.star_count(upper + 1, n) == 1, "Unlimited moves still earn a star")
	b.goals[0].done = b.goals[0].need
	for turns in range(1, b.limit + 1):
		b.moves = turns
		var expected := 3 if turns <= b.par else 2 if turns <= b.two_star_limit() else 1
		_check(b.stars() == expected, "Live rating uses the move budget")
	_check(not b.lost() and b.stars() == 1, "Win on the final move takes precedence")
	_check(b.hint().is_empty() and b.play(40, 31).is_empty(), "No moves after a win")


func _move_limits() -> void:
	var b := Board.new()
	var restored := Board.new()
	b.start(1)
	_check(b.moves == 0 and b.left() == b.limit, "Whole move allowance is available")
	var start := b.save_state()
	b.moves = b.limit - 1
	_check(b.play(0, 1).is_empty() and b.left() == 1, "Bad swaps do not spend moves")
	_check(not b.play(40, 31).is_empty() and b.left() == 0 and b.lost(), "Last legal move can lose")
	var loss := b.save_state()
	_check(b.play(31, 31).is_empty() and b.hint().is_empty() and b.save_state() == loss, "Lost board is locked")
	_check(restored.restore(loss) and restored.lost(), "Saving and loading cannot reset an exhausted budget")
	b.start(1)
	_check(start == b.save_state(), "Retry repeats the exact deal, drops, par and limit")
	for generation in [1, 2]:
		for n in [1, 4, 35, 4021]:
			b.start(n, generation)
			_check(b.difficulty == Board.Levels.difficulty_for(n), "Map and board difficulty agree")
			var gesture := b.hint()
			b.play(gesture[0], gesture[1])
			var old := b.save_state()
			old.erase("limit")
			old.erase("par")
			old.moves = 136
			_check(restored.restore(old), "Accept a save from unlimited play")
			_check(restored.left() >= 3 and not restored.lost(), "No loss just for upgrading")
			_check(restored.cells == b.cells and restored.sand == b.sand, "Upgrade preserves the board")
			var migrated := restored.save_state()
			_check(b.restore(migrated) and migrated == b.save_state(), "Migration budget only granted once")
	_check(Board.original_par(1, 1) == 8 and Board.original_par(1, 2) == 7, "Original par remains available")
	var impossible := _fixture()
	impossible.goals[0].need = 100000000
	var before := impossible.save_state()
	var fallback := impossible._budget()
	_check(fallback.x == Board.PROBE_LIMIT and fallback.y > fallback.x, "Bounded planning for a pathological objective")
	_check(impossible.save_state() == before, "Budget probes cannot change drops or progress")


func _clear_fallback() -> void:
	# Force both bounded searches to fail without changing any actual level
	# definition. Use a sand board with a power to check the retained gift.
	var b := Board.new()
	b._prepare(3, Board.VERSION)
	var shape := b.shape_name
	var gifts := b.cells.map(func(code): return code / 10)
	b.goals[0].need = 100000000
	Board._budgets.clear()
	b._set_budget()
	var initial := b.save_state()
	_check(initial.clear_fallback and b.goals.size() == 1 and b.goals[0].kind == "clear", "Failed deals switch to a clear goal")
	_check(b.goals[0].need == 30 and b.sand.count(0) == b.sand.size(), "No stale sand remains")
	_check(b.shape_name == shape and b.cells.map(func(code): return code / 10) == gifts, "Fallback retains shape and power positions")
	b.start(3)
	_check(b.save_state() == initial, "Cached fallback retry has identical cells, goal and drops")
	Board._budgets.clear()
	var restored := Board.new()
	_check(restored.restore(initial), "Fallback highlight loads without a cache")
	for step in b.par:
		var m := b.hint()
		_check(b.play(m[0], m[1]) == restored.play(m[0], m[1]), "Fallback replay preserves drops")
		var state := b.save_state()
		_check(restored.restore(state) and restored.save_state() == state, "Fallback save round trip")
		if b.won():
			break
	_check(b.won() and b.stars() == 3, "The verified hint route earns all three stars")
	b.start(3)
	_check(not b.save_state().clear_fallback and b.goals[0].kind == "sand", "Regular starts use the original objective")


func _check_shape(b: Board) -> void:
	var name := b.shape_name
	var rows: Array = Board.Levels.SHAPES[name]
	_check(b.w <= 9 and b.h <= 10 and b.cells.has(Board.HOLE), "Distinct silhouette fits portrait")
	for y in b.h:
		_check(rows[y].length() == b.w, "Consistent row width in " + name)
		for x in b.w:
			_check((b.cells[y * b.w + x] == Board.HOLE) == (rows[y][x] == "."), "Mask matches " + name)
	# Color every tile alike. Every square must belong to a line or square
	# match, including the narrowest point of each glyph.
	var playable := 0
	for i in b.cells.size():
		if b.cells[i] != Board.HOLE:
			b.cells[i] = 0
			playable += 1
	var covered := 0
	for group in b._groups():
		covered += group.members.size()
	_check(covered == playable, "No unmatchable tiles on " + name)


func _generation() -> void:
	var b := Board.new()
	var shapes := {}
	var kinds := {}
	for n in range(1, 1001):
		b._prepare(n, Board.VERSION)
		var shape := ""
		var layers := 0
		for i in b.cells.size():
			shape += "." if b.cells[i] < 0 else "#"
			layers += b.sand[i]
		if shapes.has(shape):
			_check(n - shapes[shape] >= 25, "No recent shape repeated")
		shapes[shape] = n
		for goal in b.goals:
			kinds[goal.kind] = true
			_check(goal.need > 0 and goal.color < b.colors, "Goal validity")
			if goal.kind == "sand":
				_check(goal.need == layers, "Sand goal matches layers")
		_check(b._groups().is_empty() and b._has_move(), "Opening is settled and playable")
		if n <= Board.Levels.SHAPES.size():
			_check_shape(b)
	_check(shapes.size() == Board.Levels.SHAPES.size() and kinds.size() == 7, "All shapes and objectives appear")


func _random_move(b: Board, rng: RandomNumberGenerator) -> Array:
	var legal := []
	for i in b.cells.size():
		for j in [i, i + 1, i + b.w]:
			if b._valid(i, j):
				legal.append([i, j])
	return legal[rng.randi_range(0, legal.size() - 1)]


func _attempt(b: Board, strategy: String, n: int, seed_id: int) -> Dictionary:
	var player := VisiblePlayer.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 101 * n + 60 + 4957 * seed_id
	player.rng.seed = 167 * n + 7549 * seed_id
	var chains := 0
	var first_power := 0
	while not b.won() and not b.lost():
		var m := []
		if strategy == "Visible":
			m = player.choose(b)
		elif strategy == "Random" or (strategy == "Mixed" and rng.randf() < 0.60):
			m = _random_move(b, rng)
		elif strategy == "Alternate":
			m = b._suggest(true)
		elif strategy == "Alternating":
			m = b._suggest(b.moves % 2 == 1)
		else:
			m = b.hint()
		if m.is_empty():
			_check(false, "No legal move at level %d" % n)
			break
		var waves := b.play(m[0], m[1])
		if waves.is_empty():
			_check(false, "Illegal move at level %d" % n)
			break
		if first_power == 0 and waves.any(func(wave): return not wave.created.is_empty()):
			first_power = b.moves
		_check(waves.back().after == b.cells and waves.back().goals == b.goals, "Snapshots finish at committed state")
		_check(b._groups().is_empty(), "Settled after every move")
		chains += int(waves.size() >= 4)
	_check(b.moves <= b.limit and (b.lost() != b.won()), "Exactly one terminal result")
	if strategy == "Visible" and n == 1:
		_check(first_power == 1, "Opening power easy to spot without hints")
	return {"chains": chains, "moves": b.moves, "stars": b.stars(), "left": b.left(), "depth": b.best_chain}


func _new_stats() -> Dictionary:
	return {"count": 0, "moves": 0, "wins": 0, "chains": 0, "depth": 0, "lengths": [], "left": 0, "stars": [0, 0, 0, 0]}


func _add(stats: Dictionary, result: Dictionary) -> void:
	stats.count += 1
	stats.moves += result.moves
	stats.wins += int(result.stars > 0)
	stats.stars[result.stars] += 1
	stats.chains += result.chains
	stats.depth = maxi(stats.depth, result.depth)
	stats.lengths.append(result.moves)
	stats.left += result.left


func _report(label: String, stats: Dictionary) -> void:
	var lengths: Array = stats.lengths
	lengths.sort()
	var attempts: int = stats.count
	print("%s  %d/%d wins (%.1f%%), 3/2/1 stars %d/%d/%d, avg %.1f moves, P90 %d, max %d, avg %.1f spare, %.1f%% chains of 4+, longest %d" % [
		label, stats.wins, attempts, 100.0 * stats.wins / attempts, stats.stars[3], stats.stars[2], stats.stars[1],
		float(stats.moves) / attempts, lengths[attempts * 9 / 10], lengths.back(), float(stats.left) / maxi(1, stats.wins),
		100.0 * stats.chains / stats.moves, stats.depth])


func _survey(count: int) -> void:
	var b := Board.new()
	var results := {}
	var times := []
	var cached := []
	var labels := ["Gentle", "Steady", "Tricky"]
	var strategies := ["Visible", "Hints", "Mixed", "Random"]
	var repetitions := 4 if count > 120 else 1
	for style in strategies:
		results[style] = {"All": _new_stats(), "1–30": _new_stats(), "31–90": _new_stats(), "91+": _new_stats()}
		for name in labels:
			results[style][name] = _new_stats()
			results[style][name + " 91+"] = _new_stats()
	Board._budgets.clear()
	for n in range(1, count + 1):
		var t := Time.get_ticks_usec()
		b.start(n)
		times.append(Time.get_ticks_usec() - t)
		var first := b.save_state()
		_check(b.par > 0 and b.par < b.two_star_limit() and b.two_star_limit() < b.limit, "Every rating has a turn range")
		var verified := false
		var group := "1–30" if n < 31 else "31–90" if n < 91 else "91+"
		for style in strategies:
			for i in (repetitions if style == "Mixed" else 1):
				t = Time.get_ticks_usec()
				b.start(n)
				cached.append(Time.get_ticks_usec() - t)
				_check(first == b.save_state(), "Identical new board and move budget")
				var result := _attempt(b, style, n, i)
				for band in ["All", group, b.difficulty]:
					_add(results[style][band], result)
				if n >= 91:
					_add(results[style][b.difficulty + " 91+"], result)
				if style == "Hints":
					verified = result.stars == 3
		if not verified:
			b.start(n)
			verified = _attempt(b, "Alternate", n, 0).stars == 3
		if not verified:
			b.start(n)
			verified = _attempt(b, "Alternating", n, 0).stars == 3
		_check(verified, "At least one verified route to 3 stars for level %d" % n)
		_check(Board._budgets.size() <= Board.BUDGET_CACHE_SIZE, "Move budget cache is bounded")
		if count > 120 and (n <= 10 or b.limit > 35):
			print("L%d %s %s par %d / two %d / limit %d" % [n, b.shape_name, b.difficulty, b.par, b.two_star_limit(), b.limit])
	times.sort()
	cached.sort()
	print("Cold deal incl. validation P50/P95/max %d/%d/%d us. Cached P95 %d us" % [
		times[count / 2], times[count * 95 / 100], times.back(), cached[cached.size() * 95 / 100]])
	for style in strategies:
		var by_band: Dictionary = results[style]
		_report(style, by_band.All)
		for band in ["1–30", "31–90", "91+", "Gentle", "Steady", "Tricky"]:
			_report("  " + band, by_band[band])
		if count > 120:
			for label in labels:
				_report("  " + label + " 91+", by_band[label + " 91+"])
		_check(by_band.All.chains * 100 / by_band.All.moves >= 4, "Frequent spectacular cascades")
	var mixed: Dictionary = results.Mixed
	_check(mixed["1–30"].wins >= 0.8 * mixed["1–30"].count, "Casual opening is forgiving")
	_check(mixed["91+"].wins >= 0.5 * mixed["91+"].count, "Later boards allow casual wins")
	_check(mixed["91+"].wins < 0.8 * mixed["91+"].count, "Later boards retain challenge")
	for i in 2:
		var easy: Dictionary = mixed[labels[i]]
		var hard: Dictionary = mixed[labels[i + 1]]
		_check(easy.wins * hard.count > hard.wins * easy.count, "Difficulty predicts win rates")
