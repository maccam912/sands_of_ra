extends SceneTree

const Profile := preload("res://scripts/profile.gd")
const Board := preload("res://scripts/board.gd")
var failures := 0


func _initialize() -> void:
	var temporary := DirAccess.create_temp("sands-profile")
	if temporary == null:
		push_error("Could not create isolated save directory")
		quit(1)
		return
	var folder := temporary.get_current_dir()
	var profile := _load(folder)
	_check(profile.current == 1 and profile.saved.is_empty(), "New voyage")
	_check(profile.volume == 0.65 and not profile.haptics and not profile.reduced and profile.hints, "Defaults")
	_check(profile.record(1).is_empty(), "No invented records")
	var board := Board.new()
	board.start(1)
	board.play(31, 24)
	_check(not profile.finish(board), "Unfinished board cannot advance")
	profile.saved = board.save_state()
	profile.volume = 0.3
	profile.hints = false
	profile.haptics = true
	profile.reduced = true
	_check(profile.flush(), "Save settings and in-progress board")
	profile = _load(folder)
	_check(profile.volume == 0.3 and profile.haptics and profile.reduced and not profile.hints, "Preferences round trip")
	var restored := Board.new()
	_check(restored.restore(profile.saved) and restored.save_state() == board.save_state(), "Exact board resume")
	var move := board.hint()
	_check(board.play(move[0], move[1]) == restored.play(move[0], move[1]), "Same refills after resume")
	var previous := FileAccess.get_file_as_bytes(folder.path_join("profile.sav"))
	_check(profile.finish(_win(1, 8, 1000, 4)), "First win saved")
	_check(profile.current == 2 and profile.saved.is_empty(), "Unlock and clear resume")
	# Simulate the OS stopping the process after the record write and before
	# the profile update, with a partial temporary file left behind.
	_put(folder, "profile.sav", previous)
	_put(folder, "profile.bak", previous)
	_put(folder, "profile.tmp", PackedByteArray([1, 2]))
	profile = _load(folder)
	_check(profile.current == 2 and profile.saved.is_empty(), "Recover interrupted win")
	board.start(2)
	profile.saved = board.save_state()
	_check(profile.finish(_win(1, 6, 800, 7)), "Replay")
	_check(profile.finish(_win(1, 10, 1500, 3)), "Second replay")
	_check(not profile.finish(_win(3, 2, 1000, 1)), "Locked levels cannot advance")
	var expected := {"moves": 6, "score": 1500, "chain": 7}
	_check(profile.record(1) == expected, "Bests are independent")
	_corrupt(folder, "profile.sav")
	_corrupt(folder, "records-0.sav")
	profile = _load(folder)
	_check(profile.current == 2 and profile.saved == board.save_state(), "Backup preserves live board across replays")
	_check(profile.record(1) == expected, "Recover corrupted record page")
	profile.saved.cells[0] = -50
	_check(profile.flush(), "Create snapshot with incompatible puzzle data")
	profile = _load(folder)
	_check(profile.saved.is_empty() and profile.current == 2 and profile.haptics, "Drop only the invalid board")
	# Block one page's temporary file to exercise retry without changing
	# permissions or exhausting real storage.
	var blocked := folder.path_join("records-1.tmp")
	_check(DirAccess.make_dir_absolute(blocked) == OK, "Set up failed write")
	profile.current = Profile.PAGE_SIZE + 1
	_check(not profile.finish(_win(profile.current, 2, 450, 3)), "Report a failed record write")
	_check(DirAccess.rename_absolute(blocked, folder.path_join("unblocked")) == OK, "Allow retry")
	_check(profile.flush(), "Retry pending record")
	profile = _load(folder)
	_check(profile.record(Profile.PAGE_SIZE + 1).get("score") == 450, "Retry persisted the record")
	var distant := 9007199254740993
	profile.current = distant
	_check(profile.finish(_win(distant, 4, 2000, 5)), "Far future win")
	profile = _load(folder)
	_check(profile.record(distant).get("moves") == 4 and profile.record(1) == expected, "Cross-page lookup")
	_check(profile.current == distant + 1, "Integer precision")
	_corrupt(folder, "profile.sav")
	_corrupt(folder, "profile.bak")
	profile = _load(folder)
	_check(profile.current == distant + 1, "Rebuild unlock from records after losing both snapshots")
	if failures == 0:
		print("Profile CHECKS PASSED")
	quit(int(failures > 0))


func _load(folder: String) -> Profile:
	var profile := Profile.new(folder)
	profile.load_data()
	return profile


func _win(level: int, moves: int, score: int, chain: int) -> Board:
	var board := Board.new()
	board.start(level)
	for goal in board.goals:
		goal.done = goal.need
	board.moves = moves
	board.score = score
	board.best_chain = chain
	return board


func _put(folder: String, name: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _corrupt(folder: String, name: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(folder.path_join(name))
	bytes[-1] ^= 1
	_put(folder, name, bytes)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
