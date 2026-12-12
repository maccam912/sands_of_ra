extends "res://scripts/art.gd"
## Board input stays locked only while an atomic move is being shown.
## Model state and the last saved position are already at the end of the move.

signal request(a: int, b: int)
signal hud_changed
signal settled

const Board := preload("res://scripts/board.gd")
enum { IDLE, DEAL, SWAP, REJECT, FLASH, FALL, MIX, FINISH }

var board: Board
var audio: Node
var reduced := false
var auto_hint := true
var unit := 88.0
var tiles := []
var sand := []
var goals := []
var shown_score := 0
var state := IDLE
var selected := -1
var hint := []
var idle := 0.0
var banner := ""
var banner_time := 0.0
var banner_total := 0.0
var banner_color := GOLD
var _floor := Node2D.new()
var _touch := -1
var _anchor := Vector2.ZERO
var _elapsed := 0.0
var _length := 0.0
var _a := 0
var _b := 0
var _waves := []
var _depth := 0
var _wave := {}
var _drops := {}
var _hit := {}
var _old_score := 0
var goal_targets := {}
var _flights := []
var _idle_frame := 0.0
var _replay := false
var _glow := GradientTexture2D.new()


func _ready() -> void:
	_floor.show_behind_parent = true
	add_child(_floor)
	_floor.draw.connect(_draw_floor)
	_glow.width = 128
	_glow.height = 128
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5,0.5)
	_glow.fill_to = Vector2(1,0.5)
	_glow.gradient = Gradient.new()
	_glow.gradient.offsets = PackedFloat32Array([0,0.33,1])
	_glow.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.52),Color(1,1,1,0)])


func attach(b: Board, enter := true) -> void:
	board = b
	_replay = false
	tiles = board.cells.duplicate()
	sand = board.sand.duplicate()
	goals = board.goals.duplicate(true)
	shown_score = b.score
	_depth = 0
	_wave = {}
	_waves = []
	_flights.clear()
	banner_time = 0
	cancel_touch()
	_forget_hint()
	_phase(DEAL if enter else IDLE,0.48)
	_floor.queue_redraw()
	queue_redraw()


func layout(origin: Vector2, pitch: float) -> void:
	position = origin
	unit = pitch
	_floor.queue_redraw()
	queue_redraw()


func center(i: int) -> Vector2:
	return Vector2((i%board.w)+0.5,(i/board.w)+0.5)*unit


func at(pos: Vector2) -> int:
	var grid := Vector2i((pos/unit).floor())
	if grid.x < 0 or grid.y < 0 or grid.x >= board.w or grid.y >= board.h:
		return -1
	var i := grid.y*board.w+grid.x
	return i if tiles[i] >= 0 else -1


func cancel_touch() -> void:
	_touch = -1
	selected = -1


func _forget_hint() -> void:
	hint = []
	idle = 0


func press(pos: Vector2) -> void:
	if state != IDLE:
		return
	_forget_hint()
	_touch = at(pos)
	_anchor = pos
	if _touch < 0:
		selected = -1
	queue_redraw()


func drag(pos: Vector2) -> void:
	if _touch < 0 or state != IDLE:
		return
	var shift := pos-_anchor
	if shift.length() < 0.29*unit:
		return
	var v := Vector2(signf(shift.x),0) if absf(shift.x)>absf(shift.y) else Vector2(0,signf(shift.y))
	var origin := _touch
	var neighbor := at(center(origin)+v*unit)
	cancel_touch()
	if neighbor >= 0:
		request.emit(origin,neighbor)
	else:
		audio.play("invalid")
	queue_redraw()


func release(pos: Vector2) -> void:
	drag(pos)
	if _touch < 0 or state != IDLE:
		return
	var origin := _touch
	_touch = -1
	if selected != -1 and center(origin).distance_to(center(selected)) < unit*1.1 and selected != origin:
		request.emit(selected,origin)
	elif tiles[origin] >= 10:
		request.emit(origin,origin)
	else:
		selected = -1 if selected == origin else origin
		audio.play("select")
	queue_redraw()


