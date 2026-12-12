extends "res://scripts/art.gd"
## Board input stays locked only while an atomic move is being shown.
## Model state and the last saved position are already at the end of the move.

signal request(a: int, b: int)
signal hud_changed
signal impact(strength: float)
signal settled

const Board := preload("res://scripts/board.gd")
const SAND_TRAVEL := .15
const SAND_CRACK := [Vector2(-.48,.14),Vector2(-.32,.41),Vector2(-.16,.32),
	Vector2(-.11,.43),Vector2(.23,.30),Vector2(.38,.46)]
enum { IDLE, DEAL, SWAP, REJECT, FLASH, FALL, MIX, FINISH, CHARGE }

var board: Board
var audio: Node
var reduced := false
var auto_hint := true
var unit := 88.0
var tiles := []
var sand := []
var goals := []
var shown_score := 0
var move_origin := Vector2.ZERO
var bonus_age := 0.0
var _bonus_round := 0
var _bonus := false
var state := IDLE
var selected := -1
var hint := []
var idle := 0.0
var banner := ""
var banner_time := 0.0
var banner_total := 0.0
var banner_color := GOLD
var _floor := preload("res://scripts/floor.gd").new()
var grains := preload("res://scripts/sand.gd").new()
var _shine := ShaderMaterial.new()
var _forge_sound := false
var _landed := false
var _pull := Vector2.ZERO
var _hold := 0.0
var _afterglow := 0.0
var _rim_glow := 0.0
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
var _sand_sources := {}
var _sand_waves := 0
var _old_score := 0
var _reversed := []
var _rewind := 0.0
var goal_targets := {}
var _flights := []
var _idle_frame := 0.0
var _replay := false
var _glow := GradientTexture2D.new()


func _ready() -> void:
	_floor.show_behind_parent = true
	add_child(_floor)
	add_child(grains)
	_shine.shader = preload("res://scripts/shaders/jewels.gdshader")
	material = _shine
	_glow.width = 128
	_glow.height = 128
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5,0.5)
	_glow.fill_to = Vector2(1,0.5)
	_glow.gradient = Gradient.new()
	_glow.gradient.offsets = PackedFloat32Array([0,0.33,1])
	_glow.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.52),Color(1,1,1,0)])


func attach(b: Board, enter := true) -> void:
	_bonus = false
	_rim_glow = 0.0
	bonus_age = 0
	_bonus_round = 0
	_rewind = 0
	_reversed = []
	board = b
	_replay = false
	tiles = board.cells.duplicate()
	sand = board.sand.duplicate()
	goals = board.goals.duplicate(true)
	shown_score = b.score
	_depth = 0
	_wave = {}
	_waves = []
	_sand_sources.clear()
	_flights.clear()
	banner_time = 0
	cancel_touch()
	_forget_hint()
	_phase(DEAL if enter else IDLE,0.48)
	_style_floor()
	queue_redraw()


func rewind(b: Board) -> void:
	var outgoing := tiles
	attach(b,false)
	_reversed = outgoing
	_rewind = 0.31


func layout(origin: Vector2, pitch: float) -> void:
	position = origin
	unit = pitch
	_style_floor()
	queue_redraw()


func _style_floor() -> void:
	if board == null:
		return
	_floor.setup(board.w,unit,tiles,sand,look)
	grains.setup(board.w, board.h, unit, tiles)
	grains.color = Styles.LIGHT[look]
	grains.reduced = reduced
	_shine.set_shader_parameter("glint",Styles.LIGHT[look])
	_shine.set_shader_parameter("lacquer",float(look>0))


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
	_pull = Vector2.ZERO


func _forget_hint() -> void:
	hint = []
	idle = 0


func press(pos: Vector2) -> void:
	if state != IDLE:
		return
	_forget_hint()
	_touch = at(pos)
	_anchor = pos
	_hold = 0.0
	_pull = Vector2.ZERO
	if _touch < 0:
		selected = -1
	queue_redraw()


func drag(pos: Vector2) -> void:
	if _touch < 0 or state != IDLE:
		return
	var shift := pos-_anchor
	_pull = shift.limit_length(unit*.27)*0.75
	queue_redraw()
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


func bonus_active() -> bool:
	return _bonus and state != IDLE


func firing_stock() -> bool:
	return _bonus and _wave.spent == 0


