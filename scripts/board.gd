extends RefCounted
## Pure game state. Positions are row-major indices. A tile encodes its color
## in the units digit and optional power in the tens digit. Powers keep their
## color and work in ordinary matches as well as on taps and swipes.
##
## play() commits a whole move before returning animation snapshots. Hints
## inspect visible tiles only and never draw from the refill generator.

const Levels := preload("res://scripts/levels.gd")
const LegacyLevels := preload("res://scripts/legacy_levels.gd")
const VERSION := 2
const HOLE := -2
const EMPTY := -1
enum { NONE, ROW, COLUMN, BURST, SEEKER, SUN }
const OPENING_MOVE := [40, 31]
const LEGACY_OPENING_MOVE := [31, 24]
const MAX_WAVES := 48
const BUDGET_CACHE_SIZE := 64
const PROBE_LIMIT := 40
const SAFETY_BUDGET := Vector2i(PROBE_LIMIT, PROBE_LIMIT + 8)
const CLEAR_TARGET := 30

# Only small bounds are shared across attempts. Never cache the winning
# gestures or future tiles in the player's board.
static var _budgets := {}

var level: int
var version: int
var shape_name: String
var w: int
var h: int
var colors: int
var moves: int
var par: int
var limit: int
var difficulty: String
var score: int
var best_chain: int
var cells: Array[int] = []
var sand: Array[int] = []
var goals: Array = []

var _rng := RandomNumberGenerator.new()
var _clear_fallback := false


func start(number: int, generation := VERSION) -> void:
	_prepare(number, generation)
	_set_budget()


func _set_budget() -> void:
	var key := "%d/%d" % [version, level]
	if _budgets.has(key):
		if _budgets[key].redeal:
			_deal_again()
		if _budgets[key].clear_fallback:
			_use_clear_goal()
	else:
		if _budgets.size() >= BUDGET_CACHE_SIZE:
			_budgets.erase(_budgets.keys()[0])
		var plan := _budget()
		var redeal := plan == SAFETY_BUDGET and version == VERSION
		if redeal:
			_deal_again()
			plan = _budget()
			if plan == SAFETY_BUDGET:
				_use_clear_goal()
				plan = _clear_budget()
		_budgets[key] = {"plan": plan, "redeal": redeal, "clear_fallback": _clear_fallback}
	par = _budgets[key].plan.x
	limit = _budgets[key].plan.y


func _deal_again() -> void:
	# Only before a fresh board is shown. The next deal from the level's
	# own stream keeps its shape, sand, gifts and goals, even on retries.
	var initial := cells.duplicate()
	_deal()
	for i in cells.size():
		if initial[i] >= 10:
			cells[i] = initial[i] / 10 * 10 + cells[i] % 10


func _use_clear_goal() -> void:
	# A new board that defeated both searches keeps its second deal and
	# gifts. Replace the unsolved objectives before the first presentation.
	_clear_fallback = true
	sand.fill(0)
	goals = [{"kind": "clear", "color": -1, "need": CLEAR_TARGET, "done": 0}]


func _clear_budget() -> Vector2i:
	# Every legal move clears at least one tile and dead ends redeal, so a
	# clear-only goal must finish within CLEAR_TARGET moves. Measure the
	# exact visible-hint route to give it a suitably short three-star target.
	var proof = _trial()
	for step in CLEAR_TARGET:
		if proof._probe_move(false):
			break
	assert(proof.won())
	var target := maxi(5, proof.moves)
	return Vector2i(target, target + 4)


static func original_par(number: int, generation := 1) -> int:
	# The old records lived on unlimited boards and used their original
	# targets. Restoring a profile doesn't need to solve every past level.
	var historical = new()
	historical._prepare(number, generation)
	return historical.par


