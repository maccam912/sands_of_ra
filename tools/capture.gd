extends SceneTree
## Run with a graphical display. This only uses a disposable profile.
const Main := preload("res://scripts/main.gd")
var game := Main.new()


func _initialize() -> void:
	run.call_deferred()


func capture(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png("res://build/%s.png" % label)


func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	game.profile = Main.Profile.new("res://build/preview-%d" % Time.get_ticks_usec())
	root.add_child(game)
	game.audio.volume = 0
	await create_timer(0.60).timeout
	await capture("title")
	for page in ["guide","basics","pairs","settings","map","themes"]:
		game.menus.open(page)
		await create_timer(0.61).timeout
		await capture(page)
		game.menus.hide_all()
	for n in [1,2,3,4,5,6,7,10,15,27,103]:
		game.profile.current = n
		game.start(n,true)
		await create_timer(0.58).timeout
		await capture("level-%d" % n)
		if n == 1 or n == 5:
			game.field.show_hint()
			await capture("hint-%d" % n)
			var m := game.board.hint()
			game._move(m[0],m[1])
			await create_timer(0.42).timeout
			await capture("swap-%d" % n)
			await game.field.settled
			await capture("result-%d" % n)
			if n == 1:
				game.menus.open("pause")
				await create_timer(0.61).timeout
				await capture("pause")
				game.menus.hide_all()
				while not game.board.won():
					m = game.board.hint()
					game._move(m[0],m[1])
					await game.field.settled
				await create_timer(1.55).timeout
				await capture("win")
				game.menus.open("themes")
				await create_timer(0.65).timeout
				await capture("moon")
				game.menus.open("map")
				await create_timer(0.95).timeout
				await capture("journey")
	quit()