func show_hint(manual := true) -> void:
	if state != IDLE:
		return
	cancel_touch()
	hint = board.hint()
	if manual:
		audio.play("hint")
	queue_redraw()


func play(a: int, b: int, waves: Array, replay := false) -> void:
	_forget_hint()
	cancel_touch()
	_a = a
	_b = b
	_depth = 0
	_replay = replay
	_waves = waves
	_phase(REJECT if waves.is_empty() else SWAP,0.26 if waves.is_empty() else (0.54 if replay else 0.145))
	audio.play("invalid" if waves.is_empty() else "swap")
	queue_redraw()


func announce(message: String, duration := 1.55, color := GOLD) -> void:
	banner = message
	banner_time = duration
	banner_total = duration
	banner_color = color
	hud_changed.emit()


func _phase(next: int, seconds: float) -> void:
	state = next
	_elapsed = 0
	_length = seconds * (0.55 if reduced else 1.0) * (1.3 if _replay else 1.0)


func _flash() -> void:
	_wave = _waves[_depth]
	_depth += 1
	tiles = _wave.before
	var combo: String = _wave.combo
	var firing: Array = _wave.fired
	var duration := 0.205
	if not firing.is_empty():
		duration = 0.38
		for event in firing:
			if event[1] >= Board.SEEKER:
				duration = 0.49
		duration += minf(0.22,0.055*(firing.size()-1))
	if not combo.is_empty():
		duration = 0.65 if firing.size() < 7 else 0.83
		announce(COMBOS[combo],1.25,LIGHT)
	elif _depth > 1:
		var title := "Cascade" if _depth < 4 else ("Radiant" if _depth < 7 else "Divine")
		announce("%s  ×%d" % [title,_depth],1.25,JADE if _depth < 4 else LIGHT)
	elif not _wave.created.is_empty():
		announce(POWERS[_wave.created.values()[0]/10]+" formed",1.15)
	elif not firing.is_empty():
		announce(POWERS[firing[0][1]],0.88)
	_hit.clear()
	for i in _wave.hits:
		_hit[i] = true
	audio.cascade(_depth,_hit.size(),_wave.created.size(),firing.size(),not combo.is_empty())
	_phase(FLASH,duration)


func _fall() -> void:
	tiles = _wave.after
	_old_score = shown_score
	shown_score = _wave.score
	_flights.clear()
	for i in goals.size():
		var g: Dictionary = goals[i]
		if not reduced and g.kind == "collect" and goal_targets.has(g.color):
			var count := mini(_wave.goals[i].done - g.done, 4)
			for idx in _wave.hits:
				if count <= 0:
					break
				if _wave.before[idx]%10 == g.color:
					_flights.append([center(idx), goal_targets[g.color], g.color])
					count -= 1
		if goals[i].done < goals[i].need and _wave.goals[i].done >= goals[i].need:
			audio.play("goal")
	goals = _wave.goals
	if sand != _wave.sand:
		sand = _wave.sand
		_floor.queue_redraw()
	hud_changed.emit()
	_drops.clear()
	var distance := 1
	for pair in _wave.falls:
		var rows: int = (pair[1]/board.w)-(pair[0]/board.w)
		_drops[pair[1]] = rows
		distance = maxi(distance,rows)
	if _wave.shuffled:
		announce("Fresh jewels",1.4,JADE)
		audio.play("reshuffle")
		_phase(MIX,0.52)
	else:
		_phase(FALL,0.20+sqrt(distance)*0.07)


func _step() -> void:
	match state:
		DEAL, REJECT:
			_phase(IDLE,0)
			hud_changed.emit()
		SWAP:
			_flash()
		FLASH:
			_fall()
		FALL, MIX:
			audio.play("land")
			if _depth < _waves.size():
				_flash()
			elif board.won():
				_phase(FINISH,0.52)
			else:
				_phase(IDLE,0)
				settled.emit()
		FINISH:
			_phase(IDLE,0)
			settled.emit()


