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
const PUFF_TICKS := 52
const POUR_RADIUS := 4
const POUR_INTERVAL := 3
const POUR_LIMIT := 26

class Grain:
	var p: Vector2
	var v: Vector2
	var axis: Vector2
	var spin: float
	var width: float
	var tint: Color
	var release_tick: int
	var bright: bool


class Puff:
	var p: Vector2
	var start: int
	var strength: float


## One narrow stream over a lip. Grains crossing empty space follow a
## parabola until the next rim, where they rejoin the board simulation.
class Trickle:
	var bin: int
	var lip: Vector2
	var gap: int
	var caught: bool
	var flight: int
	var age := -1
	var released := 0

	func position(n: int, t: float) -> Vector2:
		var drift := .043 * sin(n * .37) + (.036 + .065 * t) * sin(n * 2.4)
		return lip + Vector2(drift, gap * t * t)


var color := Color("ffd98e")
var glow: Texture2D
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
var _fresh := PackedInt32Array()
var _pour_at := 0
var _stream: Trickle
var _puffs: Array[Puff] = []
var _next_puff := 0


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
	_fresh.resize(_ledges.size())
	_dunes = Image.create_empty(_bins.size(), LAYERS, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_dunes)
	_clear()


func _clear() -> void:
	_carry = 0.0
	_wind = 0.0
	_tick = 0
	_erode_at = 0
	_fresh.fill(0)
	_pour_at = 0
	_stream = null
	_puffs.clear()
	_next_puff = 0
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


func _wake() -> void:
	set_process(true)
	_erode_at = _tick + 3 * HZ
	if not _pour_at:
		_fresh.fill(0)
	_pour_at = _tick + HZ


func burst(hits: Array, depth: int, combined: bool) -> void:
	if reduced or hits.is_empty() or _w == 0:
		return
	_wake()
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
			var p := _surface(x)
			if _bins[x] > 0:
				_erode(x)
			_launch(p, Vector2(_wind * _rng.randf_range(3.0, 9.5), -_rng.randf_range(0.8, 6.0)))


func _surface(x: int) -> Vector2:
	var cell := _ledges[x / BINS]
	return Vector2(cell % _w + (x % BINS + .5) * GRAIN, cell / _w + 1 - (_bins[x] + .5) * GRAIN)


func land(drops: Dictionary) -> void:
	if reduced or _mass == 0:
		return
	# The jewel squeezes the top of its pile out to either side. Even a
	# board-wide refill only borrows a few dozen grains from the dunes.
	var budget := mini(36, LIMIT - _active)
	for cell in drops:
		var slot := _slot[cell]
		if slot < 0:
			continue
		var force := minf(1., .5 + .125 * drops[cell])
		for j in range(0, BINS, 2):
			if budget <= 0:
				return
			var x := slot * BINS + j + _rng.randi_range(0, 1)
			if _bins[x] == 0:
				continue
			_erode(x)
			var p := _surface(x)
			if _tick >= _next_puff:
				_puff(p, force)
			var side := -1 if x % BINS < BINS / 2 else 1
			var kick := Vector2(side * _rng.randf_range(1.6, 3.4), -_rng.randf_range(2.4, 4.3))
			_launch(p, kick * force, 0, GRAIN)
			budget -= 1


func blow_away(before: Array, after: Array, sources: Dictionary) -> void:
	if reduced or _w == 0:
		return
	var targets: Array[int] = []
	for i in before.size():
		if before[i] > after[i]:
			targets.append(i)
	if targets.is_empty():
		return
	_wake()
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
	grain.bright = shade > (.955 if size > 0. else .83)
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
	var moving := _active > 0 or _stream != null or not _puffs.is_empty()
	for n in steps:
		_step()
	if _dirty or moving and steps > 0:
		queue_redraw()
	if _active == 0 and _mass == 0 and not _stream and _puffs.is_empty():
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
				if v.y > 5. and _tick >= _next_puff:
					_puff(p, minf(1., v.y / 9.))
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
	if _tick == _pour_at:
		_pour_at = 0
		if not _stream:
			_start_trickle()
	if _stream:
		_step_trickle()
	while not _puffs.is_empty() and _tick - _puffs[0].start >= PUFF_TICKS:
		_puffs.pop_front()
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
	if _pour_at:
		_fresh[x / BINS] += 1
	_dirty = true
	return true


func _erode(x: int) -> void:
	_dunes.set_pixel(x, LAYERS - _bins[x], Color.TRANSPARENT)
	_bins[x] -= 1
	_mass -= 1
	_dirty = true


