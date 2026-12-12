extends Node2D
## Decorative sand lives in tile coordinates, independent of board logic and RNG.
## Only airborne grains move. Settled grains share one small, cached dune texture.

const HZ := 120
const STEP := 1.0 / HZ
const LIMIT := 288
const RADIUS := 0.391
const BINS := 29
const LAYERS := 7
const GRAIN := 1.0 / BINS
const OPEN_TICKS := 39

class Grain:
	var p: Vector2
	var v: Vector2
	var axis: Vector2
	var spin: float
	var width: float
	var tint: Color


var color := Color("ffd98e")
var reduced := false:
	set(value):
		if reduced != value:
			reduced = value
			_clear()

var _w := 0
var _h := 0
var _unit := 0.0
var _open := PackedInt32Array()
var _bins := PackedByteArray()
var _mass := 0
var _dunes: Image
var _texture: ImageTexture
var _dirty := false
var _grains: Array[Grain] = []
var _active := 0
var _replace := 0
var _rng := RandomNumberGenerator.new()
var _carry := 0.0
var _tick := 0
var _wind := 0.0
var _erode_at := 0


func _init() -> void:
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in LIMIT:
		_grains.append(Grain.new())


func setup(w: int, h: int, unit: float, cells: Array) -> void:
	_w = w
	_h = h
	_unit = unit
	_open.resize(w * h)
	for i in _open.size():
		_open[i] = -1 if cells[i] == -2 else 0
	_bins.resize(w * BINS)
	_dunes = Image.create_empty(_bins.size(), LAYERS, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_dunes)
	_clear()


func _clear() -> void:
	_carry = 0.0
	_wind = 0.0
	_tick = 0
	_active = 0
	_replace = 0
	_mass = 0
	for i in _open.size():
		if _open[i] != -1:
			_open[i] = 0
	_bins.fill(0)
	if _dunes:
		_dunes.fill(Color.TRANSPARENT)
		_dirty = true
	set_process(false)
	queue_redraw()


func burst(hits: Array, depth: int, combined: bool) -> void:
	if reduced or hits.is_empty() or _w == 0:
		return
	set_process(true)
	_erode_at = _tick + 2 * HZ
	var gust := combined or depth >= 4 and depth % 3 == 1
	var count := mini(194, hits.size() * (17 + mini(depth, 5)))
	# Spread large blasts evenly over all hit cells rather than truncating rows.
	for i in hits:
		if _open[i] != -1:
			_open[i] = _tick + OPEN_TICKS
	for j in count:
		var i: int = hits[j % hits.size()]
		var center := Vector2(i % _w + 0.5, i / _w + 0.5)
		var direction := Vector2.from_angle(_rng.randf() * TAU)
		var push := direction * _rng.randf_range(1.55, 4.6) + Vector2.UP * 1.15
		_launch(center + direction * _rng.randf_range(0.11, 0.34), push)
	if gust:
		# Combos stir existing dunes into the gust and kick dust across the rails.
		_wind = -1.0 if _rng.randi() & 1 else 1.0
		for j in 65:
			var x := _rng.randi_range(0, _bins.size() - 1)
			var p := Vector2(0.03 if _wind > 0 else _w - 0.03, _rng.randf_range(0.08, _h * 0.8))
			if _bins[x] > 0:
				p = Vector2((x + 0.5) * GRAIN, _h - _bins[x] * GRAIN)
				_erode(x)
			_launch(p, Vector2(_wind * _rng.randf_range(3.0, 9.5), -_rng.randf_range(0.8, 6.0)))


func _launch(p: Vector2, v: Vector2) -> void:
	var grain: Grain
	if _active < LIMIT:
		grain = _grains[_active]
		_active += 1
	else:
		grain = _grains[_replace]
		_replace = (_replace + 1) % LIMIT
	grain.p = p
	grain.v = v
	grain.axis = Vector2.from_angle(_rng.randf() * TAU) * 0.015
	grain.spin = _rng.randf_range(-18.0, 18.0)
	grain.width = _unit * _rng.randf_range(0.017, 0.037)
	var shade := _rng.randf()
	grain.tint = color.lerp(Color("c57432"), shade * 0.72) if shade < 0.83 else color.lightened(0.52)
	grain.tint.a = color.a * _rng.randf_range(0.66, 1.0)