func skip_bonus() -> void:
	if not bonus_active():
		return
	attach(board,false)
	set_process(true)
	hud_changed.emit()
	settled.emit()


func moves_display() -> int:
	if not _bonus:
		return board.left()
	if state != CHARGE or _wave.spent == 0:
		return _wave.left
	var t := clampf(_elapsed/_length,0,1)
	var count: int = _wave.spent
	return _wave.left+count-clampi(ceili((t-.06)*count/.43),0,count)


func _charge() -> void:
	# An extra beat between the last player cascade and the automatic
	# blasts. Throw one miniature sun from the counter per unspent turn.
	_wave = _waves[_depth]
	if not _bonus:
		_bonus = true
		bonus_age = 0
		banner_time = 0
	_bonus_round += 1
	var count: int = _wave.spent
	var duration := 0.36 if count==0 else 0.42+minf(0.19,0.028*count)
	_phase(CHARGE,duration)
	audio.play("bonus" if _bonus_round==1 else "charge")
	hud_changed.emit()


func _flash() -> void:
	_wave = _waves[_depth]
	_depth += 1
	tiles = _wave.before
	var combo: String = _wave.combo
	var firing: Array = _wave.fired
	var duration := 0.23 if _wave.created.is_empty() else 0.405
	_forge_sound = false
	if not firing.is_empty():
		duration = 0.38
		for event in firing:
			if event[1] >= Board.SEEKER:
				duration = 0.49
		duration += minf(0.22,0.055*(firing.size()-1))
	if _bonus:
		duration = 0.48 if _wave.spent==0 else 0.36
	elif not combo.is_empty():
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
	_trace_sand()
	_afterglow = minf(1,0.12*_depth+.025*_hit.size())
	impact.emit(_afterglow)
	grains.burst(_wave.hits,_depth,not combo.is_empty() or _bonus)
	audio.cascade(_bonus_round+2 if _bonus else _depth,_hit.size(),_wave.created.size(),firing.size(),not combo.is_empty())
	_phase(FLASH,duration)
	if _bonus:
		hud_changed.emit()


func _trace_sand() -> void:
	_sand_sources.clear()
	if reduced or sand == _wave.sand:
		return
	# Follow the actual layer changes. Even a tile between two matches
	# loses just one layer, so give it a single incoming pulse.
	for i in sand.size():
		if sand[i] <= _wave.sand[i] or _hit.has(i):
			continue
		for direction in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			var source := at(center(i)+direction*unit)
			if _hit.has(source):
				_sand_sources[i] = source
				break
	if not _sand_sources.is_empty() and not _replay:
		_sand_waves += 1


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
		_floor.layers = sand
		_floor.queue_redraw()
	hud_changed.emit()
	_landed = false
	_drops.clear()
	var distance := 1
	for pair in _wave.falls:
		var rows: int = (pair[1]/board.w)-(pair[0]/board.w)
		_drops[pair[1]] = rows
		distance = maxi(distance,rows)
	if _wave.shuffled and not _bonus:
		announce("Fresh jewels",1.4,JADE)
		audio.play("reshuffle")
		_phase(MIX,0.52)
	elif _bonus:
		_phase(MIX if _wave.shuffled else FALL,0.32)
	else:
		_phase(FALL,0.212+sqrt(distance)*0.077)


func _step() -> void:
	match state:
		DEAL, REJECT:
			_phase(IDLE,0)
			hud_changed.emit()
		SWAP, CHARGE:
			_flash()
		FLASH:
			_fall()
		FALL, MIX:
			if not _landed:
				audio.play("land")
			if _depth < _waves.size() and _waves[_depth].get("bonus",false):
				_charge()
			elif _depth < _waves.size():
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
	if _rewind>0:
		_rewind = maxf(0.,_rewind-delta)
		queue_redraw()
	_hold += delta
	_afterglow = maxf(0,_afterglow-delta*1.5)
	var lit := (_depth >= 3 or _bonus) and state in [FLASH,FALL,MIX,CHARGE]
	_rim_glow = move_toward(_rim_glow,1.0 if lit else 0.0,delta*2.0)
	_shine.set_shader_parameter("tempo",clock)
	_shine.set_shader_parameter("surge",0.0 if reduced else _afterglow)
	if state == FLASH and not _forge_sound and not _wave.created.is_empty() and _elapsed+delta >= _length*.58:
		audio.play("forge")
		_forge_sound = true
	if state == FALL and not _landed and _elapsed+delta >= _length*.66:
		_landed = true
		audio.play("land")
	if banner_time > 0:
		banner_time = maxf(0,banner_time-delta)
		if banner_time<.17 or banner_total-banner_time<.24:
			hud_changed.emit()
	if state != IDLE:
		_elapsed += delta
		if _bonus:
			bonus_age += delta
			hud_changed.emit()
		elif state == FALL and not reduced:
			hud_changed.emit()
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


