extends RefCounted
## One small snapshot per turn. Personal bests live in separate pages that
## change only on a win. A single page stays in memory for nearby replays.

const Board := preload("res://scripts/board.gd")
const PAGE_SIZE := 128
const VERSION := 1
const LIMIT := 128 * 1024
const COSTS := [0, 3, 8, 16, 28, 45, 70]

var current := 1
var total_stars := 0
var earned := 0
var chosen := 0
var saved := {}
var highlight := {}
var volume := 0.65
var haptics := false
var reduced := false
var hints := true

var _folder: String
var _page := ""
var _records := {}
var _pending := {}


func _init(folder := "user://voyage") -> void:
	_folder = ProjectSettings.globalize_path(folder)


func load_data() -> void:
	_page = ""
	_records = {}
	var data := _read("profile")
	current = maxi(1, data.get("current", 1))
	volume = clampf(data.get("volume", 0.65), 0.0, 1.0)
	haptics = data.get("haptics", false)
	reduced = data.get("reduced", false)
	hints = data.get("hints", true)
	earned = 0
	_pending = data.get("pending", {})
	for level in _pending.keys():
		_select_page(level)
		if _records.get(level) == _pending[level]:
			_pending.erase(level)
	if not data.has("total_stars"):
		_rebuild_stars()
	else:
		total_stars = data.total_stars
		# Recover a record ahead of the profile, including an interrupted
		# clear from an older app that saved its record page first.
		while not _best(current).is_empty():
			total_stars += stars(current)
			current += 1
	chosen = data.get("chosen", 0)
	if not unlocked(chosen):
		chosen = 0
	saved = {}
	highlight = {}
	var state: Dictionary = data.get("saved", {})
	if state.get("level") == current:
		var board := Board.new()
		if board.restore(state) and not board.won() and not board.lost():
			saved = board.save_state()
			var move: Dictionary = data.get("highlight", {})
			var replay := Board.new()
			if move.get("a") is int and move.get("b") is int and replay.restore(move.get("state", {})) and replay.level == current:
				var waves := replay.play(move.a,move.b)
				var points: int = replay.score - move.state.score
				if waves.size() == board.best_chain and not waves.is_empty() and replay.moves <= board.moves:
					highlight = {"state":move.state, "a":move.a, "b":move.b, "points":points,
						"depth":waves.size(), "rank":waves.size()*1000000+points}


func _select_page(level: int) -> void:
	var page := "records-%d" % ((level - 1) / PAGE_SIZE)
	if page != _page:
		_page = page
		_records = _read(page)


func _best(level: int) -> Dictionary:
	if level < 1:
		return {}
	if _pending.has(level):
		return _pending[level]
	_select_page(level)
	return _records.get(level, {})


func record(level: int) -> Dictionary:
	var best := _best(level).duplicate()
	best.erase("stars")
	return best


func _rating(level: int, best: Dictionary) -> int:
	if not best.has("stars"):
		# Old records predate ratings. Evaluate moves against their original
		# par and cache the result so drawing a page never regenerates boards.
		best.stars = Board.star_count(best.moves, Board.original_par(level,1))
	return best.stars


func _rebuild_stars() -> void:
	# Only scan history on migration or loss of both snapshot copies. Every
	# unlocked predecessor still merits one star if a page is missing.
	total_stars = 0
	if DirAccess.dir_exists_absolute(_folder):
		var seen := {}
		for file in DirAccess.get_files_at(_folder):
			if not file.begins_with("records-") or file.get_extension() not in ["sav", "bak"]:
				continue
			var name := file.get_basename()
			if seen.has(name):
				continue
			seen[name] = true
			var page := _read(name)
			for level in page:
				current = maxi(current, level + 1)
				total_stars += _rating(level, page[level]) - 1
	total_stars += current - 1


func stars(level: int) -> int:
	var best := _best(level)
	if best.is_empty():
		return int(level >= 1 and level < current)
	return _rating(level, best)


func unlocked(id: int) -> bool:
	return id >= 0 and id < COSTS.size() and total_stars >= COSTS[id]


func equip(id: int) -> bool:
	if not unlocked(id):
		return false
	chosen = id
	return flush()


func finish(board: Board) -> bool:
	earned = 0
	if not board.won() or board.moves>board.limit or board.level < 1 or board.level > current:
		return false
	var best := _best(board.level)
	var previous := stars(board.level)
	earned = maxi(0, board.stars() - previous)
	total_stars += earned
	_pending[board.level] = {
		"moves": mini(board.moves, best.get("moves", board.moves)),
		"score": maxi(board.score, best.get("score", 0)),
		"chain": maxi(board.best_chain, best.get("chain", 0)),
		"stars": previous + earned,
	}
	if board.level == current:
		current += 1
		saved = {}
		highlight = {}
	return flush()


func flush() -> bool:
	if DirAccess.make_dir_recursive_absolute(_folder) != OK:
		return false
	# Commit new totals and pending personal bests together. If interrupted
	# before writing a page, the next load sees the same rating and won't
	# credit it again. A later flush retries the outstanding page writes.
	if not _write("profile", {
		"current": current, "saved": saved if saved.get("level") == current else {},
		"total_stars": total_stars, "chosen": chosen, "pending": _pending,
		"highlight": highlight, "volume": volume, "haptics": haptics, "reduced": reduced, "hints": hints,
	}):
		return false
	for level in _pending.keys():
		_select_page(level)
		_records[level] = _pending[level]
		if not _write(_page, _records):
			return false
		_pending.erase(level)
	return true


func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish()


func _write(slot: String, data: Dictionary) -> bool:
	var path := _folder.path_join(slot)
	var temp := path + ".tmp"
	# Godot variants preserve full-width integers, typed arrays and numeric
	# dictionary keys. No objects are encoded or instantiated.
	var bytes := var_to_bytes([VERSION, data])
	if bytes.size() > LIMIT:
		return false
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return false
	var ok := file.store_buffer(_digest(bytes)) and file.store_buffer(bytes)
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(temp, path + ".sav") != OK:
		return false
	# Mirror only after the primary is committed. If interrupted during this
	# copy the primary still contains the complete, newest snapshot.
	DirAccess.copy_absolute(path + ".sav", path + ".bak")
	return true


func _read(slot: String) -> Dictionary:
	for extension in [".sav", ".bak"]:
		var path := _folder.path_join(slot) + str(extension)
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if not file:
			continue
		var size := file.get_length() - 32
		if size <= 0 or size > LIMIT:
			continue
		var digest := file.get_buffer(32)
		var bytes := file.get_buffer(size)
		if bytes.size() != size or digest != _digest(bytes):
			continue
		var result = bytes_to_var(bytes)
		if result is Array and result.size() == 2 and result[0] == VERSION and result[1] is Dictionary:
			return result[1]
	return {}
