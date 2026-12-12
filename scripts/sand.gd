extends Node2D
## Broken sand layers and decorative dust share a pool in tile coordinates.
## Only airborne grains move. Settled grains share one small, cached dune texture.

const HZ := 120
const STEP := 1.0 / HZ
const DUST_LIMIT := 288
const LAYER_LIMIT := 704
const LIMIT := DUST_LIMIT + LAYER_LIMIT
const RADIUS := 0.391
const BINS := 22
const LAYERS := 10
const GRAIN := 1.0 / BINS
const OPEN_TICKS := 39
const LEFT := 1
const RIGHT := 2
const TOP := 4

class Grain:
	var p: Vector2
	var v: Vector2
	var axis: Vector2
	var spin: float
	var width: float
	var tint: Color
	var release_tick: int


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
var _walls := PackedByteArray()
var _ledges := PackedInt32Array()
var _slot := PackedInt32Array()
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
	# Each exposed lower edge gets its own strip of sand in the texture,
	# including shelves over holes and multiple floors in the same column.
	_walls.resize(cells.size())
	_walls.fill(0)
	_slot.resize(cells.size())
	_slot.fill(-1)
	_ledges.clear()
	for i in cells.size():
		if _open[i] < 0:
			continue
		if i % w == 0 or _open[i-1] < 0:
			_walls[i] |= LEFT
		if i % w == w-1 or _open[i+1] < 0:
			_walls[i] |= RIGHT
		if i < w or _open[i-w] < 0:
			_walls[i] |= TOP
		if i+w >= cells.size() or _open[i+w] < 0:
			_slot[i] = _ledges.size()
			_ledges.append(i)
	_bins.resize(_ledges.size() * BINS)
	_dunes = Image.create_empty(_bins.size(), LAYERS, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_dunes)
	_clear()


func _clear() -> void:
	_carry = 0.0
	_wind = 0.0
	_tick = 0
	_erode_at = 0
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
	_erode_at = _tick + 3 * HZ
	var gust := combined or depth >= 4 and depth % 3 == 1
	# Leave room for solid layers. Later cascades mustn't erase a sandfall.
	var count := mini(194, hits.size() * (17 + mini(depth, 5)))
	count = mini(count, maxi(0, DUST_LIMIT - _active))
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
		# Lift sand from real ledges so the gust always starts inside the board.
		_wind = -1.0 if _rng.randi() & 1 else 1.0
		for j in mini(65, maxi(0, DUST_LIMIT - _active)):
			var x := _rng.randi_range(0, _bins.size() - 1)
			var cell := _ledges[x / BINS]
			var p := Vector2(cell % _w + (x % BINS + .5) * GRAIN, cell / _w + 1 - (_bins[x] + .5) * GRAIN)
			if _bins[x] > 0:
				_erode(x)
			_launch(p, Vector2(_wind * _rng.randf_range(3.0, 9.5), -_rng.randf_range(0.8, 6.0)))


func blow_away(before: Array, after: Array, sources: Dictionary) -> void:
	if reduced or _w == 0:
		return
	var targets: Array[int] = []
	for i in before.size():
		if before[i] > after[i]:
			targets.append(i)
	if targets.is_empty():
		return
	set_process(true)
	_erode_at = _tick + 3 * HZ
	# Replace each tile with a sheet of grains. Sample more coarsely
	# during huge blasts so every tile gets its share of the pool.
	var side := mini(14, floori(sqrt(float(LAYER_LIMIT) / targets.size())))
	var size := minf(.105, 1.1 / side)
	for i in targets:
		var center := Vector2(i % _w + .5, i / _w + .5)
		var source: int = sources.get(i, i)
		var away := Vector2(i % _w - source % _w, i / _w - source / _w)
		for y in side:
			for x in side:
				var d := (Vector2(x,y) + Vector2(.5,.5))/side - Vector2(.5,.5)
				# Peel from the struck edge, or out from the middle on a direct hit.
				var front := d.dot(away) + .5 if source != i else d.length()
				var delay := roundi(front * .15 * HZ) + _rng.randi_range(0, 3)
				var push := away * _rng.randf_range(3.6, 6.6) + d * _rng.randf_range(3., 8.)
				push.y -= _rng.randf_range(1.5, 4.6)
				# A downward hit on a ledge sprays back off the rim.
				if _slot[i] >= 0:
					push.y = -absf(push.y) - 1.6
				_launch(center + d, push, delay, size)


