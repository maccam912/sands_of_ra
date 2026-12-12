extends SceneTree
## Drive the real scene through viewport touch events and its drawn button
## rectangles. Advance the playfield clock one phase at a time so even a
## long cascade finishes without wall-clock sleeps or a global timescale.

const Scene := preload("res://main.tscn")
const Game := preload("res://scripts/main.gd")
const Profile := preload("res://scripts/profile.gd")

var game: Game
var folder := "user://game-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0
var count := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	count += 1
	if not condition:
		if failures < 8:
			push_error(label)
		failures += 1


func _launch() -> void:
	if is_instance_valid(game):
		game.free()
	game = Scene.instantiate()
	game.profile = Profile.new(folder)
	root.add_child(game)
	await process_frame
	await process_frame


func _touch(where: Vector2, pressed: bool, index := 0, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = where
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _tap(where: Vector2) -> void:
	_touch(where, true)
	_touch(where, false)


func _cell(i: int) -> Vector2:
	return game.field.to_global(game.field.center(i))


func _swipe(a: int, b: int) -> void:
	if a == b:
		_tap(_cell(a))
		return
	_touch(_cell(a), true)
	var drag := InputEventScreenDrag.new()
	drag.position = _cell(b)
	drag.relative = _cell(b) - _cell(a)
	root.push_input(drag, true)
	_touch(_cell(b), false)


func _button(key: String) -> void:
	await process_frame
	var targets: Dictionary = game.menus.targets if game.menus.active() else game.targets
	_check(targets.has(key), "Missing button %s among %s" % [key, targets.keys()])
	if targets.has(key):
		_tap(game.to_global(targets[key].get_center()))


func _settle() -> void:
	var field := game.field
	for i in 120:
		if field.state == field.IDLE:
			break
		field._process(1.0)
	_check(field.state == field.IDLE, "Playback settled")
	_check(field.tiles == game.board.cells and field.sand == game.board.sand, "Final board matches rendered tiles")
	_check(field.goals == game.board.goals and field.shown_score == game.board.score, "Final goals and score match HUD")


func _run() -> void:
	var path := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(path):
		push_error("Refusing to reuse a test profile directory")
		quit(1)
		return
	await _launch()
	await _exercise()
	game.free()
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			_check(DirAccess.remove_absolute(path.path_join(file)) == OK, "Clean up temporary save")
		_check(DirAccess.remove_absolute(path) == OK, "Clean up temporary profile")
	if failures == 0:
		print("CHECKS PASSED — %d game integration checks" % count)
	else:
		print("%d game integration checks failed" % failures)
	quit(int(failures > 0))


func _exercise() -> void:
	_check(not game.playing and game.profile.current == 1, "Fresh profile opens on the title screen")
	await _button("guide")
	await _button("pairs")
	await _button("basics")
	await _button("powers")
	await _button("back")
	await _button("map")
	await process_frame
	_check(game.menus.targets.has("level_1") and not game.menus.targets.has("level_2"), "Only level 1 is unlocked")
	await _button("level_1")
	if not game.playing:
		_check(false, "A touch starts the opening board")
		return
	_settle()
	var field := game.field
	var initial := game.board.save_state()
	field._process(1.5)
	_check(field.hint == [31, 24], "Automatic opening hint")
	_touch(_cell(31), true)
	_touch(_cell(24), true, 1)
	_touch(_cell(24), false, 1)
	_touch(_cell(31), false, 0, true)
	_check(game.board.moves == 0 and field.selected < 0, "Canceled pointer leaves no selection")
	_swipe(0, 1)
	_check(field.state == field.REJECT, "Nonmatching swap animates back")
	_settle()
	_check(game.board.save_state() == initial and game.history.is_empty(), "Rejection costs nothing")
	await _button("hint")
	_check(field.hint == [31, 24], "Manual hint")
	_swipe(31, 24)
	_check(field.state == field.SWAP and game.board.moves == 1, "Swipe commits once")
	var first_move := game.board.save_state()
	_swipe(31, 24)
	_check(game.board.save_state() == first_move, "No gameplay input during animation")
	await _button("pause")
	_settle()
	_check(game.menus.stack == ["pause"], "Pause during a move takes effect after settling")
	_check(field.tiles[24] == 10 and field.goals[0].done == 4, "Opening creates a red row ray")
	await _button("settings")
	await _button("volume")
	await _button("volume")
	await _button("haptics")
	await _button("reduced")
	await _button("hints")
	_check(game.audio.volume == 0 and game.audio.haptics and field.reduced and not field.auto_hint, "Settings apply immediately")
	game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(game.menus.stack == ["pause"], "Android Back returns from settings to pause")
	await _button("back")
	await _button("undo")
	_check(game.board.save_state() == initial and game.profile.saved == initial, "Undo restores game and saved state")
	field._process(15.0)
	_check(field.hint.is_empty(), "Automatic hints disabled")
	await _button("hint")
	_check(field.hint == [31, 24], "Manual hints remain available")
	_tap(_cell(31))
	_check(field.selected == 31, "Tap selects a jewel")
	_tap(_cell(24))
	_settle()
	_check(game.board.save_state() == first_move, "Two taps repeat the same seeded swap")
	_tap(_cell(24))
	_check(field.state == field.SWAP and field._waves[0].fired[0][0] == 24, "Tap fires the ray without a match")
	_settle()
	await _button("pause")
	await _button("restart")
	await _button("back")
	_check(game.board.moves == 2, "Canceling restart keeps moves")
	await _button("restart")
	await _button("again")
	_settle()
	_check(game.history.is_empty() and game.board.save_state() == initial, "Confirmed restart restores original seed")

	# Relaunch in the middle of playback. The atomic snapshot already
	# contains the final position, including the random generator state.
	_swipe(31, 24)
	await _launch()
	_check(game.profile.saved == first_move and not game.save_failed, "Reloaded committed move")
	_check(game.audio.volume == 0 and game.audio.haptics and game.field.reduced and not game.field.auto_hint, "Reloaded settings")
	await _button("play")
	_settle()
	_check(game.board.save_state() == first_move, "Continue resumes the exact board")
	_check(game.highlight.get("state") == initial, "Continue retains the strongest cascade")
	await _journey()


func _journey() -> void:
	# Complete actual objectives via touch, never by mutating progress.
	for level in range(1, 5):
		if level > 1:
			await _button("next")
			_settle()
		_check(game.board.level == level and game.profile.current == level, "Advanced one level")
		if level == 2:
			var ray := game.board.cells.find_custom(func(code): return code / 10 == Game.Board.COLUMN)
			_check(ray >= 0, "Second level includes a column power")
			_swipe(ray, ray + 1)
			var first: Dictionary = game.field._waves[0]
			_check(first.fired[0][0] == ray + 1 and first.combo == "", "Swipe fires power at destination")
			_settle()
		if level == 3:
			_check(game.field.sand.has(1), "Sand is present on the opening field")
			var snapshot := game.board.save_state()
			_swipe(2, 1)
			_check(game.board.save_state() == snapshot, "Swipe into a gap is ignored")
		for i in 60:
			if game.board.won():
				break
			var m := game.board.hint()
			_swipe(m[0], m[1])
			_settle()
		_check(game.board.won() and game.menus.stack == ["win"], "Completion opens results")
		if not game.board.won():
			return
		_check(game.profile.current == level + 1 and game.profile.saved.is_empty(), "Win unlocks exactly one board")
		var record := game.profile.record(level)
		_check(record.get("moves") == game.board.moves and record.get("score") == game.board.score, "Personal best recorded")
		_check(record.get("chain") == game.board.best_chain and not game.save_failed, "Best cascade persisted")
		var victory := game.board.save_state()
		await _button("watch")
		_check(game.watching and not game.menus.active() and game.field.board != game.board, "Replay uses its own board")
		_check(game.field.board.score - game.highlight.state.score == game.highlight.points, "Recreated the exact combo")
		_settle()
		_check(game.menus.stack == ["win"] and not game.watching, "Replay returns to victory")
		await _button("watch")
		await _button("stop_replay")
		_check(game.menus.stack == ["win"] and game.board.save_state() == victory, "Can skip a replay")
		_check(game.profile.current == level + 1 and game.profile.record(level) == record, "Replays cannot duplicate rewards")

	await _button("next")
	_settle()
	var powers := game.board.hint()
	_check(game.board.level == 5 and game.board.cells[powers[0]] >= 10 and game.board.cells[powers[1]] >= 10, "Opening power pair")
	_swipe(powers[0], powers[1])
	var field := game.field
	field._process(1.0)
	_check(field.state == field.FLASH and field._wave.combo == "1+3", "Fusing a ray and a nova")
	_check(field.banner == field.COMBOS["1+3"] and field._wave.fired.size() == 6, "Named combo and six rays")
	_settle()
	var mid_level := game.board.save_state()
	var best_move := game.highlight
	_check(not game.board.won(), "Fifth board has moves left for replay test")
	if game.board.won():
		return
	await _button("pause")
	await _button("home")
	await _button("map")
	await _button("level_1")
	_settle()
	_swipe(31, 24)
	_settle()
	_check(game.profile.current == 5 and game.profile.saved == mid_level, "Playing a past level preserves ongoing board")

	await _launch()
	_check(game.profile.current == 5 and not game.profile.record(4).is_empty(), "Unlock and personal best survived relaunch")
	await _button("play")
	_settle()
	_check(game.board.save_state() == mid_level, "Resume current board after replay")
	_check(game.highlight == best_move, "Older level cannot replace the highlight")