func _process(delta: float) -> void:
	if not visible or board == null:
		return
	clock += delta if not reduced else 0.0
	if banner_time > 0:
		banner_time = maxf(0,banner_time-delta)
		if banner_time == 0:
			hud_changed.emit()
	if state != IDLE:
		_elapsed += delta
		if _elapsed >= _length:
			_step()
		queue_redraw()
		return
	idle += delta
	if auto_hint and idle > (1.2 if board.level == 1 and board.moves == 0 else 12.0) and hint.is_empty() and selected < 0 and _touch < 0:
		show_hint(false)
	_idle_frame += delta
	if not reduced and _idle_frame >= 1.0/30:
		_idle_frame = 0
		queue_redraw()


func _draw_floor() -> void:
	if board == null:
		return
	var extent := Vector2(board.w,board.h)*unit
	var r := Rect2(Vector2.ZERO,extent)
	var f := _floor
	# A double inlaid rail with lapis and turquoise corner studs.
	f.draw_rect(r.grow(17),Color("060f1c"))
	f.draw_rect(r.grow(15),Color("cd8a3d"),false,3)
	f.draw_rect(r.grow(11),Color("ffd97a"),false,2)
	f.draw_rect(r.grow(7),Color("155060"),false,5)
	f.draw_rect(r.grow(4),Color("bb853f"),false,2)
	for corner in [Vector2.ZERO,Vector2(extent.x,0),extent,Vector2(0,extent.y)]:
		var side: Vector2 = (corner-extent*0.5).sign()
		var anchor: Vector2 = corner+side*10.0
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			f.draw_line(anchor,anchor-axis*side*45,GOLD,5,true)
			f.draw_line(anchor-axis*side*50,anchor-axis*side*61,JADE,5,true)
		f.draw_circle(anchor,11,BRONZE)
		f.draw_circle(anchor,9,LIGHT)
		f.draw_circle(anchor,6,Color("047d8b"))
		f.draw_circle(anchor-Vector2(1,1),3,JADE)
	for i in tiles.size():
		var p := center(i)
		if tiles[i] < 0:
			f.draw_circle(p,unit*0.12,Color("15303a"),false,1.6,true)
			f.draw_circle(p,unit*0.05,Color("15303a"))
			continue
		var rect := Rect2(p-Vector2.ONE*unit*0.5,Vector2.ONE*unit).grow(-1)
		var even := (i/board.w + i%board.w)%2 == 0
		var color := Color("17485b") if even else Color("12374c")
		if sand[i]:
			color = Color("c38140") if sand[i] == 1 else Color("f7c86b")
		f.draw_rect(rect,color)
		f.draw_line(rect.position,rect.position+Vector2(rect.size.x,0),Color("ffffff14"),2)
		if sand[i]:
			f.draw_rect(rect.grow(-2),LIGHT,false,3)
			for k in 13:
				var dot := Vector2(fmod(k*0.618,1),fmod(k*0.732,1))
				f.draw_circle(rect.position+rect.size*dot,1.9,Color("ffe495"))
			if sand[i] > 1:
				f.draw_rect(rect.grow(-7),BRONZE,false,3)


func _aura(p: Vector2, radius: float, color: Color) -> void:
	draw_texture_rect(_glow,Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),false,color)


