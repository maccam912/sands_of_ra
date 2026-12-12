extends SceneTree

const Board := preload("res://scripts/board.gd")
const Finale := preload("res://scripts/finale.gd")
var failed := 0
var checks := 0
var moving := 0
var recolored := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		if failed < 10:
			push_error(label)
		failed += 1


func _initialize() -> void:
	var b := Board.new()
	b.start(1)
	var fresh := b.save_state()
	_check(Finale.resolve(b).is_empty() and fresh == b.save_state(), "No bonus before victory")
	for move in [[40,31], [31,31], [41,50], [31,32]]:
		b.play(move[0], move[1])
	_check(b.won(), "Real four-move opening win")
	_verify(b)

	b = _fixture(1, 0)
	var final_turn := b.save_state()
	_check(Finale.resolve(b).is_empty() and b.save_state() == final_turn, "No spare moves or powers")
	b = _fixture(1, 0)
	# Five overlapping powers, including a prism and seeking falcon.
	for i in 5:
		b.cells[29 + i] += 10 * (1 + i)
	var waves := _verify(b)
	_check(waves.size() == 1 and waves[0].fired.size() == 5, "All powers fire with zero spare moves")
	b = _fixture(1, 72)
	waves = _verify(b)
	_check(waves.size() == 3 and waves[-1].left == 0, "Even 72 moves fit in three volleys")
	var previous := 0
	for spare in range(1, 34):
		b = _fixture(1, spare)
		_verify(b)
		_check(b.score > previous, "Another move always adds points on the same layout")
		previous = b.score
	var samples := 5000 if "--stress" in OS.get_cmdline_user_args() else 120
	for n in range(1, samples + 1):
		_verify(_fixture(n, n % 31))
	_verify(_fixture(10, 12, 1))
	_check(moving > 0 and recolored * 100 < moving * 5, "Nearly all surviving jewels retain their color")
	print("Finale tests: %d checks, %d failures, %d of %d falling survivors retinted" % [checks, failed, recolored, moving])
	if not failed:
		print("CHECKS PASSED")
	quit(int(failed > 0))


func _fixture(level: int, left: int, version := Board.VERSION) -> Board:
	var b := Board.new()
	b._prepare(level, version)
	for goal in b.goals:
		goal.done = goal.need
	b.sand.fill(0)
	b.moves = maxi(2, b.par + 2 - left)
	b.limit = b.moves + left
	b.score = 1290
	b.best_chain = 3
	return b


func _verify(b: Board) -> Array:
	var state := b.save_state()
	var clone := Board.new()
	_check(clone.restore(state), "Pre-bonus snapshot loads")
	var left := b.left()
	var stars := b.stars()
	var total := b.score
	var powers := []
	for i in b.cells.size():
		if b.cells[i] >= 10:
			powers.append(i)
	var waves := Finale.resolve(b)
	_check(waves == Finale.resolve(clone) and clone.save_state() == b.save_state(), "Deterministic snapshots and refill RNG")
	_check(waves.size() <= 3 + int(not powers.is_empty()), "Bounded bonus animation")
	_check(b.won() and b.moves == state.moves and b.best_chain == state.best_chain and b.stars() == stars, "Player results unchanged")
	_check(b.goals == state.goals and b.sand == state.sand and b.limit == state.limit and b.par == state.par, "No objective or budget changes")
	var prev: Array[int] = state.cells
	for wave in waves:
		_check(wave.bonus and wave.before == prev and wave.sand == state.sand and wave.goals == state.goals, "Consecutive wave snapshots")
		_check(wave.combo.is_empty() and wave.forge.is_empty() and wave.created.is_empty(), "No bonus matches or forged powers")
		_check(wave.sources.size() == wave.spent, "Exactly one source per spare move")
		left -= wave.spent
		_check(wave.left == left and left >= 0, "Running balance")
		var origins := []
		var expected := {}
		var events := []
		clone.cells = prev.duplicate()
		for event in wave.fired:
			origins.append(event[0])
			clone._fire(expected, events, event[0], event[1])
			if wave.spent == 0:
				_check(event[1] == prev[event[0]] / 10, "Existing power keeps its own effect")
		_check(wave.hits == expected.keys() and wave.fired == events, "Unique hits and actual power footprints")
		if not powers.is_empty():
			_check(wave.spent == 0 and origins == powers, "Powers fire first, once each")
			powers.clear()
		else:
			_check(wave.spent > 0 and origins == wave.sources, "Every bonus projectile has a blast")
			var unique := {}
			for i in origins:
				unique[i] = true
				_check(prev[i] >= 0, "No bonus launch in a hole")
			_check(unique.size() == origins.size(), "Distinct launch sites within each volley")
		total += wave.hits.size() * 20 + wave.fired.size() * 30
		_check(wave.score == total, "No double scoring or cascade multiplier")
		var landed := {}
		for f in wave.falls:
			landed[f[1]] = true
			if f[0] >= 0:
				moving += 1
				recolored += int(wave.before[f[0]] != wave.after[f[1]])
		for i in prev.size():
			if not landed.has(i):
				_check(wave.after[i] == prev[i], "Stationary gems and gaps stay put")
		clone.cells = wave.after.duplicate()
		_check(clone.cells.max() < 10 and clone._groups().is_empty() and clone._has_move(), "Stable refill without powers")
		prev = wave.after
	_check(powers.is_empty() and left == 0 and b.score == total and prev == b.cells, "Complete bonus accounting")
	_check(clone.restore(b.save_state()) and clone.save_state() == b.save_state(), "Final board round trips")
	return waves
