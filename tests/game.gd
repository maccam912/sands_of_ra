extends SceneTree
## Drive the real scene through viewport touch events and its drawn button
## rectangles. Advance the playfield clock one phase at a time so even a
## long cascade finishes quickly. Screen and menu transitions use real frames.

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
	await _transitions()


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


func _transitions() -> void:
	# The overlay stack and destination screen change midway through their
	# transitions. Give the destination a complete frame to draw its targets.
	for frame in 600:
		var ready := not game.passage.active and not game.menus.busy
		await process_frame
		if ready and not game.passage.active and not game.menus.busy:
			return
	_check(false, "Screen transition did not finish")


func _button(key: String) -> void:
	await _transitions()
	var targets: Dictionary = game.menus.targets if game.menus.active() else game.targets
	_check(targets.has(key), "Missing button %s among %s" % [key, targets.keys()])
	if targets.has(key):
		_tap(game.to_global(targets[key].get_center()))
		await _transitions()


func _settle() -> void:
	var field := game.field
	for i in 8 + 4 * field._waves.size():
		if field.state == field.IDLE:
			break
		field._process(1.0)
	await _transitions()
	_check(field.state == field.IDLE, "Playback settled")
	_check(field.tiles == game.board.cells and field.sand == game.board.sand, "Final board matches rendered tiles")
	_check(field.goals == game.board.goals and field.shown_score == game.board.score, "Final goals and score match HUD")


func _run() -> void:
	Engine.time_scale = 3.0
	await _scenario(_exercise)
	folder += "-limits"
	await _scenario(_limits)
	folder += "-sand"
	await _scenario(_sand_pulse)
	# In fixed-frame mode the whole run can finish before the audio thread
	# releases its queued players. Let the mixer catch up after teardown.
	if "--fixed-fps" in OS.get_cmdline_args():
		for i in 4:
			OS.delay_msec(1 + ceili(AudioServer.get_time_to_next_mix() * 1000))
			await process_frame
	if failures == 0:
		print("CHECKS PASSED — %d game integration checks" % count)
	else:
		print("%d game integration checks failed" % failures)
	quit(int(failures > 0))


func _scenario(exercise: Callable) -> void:
	var path := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(path):
		_check(false, "Refusing to reuse a test profile directory")
		return
	await _launch()
	await exercise.call()
	game.free()
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			_check(DirAccess.remove_absolute(path.path_join(file)) == OK, "Clean up temporary save")
		_check(DirAccess.remove_absolute(path) == OK, "Clean up temporary profile")


func _sand_pulse() -> void:
	game.profile.current = 3
	game.profile.volume = 0
	game.apply_settings()
	game.start(3, true)
	await _settle()
	var field := game.field
	# The match at 22–24 touches sand above and left of 22. The jewel
	# above will fall into the gap, while the one on the left stays put.
	var side_gem: int = field.tiles[21]
	_swipe(14, 23)
	field._process(1.0)
	_check(field.state == field.FLASH and field._sand_sources == {13: 22, 21: 22}, "Both sand pulses originate at the touching jewel")
	field._process(0.1)
	_check(field.sand[13] == 1 and field.sand[21] == 1, "Sand remains visible while the pulse travels")
	var dust := field.grains._active
	field._process(1.0)
	_check(field.state == field.FALL and field.grains._active > dust, "Sand breaks into loose grains when the layer clears")
	_check(field.grains._open[21] == 0, "The surviving jewel still deflects the sand")
	await _settle()
	_check(field.sand[13] == 0 and field.sand[21] == 0 and field.tiles[21] == side_gem, "Adjacent sand clears without popping its jewel")
	await _button("undo")
	_check(field._sand_sources.is_empty() and field.sand[21] == 1, "Undo restores sand without a stale pulse")
	_check(field.grains._active == 0 and field.grains._mass == 0, "Undo clears airborne and settled sand")

	_swipe(41, 50)
	field._process(1.0)
	_check(field.state == field.FLASH and 42 in field._wave.hits and field._sand_sources.is_empty(), "No pulse for direct hits")
	dust = field.grains._active
	field._process(1.0)
	_check(field.grains._active > dust, "Direct hits also release sand")
	await _settle()
	_check(field.sand[42] == 0, "Direct hits still clear sand")
	await _button("undo")

	game.profile.reduced = true
	game.apply_settings()
	_swipe(14, 23)
	field._process(1.0)
	_check(field.state == field.FLASH and field._sand_sources.is_empty(), "Reduced motion skips traveling pulses")
	await _settle()
	_check(field.sand[13] == 0 and field.sand[21] == 0, "Reduced motion clears the same adjacent sand")
	_check(field.grains._active == 0 and field.grains._mass == 0, "Reduced motion skips the sandfall")
	await _sun_falcon()


