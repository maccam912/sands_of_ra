extends SceneTree

const Audio = preload("res://scripts/audio.gd")
const CUES := [
	"tap", "select", "swap", "invalid", "land", "start", "hint", "reshuffle", "goal", "win",
	"travel", "open", "close", "equip", "forge", "star1", "star2", "star3",
	"rest", "bonus", "charge",
]
var audio := Audio.new()


func _initialize() -> void:
	run.call_deferred()


func active_voices() -> int:
	var active := 0
	for player in audio.get_children():
		if player.playing:
			active += 1
	return active


func run() -> void:
	root.add_child(audio)
	var last_pitch := 0.0
	for cue in CUES:
		audio.volume = 0.7
		audio.play(cue)
		if active_voices() == 0:
			push_error("No sound for " + cue)
			quit(1)
			return
		if cue in ["land", "forge", "goal"]:
			var prior := active_voices()
			audio.play(cue)
			if active_voices() != prior:
				push_error("Multiple simultaneous " + cue + " cues stacked")
				quit(1)
				return
		for player in audio.get_children():
			if not player.playing:
				continue
			if cue == "travel" and absf(player.stream.get_length() / player.pitch_scale - 0.5) > 0.02:
				push_error("Travel must last a half second")
				quit(1)
				return
			if cue in ["star1", "star2", "star3"]:
				if player.pitch_scale <= last_pitch:
					push_error("Star awards should ascend")
					quit(1)
					return
				last_pitch = player.pitch_scale
		audio.volume = 0.0
		if active_voices() > 0:
			push_error("Mute failed for " + cue)
			quit(1)
			return

	audio.volume = 1.0
	for depth in range(1, 65):
		audio.cascade(depth, 13, 1, 1, depth == 1)
	if active_voices() != Audio.POLYPHONY or audio.get_child_count() != Audio.POLYPHONY:
		push_error("Unexpected voice pool size during cascades")
		quit(1)
		return

	# Unmuting must not resurrect the end of a cascade or victory arpeggio.
	audio.volume = 0.0
	audio.play("win")
	audio.cascade(1, 40, 2, 3, true)
	audio.volume = 0.7
	await create_timer(0.55).timeout
	if active_voices() > 0:
		push_error("Muted notes started playing after unmute")
		quit(1)
		return
	print("Audio cues, voice pool and mute passed")
	quit()