func score_display() -> int:
	if state!=FALL or reduced:
		return shown_score
	var u := smoothstep(0.,0.87,_elapsed/_length)
	return roundi(lerpf(_old_score,shown_score,u))


func _aura(p: Vector2, radius: float, color: Color) -> void:
	draw_texture_rect(_glow,Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),false,color)


func _draw() -> void:
	if board == null:
		return
	var t := minf(1.0,_elapsed/maxf(_length,0.001))
	var pulse := 0.5 + sin(clock*5.5)*0.5
	var special := state == SWAP or state == REJECT
	var focus := _touch if _touch != -1 else selected
	var size := unit*0.845
	# Keep the fractures and dust underneath surviving jewels.
	var sand_time := 0.0
	if not _sand_sources.is_empty() and state in [FLASH,FALL,MIX]:
		# The floor changes at the start of gravity. Work back from that
		# instant so long power combos and short matches have the same cue.
		sand_time = (_elapsed - _length if state == FLASH else _elapsed) / (1.3 if _replay else 1.0)
		_sand_impact(sand_time)
	for i in tiles.size():
		var code: int = tiles[i]
		if code < 0 or (special and (i == _a or i == _b)):
			continue
		var pos := center(i)
		var scale_by := 1.0
		var tint := Color.WHITE
		var stretch := Vector2.ONE
		if state == IDLE:
			if _rewind>0 and _reversed[i]!=code:
				var restore := smoothstep(0.,.77,1.-_rewind/.31-.18*(1.-pos.y/(unit*board.h)))
				var shift := 0.0 if reduced else unit*.27
				jewel(pos+Vector2(0,-restore*shift),_reversed[i],size,Color(1,1,1,1-restore))
				tint.a = restore
				pos.y += shift*(1.-restore)
				if not reduced:
					scale_by = 1.+.22*sin(PI*restore)
			if i == focus or i in hint:
				var c := LIGHT if i == focus else JADE
				var select := Rect2(pos-Vector2.ONE*unit*0.5,Vector2.ONE*unit).grow(-2)
				glass(select,unit*.19,Color(c,0.18),Color(c,0.74+pulse*0.26),3)
				if i == _touch and not reduced:
					pos += _pull
					var grip := sin(minf(1,_hold/.17)*PI)
					stretch = Vector2(1+.16*grip,1-.13*grip)
				scale_by = 1.085 if i == focus else 0.95+pulse*0.12
			if code >= 10:
				scale_by *= 0.91+pulse*0.07
				pos.y += (pulse-.5)*unit*.047
		elif state == CHARGE:
			var index: int = _wave.sources.find(i)
			if code >= 10 or index >= 0:
				var phase := smoothstep(0.,1.,t) if code>=10 else _flight_time(index,t)
				var strength := smoothstep(.63,1.,phase)
				_aura(pos,unit*(.59+.58*strength),Color(GOLD,.23+.57*strength))
				if not reduced:
					scale_by += .16*strength
					stretch = Vector2(1.+.12*strength,1.-.11*strength)
					for j in 3:
						var v := Vector2.from_angle(j*TAU/3.+phase*1.7)
						sparkle(pos+unit*(.85-.47*phase)*v,unit*.16*phase,LIGHT)
		elif state in [DEAL,MIX]:
			var delay := 0.26*float(i/board.w)/board.h + 0.12*absf((i%board.w+0.5)/board.w-0.5)
			var show := clampf((t-delay)/.66,0,1)
			tint.a = smoothstep(0,.58,show)
			if not reduced:
				scale_by = 1.0-pow(1.0-show,3.0)+.145*sin(show*TAU-PI*.62)*sin(PI*show)
				pos.y -= unit*(1-show)*(1-show)*0.73
				stretch = Vector2(1+.135*sin(show*PI),1-.09*sin(show*PI))
		elif state == FLASH and _hit.has(i):
			var stagger := minf(.17,float(i%board.w+i/board.w)*.014)
			var ht := clampf((t-stagger)/(1.-stagger),0.,1.)
			if reduced:
				tint.a = 1.-ht
			elif _wave.forge.has(i):
				# Siphon all matched stones into the actual spawning cell.
				var destination := center(_wave.forge[i])
				var pull := smoothstep(.08,.68,ht)
				var mid := pos.lerp(destination,pull)
				mid.y -= unit*.16*sin(pull*PI)
				_aura(mid,unit*.68,Color(FACES[code%10],.64*sin(ht*PI)))
				if i != _wave.forge[i] and ht < .68:
					var tail := pos.lerp(mid,.7)
					draw_line(tail,mid,Color(LIGHT,.65*sin(pull*PI)),unit*.094,true)
				pos = mid
				scale_by = (1.-pull)*(1.+.16*sin(ht*TAU))
			else:
				var hit_t := smoothstep(.16,.96,ht) if not _wave.fired.is_empty() else ht
				var coil := sin(PI*clampf(hit_t/.3,0.,1.))
				stretch = Vector2(1.+coil*.17,1.-coil*.16)
				var release := smoothstep(.24,.9,hit_t)
				_aura(pos,unit*(.66+release*.35),Color(FACES[code%10],sin(hit_t*PI)*.88))
				scale_by = (1.+.24*sin(release*PI*1.32))*(1.-release)
				tint = Color.WHITE.lerp(Color(1.8,1.8,1.8),release)
		elif state == FALL and _drops.has(i):
			if reduced:
				tint.a = t
			else:
				var rows: int = _drops[i]
				var lag := 0.075*fmod((i%board.w)*.738,1.)+.055*(1.-float(i/board.w)/board.h)
				var u := clampf((t-lag)/(.99-lag),0.,1.)
				var flight := minf(1.,u/.615)
				var hit := maxf(0.,(u-.615)/.385)
				var heft := minf(1.0,.42+rows*.165)
				var squash := sin(PI*minf(1.0,hit*3.55))
				var bounce := clampf((hit-.145)/.855,0.,1.)
				var echo := sin(bounce*PI)*heft
				var force := heft*(.30*squash-.14*flight*float(u<.615)-.16*sin(bounce*TAU)*(1.-bounce))
				stretch = Vector2(1.+force*.8,1.-force)
				pos.y -= unit*(rows*(1.-flight*flight)+.19*echo-.36*force)
				if pos.y < unit*.5:
					tint.a = clampf((pos.y+unit*.23)/unit/.73,0,1)
					if tint.a == 0:
						continue
				# The score-only refill may change a falling survivor to
				# prevent an endless automatic match. Dissolve it in flight.
				var origin := i-rows*board.w
				if _bonus and origin>=0 and _wave.before[origin]!=code and flight<1.:
					var mix_amount := smoothstep(.16,.84,flight)
					jewel(pos,_wave.before[origin],size,Color(1,1,1,1.-mix_amount),stretch)
					tint.a *= mix_amount
					_aura(pos,unit*.76,Color(GOLD,sin(mix_amount*PI)*.72))
				if flight>.70 and flight<1.0 and rows>1:
					jewel(pos-Vector2(0,unit*.23),code,size,Color(1,1,1,.17),stretch)
				if hit>0 and hit<.6 and rows>1:
					for d in [-1.,1.]:
						var kick := pos+Vector2(d*(.28+hit*.42),.28-sin(hit*4.2)*.22)*unit
						sparkle(kick,unit*.074*(1-hit/.6),LIGHT)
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
			var arc := (center(_a)-center(_b)).orthogonal()*.12*sin(PI*amount) if not reduced else Vector2.ZERO
			jewel(center(_b).lerp(center(_a),amount)+arc,tiles[_b],size*(1.-.08*sin(t*PI)))
		var lead := (center(_b)-center(_a)).orthogonal()*.12*sin(PI*amount) if not reduced else Vector2.ZERO
		jewel(center(_a).lerp(center(_b),amount)+lead,tiles[_a],size*(1.0+sin(t*PI)*0.16))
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
	elif state == CHARGE and not reduced:
		_send_suns(t)
	elif state == FLASH and not reduced:
		_effects(t)
		if not _sand_sources.is_empty():
			_sand_pulse(1.0 + sand_time/SAND_TRAVEL)
	elif state == FALL and not reduced:
		_flecks(t*0.53+0.47)
		_collect(t)
		var center_hit := center(_wave.hits[_wave.hits.size()/2])
		var gain := shown_score-_old_score
		if gain >= 100:
			var p := center_hit + Vector2(0,-unit*(0.16+0.47*t))
			text_at("+%d" % gain,p,36,Color(LIGHT,1-t*t),false,200,8)
	if _rim_glow > 0.0 and not reduced and not _floor.rails.is_empty():
		# Two fixed glints on the outer rim share a slow pulse across waves.
		var rim_path := _floor.rails[0]
		var fade := smoothstep(0.0,1.0,_rim_glow)
		for i in 2:
			var point := rim_path[i*rim_path.size()/2]
			var shine := fade*(.62+.38*sin(clock*2.4+i*PI))
			_aura(point,unit*.55,Color(Styles.LIGHT[look],.32*shine))
			sparkle(point,unit*(.09+.07*shine),Color(LIGHT,.8*shine))


