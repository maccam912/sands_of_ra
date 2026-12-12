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
	_stars_and_themes(folder.path_join("stars"))
	_migration(folder.path_join("legacy"))
	_limit_migration(folder.path_join("open-ended"))
	var profile := _load(folder)
	_check(profile.current == 1 and profile.saved.is_empty(), "New voyage")
	_check(profile.volume == 0.65 and not profile.haptics and not profile.reduced and profile.hints, "Defaults")
	_check(profile.record(1).is_empty(), "No invented records")
	var board := Board.new()
	# A live board from the first release keeps its original layout and RNG.
	board.start(1, 1)
	var opening := board.hint()
	board.play(opening[0], opening[1])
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
	_check(profile.total_stars == profile.stars(1), "Recover rating alongside interrupted unlock")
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


func _stars_and_themes(folder: String) -> void:
	var p := _load(folder)
	_check(p.total_stars == 0 and p.earned == 0 and p.chosen == 0, "Star defaults")
	_check(p.stars(1) == 0 and p.unlocked(0) and not p.equip(1), "No premature unlock")
	_check(not p.unlocked(-1) and not p.equip(Profile.COSTS.size()), "Out-of-range themes rejected")
	var maximum := _win(1, 1, 3500, 1).limit
	_check(not p.finish(_win(1, maximum+1, 3500, 1)), "Reject an over-budget win")
	_check(p.finish(_win(1, maximum, 3500, 1)) and p.earned == 1 and p.total_stars == 1, "Last-turn clear earns a star")
	var board := _win(1, 1, 500, 2)
	board.moves = board.par + 1
	_check(p.finish(board) and p.earned == 1 and p.stars(1) == 2, "Only credit improvement")
	_check(p.finish(board) and p.earned == 0 and p.total_stars == 2, "No duplicate rating")
	# A replay can improve a page far from the active level. Simulate
	# restarting after the totals commit but before its page could follow.
	var blocked := folder.path_join("records-0.tmp")
	_check(DirAccess.make_dir_absolute(blocked) == OK, "Block replay page")
	board.moves = board.par
	_check(not p.finish(board) and p.earned == 1, "Retain unsaved improvement")
	p = _load(folder)
	_check(p.stars(1) == 3 and p.total_stars == 3 and p.earned == 0, "Restart keeps pending stars")
	_check(DirAccess.rename_absolute(blocked, folder.path_join("unblocked")) == OK, "Restore replay page")
	_check(p.finish(board) and p.earned == 0 and p.total_stars == 3, "Retry credits no extra stars")
	_check(p.unlocked(1) and p.equip(1) and p.total_stars == 3, "Themes never consume stars")
	_check(not p.equip(2) and p.chosen == 1, "Locked theme cannot change selection")
	p = _load(folder)
	_check(p.chosen == 1 and p.finish(_win(1, maximum, 8000, 5)), "Selection survives restart")
	_check(p.stars(1) == 3 and p.earned == 0 and p.record(1).score == 8000, "Rating independent of score")
	for id in range(1, Profile.COSTS.size()):
		p.total_stars = Profile.COSTS[id] - 1
		_check(not p.unlocked(id), "Theme still locked below milestone")
		p.total_stars += 1
		_check(p.unlocked(id), "Theme unlocks at milestone")


func _migration(folder: String) -> void:
	_check(DirAccess.make_dir_recursive_absolute(folder) == OK, "Create old save")
	var p := Profile.new(folder)
	var records := {}
	for level in range(1, 4):
		var par := Board.original_par(level,1)
		records[level] = {"moves": [par, par+1, 100][level - 1], "score": 1000, "chain": 3}
	_check(p._write("profile", {"current": 5, "volume": 0.1}), "Old settings fixture")
	_check(p._write("records-0", records), "Old records fixture")
	p = _load(folder)
	_check(p.current == 5 and p.volume == 0.1, "Old save remains playable")
	_check([p.stars(1), p.stars(2), p.stars(3), p.stars(4)] == [3, 2, 1, 1], "Legacy par and missing clear")
	_check(p.total_stars == 7 and not p.unlocked(2), "Retroactive stars counted once")
	_check(p.finish(_win(2, 1, 2200, 4)) and p.earned == 1 and p.equip(2), "Replay old level to unlock theme")
	p = _load(folder)
	_check(p.chosen == 2 and p.total_stars == 8, "Persist migrated totals")
	_check(p.finish(_win(4, 1, 2100, 2)) and p.earned == 2, "Missing clear keeps its prior star")
	_corrupt(folder, "profile.sav")
	_corrupt(folder, "profile.bak")
	p = _load(folder)
	_check(p.current == 5 and p.total_stars == 10 and p.unlocked(2), "Rebuild stars from mixed records")


func _limit_migration(folder: String) -> void:
	var p := Profile.new(folder)
	var b := Board.new()
	b.start(1)
	b.play(40,31)
	b.moves = 70
	var state := b.save_state()
	state.erase("par")
	state.erase("limit")
	p.saved = state
	_check(p.flush(),"Write a pre-limit save beyond today's cap")
	p = _load(folder)
	var live := Board.new()
	_check(live.restore(p.saved) and live.moves==70 and live.cells==b.cells and live.left()>0,
		"Existing runs keep their turns and get a new allowance")
	var allowance := live.left()
	_check(p.flush() and live.restore(_load(folder).saved) and live.left()==allowance, "Grant the allowance only once")
	live.moves = live.limit
	p.saved = live.save_state()
	_check(p.flush() and _load(folder).saved.is_empty(),"Never resume a dead board")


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