func _draw() -> void:
	if board == null:
		return
	var t := minf(1.0,_elapsed/maxf(_length,0.001))
	var pulse := 0.5 + sin(clock*5.5)*0.5
	var special := state == SWAP or state == REJECT
	var focus := _touch if _touch != -1 else selected
	var size := unit*0.825
	for i in tiles.size():
		var code: int = tiles[i]
		if code < 0 or (special and (i == _a or i == _b)):
			continue
		var pos := center(i)
		var scale_by := 1.0
		var tint := Color.WHITE
		var stretch := Vector2.ONE
		if state == IDLE:
			if i == focus or i in hint:
				var c := LIGHT if i == focus else JADE
				var select := Rect2(pos-Vector2.ONE*unit*0.5,Vector2.ONE*unit).grow(-2)
				draw_rect(select,Color(c,0.22))
				draw_rect(select,Color(c,0.7+pulse*0.3),false,4.0,true)
				scale_by = 1.06 if i == focus else 0.92+pulse*0.11
			if code >= 10:
				scale_by *= 0.92+pulse*0.055
		elif state in [DEAL,MIX]:
			var show := clampf((t-0.36*(i/board.w)/float(board.h))/0.64,0,1)
			tint.a = show
			if not reduced:
				scale_by = 1-pow(1-show,3)+0.11*sin(PI*show)
				pos.y -= unit*(1-show)*0.4
		elif state == FLASH and _hit.has(i):
			var hit_t := clampf((t-0.22)/0.78,0.0,1.0) if not _wave.fired.is_empty() else t
			if reduced:
				tint.a = 1.0-hit_t
			else:
				_aura(pos,unit*0.86,Color(FACES[code%10],sin(hit_t*PI)*0.91))
				scale_by = (1+0.2*sin(hit_t*PI))*maxf(0,1.0-pow(hit_t*1.32,3))
				tint = Color.WHITE*(1.0+hit_t)
				tint.a = 1
		elif state == FALL and _drops.has(i):
			if reduced:
				tint.a = t
			else:
				var delay := 0.06*fmod(i*0.614,1)
				var progress := clampf((t-delay)/0.77,0,1)
				pos.y -= unit*_drops[i]*(1.0-progress*progress)
				var rebound := clampf((t-delay-0.77)/0.17,0,1)
				pos.y -= 0.078*unit*sin(rebound*PI)
				stretch = Vector2(1,1.0+0.09*progress-0.09*rebound)
				if pos.y < unit*0.5:
					tint.a = clampf((pos.y+unit*0.25)/unit/0.75,0,1)
					if tint.a == 0:
						continue
		elif state == FINISH and not reduced:
			var wave := clampf(3.2*t-1.9*float(i)/tiles.size(),0,1)
			scale_by += 0.13*sin(wave*PI)
		jewel(pos,code,size*scale_by,tint,stretch)
	if special:
		if _replay:
			for i in [_a,_b]:
				draw_rect(Rect2(center(i)-Vector2.ONE*unit*0.5,Vector2.ONE*unit).grow(-2),JADE,false,4,true)
			t = smoothstep(0.57,1.0,t)
		var amount := sin(t*PI)*0.72 if state==REJECT else smoothstep(0,1,t)
		if _a != _b:
			jewel(center(_b).lerp(center(_a),amount),tiles[_b],size)
		jewel(center(_a).lerp(center(_b),amount),tiles[_a],size*(1.0+sin(t*PI)*0.12))
	elif state == IDLE and not hint.is_empty():
		if hint[0] != hint[1]:
			var a := center(hint[0])
			var b := center(hint[1])
			var v := (b-a).normalized()
			var mid := a.lerp(b,0.48+0.10*pulse)
			var tail := mid-v*unit*0.12
			var tip := mid+v*unit*0.12
			for pass_i in 2:
				var c := PEARL if pass_i else INK
				var thick := 5 if pass_i else 10
				draw_line(tail-v*unit*0.09,tip,c,thick,true)
				draw_polyline(PackedVector2Array([tail+v.orthogonal()*unit*0.17,tip,tail-v.orthogonal()*unit*0.17]),c,thick,true)
		else:
			draw_circle(center(hint[0]),unit*(0.35+pulse*0.16),PEARL,false,3,true)
	elif state == FLASH and not reduced:
		_effects(t)
	elif state == FALL and not reduced:
		_flecks(t*0.53+0.47)
		_collect(t)
		var center_hit := center(_wave.hits[_wave.hits.size()/2])
		var gain := shown_score-_old_score
		if gain >= 100:
			var p := center_hit + Vector2(0,-unit*(0.16+0.47*t))
			text_at("+%d" % gain,p,36,Color(LIGHT,1-t*t),false,200,8)
	if state in [FLASH,FALL] and _depth >= 3 and not reduced:
		var color := Color(GOLD if _depth < 5 else JADE,0.78)
		var amount := t*0.5 + (0.5 if state == FALL else 0.0)
		var extent := unit*Vector2(board.w,board.h)
		for d in [-1,1]:
			var start := Vector2(extent.x/2,-11)
			var travel := Vector2(d*(extent.x/2+11),extent.y+22)
			var sweep := start + travel * Vector2(clampf(amount*3.5,0,1),smoothstep(0.28,1,amount))
			_aura(sweep,unit*0.81,color)
			sparkle(sweep,unit*0.24,LIGHT)