func _sand_pulse(t: float) -> void:
	if t <= 0.0:
		return
	# Ease off after the first few examples in this session.
	var strength := lerpf(1.0,.68,smoothstep(1.,4.,_sand_waves))
	var reach := unit*(.12+.73*t)
	var width := .83-.30*t
	var light := strength*smoothstep(0.,.22,t)*(1.-smoothstep(.69,1.,t))
	for i in _sand_sources:
		var start := center(_sand_sources[i])
		var axis := start.direction_to(center(i))
		var angle := axis.angle()
		_aura(start+axis*reach,unit*.51,Color(GOLD,.85*light))
		draw_arc(start,reach,angle-width,angle+width,18,Color("ffac29",.67*light),unit*.14,true)
		draw_arc(start,reach,angle-width,angle+width,18,Color(PEARL,light),unit*.055,true)
		draw_arc(start,reach*.74,angle-width*.8,angle+width*.8,16,Color(LIGHT,.72*light),unit*.029,true)


func _sand_impact(seconds: float) -> void:
	if seconds < -.07 or seconds >= .24:
		return
	var progress := smoothstep(-.07,0.,seconds)
	var dust := maxf(0.,seconds/.24)
	var fade := 1.-dust
	for i in _sand_sources:
		var p := center(i)
		var axis := center(_sand_sources[i]).direction_to(p)
		for side: float in [-1.,1.]:
			var across := axis.orthogonal()*side
			var cloud := p+unit*(across*.35+axis*(dust-.27))
			_aura(cloud,unit*(.47+.28*dust),Color(GOLD,progress*fade))
			if seconds < 0.:
				var crack := PackedVector2Array()
				for point in SAND_CRACK:
					var x := lerpf(-.48,point.x,progress)
					crack.append(p+unit*(axis*x+across*point.y))
				draw_polyline(crack,Color("753615",progress),unit*.066,true)
				draw_polyline(crack,Color(LIGHT,progress),unit*.023,true)
			else:
				# Stable variation per chip keeps the scatter attached to the tile.
				for k in 8:
					var seed: float = i*1.7+k*4.1+side
					var offset := axis*(k*.12-.42)+across*(.37+.10*sin(seed))
					var speed := offset*(.56+.36*cos(seed))+axis*.30
					var grain := p+unit*(offset+speed*dust+Vector2.DOWN*dust*(dust-.84))
					var radius := unit*(.054+.025*cos(3.*seed))*fade
					var edge := Vector2.from_angle(seed+dust*5.)*radius
					var tint := LIGHT if k%2 else GOLD
					draw_line(grain-edge,grain+edge,Color(tint,fade),radius*1.3,true)