func _start_trickle() -> void:
	# Wait for the cascade to settle, then choose just one freshly filled
	# shelf. Favor holes where the stream can feed another part of the board.
	var best := 0
	for slot in _ledges.size():
		var cell := _ledges[slot]
		if _fresh[slot] < 8 or cell / _w == _h - 1:
			continue
		var below := cell + _w
		while below < _open.size() and _open[below] < 0:
			below += _w
		var caught := below < _open.size()
		# Look on the two shoulders of the mound, clear of the jewel.
		for offset in [POUR_RADIUS, BINS - 1 - POUR_RADIUS]:
			var x: int = slot * BINS + offset
			var available := 0
			for k in range(x - POUR_RADIUS, x + POUR_RADIUS + 1):
				available += _bins[k]
			var score := available + mini(available, _fresh[slot]) + (40 if caught else 0)
			if available < (8 if caught else 14) or score <= best:
				continue
			best = score
			_stream = Trickle.new()
			_stream.bin = x
			_stream.lip = Vector2(_surface(x).x, cell / _w + 1)
			_stream.caught = caught
			_stream.gap = (below - cell) / _w - 1
			if not caught:
				_stream.gap = mini(2, _stream.gap)
			# Match the free-fall acceleration of 18 tiles/s² on the board.
			_stream.flight = roundi(HZ * sqrt(_stream.gap / 9.))


func _step_trickle() -> void:
	var s := _stream
	s.age += 1
	if s.age == s.released * POUR_INTERVAL and s.released < POUR_LIMIT:
		var x := s.bin
		for k in range(s.bin - POUR_RADIUS, s.bin + POUR_RADIUS + 1):
			if _bins[k] > _bins[x]:
				x = k
		if _bins[x] > 0:
			_erode(x)
			s.released += 1
	var arrival := s.age - s.flight
	if arrival >= 0 and arrival % POUR_INTERVAL == 0:
		var n := arrival / POUR_INTERVAL
		if s.caught and _active < LIMIT:
			var p := s.position(n, 1.)
			if n == 0:
				_puff(p, 1.)
			_launch(p, Vector2(_rng.randf_range(-1.6, 1.6), 3.2), 0, GRAIN)
		if n + 1 >= s.released:
			_stream = null


func _puff(p: Vector2, strength: float) -> void:
	var puff := Puff.new()
	puff.p = p
	puff.start = _tick
	puff.strength = strength
	_puffs.append(puff)
	_next_puff = _tick + 36


func _draw_puff(puff: Puff) -> void:
	var t := float(_tick - puff.start) / PUFF_TICKS
	var fade := (1. - t) * (1. - t)
	var r := _unit * puff.strength
	var p := puff.p * _unit
	# Two soft curls and a short fan of grit thrown off the point of contact.
	if glow:
		var extent := Vector2(.32 + .36 * t, .17 + .42 * t) * r
		for side in [-1, 1]:
			var center := p + Vector2(side * (.06 + .4 * t), -.06 - .28 * t) * r
			draw_texture_rect(glow, Rect2(center - extent, 2. * extent), false,
				Color(color, .52 * fade * smoothstep(0., .15, t)))
	for j in 8:
		var v := Vector2((j - 3.5) * .34, -1.18 - .53 * sin(j * 2.4 + puff.start))
		var at := p + (v * t + Vector2.DOWN * 1.5 * t * t) * r
		if at.y > p.y:
			continue
		draw_circle(at, _unit * (.022 + .009 * (j % 2)), Color(color.lightened(.36), fade), true, -1, true)


func _draw_trickle() -> void:
	var s := _stream
	for n in s.released:
		var t := float(s.age - n * POUR_INTERVAL) / s.flight
		if t >= 1.:
			continue
		var p := s.position(n, t) * _unit
		var light := color.lightened(.55) if n % 3 == 0 else Color("ffc462")
		var opacity := 1. if s.caught else 1. - smoothstep(.42, 1., t)
		var tail := s.position(n, maxf(0., t - 2.5 / s.flight)) * _unit
		draw_line(tail, p, Color(light, .44 * opacity), _unit * .029, true)
		draw_circle(p, _unit * .024, Color(light, opacity), true, -1, true)
		var dust := Vector2(sin(n * 7.5) * (.035 + .14 * t), -.065 * t)
		draw_circle(p + dust * _unit, _unit * .017, Color(color, .83 * opacity), true, -1, true)


func _draw_glint(g: Grain) -> void:
	# A few tumbling faces catch the light as they pick up speed.
	var p := g.p * _unit
	var strength := smoothstep(1.8, 5.6, g.v.y) * (.7 + .3 * sin(_tick * .09 + g.spin))
	var tail := g.v * _unit * .037
	draw_line(p, p - tail, Color(color, .46 * strength), _unit * .039, true)
	draw_line(p, p - tail * .46, Color(g.tint, .79 * strength), _unit * .049, true)
	if glow and strength > .35:
		var r := _unit * .23
		var shine := (strength - .35) / .65
		draw_texture_rect(glow, Rect2(p - Vector2.ONE * r, Vector2.ONE * r * 2.), false,
			Color(color, .54 * shine))
		var beam := Vector2.RIGHT * _unit * .094 * shine
		draw_line(p - beam, p + beam, Color(Color.WHITE, shine), _unit * .022, true)
		beam = beam.orthogonal() * 1.25
		draw_line(p - beam, p + beam, Color(Color.WHITE, shine), _unit * .022, true)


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
	if _stream:
		_draw_trickle()
	for puff in _puffs:
		_draw_puff(puff)
	for i in _active:
		var g := _grains[i]
		var axis := g.axis + g.v * 0.0017
		if g.bright and g.v.y > 1.8 and _tick > g.release_tick:
			_draw_glint(g)
		draw_line((g.p - axis) * _unit, (g.p + axis) * _unit, g.tint, g.width)
