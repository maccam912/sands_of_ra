extends SceneTree

const Sand := preload("res://scripts/sand.gd")
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		push_error(label)


func _inside(s: Sand, cells: Array) -> bool:
	for i in s._active:
		var p := s._grains[i].p
		if p.x < 0 or p.y < 0 or p.x >= s._w or p.y >= s._h or cells[int(p.y)*s._w+int(p.x)] == -2:
			return false
	return true


func _sandfall(s: Sand) -> void:
	# A notch under 8 and a fully enclosed hole under 5.
	var cells := [-2,0,0,-2, 0,0,0,0, 0,-2,0,0, -2,0,0,0]
	s.setup(4, 4, 80.0, cells)
	var after := cells.duplicate()
	after.fill(0)
	var before := after.duplicate()
	for i in [5,8,10,13]:
		before[i] = 1
	s.blow_away(before, after, {5:6, 8:4, 10:11})
	_check(s._active > 0 and s._open[5] == 0, "Blown sand leaves a surviving jewel solid")
	for tick in 8 * Sand.HZ:
		if not _inside(s, cells):
			_check(false, "Sand escaped the playable outline at tick %d" % tick)
			break
		if s._active == 0:
			break
		s._step()
	_check(s._active == 0, "All loose sand settles on a shaped board")
	for i in [5,8,13]:
		var start := s._slot[i] * Sand.BINS
		_check(start >= 0 and s._bins.slice(start,start+Sand.BINS).count(0) < Sand.BINS, "Sand gathers on ledge %d" % i)


func _run() -> void:
	var s := Sand.new()
	root.add_child(s)
	s._rng.seed = 128
	var cells := [0,0,0, 0,0,-2, 0,0,0]
	s.setup(3, 3, 80.0, cells)
	s._launch(Vector2(1.5, 0.96), Vector2(0, 4))
	s._launch(Vector2(2.5, 0.96), Vector2(0, 4))
	for i in 6:
		s._step()
	_check(s._grains[0].v.y < 0, "A grain should bounce off the jewel")
	_check(s._grains[1].v.y < 0, "A grain should bounce off the edge above a gap")

	# Fill two bins on the left lip above the gap. A third grain must
	# roll off into the deeper neighboring column instead of stacking.
	s.setup(3, 3, 80.0, cells)
	s._erode_at = 3 * Sand.HZ
	for bin in [0,1,0]:
		s._launch(Vector2(2. + (bin + .5)*Sand.GRAIN,.99), Vector2.DOWN)
		s._step()
	_check(s._mass == 2 and s._active == 1 and s._grains[0].p.x < 2., "A pile spills over the ledge")
	for tick in 300:
		s._step()
	var shelf := s._slot[2]*Sand.BINS
	_check(s._mass == 3 and s._bins.slice(shelf,shelf+Sand.BINS).count(1) == 2, "The spilled grain settles below")
	_sandfall(s)

	s.setup(3, 3, 80.0, cells)
	s.burst([4], 1, false)
	_check(s._active > 0 and s._open[4] == 39, "A match should open a temporary channel")
	s._process(1.0 / 60)
	var after_two := s._grains[0].p
	s._process(1.0 / 240)
	_check(s._tick == 2 and s._grains[0].p == after_two, "Simulation waits for a full step")
	s._process(1.0 / 240)
	_check(s._tick == 3, "Fixed step runs at 120 Hz")
	for i in 380:
		s._step()
	_check(s._active == 0 and s._mass > 0, "Falling sand settles into dunes")
	_check(s._open[4] <= s._tick and s._open[5] == -1, "Closing a channel preserves the board outline")

	cells.resize(81)
	cells.fill(0)
	s.setup(9, 9, 72.0, cells)
	_check(s._mass == 0 and s._active == 0, "New layout removes old sand")
	var full := cells.duplicate()
	full.fill(1)
	for j in 8:
		s.burst(range(81), j+1, true)
		s.blow_away(full, cells, {})
		_check(s._active <= Sand.LIMIT and absf(s._wind) > 0, "Bounded combo gust")
		for i in 55:
			s._step()
	for i in 560:
		s._step()
	var mass := 0
	var tallest := 0
	for h in s._bins:
		mass += h
		tallest = maxi(tallest, h)
	_check(tallest > 1 and tallest <= Sand.LAYERS and mass == s._mass, "Piles retain a shallow profile")
	_check(s._active == 0, "Grains do not stick to jewels")
	for i in 6500:
		s._process(Sand.STEP)
		if not s.is_processing():
			break
	_check(s._mass == 0 and not s.is_processing(), "Idle sand erodes and stops processing")
	s.burst([0,1,2], 1, false)
	s.reduced = true
	s.burst([0,1,2], 1, true)
	s.blow_away(full, cells, {})
	_check(s._active == 0 and s._mass == 0 and not s.is_processing(), "Reduced motion disables sand")
	s.free()
	if failed == 0:
		print("CHECKS PASSED — sand contacts, ledges, spills, timing, storms, erosion and reduced motion")
	quit(int(failed != 0))
