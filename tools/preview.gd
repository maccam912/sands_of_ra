extends SceneTree
## Record with --fixed-fps 60 --write-movie build/preview.avi --script tools/preview.gd.
## Each excerpt uses the live board, real input and ordinary transitions.
const Main := preload("res://scripts/main.gd")
const FPS := 60
var game := Main.new()
var first_frame := 0


func _initialize() -> void:
	run.call_deferred()


func hold(frames: int) -> void:
	for _i in frames:
		await process_frame


func mark(label: String) -> void:
	print("%5.2fs  %s" % [(Engine.get_process_frames() - first_frame) / float(FPS), label])


func button(action: String) -> void:
	while game.passage.active or game.menus.busy:
		await process_frame
	var layer = game.menus if game.menus.active() else game
	layer.pressed = action
	layer.queue_redraw()
	await hold(6)
	layer.pressed = ""
	layer.queue_redraw()
	if game.menus.active():
		if action in ["later", "equip"]:
			game.audio.play("tap")
		game.menus.activate(action)
	else:
		game._activate(action)
	mark(action)


func touch(p: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = p
	event.pressed = pressed
	root.push_input(event, true)


func gesture(a: int, b: int) -> void:
	while game.passage.active or game.menus.busy or game.field.state != game.field.IDLE:
		await process_frame
	var origin := game.field.to_global(game.field.center(a))
	var target := game.field.to_global(game.field.center(b))
	touch(origin, true)
	await hold(8 if a == b else 5)
	if a != b:
		for i in 8:
			var drag := InputEventScreenDrag.new()
			drag.position = origin.lerp(target, (i+1)*(i+1)/64.0)
			root.push_input(drag, true)
			await process_frame
	touch(target, false)
	if game.field.state == game.field.IDLE or game.field.state == game.field.REJECT:
		push_error("Preview gesture rejected on level %d, %d to %d" % [game.board.level,a,b])
		quit(1)
		await process_frame
	await game.field.settled
	mark("%s  move %d  /  %d points" % [game.board.shape_name, game.board.moves, game.board.score])


func excerpt(level: int) -> void:
	# Jump ahead only on the isolated movie profile, behind the sand curtain.
	if level == 5:
		game.profile.equip(0)
		game.apply_settings()
	game.profile.current = level
	game.start(level, true)


func run() -> void:
	first_frame = Engine.get_process_frames()
	game.profile = Main.Profile.new("res://build/reel-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	root.add_child(game)
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_args().has("--write-movie"):
		# A fast dry run has no audio clock. Preserve normal SFX in the recording.
		game.profile.volume = 0
		game.apply_settings()
	if "--bounty" in OS.get_cmdline_user_args():
		# A real nine-wave cascade with a spare power and eleven moves.
		game.profile.current = 3
		game.profile.total_stars = 6
		game.start(3,true)
		await hold(77)
		await gesture(22,31)
		await hold(27)
		await gesture(31,31)
		if not game.board.won() or game.bonus_score<=0 or game.bonus_powers!=1:
			push_error("Missing victory bonus")
			quit(1)
			return
		await hold(175)
		await finish_movie()
		return
	await hold(84)
	await button("play")
	await hold(63)
	game.field.show_hint(false)
	await hold(35)
	await gesture(40,31)
	await hold(22)
	await gesture(31,31)
	await hold(18)
	await gesture(41,50)
	await hold(18)
	await gesture(31,32)
	if not game.board.won() or game.profile.total_stars != 3:
		push_error("Opening sequence needs three earned stars")
		quit(1)
		return
	await hold(137)
	await button("themes")
	await hold(100)
	await button("equip")
	await hold(47)
	if game.profile.chosen != 1:
		push_error("Moon glass was not equipped")
		quit(1)
		return
	await button("back")
	await hold(26)
	game.travel(excerpt.bind(4))
	await hold(70)
	await gesture(56,57)
	await hold(22)
	game.travel(excerpt.bind(5))
	await hold(68)
	game.field.show_hint(false)
	await hold(30)
	await gesture(30,31)
	await hold(50)
	await finish_movie()


func finish_movie() -> void:
	game.audio.volume = 0
	await game.create_tween().tween_property(game,"modulate:a",0.0,0.46).finished
	game.free()
	await hold(4)
	mark("End")
	quit()