func _sun_falcon() -> void:
	game.profile.reduced = false
	game.profile.current = 67
	game.apply_settings()
	game.start(67, true)
	await _settle()
	var field := game.field
	var grains := field.grains
	grains._rng.seed = 128
	_swipe(51, 52)
	var saved := game.board.save_state()
	for frame in 96:
		field._process(1. / 60.)
		grains._process(1. / 60.)
	_check(field.state == field.IDLE and grains._stream != null, "A trickle continues after the board unlocks")
	_check(game.board.save_state() == saved, "The trickle leaves goals, moves and refills alone")
	# Play through the trickle. A jewel drops four rows onto the loaded shelf.
	_swipe(32, 33)
	_check(field.state == field.SWAP, "Falling sand never blocks the next swipe")
	var kicked := false
	for frame in 60:
		var mass := grains._mass
		field._process(1. / 60.)
		if field.state == field.FALL and field._landed and grains._mass < mass:
			kicked = true
		grains._process(1. / 60.)
	_check(kicked, "The landing displaces sand on contact")
	await _settle()
	await _button("undo")
	_check(game.board.save_state() == saved and not grains._stream and grains._puffs.is_empty(),
		"Undo restores the puzzle and clears residual dust")


func _limits() -> void:
	# Start the opening puzzle with a single turn left. Use a real saveable
	# move count so undo has to restore the same remaining budget.
	# The sped-up loop can queue a whole finale before the first audio mix.
	# Exercise sound in the journey and leave this disposable profile quiet.
	game.profile.volume = 0.0
	game.apply_settings()
	await _button("play")
	await _settle()
	var initial := game.board.save_state()
	var limit := game.board.limit
	_check(limit > 1 and game.board.left() == limit, "A new board starts with its full move budget")
	game.board.moves = limit - 1
	var one_left := game.board.save_state()
	_swipe(0, 1)
	await _settle()
	_check(game.board.left() == 1 and not game.board.lost(), "An invalid swap never spends the last move")
	_swipe(40, 31)
	await _settle()
	_check(game.board.left() == 0 and game.board.lost() and game.menus.stack == ["loss"], "Missing a goal opens loss")
	_check(game.profile.current == 1 and game.profile.record(1).is_empty(), "Loss does not unlock or record a clear")
	_check(game.profile.total_stars == 0 and game.bonus_score == 0, "Loss awards no stars or bonus")
	await _button("undo")
	await _settle()
	_check(not game.menus.active() and not game.board.lost() and game.board.left() == 1, "Free undo restores the turn")
	_check(game.board.save_state() == one_left and game.profile.saved == one_left, "Undo restores the exact board and save")
	_swipe(40, 31)
	await _settle()
	await _button("again")
	await _settle()
	_check(game.board.save_state() == initial and game.board.left() == limit, "Free retry restores the seed and budget")
	_check(game.history.is_empty() and game.highlight.is_empty(), "Retry clears previous attempt history")

	game.board.moves = limit - 1
	_swipe(40, 31)
	await _settle()
	await _button("home")
	_check(not game.playing and not game.menus.active(), "Loss can return to title")
	await _button("play")
	await _settle()
	_check(game.board.save_state() == initial, "Title screen offers a playable new attempt")

	game.board.moves = limit - 1
	_swipe(40, 31)
	await _settle()
	await _launch()
	_check(game.profile.current == 1 and game.profile.total_stars == 0, "Lost attempts stay unrewarded across relaunch")
	await _button("play")
	await _settle()
	_check(game.board.save_state() == initial, "Returning after loss starts fresh")

	# Follow an actual winning route, with exactly enough turns left for it.
	var preview := Game.Board.new()
	preview.start(1)
	var route := []
	while not preview.won() and not preview.lost() and route.size() < limit:
		var move := preview.hint()
		route.append(move)
		preview.play(move[0], move[1])
	_check(preview.won(), "Opening route fits within the move limit")
	game.board.moves = limit - route.size()
	for move in route:
		_swipe(move[0], move[1])
		if game.board.won():
			await _finale(false)
		await _settle()
	_check(game.board.left() == 0 and game.board.won() and not game.board.lost(), "A last-turn win takes precedence")
	_check(game.menus.stack == ["win"] and game.profile.current == 2, "Last-turn win unlocks the next board")
	_check(game.profile.total_stars == 1 and game.profile.stars(1) == 1, "A last-turn win still earns its star")
	_check(game.board.score - game.bonus_score == preview.score, "The final move scores in full")
	var unused := preview.cells.filter(func(code): return code >= 10)
	_check(game.bonus_powers == unused.size(), "Only leftover powers can fire when no moves remain")