func _prepare(number: int, generation: int) -> void:
	version = generation
	_clear_fallback = false
	level = maxi(1, number)
	difficulty = Levels.difficulty_for(level)
	limit = 0
	moves = 0
	score = 0
	best_chain = 0
	_rng.seed = ("Sands of Ra %d" % level).sha256_text().left(15).hex_to_int()
	var gifts := LegacyLevels.prepare(self, _rng) if version == 1 else Levels.prepare(self, _rng)
	_deal()
	if level == 1 and version == 1:
		# The central red piece slides up to complete four. The rest of this
		# layout is authored to leave several alternatives on the first turn.
		cells.assign([
			1, 2, 3, 0, 1, 3, 2,
			3, 0, 1, 2, 3, 0, 1,
			2, 3, 2, 1, 0, 1, 3,
			1, 0, 0, 2, 0, 1, 3,
			1, 2, 1, 0, 3, 2, 0,
			0, 3, 0, 1, 2, 0, 1,
			3, 1, 2, 3, 1, 2, 3,
		])
	elif level == 1:
		# The central ruby slides up into a four across the outstretched wings.
		cells.assign([
			1, 2, -2, 0, 1, 3, -2, 2, 0,
			3, 0, -2, 2, 3, 0, -2, 1, 3,
			2, 3, 1, -2, 1, -2, 2, 0, 1,
			0, 1, 0, 0, 2, 0, 1, 3, 2,
			-2, 1, 2, 1, 0, 3, 2, 0, -2,
			-2, -2, 3, 0, 1, 2, 0, -2, -2,
			-2, -2, 1, 2, -2, 1, 3, -2, -2,
			-2, -2, -2, 3, 2, 0, -2, -2, -2,
		])
	if not gifts.is_empty():
		# Find an adjacent horizontal pair as close to the center as possible.
		var at := -1
		var distance := INF
		for i in cells.size() - 1:
			if cells[i] < 0 or cells[i + 1] < 0 or (i + 1) % w == 0:
				continue
			var d := Vector2(i % w + gifts.size() * 0.5 - w * 0.5, i / w + 0.5 - h * 0.5).length_squared()
			if d < distance:
				at = i
				distance = d
		for j in gifts.size():
			cells[at + j] += 10 * gifts[j]


func _trial() -> Variant:
	# A separate board with its own random stream. This also works from
	# the middle of an old save whose next refill differs from a new deal.
	var trial = new()
	trial.level = level
	trial.version = version
	trial.w = w
	trial.h = h
	trial.colors = colors
	trial.cells = cells.duplicate()
	trial.sand = sand.duplicate()
	trial.goals = goals.duplicate(true)
	trial.score = score
	trial.moves = moves
	trial.limit = 0x7fffffffffffffff
	trial._rng.seed = _rng.seed
	trial._rng.state = _rng.state
	return trial


func _probe_move(prefer_last: bool) -> bool:
	var m := _suggest(prefer_last)
	if m.is_empty():
		return false
	play(m[0], m[1])
	return won()


func _budget() -> Vector2i:
	var plan := Levels.targets(level, par)
	if won():
		return plan
	# Verify an actual solution by par. If the first route falls behind,
	# try taking the last equally good move instead. Race the two routes
	# from then on so a slow one can't delay the start of the level.
	var first = _trial()
	var second
	var third
	for turn in range(1, PROBE_LIMIT + 1):
		if turn == plan.x + 1:
			second = _trial()
			for step in plan.x:
				if second._probe_move(true):
					return plan
		if turn == 33:
			third = _trial()
			for step in range(1, turn):
				if third._probe_move(step % 2 == 0):
					return Vector2i(maxi(plan.x, step), maxi(plan.y, step + 2))
		if first._probe_move(false) or (second != null and second._probe_move(true)) or (third != null and third._probe_move(turn % 2 == 0)):
			var target := maxi(plan.x, turn)
			return Vector2i(target, maxi(plan.y, target + 2))
	# Existing saves cannot be redealt. Grant some room beyond the search
	# horizon if none of the three bounded strategies solved the position.
	return SAFETY_BUDGET


func left() -> int:
	return maxi(0, limit - moves)


func lost() -> bool:
	return left() == 0 and not won()


func won() -> bool:
	for goal in goals:
		if goal.done < goal.need:
			return false
	return not goals.is_empty()


static func star_count(turns: int, target: int) -> int:
	if turns <= target:
		return 3
	# Exactly ceil(1.4 * par) without rounding up a floating-point product.
	return 2 if turns <= (7 * target + 4) / 5 else 1


func two_star_limit() -> int:
	return par + (limit - par) / 2


func stars() -> int:
	if not won():
		return 0
	return 3 if moves <= par else (2 if moves <= two_star_limit() else 1)


func save_state() -> Dictionary:
	# Store the full 64-bit generator state as a string for JSON round trips.
	return {
		"version": version, "level": level, "moves": moves, "best_chain": best_chain,
		"par": par, "limit": limit, "clear_fallback": _clear_fallback,
		"score": score, "cells": cells.duplicate(), "sand": sand.duplicate(),
		"goals": goals.duplicate(true), "rng": str(_rng.state)
	}