func _process(delta: float) -> void:
	if reduced or not is_visible_in_tree():
		return
	# Discard long pauses rather than spending a frame catching up on old dust.
	_carry = minf(6.0, _carry + delta * HZ)
	var steps := int(_carry)
	_carry -= steps
	var moving := _active > 0
	for n in steps:
		_step()
	if _dirty or moving and steps > 0:
		queue_redraw()
	if _active == 0 and _mass == 0:
		set_process(false)


func _step() -> void:
	_tick += 1
	_wind = move_toward(_wind, 0.0, STEP * 1.65)
	var accel := Vector2(_wind * 19.0, 18.0 - absf(_wind) * 8.0) * STEP
	var i := _active
	while i > 0:
		i -= 1
		var g := _grains[i]
		var v := (g.v + accel) * 0.997
		var p := g.p + v * STEP
		if p.x < 0.02 or p.x > _w - 0.02:
			p.x = clampf(p.x, 0.02, _w - 0.02)
			v.x *= -0.51
		if p.y < 0.02:
			p.y = 0.02
			v.y *= -0.45

		# Each jewel fits inside one cell. No all-pairs collision search.
		if p.y < _h:
			var x := int(p.x)
			var y := int(p.y)
			var until := _open[y * _w + x]
			if until >= 0 and until <= _tick:
				var center := Vector2(x + 0.5, y + 0.5)
				var d := p - center
				if d.length_squared() < RADIUS * RADIUS:
					var normal := d.normalized() if d != Vector2.ZERO else Vector2.RIGHT
					p = center + normal * RADIUS
					var impact := v.dot(normal)
					if impact < 0:
						v = (v - 1.38 * impact * normal) * 0.86
						g.spin *= -0.87
						# Give grains balanced on a crown a small rolling start.
						if normal.y < -0.98 and absf(v.x) < 0.18:
							v.x = 0.46 if normal.x > 0 else -0.46

		var bin := int(p.x * BINS)
		var floor_y := _h - (_bins[bin] + 0.5) * GRAIN
		if p.y >= floor_y:
			if v.y < 2.3:
				_deposit(bin, g.tint)
				_active -= 1
				_grains[i] = _grains[_active]
				_grains[_active] = g
				continue
			p.y = floor_y
			v = Vector2(v.x * 0.62, -v.y * 0.24)
		g.p = p
		g.v = v
		g.axis = g.axis.rotated(g.spin * STEP)
	if _mass > 0 and _tick > _erode_at:
		var bin := _rng.randi_range(0, _bins.size() - 1)
		if _bins[bin] > 0:
			_erode(bin)


func _deposit(x: int, tint: Color) -> void:
	# Roll downhill until adding one grain will preserve the slope of repose.
	var side := 1 if _rng.randi() & 1 else -1
	while _bins[x] > 0:
		if x + side >= 0 and x + side < _bins.size() and _bins[x + side] < _bins[x]:
			x += side
		elif x - side >= 0 and x - side < _bins.size() and _bins[x - side] < _bins[x]:
			x -= side
		else:
			break
	if _bins[x] == LAYERS:
		return
	var y := LAYERS - _bins[x] - 1
	if _bins[x]:
		var under := _dunes.get_pixel(x, y + 1)
		_dunes.set_pixel(x, y + 1, under.darkened(0.24))
	_dunes.set_pixel(x, y, tint.lightened(0.12))
	_bins[x] += 1
	_mass += 1
	_dirty = true


func _erode(x: int) -> void:
	_dunes.set_pixel(x, LAYERS - _bins[x], Color.TRANSPARENT)
	_bins[x] -= 1
	_mass -= 1
	_dirty = true


func _draw() -> void:
	if reduced or not _texture:
		return
	if _dirty:
		_texture.update(_dunes)
		_dirty = false
	if _mass > 0:
		var height := LAYERS * GRAIN
		draw_texture_rect(_texture, Rect2(0, (_h - height) * _unit, _w * _unit, height * _unit), false)
	for i in _active:
		var g := _grains[i]
		var axis := g.axis + g.v * 0.0017
		draw_line((g.p - axis) * _unit, (g.p + axis) * _unit, g.tint, g.width)