func _is_bonus(wave: Dictionary) -> bool:
	return wave.get("bonus", false)


func _finale(skip: bool) -> void:
	var field := game.field
	var remaining := game.board.left()
	var base := 0
	var bonus := false
	for wave in field._waves:
		if not _is_bonus(wave):
			_check(not bonus, "All player cascades finish before the finale")
			base = wave.score
			continue
		bonus = true
		remaining -= wave.spent
		_check(wave.spent == wave.sources.size(), "One bonus source per converted move")
		_check(remaining >= 0 and wave.left == remaining, "Finale counter follows the budget")
	_check(remaining == 0 and game.board.score - base == game.bonus_score, "All moves convert and extra points reconcile")
	_check(game.profile.record(game.board.level).get("score") == game.board.score, "Final score commits before playback")
	if not skip:
		return
	var result := game.board.save_state()
	var points := game.bonus_score
	_check(points > 0 and not field.bonus_active(), "The gesture plays before a skippable bonus")
	for i in 4 * field._waves.size() + 8:
		if field.bonus_active() or field.state == field.IDLE:
			break
		field._process(1.0)
	_check(field.bonus_active() and field.shown_score == base, "Bonus starts at the player's score")
	await _button("skip")
	_check(not field.bonus_active() and game.menus.stack == ["win"], "Skipping goes straight to results")
	_check(game.board.save_state() == result and game.bonus_score == points, "Skip keeps all points and final tiles")