func restore(data: Dictionary) -> bool:
	if data.get("version", 0) != 1 and data.get("version", 0) != VERSION:
		return false
	if not data.get("level") is float and not data.get("level") is int:
		return false
	if data.level < 1 or not data.get("rng") is String or not data.rng.is_valid_int():
		return false
	for key in ["score", "moves", "best_chain"]:
		if not (data.get(key) is int or data.get(key) is float) or data[key] < 0:
			return false
	for key in ["cells", "sand", "goals"]:
		if not data.get(key) is Array:
			return false
	_prepare(int(data.level), int(data.version))
	if data.get("clear_fallback", false):
		if version != VERSION or not data.has("limit"):
			return false
		_use_clear_goal()
	if data.cells.size() != cells.size() or data.sand.size() != sand.size() or data.goals.size() != goals.size():
		return false
	var remaining := 0
	for i in cells.size():
		if not (data.cells[i] is int or data.cells[i] is float) or not (data.sand[i] is int or data.sand[i] is float):
			return false
		var code := int(data.cells[i])
		var depth := int(data.sand[i])
		if cells[i] == HOLE:
			if code != HOLE or depth != 0:
				return false
		elif code < 0 or code / 10 > SUN or code % 10 >= colors or depth < 0 or depth > sand[i]:
			return false
		remaining += depth
		cells[i] = code
		sand[i] = depth
	for i in goals.size():
		var saved = data.goals[i]
		if not saved is Dictionary or not (saved.get("done") is float or saved.get("done") is int):
			return false
		for key in ["kind", "need", "color"]:
			if saved.get(key) != goals[i][key]:
				return false
		goals[i].done = int(saved.done)
		if saved.done < 0 or saved.done > goals[i].need:
			return false
		if saved.kind == "sand" and remaining != goals[i].need - goals[i].done:
			return false
	score = int(data.score)
	moves = int(data.moves)
	best_chain = int(data.best_chain)
	_rng.state = data.rng.to_int()
	if not _groups().is_empty() or not _has_move():
		return false
	if data.has("limit"):
		for key in ["limit", "par"]:
			if not (data.get(key) is int or data.get(key) is float) or data[key] < 1:
				return false
		limit = int(data.limit)
		par = int(data.par)
		return limit >= moves and limit - par >= 2
	# Unlimited-mode saves have no budget. Verify from the saved position
	# and grant a full allowance of new attempts, even well past old par.
	var plan := _budget()
	par = plan.x
	limit = moves + plan.y
	return true


func _deal() -> void:
	# At most three colors conflict with previously dealt cells (above,
	# left, square), so with four or more colors an option always exists.
	for attempt in 32:
		for i in cells.size():
			if cells[i] == HOLE:
				continue
			var x := i % w
			var blocked := 0
			if x >= 2 and cells[i - 1] >= 0 and cells[i - 1] == cells[i - 2]:
				blocked |= 1 << cells[i - 1]
			if i >= 2 * w and cells[i - w] >= 0 and cells[i - w] == cells[i - 2 * w]:
				blocked |= 1 << cells[i - w]
			if x > 0 and i >= w and cells[i - w] >= 0 and cells[i - w] == cells[i - 1] and cells[i - w] == cells[i - w - 1]:
				blocked |= 1 << cells[i - w]
			var color := _rng.randi_range(0, colors - 1)
			while blocked & (1 << color):
				color = _rng.randi_range(0, colors - 1)
			cells[i] = color
		if _has_move():
			return
	# A deterministic escape for even an exceptionally unlucky stream.
	for i in cells.size():
		if cells[i] >= 0:
			cells[i] += 10 * SEEKER
			return


func _swap(a: int, b: int) -> void:
	var first := cells[a]
	cells[a] = cells[b]
	cells[b] = first


func _valid(a: int, b: int) -> bool:
	if a < 0 or b < 0 or a >= cells.size() or b >= cells.size() or cells[a] < 0 or cells[b] < 0:
		return false
	if a == b:
		return cells[a] >= 10
	if absi(a % w - b % w) + absi(a / w - b / w) != 1:
		return false
	if cells[a] >= 10 or cells[b] >= 10:
		return true
	if cells[a] == cells[b]:
		return false
	_swap(a, b)
	var ok := _matches_at(a) or _matches_at(b)
	_swap(a, b)
	return ok