func _flight_time(index: int, t: float) -> float:
	var start := .06+.43*index/maxf(1.,_wave.spent)
	return clampf((t-start)/.51,0.,1.)


func _send_suns(t: float) -> void:
	for k in _wave.sources.size():
		var f := _flight_time(k,t)
		if f<=0. or f>=1.:
			continue
		var end := center(_wave.sources[k])
		var r := unit*(.10+.065*sin(f*PI))
		var start := move_origin
		var bend := Vector2(unit*(.3+k%4*.35),-unit*2.3)
		var a := start+bend
		var b := end+Vector2(-bend.x,-unit*.74)
		var head := start.bezier_interpolate(a,b,end,f)
		var prev := head
		for j in range(1,10):
			var tail := start.bezier_interpolate(a,b,end,maxf(0.,f-j*.018))
			var w := 1.-j*.10
			draw_line(prev,tail,Color(GOLD,.86*w),r*w,true)
			prev = tail
		_aura(head,r*4.9,Color(GOLD,.92))
		draw_circle(head,r,LIGHT,true,-1,true)
		sparkle(head,r*1.93,PEARL)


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
				var beam: Color = Styles.LIGHT[look]
				var heat := sin(PI*progress)
				for k in 5:
					draw_line(a,b,Color(beam,heat*(0.06+.025*k)),unit*(.88-.135*k)*heat,true)
				draw_line(a,b,Color(beam,heat),unit*.155*heat,true)
				draw_line(a,b,Color(Color.WHITE,heat),unit*.066*heat,true)
				for tip in [a,b]:
					_aura(tip,unit*.85,Color(beam,heat))
					sparkle(tip,unit*.45*heat,LIGHT)
					for k in 4:
						var shift := v.orthogonal()*(.21+.066*k)*unit*(1 if k%2==0 else -1)
						var flight := fposmod(progress*1.63+k*.64,1.)
						var at := p.lerp(tip,flight)+shift
						draw_line(at,at.lerp(p+shift,.28),Color(beam,heat*sin(PI*flight)),2.4,true)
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
			var ignite := smoothstep(.49,.84,t)
			var cone := clampf((t-.46)/.54,0.,1.)
			var accent: Color = Styles.LIGHT[look]
			_aura(pos,unit*1.38,Color(accent,sin(PI*cone)*.88))
			for k in 7:
				var v := Vector2.from_angle(k*TAU/7+cone*1.4)
				var reach := .42+.51*cone
				sparkle(pos+unit*reach*v,unit*.13*sin(cone*PI),accent)
			if ignite>.005:
				draw_circle(pos,unit*(.18+.72*cone),Color(accent,1.-cone),false,2.5,true)
				var scale_up := ignite*(1.+.24*sin(smoothstep(.12,1.,cone)*PI))
				jewel(pos,_wave.created[i],unit*.85*scale_up)
				sparkle(pos,unit*.7*sin(cone*PI),Color(PEARL,1.-cone))
		elif t > 0.42:
			sparkle(pos,unit*(1-t)*0.7,Color(LIGHT,bright))
	_flecks(t*0.47)