func _exercise() -> void:
	_check(not game.playing and game.profile.current == 1, "Fresh profile opens on the title screen")
	await _button("themes")
	_check(game.menus.stack == ["themes"], "Title opens the theme gallery")
	await _button("later")
	_check(not game.menus.targets.has("equip") and game.profile.chosen == 0, "Previewing a locked theme cannot equip it")
	await _button("prev")
	await _button("back")
	_check(not game.menus.active() and not game.playing, "Closing the gallery returns to the title")
	await _button("guide")
	await _button("pairs")
	await _button("basics")
	await _button("powers")
	await _button("back")
	await _button("map")
	_check(game.menus.targets.has("level_1") and not game.menus.targets.has("level_2"), "Only level 1 is unlocked")
	await _button("level_1")
	if not game.playing:
		_check(false, "A touch starts the opening board")
		return
	await _settle()
	var field := game.field
	var initial := game.board.save_state()
	field._process(1.5)
	_check(field.hint == [40, 31], "Automatic opening hint")
	_touch(_cell(40), true)
	_touch(_cell(31), true, 1)
	_touch(_cell(31), false, 1)
	_touch(_cell(40), false, 0, true)
	_check(game.board.moves == 0 and field.selected < 0, "Canceled pointer leaves no selection")
	_swipe(0, 1)
	_check(field.state == field.REJECT, "Nonmatching swap animates back")
	await _settle()
	_check(game.board.save_state() == initial and game.history.is_empty(), "Rejection costs nothing")
	await _button("hint")
	_check(field.hint == [40, 31], "Manual hint")
	_swipe(40, 31)
	_check(field.state == field.SWAP and game.board.moves == 1, "Swipe commits once")
	var first_move := game.board.save_state()
	_swipe(40, 31)
	_check(game.board.save_state() == first_move, "No gameplay input during animation")
	await _button("pause")
	await _settle()
	_check(game.menus.stack == ["pause"], "Pause during a move takes effect after settling")
	_check(field.tiles[31] == 10 and field.goals[0].done == 4, "Opening creates a red row ray")
	await _button("themes")
	await _button("back")
	_check(game.menus.stack == ["pause"] and game.board.save_state() == first_move, "Gallery leaves paused game intact")
	await _button("settings")
	await _button("volume")
	await _button("volume")
	await _button("haptics")
	await _button("reduced")
	_check(game.sky.reduced and field.reduced and field.grains.reduced, "Reduced motion applies immediately")
	await _button("hints")
	_check(game.audio.volume == 0 and game.audio.haptics and field.reduced and not field.auto_hint, "Settings apply immediately")
	game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _transitions()
	_check(game.menus.stack == ["pause"], "Android Back returns from settings to pause")
	await _button("back")
	await _button("undo")
	_check(game.board.save_state() == initial and game.profile.saved == initial, "Undo restores game and saved state")
	field._process(15.0)
	_check(field.hint.is_empty(), "Automatic hints disabled")
	await _button("hint")
	_check(field.hint == [40, 31], "Manual hints remain available")
	_tap(_cell(40))
	_check(field.selected == 40, "Tap selects a jewel")
	_tap(_cell(31))
	await _settle()
	_check(game.board.save_state() == first_move, "Two taps repeat the same seeded swap")
	_tap(_cell(31))
	_check(field.state == field.SWAP and field._waves[0].fired[0][0] == 31, "Tap fires the ray without a match")
	await _settle()
	await _button("pause")
	await _button("restart")
	await _button("back")
	_check(game.board.moves == 2, "Canceling restart keeps moves")
	await _button("restart")
	await _button("again")
	await _settle()
	_check(game.history.is_empty() and game.board.save_state() == initial, "Confirmed restart restores original seed")

	# Relaunch in the middle of playback. The atomic snapshot already
	# contains the final position, including the random generator state.
	_swipe(40, 31)
	await _launch()
	_check(game.profile.saved == first_move and not game.save_failed, "Reloaded committed move")
	_check(game.audio.volume == 0 and game.audio.haptics and game.field.reduced and not game.field.auto_hint, "Reloaded settings")
	await _button("play")
	await _settle()
	_check(game.board.save_state() == first_move, "Continue resumes the exact board")
	_check(game.highlight.get("state") == initial, "Continue retains the strongest cascade")
	await _journey()