func _matches_at(i: int) -> bool:
	var k := cells[i] % 10
	var x := i % w
	var left := x > 0 and cells[i - 1] % 10 == k
	var right := x + 1 < w and cells[i + 1] % 10 == k
	var up := i >= w and cells[i - w] % 10 == k
	var down := i + w < cells.size() and cells[i + w] % 10 == k
	if (left and right) or (up and down):
		return true
	if left and x >= 2 and cells[i - 2] % 10 == k or right and x + 2 < w and cells[i + 2] % 10 == k:
		return true
	if up and i >= 2 * w and cells[i - 2 * w] % 10 == k or down and i + 2 * w < cells.size() and cells[i + 2 * w] % 10 == k:
		return true
	if left and (up and cells[i - w - 1] % 10 == k or down and cells[i + w - 1] % 10 == k):
		return true
	return right and (up and cells[i - w + 1] % 10 == k or down and cells[i + w + 1] % 10 == k)


func _has_move() -> bool:
	for i in cells.size():
		if cells[i] >= 10 or _valid(i, i + 1) or _valid(i, i + w):
			return true
	return false


func _groups() -> Array:
	var groups := []
	for i in cells.size():
		if cells[i] < 0:
			continue
		var k := cells[i] % 10
		var x := i % w
		if x + 2 < w and (x == 0 or cells[i - 1] % 10 != k):
			var end := i + 1
			while end < i + w - x and cells[end] % 10 == k:
				end += 1
			if end - i >= 3:
				_join(groups, range(i, end), ROW)
		if i + 2 * w < cells.size() and (i < w or cells[i - w] % 10 != k):
			var end := i + w
			while end < cells.size() and cells[end] % 10 == k:
				end += w
			if end - i >= 3 * w:
				_join(groups, range(i, end, w), COLUMN)
		if x + 1 < w and i + w < cells.size() and cells[i + 1] % 10 == k and cells[i + w] % 10 == k and cells[i + w + 1] % 10 == k:
			_join(groups, [i, i + 1, i + w, i + w + 1], SEEKER)
	return groups


func _join(groups: Array, members: Array, shape: int) -> void:
	# Groups are disjoint. A newly detected run can bridge several of them.
	var line := shape != SEEKER
	var longest := members.size() if line else 0
	var axes := shape if line else 0
	var square := not line
	for j in range(groups.size() - 1, -1, -1):
		var previous: Dictionary = groups[j]
		if not previous.members.any(func(idx): return idx in members):
			continue
		for idx in previous.members:
			if idx not in members:
				members.append(idx)
		axes |= previous.axes
		longest = maxi(longest, previous.longest)
		square = square or previous.square
		groups.remove_at(j)
	var power := NONE
	if longest >= 5:
		power = SUN
	elif axes == (ROW | COLUMN):
		power = BURST
	elif longest == 4:
		power = axes
	elif square:
		power = SEEKER
	groups.append({"members": members, "axes": axes, "longest": longest, "square": square, "power": power})


func hint() -> Array:
	if won() or lost():
		return []
	return _suggest(false)


func _suggest(prefer_last: bool) -> Array:
	if level == 1 and moves == 0:
		var opening := LEGACY_OPENING_MOVE if version == 1 else OPENING_MOVE
		if _valid(opening[0], opening[1]):
			return opening.duplicate()
	var best := []
	var best_value := 0
	for a in cells.size():
		if cells[a] < 0:
			continue
		for b in [a, a + 1, a + w]:
			if not _valid(a, b):
				continue
			var value := _move_value(a, b)
			if value > best_value or (prefer_last and value == best_value):
				best = [a, b]
				best_value = value
	return best


func _wanted(k: int) -> bool:
	for goal in goals:
		if goal.done < goal.need and goal.kind == "collect" and goal.color == k:
			return true
	return false


func _move_value(a: int, b: int) -> int:
	_swap(a, b)
	var value := 0
	if a != b and cells[a] >= 10 and cells[b] >= 10:
		value = 1000
	elif cells[a] >= 10 or cells[b] >= 10:
		var origin := a if cells[a] >= 10 else b
		var power := cells[origin] / 10
		var affected := {}
		var k := cells[a + b - origin] % 10 if a != b else _most_common()
		_fire(affected, [], origin, power, k)
		value = 6 + int(a == b)
		for i in affected:
			value += 1 + 2 * int(_wanted(cells[i] % 10)) + 8 * mini(sand[i], 1)
	else:
		for group in _groups():
			value += [0, 13, 13, 17, 15, 28][group.power]
			for i in group.members:
				value += 1 + 3 * int(_wanted(cells[i] % 10)) + 8 * mini(sand[i], 1)
	_swap(a, b)
	return value