func _flecks(t: float) -> void:
	if t <= 0.12 or t >= 0.995:
		return
	var f := (t-0.12)/0.88
	var density := 9 if _wave.hits.size() < 12 else 4
	for idx in _wave.hits:
		if _wave.forge.has(idx):
			continue
		var origin := center(idx)
		for k in density:
			var v := Vector2.from_angle(idx*1.46+k*TAU/density+.38*sin(idx*k))
			var p := origin + v*unit*(.22+1.22*(1.-pow(1.-f,2)))*(.9+.33*sin(idx+k)) + Vector2(0,unit*.98*f*f)
			var c: Color = Styles.LIGHT[look] if k%2 else FACES[_wave.before[idx]%10]
			var radius := unit*(.087 if k%2 else .146)*(1.-f)
			if k%2:
				match look:
					1,6: sparkle(p,radius*1.65,c)
					5: draw_circle(p,radius*1.42,c,false,1.6,true)
					2: draw_line(p-v*radius*2,p+v*radius*2,c,radius,true)
					_: lozenge(p,radius*.67,radius,Color(c,1.-f*f))
			else:
				# Spinning shards have a bright fractured edge and darker back face.
				var a := v.rotated(f*(5.+k))*radius
				var b := a.orthogonal()*(.44+.22*sin(k+f*7))
				draw_primitive(PackedVector2Array([p+a,p+b,p-a*.83,p-b*.56]),
					PackedColorArray([c.lightened(.66),c,c.darkened(.36),c]),PackedVector2Array())
