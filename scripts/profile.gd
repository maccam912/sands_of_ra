extends RefCounted
## One small snapshot per turn. Personal bests live in separate pages that
## change only on a win. A single page stays in memory for nearby replays.

const Board := preload("res://scripts/board.gd")
const PAGE_SIZE := 128
const VERSION := 1
const LIMIT := 128 * 1024

var current := 1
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
	_pending.clear()
	var data := _read("profile")
	current = maxi(1, data.get("current", 1))
	volume = clampf(data.get("volume", 0.65), 0.0, 1.0)
	haptics = data.get("haptics", false)
	reduced = data.get("reduced", false)
	hints = data.get("hints", true)
	# A clear reaches its record page before the profile advances. Recover
	# that unlock even if the process was killed between the two writes.
	if data.is_empty() and DirAccess.dir_exists_absolute(_folder):
		# Both snapshots lost. Find the last page by name without loading
		# every previous record. Ignore unfinished temporary files.
		var last := -1
		for file in DirAccess.get_files_at(_folder):
			if file.begins_with("records-") and file.get_extension() in ["sav", "bak"]:
				last = maxi(last, file.get_basename().trim_prefix("records-").to_int())
		if last >= 0:
			var page := _read("records-%d" % last)
			if not page.is_empty():
				current = page.keys().max() + 1
	else:
		while not record(current).is_empty():
			current += 1
	saved = {}
	highlight = {}
	var state: Dictionary = data.get("saved", {})
	if state.get("level") == current:
		var board := Board.new()
		if board.restore(state) and not board.won():
			saved = state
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


func record(level: int) -> Dictionary:
	if level < 1:
		return {}
	if _pending.has(level):
		return _pending[level].duplicate()
	_select_page(level)
	return _records.get(level, {}).duplicate()


func finish(board: Board) -> bool:
	if not board.won() or board.level < 1 or board.level > current:
		return false
	var best := record(board.level)
	_pending[board.level] = {
		"moves": mini(board.moves, best.get("moves", board.moves)),
		"score": maxi(board.score, best.get("score", 0)),
		"chain": maxi(board.best_chain, best.get("chain", 0)),
	}
	if board.level == current:
		current += 1
		saved = {}
		highlight = {}
	return flush()


func flush() -> bool:
	if DirAccess.make_dir_recursive_absolute(_folder) != OK:
		return false
	# If storage fills, keep the unsaved wins for the next flush.
	for level in _pending.keys():
		_select_page(level)
		_records[level] = _pending[level]
		if not _write(_page, _records):
			return false
		_pending.erase(level)
	return _write("profile", {
		"current": current, "saved": saved if saved.get("level") == current else {},
		"highlight": highlight, "volume": volume, "haptics": haptics, "reduced": reduced, "hints": hints,
	})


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