func play(a: int, b: int) -> Array:
	if won() or lost() or not _valid(a, b):
		return []
	_swap(a, b)
	moves += 1
	var waves := []
	var groups := _groups()
	while not groups.is_empty() or waves.is_empty():
		var depth := waves.size() + 1
		var wave := _resolve(groups, a, b, depth)
		waves.append(wave)
		groups = _groups()
		if (groups.is_empty() and not _has_move()) or (not groups.is_empty() and depth >= MAX_WAVES):
			_deal()
			wave.shuffled = true
			wave.after = cells.duplicate()
			break
	best_chain = maxi(best_chain, waves.size())
	return waves


func _resolve(groups: Array, a: int, b: int, depth: int) -> Dictionary:
	var hits := {}
	var made := {}
	var forge := {}
	var fired := []
	var triggered := {}
	var combo := ""
	for group in groups:
		var members: Array = group.members
		for i in members:
			hits[i] = true
		if group.power != NONE:
			var at: int = members[members.size() / 2]
			if depth == 1:
				if b in members:
					at = b
				elif a in members:
					at = a
			# An earned power survives its own wave, even if a blast hits
			# the same cell. Any old power there still gets to fire.
			made[at] = cells[at] % 10 + 10 * group.power
			for i in members:
				forge[i] = at
	if depth == 1 and (cells[a] >= 10 or cells[b] >= 10):
		if a != b and cells[a] >= 10 and cells[b] >= 10:
			combo = _pair(a, b, hits, fired, triggered)
		else:
			var origin := a if cells[a] >= 10 else b
			var target := cells[a + b - origin] % 10 if a != b else -1
			_fire(hits, fired, origin, cells[origin] / 10, target)
			triggered[origin] = true
	# Breadth-first chain reaction. Dictionary keys are copied per pass so
	# the order stays deterministic even when the same tile is hit twice.
	var pending := 0
	while pending < hits.size():
		var queue := hits.keys()
		for j in range(pending, queue.size()):
			var i: int = queue[j]
			if cells[i] >= 10 and not triggered.has(i):
				_fire(hits, fired, i, cells[i] / 10)
				triggered[i] = true
		pending = queue.size()
	var before := cells.duplicate()
	var removed := _erode(hits)
	var counts := [0, 0, 0, 0, 0, 0]
	for i in hits:
		counts[cells[i] % 10] += 1
		cells[i] = made.get(i, EMPTY)
	var gained := (hits.size() * 20 + made.size() * 50 + triggered.size() * 30) * depth
	score += gained
	for goal in goals:
		var delta := 0
		match goal.kind:
			"collect": delta = counts[goal.color]
			"clear": delta = hits.size()
			"sand": delta = removed
			"make": delta = made.size()
			"fire": delta = triggered.size()
			"cascade": delta = int(depth > 1)
			"score": delta = gained
		goal.done = mini(goal.need, goal.done + delta)
	var falls := _refill()
	return {
		"before": before, "hits": hits.keys(), "created": made, "forge": forge, "fired": fired,
		"falls": falls, "after": cells.duplicate(), "sand": sand.duplicate(),
		"goals": goals.duplicate(true), "score": score, "shuffled": false, "combo": combo,
	}


func _erode(hits: Dictionary) -> int:
	var removed := 0
	for i in sand.size():
		if sand[i] == 0:
			continue
		if hits.has(i) or hits.has(i - w) or hits.has(i + w) or (i % w > 0 and hits.has(i - 1)) or (i % w + 1 < w and hits.has(i + 1)):
			sand[i] -= 1
			removed += 1
	return removed


func _refill() -> Array:
	var falls := []
	for x in w:
		var dest := (h - 1) * w + x
		for src in range(dest, -1, -w):
			if cells[src] < 0:
				continue
			while cells[dest] == HOLE:
				dest -= w
			if dest != src:
				cells[dest] = cells[src]
				cells[src] = EMPTY
				falls.append([src, dest])
			dest -= w
		var above := -w
		while dest >= 0:
			if cells[dest] != HOLE:
				cells[dest] = _rng.randi_range(0, colors - 1)
				falls.append([above, dest])
				above -= w
			dest -= w
	return falls