func _collect(t: float) -> void:
	for i in _flights.size():
		var flight: Array = _flights[i]
		var a: Vector2 = flight[0]
		var b: Vector2 = flight[1]
		var f := clampf((t - 0.055*(i%4))/0.835,0,1)
		var pos := a.lerp(b,f*f) + Vector2(sin(PI*f)*unit*(0.68 if a.x > b.x else -0.68),-sin(PI*f)*unit)
		_aura(pos,unit*0.41,Color(LIGHT,sin(PI*f)))
		jewel(pos,flight[2],unit*(0.40-0.19*f),Color(Color.WHITE,sin(PI*f)))
		if f > 0.85:
			sparkle(b,unit*0.4*(1-f)/0.15,LIGHT)


func _effects(t: float) -> void:
	var bright := sin(PI*t)
	for j in _wave.fired.size():
		var event: Array = _wave.fired[j]
		var delay := 0.0
		if _wave.fired.size() > 1:
			delay = 0.36*float(j)/(_wave.fired.size()-1)
			if _wave.combo in ["1+3","2+3","1+1","1+2","2+2"]:
				delay *= 0.32
		if t <= delay:
			continue
		var progress := (t-delay)/(1-delay)
		var burn := clampf(progress*2.4,0,1)
		var p := center(event[0])
		var main := Color(LIGHT,sin(PI*progress))
		match event[1]:
			1,2:
				var v := Vector2.RIGHT if event[1] == 1 else Vector2.DOWN
				var end := Vector2(board.w,board.h)*unit
				var a := p-v*p*burn
				var b := p+v*(end-p)*burn
				draw_line(a,b,Color("ffb723",bright*0.4),unit*0.59*bright,true)
				draw_line(a,b,main,unit*0.21*bright,true)
				draw_line(a,b,Color(Color.WHITE,bright),unit*0.075*bright,true)
			3:
				var radius := (2.5 if _wave.combo=="3+3" else 1.55)*unit*sqrt(progress)
				_aura(p,radius*1.25,Color("ffa92b",bright*0.92))
				draw_arc(p,radius,0,TAU,60,main,6*bright+0.5,true)
				draw_arc(p,radius*0.79,0,TAU,48,Color("ffb730",bright),3,true)
			4:
				var dest := center(event[2])
				var u := minf(progress*1.85,1)
				for k in range(7,-1,-1):
					var f := maxf(0,u-0.037*k)
					var pt := p.lerp(dest,f)-Vector2(0,sin(f*PI)*unit*0.91)
					draw_circle(pt,unit*(0.133-0.016*k),main)
					if k==0:
						_aura(pt,unit*0.75,main)
						sparkle(pt,unit*0.34,Color(Color.WHITE,bright))
			5:
				for idx in _wave.hits:
					var target := center(idx)
					draw_line(p,p.lerp(target,burn),Color(FACES[_wave.before[idx]%10],bright*0.9),4,true)
				_aura(p,unit*1.95,main)
	for i in _wave.hits:
		var pos := center(i)
		if _wave.created.has(i):
			_aura(pos,unit,Color(GOLD,t))
			sparkle(pos,unit*0.56*t,PEARL)
		elif t > 0.42:
			sparkle(pos,unit*(1-t)*0.7,Color(LIGHT,bright))
	_flecks(t*0.47)


func _flecks(t: float) -> void:
	if t <= 0.12 or t >= 0.995:
		return
	var f := (t-0.12)/0.88
	var density := 7 if _wave.hits.size() < 12 else 4
	for idx in _wave.hits:
		var origin := center(idx)
		for k in density:
			var v := Vector2.from_angle(idx*1.46+k*TAU/density)
			var p := origin + v*unit*(0.3+0.88*f)*(0.8+0.24*sin(idx+k)) + Vector2(0,unit*0.57*f*f)
			var c: Color = LIGHT if k%2 else FACES[_wave.before[idx]%10]
			var radius := unit*(0.073 if k%2 else 0.108)*(1.0-f)
			lozenge(p,radius*0.67,radius,Color(c,1.0-f*f))