func _launch(p: Vector2, v: Vector2, delay := 0, size := 0.) -> void:
	var grain: Grain
	if _active < LIMIT:
		grain = _grains[_active]
		_active += 1
	else:
		grain = _grains[_replace]
		_replace = (_replace + 1) % LIMIT
	grain.p = p
	grain.v = v
	grain.release_tick = _tick + delay
	grain.axis = Vector2.from_angle(_rng.randf() * TAU) * (size * .48 if size > 0. else .015)
	grain.spin = _rng.randf_range(-18.0, 18.0)
	var shade := _rng.randf()
	if size > 0.:
		grain.width = _unit * size * _rng.randf_range(.75, 1.2)
		grain.tint = Color("c5752b").lerp(Color("ffcf60"), shade)
		if shade > .84:
			grain.tint = Color("fff1a5")
		return
	grain.width = _unit * _rng.randf_range(0.017, 0.037)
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
		if g.release_tick > _tick:
			continue
		var v := (g.v + accel) * 0.997
		var p := g.p + v * STEP
		# Resolve one axis at a time. At 120 Hz a grain travels less than
		# a cell per tick, so even a diagonal step cannot cut through a wall.
		var x := int(g.p.x)
		var y := int(g.p.y)
		var walls := _walls[y * _w + x]
		if walls & LEFT and p.x < x + .03:
			p.x = x + .03
			v.x = absf(v.x) * .51
		elif walls & RIGHT and p.x > x + .97:
			p.x = x + .97
			v.x = -absf(v.x) * .51
		x = int(p.x)
		var cell := y * _w + x
		if _walls[cell] & TOP and p.y < y + .03:
			p.y = y + .03
			v.y = absf(v.y) * .45
		if _slot[cell] >= 0:
			var bin := _slot[cell] * BINS + int((p.x - x) * BINS)
			var floor_y := y + 1 - (_bins[bin] + .5) * GRAIN
			if p.y >= floor_y:
				if v.y >= 0. and v.y < 2.3:
					if _deposit(bin, g):
						_active -= 1
						_grains[i] = _grains[_active]
						_grains[_active] = g
					continue
				p.y = floor_y
				if v.y > 0.:
					v = Vector2(v.x * .62, -v.y * .24)

		# Each jewel fits inside one cell. No all-pairs collision search.
		y = int(p.y)
		if _open[y * _w + x] <= _tick:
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
		g.p = p
		g.v = v
		g.axis = g.axis.rotated(g.spin * STEP)
	if _mass > 0 and _tick > _erode_at:
		var bin := _rng.randi_range(0, _bins.size() - 1)
		if _bins[bin] > 0:
			_erode(bin)


func _deposit(x: int, g: Grain) -> bool:
	# Roll down the pile, respecting walls between unrelated texture strips.
	# At a step down, return the grain to free fall in the next tile.
	var side := 1 if _rng.randi() & 1 else -1
	while _bins[x] > 0:
		var prev := x
		for attempt in 2:
			if x % BINS + side < 0 or x % BINS + side >= BINS:
				var cell := _ledges[x / BINS]
				if _walls[cell] & (LEFT if side < 0 else RIGHT):
					side = -side
					continue
				if _slot[cell + side] < 0:
					g.p = Vector2(cell % _w + .5 + side * .54, cell / _w + .95)
					g.v = Vector2(side * .5, 1.)
					return false
			if _bins[x + side] < _bins[x]:
				x += side
				break
			side = -side
		if x == prev:
			break
	if _bins[x] == LAYERS:
		return true
	var y := LAYERS - _bins[x] - 1
	if _bins[x]:
		var under := _dunes.get_pixel(x, y + 1)
		_dunes.set_pixel(x, y + 1, under.darkened(0.24))
	_dunes.set_pixel(x, y, g.tint.lightened(0.12))
	_bins[x] += 1
	_mass += 1
	_dirty = true
	return true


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
		for slot in _ledges.size():
			var cell := _ledges[slot]
			var p := Vector2(cell % _w, cell / _w + 1 - height) * _unit
			draw_texture_rect_region(_texture, Rect2(p, Vector2(1., height) * _unit),
				Rect2(slot * BINS, 0, BINS, LAYERS))
	for i in _active:
		var g := _grains[i]
		var axis := g.axis + g.v * 0.0017
		draw_line((g.p - axis) * _unit, (g.p + axis) * _unit, g.tint, g.width)