func _most_common() -> int:
	var counts := [0, 0, 0, 0, 0, 0]
	for tile in cells:
		if tile >= 0:
			counts[tile % 10] += 1
	return counts.find(counts.max())


func _seek(hits: Dictionary, at: int) -> int:
	# Reach for an untouched goal. Prefer sand and color targets over
	# another power, and a longer flight when everything else is equal.
	var target := at
	var best := -1
	for i in cells.size():
		if cells[i] < 0 or hits.has(i):
			continue
		var rank := 500 * sand[i] + 300 * int(_wanted(cells[i] % 10)) + 150 * int(cells[i] >= 10)
		rank += (at % w - i % w) ** 2 + (at / w - i / w) ** 2
		if rank > best:
			best = rank
			target = i
	hits[target] = true
	return target


func _blast(hits: Dictionary, at: int, radius: int, plus := false) -> void:
	for y in range(maxi(at / w - radius, 0), mini(at / w + radius + 1, h)):
		for x in range(maxi(at % w - radius, 0), mini(at % w + radius + 1, w)):
			var i := y * w + x
			if cells[i] >= 0 and (not plus or x == at % w or y == at / w):
				hits[i] = true


func _fire(hits: Dictionary, fired: Array, at: int, power: int, color := -1) -> void:
	var target := -1
	hits[at] = true
	match power:
		ROW:
			for i in range(at - at % w, at - at % w + w):
				if cells[i] >= 0:
					hits[i] = true
		COLUMN:
			for i in range(at % w, cells.size(), w):
				if cells[i] >= 0:
					hits[i] = true
		BURST:
			_blast(hits, at, 1)
		SEEKER:
			_blast(hits, at, 1, true)
			target = _seek(hits, at)
		SUN:
			if color < 0:
				color = _most_common()
			for i in cells.size():
				if cells[i] >= 0 and cells[i] % 10 == color:
					hits[i] = true
	fired.append([at, power, target])


func _pair(a: int, b: int, hits: Dictionary, fired: Array, triggered: Dictionary) -> String:
	# Resolve both swiped powers once. Only an actual swap fuses a pair.
	# Powers caught in the blast then fire individually in _resolve().
	var first := a if cells[a] / 10 <= cells[b] / 10 else b
	var second := a + b - first
	var low := cells[first] / 10
	var high := cells[second] / 10
	for i in [a, b]:
		hits[i] = true
		triggered[i] = true
	if low == SUN:
		fired.append([a, SUN, -1])
		fired.append([b, SUN, -1])
		for i in cells.size():
			if cells[i] >= 0:
				hits[i] = true
	elif high == SUN:
		# A sun reflects the partner's power across its color. Leave any
		# existing powers intact so they still join the chain.
		fired.append([second, SUN, -1])
		for i in cells.size():
			if cells[i] >= 0 and cells[i] % 10 == cells[first] % 10 and i != second:
				hits[i] = true
		for i in cells.size():
			if i == first or (cells[i] >= 0 and cells[i] < 10 and cells[i] == cells[first] % 10):
				_fire(hits, fired, i, low)
				triggered[i] = true
	elif high == SEEKER:
		_blast(hits, second, 1, true)
		if low == SEEKER:
			_blast(hits, first, 1, true)
			for j in 5:
				var origin := first if j % 2 == 0 else second
				fired.append([origin, SEEKER, _seek(hits, origin)])
		else:
			var target := _seek(hits, second)
			fired.append([second, SEEKER, target])
			_fire(hits, fired, target, low)
	elif low == BURST:
		_blast(hits, b, 2)
		fired.append([a, BURST, -1])
		fired.append([b, BURST, -1])
	else:
		# Two rays cross at the destination. A burst widens both rays.
		var radius := 1 if high == BURST else 0
		for offset in range(-radius, radius + 1):
			if b / w + offset >= 0 and b / w + offset < h:
				_lane(hits, fired, b + w * offset, ROW)
			if b % w + offset >= 0 and b % w + offset < w:
				_lane(hits, fired, b + offset, COLUMN)
	return "%d+%d" % [low, high]


func _lane(hits: Dictionary, fired: Array, at: int, power: int) -> void:
	# A wide ray may land in a gap. Anchor its visual on real floor.
	if cells[at] == HOLE:
		for i in cells.size():
			if cells[i] >= 0 and ((power == ROW and i / w == at / w) or (power == COLUMN and i % w == at % w)):
				at = i
				break
	if cells[at] != HOLE:
		_fire(hits, fired, at, power)