func _journey() -> void:
	# Complete actual objectives via touch, never by mutating progress.
	var stars := 0
	for level in range(1, 5):
		if level == 2:
			var completed := game.profile.record(1)
			await _launch()
			_check(game.profile.record(1) == completed and game.profile.current == 2, "Skipped finale survives relaunch")
			_check(game.profile.total_stars == stars, "Relaunch keeps the earned stars")
			await _button("play")
			await _settle()
		elif level > 2:
			await _button("next")
			await _settle()
		_check(game.board.level == level and game.profile.current == level, "Advanced one level")
		if level == 2:
			var ray := game.board.cells.find_custom(func(code): return code / 10 == Game.Board.COLUMN)
			_check(ray >= 0, "Second level includes a column power")
			_swipe(ray, ray + 1)
			var first: Dictionary = game.field._waves[0]
			_check(first.fired[0][0] == ray + 1 and first.combo == "", "Swipe fires power at destination")
			await _settle()
		if level == 3:
			_check(game.field.sand.has(1), "Sand is present on the opening field")
			var snapshot := game.board.save_state()
			_swipe(3, 2)
			_check(game.board.save_state() == snapshot, "Swipe into a gap is ignored")
		for i in game.board.left():
			if game.board.won() or game.board.lost():
				break
			var m := game.board.hint()
			_swipe(m[0], m[1])
			if game.board.won():
				await _finale(level == 1)
			await _settle()
		_check(game.board.won() and game.menus.stack == ["win"], "Completion opens results")
		if not game.board.won():
			return
		_check(game.profile.current == level + 1 and game.profile.saved.is_empty(), "Win unlocks exactly one board")
		var record := game.profile.record(level)
		_check(record.get("moves") == game.board.moves and record.get("score") == game.board.score, "Personal best recorded")
		_check(record.get("chain") == game.board.best_chain and not game.save_failed, "Best cascade persisted")
		var rating := game.board.stars()
		stars += rating
		_check(rating in [1, 2, 3] and game.profile.stars(level) == rating, "Victory records the board rating")
		_check(game.profile.earned == rating and game.profile.total_stars == stars, "Each first clear adds its stars")
		var victory := game.board.save_state()
		var bonus := game.bonus_score
		if level == 1:
			_check(rating == 3, "Suggested moves earn three stars on the opening puzzle")
			await _button("themes")
			_check(game.menus.theme == 1, "Unlock button opens the new theme directly")
			await _button("equip")
			_check(game.profile.chosen == 1 and game.profile.total_stars == stars, "Equipping a theme never spends stars")
			_check(game.look == 1 and game.field.look == 1 and game.sky.look == 1, "Equipped theme reaches the board and sky")
			await _button("back")
			_check(game.menus.stack == ["win"] and game.board.save_state() == victory, "Theme gallery returns to results")
		await _button("watch")
		_check(game.watching and not game.menus.active() and game.field.board != game.board, "Replay uses its own board")
		_check(not game.field._waves.any(_is_bonus), "Replaying a move excludes the victory bonus")
		_check(game.field.board.score - game.highlight.state.score == game.highlight.points, "Recreated the exact combo")
		await _settle()
		_check(game.menus.stack == ["win"] and not game.watching, "Replay returns to victory")
		await _button("watch")
		await _button("stop_replay")
		_check(game.menus.stack == ["win"] and game.board.save_state() == victory, "Can skip a replay")
		_check(game.bonus_score == bonus and game.field.shown_score == victory.score, "Replay returns to the full bonus score")
		_check(game.profile.current == level + 1 and game.profile.record(level) == record and game.profile.total_stars == stars, "Replays cannot duplicate rewards")

	await _button("next")
	await _settle()
	var powers := game.board.hint()
	_check(game.board.level == 5 and game.board.cells[powers[0]] >= 10 and game.board.cells[powers[1]] >= 10, "Opening power pair")
	_swipe(powers[0], powers[1])
	var field := game.field
	field._process(1.0)
	_check(field.state == field.FLASH and field._wave.combo == "1+3", "Fusing a ray and a nova")
	_check(field.banner == field.COMBOS["1+3"] and field._wave.fired.size() == 6, "Named combo and six rays")
	await _settle()
	var mid_level := game.board.save_state()
	var best_move := game.highlight
	_check(not game.board.won(), "Fifth board has moves left for replay test")
	if game.board.won():
		return
	await _button("pause")
	await _button("home")
	await _button("map")
	await _button("level_1")
	await _settle()
	_swipe(40, 31)
	await _settle()
	_check(game.profile.current == 5 and game.profile.saved == mid_level, "Playing a past level preserves ongoing board")

	await _launch()
	_check(game.profile.current == 5 and not game.profile.record(4).is_empty(), "Unlock and personal best survived relaunch")
	_check(game.profile.chosen == 1 and game.look == 1 and game.profile.total_stars == stars, "Theme and stars survive relaunch")
	await _button("play")
	await _settle()
	_check(game.board.save_state() == mid_level, "Resume current board after replay")
	_check(game.highlight == best_move, "Older level cannot replace the highlight")
