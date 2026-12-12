extends Node
## Short, polyphonic cues only. The D4 harp and the drum provide all musical
## tones, so notes from one wave can ring over the next without a backing song.

const CLICK := preload("res://assets/audio/click.wav")
const STONE := preload("res://assets/audio/stone.wav")
const DROP := preload("res://assets/audio/drop.wav")
const SAND := preload("res://assets/audio/sand.wav")
const HARP := preload("res://assets/audio/pluck.wav")
const DRUM := preload("res://assets/audio/drum.wav")
const BLOOM := preload("res://assets/audio/bloom.wav")
const SCALE := [0, 3, 5, 7, 10, 12, 15, 17, 19]
const POLYPHONY := 16

var haptics := false
var volume := 0.7:
	set(value):
		volume = clampf(value, 0.0, 1.0)
		if is_zero_approx(volume):
			_silence()
		elif is_inside_tree():
			for i in _players.size():
				if _players[i].playing:
					_players[i].volume_db = _levels[i] + linear_to_db(volume)

var _players: Array[AudioStreamPlayer] = []
var _levels: Array[float] = []
var _next := 0
var _sequence := 0
var _last_pulse := -120
var _last_landing := -150
var _last_forge := -120
var _last_goal := -120
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for i in POLYPHONY:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
		_levels.append(0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_silence()


func _silence() -> void:
	_sequence += 1
	for player in _players:
		player.stop()


func _sound(sample: AudioStream, db: float, pitch: float) -> void:
	if is_zero_approx(volume):
		return
	# Take a free voice first, then recycle the oldest slot in a full pool.
	for i in POLYPHONY:
		if not _players[_next].playing:
			break
		_next = (_next + 1) % POLYPHONY
	var p := _players[_next]
	_levels[_next] = db
	_next = (_next + 1) % POLYPHONY
	p.stream = sample
	p.pitch_scale = pitch
	p.volume_db = db + linear_to_db(volume)
	p.play()


func _note(semitones: int, db: float, delay := 0.0) -> void:
	if is_zero_approx(volume):
		return
	if delay > 0:
		var sequence := _sequence
		await get_tree().create_timer(delay, false).timeout
		if sequence != _sequence:
			return
	_sound(HARP, db, pow(2.0, semitones / 12.0))


func _pulse(ms: int, strength: float) -> void:
	if not haptics or not OS.has_feature("mobile"):
		return
	var now := Time.get_ticks_msec()
	if now - _last_pulse >= 120:
		Input.vibrate_handheld(ms, strength)
		_last_pulse = now


func play(cue: String) -> void:
	match cue:
		"rest":
			# Warm, low notes resolve the turn, even on a near miss.
			_sound(SAND,-23,.72)
			_note(-5,-15)
			_note(0,-16,.18)
		"bonus":
			_sound(BLOOM,-23,.79)
			_note(7,-12)
			_note(10,-13,.075)
			_note(15,-15,.16)
		"charge":
			_sound(SAND,-24,1.15)
			_note(12,-15)
			_note(17,-17,.092)
		"travel":
			_sequence += 1
			# Stretch one brush of sand across the half-second transition.
			_sound(SAND, -20, 0.56)
		"open":
			# Buttons already have a tap. Only add the panel's soft movement.
			_sound(SAND, -26, 1.32)
		"close":
			_sound(SAND, -25, 0.98)
		"equip":
			_sound(BLOOM, -28, 0.61)
			_note(7, -14)
			_note(15, -16, 0.105)
			_pulse(14, 0.32)
		"tap":
			_sound(CLICK, -12, 0.45)
			_sound(DROP, -17, 0.65)
		"select":
			_sound(CLICK, -12, _rng.randf_range(0.58, 0.63))
		"swap":
			_sound(SAND, -23, _rng.randf_range(0.92, 1.0))
			_pulse(10, 0.28)
		"invalid":
			_sound(STONE, -16, 0.54)
			_sound(DROP, -14, 0.42)
		"land":
			# Falling pieces settle as one cluster instead of one tick per cell.
			var now := Time.get_ticks_msec()
			if now - _last_landing >= 150:
				_sound(STONE, -21, _rng.randf_range(0.64, 0.73))
				_last_landing = now
		"forge":
			# Several powers may form together. Give them a single glint
			# midway through the flash, after the cascade note's attack.
			var now := Time.get_ticks_msec()
			if now - _last_forge >= 120:
				_sound(CLICK, -18, 0.49)
				_sound(BLOOM, -26, 0.64)
				_last_forge = now
		"start":
			_sequence += 1
			_note(0, -11)
			_note(7, -13, 0.12)
		"hint":
			_note(7, -15)
			_note(12, -17, 0.095)
		"reshuffle":
			_sound(SAND, -18, 0.58)
			_sound(STONE, -20, 0.48)
		"goal":
			var now := Time.get_ticks_msec()
			if now - _last_goal >= 120:
				_note(12, -14)
				_note(19, -18, 0.10)
				_last_goal = now
		"win":
			_sound(DRUM, -10, 1.16)
			_sound(BLOOM, -23, 0.57)
			_note(0, -10)
			_note(7, -10, 0.11)
			_note(15, -14, 0.22)
			_note(19, -15, 0.33)
			_pulse(28, 0.43)
		"star1":
			_note(12, -13)
		"star2":
			_note(15, -14)
		"star3":
			_note(19, -15)


func cascade(depth: int, cleared: int, created := 0, fired := 0, combined := false) -> void:
	# Follow D minor pentatonic. Long chains circle the upper notes without
	# climbing into a piercing register or hitting a pitch ceiling.
	var step := maxi(depth - 1, 0)
	if step >= SCALE.size():
		step = 4 + (step - SCALE.size()) % 5
	var semis: int = SCALE[step]
	_note(semis, -9.0 - semis * 0.28)
	_sound(DROP, -16, _rng.randf_range(0.56, 0.78))
	if cleared >= 7 or depth >= 3:
		_note(semis - 12, -13, 0.055)
	if created == 0 and (fired > 0 or depth == 5):
		_sound(BLOOM, -25, 0.52)
	if combined or fired > 0 or cleared >= 12:
		# The darbuka resonates near 126 Hz. Raise it to a low D.
		_sound(DRUM, -7 if combined else -10, 1.16)
		_sound(SAND, -19, 0.63)
		_pulse(26 if combined else 18, 0.5)
	else:
		_pulse(11, 0.3)
	if combined:
		_note(7, -12, 0.07)
		_note(12, -12, 0.14)
		_note(19, -15, 0.21)
