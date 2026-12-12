extends "res://scripts/art.gd"

const Board := preload("res://scripts/board.gd")
const Finale := preload("res://scripts/finale.gd")
const Profile := preload("res://scripts/profile.gd")
const Refresh := preload("res://scripts/refresh.gd")
const LABELS := {
	"collect": "Collect", "clear": "Clear gems", "fire": "Fire powers",
	"make": "Make powers", "sand": "Clear sand", "score": "Score", "cascade": "Cascades",
}
const TIPS := {
	"collect": "Match or blast the jewels shown above.",
	"clear": "Match jewels or use powers to clear them.",
	"sand": "Match on or beside the golden sand.",
	"make": "Match four in a line or a square to make a power.",
	"fire": "Tap a power or swipe it onto a neighbor.",
	"cascade": "Each new match as jewels fall counts as a cascade.",
	"score": "Longer cascades multiply your points.",
}

var profile := Profile.new()
var board := Board.new()
var audio := preload("res://scripts/audio.gd").new()
var field := preload("res://scripts/playfield.gd").new()
var menus := preload("res://scripts/menus.gd").new()
var passage := preload("res://scripts/passage.gd").new()
var sky := preload("res://scripts/scenery.gd").new()
var history := []
var highlight := {}
var bonus_score := 0
var bonus_powers := 0
var watching := false
var playing := false
var save_failed := false
var height := 1280.0
var top := 0.0
var canvas := Rect2(0,0,720,1280)
var board_top := 0.0
var board_end := 0.0
var _finger := -1
var _down := ""
var _home_frame := 0.0
var _pending_pause := false


func _ready() -> void:
	Engine.max_fps = 120
	Refresh.request_120()
	profile.load_data()
	add_child(sky)
	add_child(audio)
	add_child(field)
	add_child(menus.shade)
	add_child(menus)
	add_child(passage)
	field.impact.connect(_illuminate)
	field.visible = false
	field.audio = audio
	field.request.connect(_move)
	field.hud_changed.connect(queue_redraw)
	field.settled.connect(_settled)
	menus.game = self
	apply_settings()
	_layout()
	modulate.a = 0
	create_tween().tween_property(self,"modulate:a",1.0,0.35)
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var view := get_viewport_rect().size
	position = Vector2((view.x-720)*0.5,0)
	canvas = Rect2(-position,view)
	top = 0
	height = view.y
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var screen := DisplayServer.screen_get_size()
		var factor := view.y/maxf(screen.y,1)
		if safe.size.y > 0:
			top = clampf(safe.position.y*factor,0,90)
			height -= clampf((screen.y-safe.end.y)*factor,0,70)
	menus.shade.position = canvas.position
	menus.shade.size = canvas.size
	menus.resize()
	passage.position = canvas.position
	passage.size = canvas.size
	sky.setup(canvas,board.level if playing else 0,look,profile.reduced)
	if playing:
		var available := height-top
		var pitch := minf(666.0 / board.w,(available-523.0)/board.h)
		var slack := available-pitch*board.h
		board_top = top+slack*0.542
		board_end = board_top+pitch*board.h
		field.layout(Vector2(360-pitch*board.w/2,board_top),pitch)
	queue_redraw()
	menus.queue_redraw()


func _illuminate(strength: float) -> void:
	sky.energy = strength


func travel(action: Callable, reverse := false) -> void:
	if passage.active:
		return
	_reset_pointer()
	audio.play("travel")
	passage.travel(action,reverse,profile.reduced,Styles.LIGHT[look])


func apply_settings() -> void:
	look = profile.chosen
	menus.look = look
	field.look = look
	field.reduced = profile.reduced
	field.grains.reduced = profile.reduced
	sky.setup(canvas,board.level if playing else 0,look,profile.reduced)
	if playing:
		field._style_floor()
		field.queue_redraw()
	audio.volume = profile.volume
	audio.haptics = profile.haptics
	field.auto_hint = profile.hints
	if not profile.hints:
		field.hint = []
		field.queue_redraw()
	queue_redraw()


func flush() -> void:
	save_failed = not profile.flush()


func _save_board() -> void:
	if board.level == profile.current:
		# Keep the final turn in the live undo stack. A cold start or a
		# return via the title screen always offers a playable attempt.
		profile.saved = {} if board.lost() else board.save_state()
		profile.highlight = {} if board.lost() else highlight
		flush()


func start(level: int, fresh := false) -> void:
	if level > profile.current or level < 1:
		return
	playing = true
	highlight = {}
	bonus_score = 0
	bonus_powers = 0
	watching = false
	_pending_pause = false
	history.clear()
	if fresh or level != profile.current or not board.restore(profile.saved) or board.lost():
		board.start(level)
		_save_board()
	else:
		highlight = profile.highlight
	menus.hide_all()
	field.visible = true
	field.attach(board)
	audio.play("start")
	_layout()


func home() -> void:
	playing = false
	field.visible = false
	sky.setup(canvas,0,look,profile.reduced)
	menus.hide_all()
	_pending_pause = false
	queue_redraw()


func _move(a: int,b: int) -> void:
	if not playing or watching or field.state != field.IDLE or menus.active() or board.lost() or board.won():
		return
	var snapshot := board.save_state()
	var waves := board.play(a,b)
	if not waves.is_empty():
		history.append([snapshot,highlight])
		if history.size()>48:
			history.pop_front()
		# Save only the seed state and the gesture. Replaying the gesture on
		# a private board recreates every fall, including chained effects.
		var points: int = board.score - snapshot.score
		var rank := waves.size()*1000000 + points
		if rank > highlight.get("rank",0):
			highlight = {"state":snapshot,"a":a,"b":b,"rank":rank,"depth":waves.size(),"points":points}
		if board.won():
			# Record the gesture before the celebration. Commit its entire
			# prize before playback so skipping and closing the app are safe.
			var before_bonus := board.score
			var finale := Finale.resolve(board)
			for wave in finale:
				if wave.spent == 0:
					bonus_powers += wave.fired.size()
			waves.append_array(finale)
			bonus_score = board.score - before_bonus
			save_failed = not profile.finish(board)
		else:
			_save_board()
	field.play(a,b,waves)
	queue_redraw()


func _settled() -> void:
	if watching:
		travel(_end_highlight,true)
		return
	if board.won():
		audio.play("win")
		menus.open("win")
	elif board.lost():
		audio.play("rest")
		menus.open("loss")
	elif _pending_pause:
		menus.open("pause")
	_pending_pause = false
	queue_redraw()


func _skip() -> void:
	if field.bonus_active() and not passage.active:
		# Freeze the current frame until the sand has covered the board.
		field.set_process(false)
		travel(field.skip_bonus)


func watch_highlight() -> void:
	if highlight.is_empty() or not board.won() or watching:
		return
	var preview := Board.new()
	if not preview.restore(highlight.state):
		return
	watching = true
	menus.hide_all()
	field.attach(preview,false)
	var waves := preview.play(highlight.a,highlight.b)
	field.play(highlight.a,highlight.b,waves,true)
	queue_redraw()


func _end_highlight() -> void:
	watching = false
	field.attach(board,false)
	menus.open("win",false)
	queue_redraw()


func _undo() -> void:
	if history.is_empty() or field.state != field.IDLE or board.won():
		return
	var entry: Array = history.pop_back()
	if board.restore(entry[0]):
		highlight = entry[1]
		_save_board()
		field.rewind(board)
		field.announce("Move undone",1.1,JADE)
		audio.play("swap")
	queue_redraw()


func _process(delta: float) -> void:
	if menus.active():
		return
	if _pending_pause and field.state == field.IDLE:
		_pending_pause = false
		menus.open("pause")
	if playing:
		return
	if not profile.reduced:
		clock += delta
		_home_frame += delta
		if _home_frame > 1.0/30:
			_home_frame = 0
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_request_refresh.call_deferred()
	if not is_node_ready():
		return
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_reset_pointer()
		if save_failed:
			flush()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _request_refresh() -> void:
	Refresh.request_120()


func _back() -> void:
	if passage.active or menus.busy:
		return
	if watching:
		travel(_end_highlight,true)
	elif menus.active():
		menus.back()
	elif field.bonus_active():
		_skip()
	elif playing:
		_pause()
	elif OS.has_feature("android"):
		get_tree().quit()


func _pause() -> void:
	if field.state == field.IDLE:
		menus.open("pause")
	else:
		_pending_pause = true


func _reset_pointer() -> void:
	_finger = -1
	_down = ""
	pressed = ""
	menus.pressed = ""
	field.cancel_touch()
	menus.queue_redraw()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if passage.active or menus.busy:
		if _finger>=0:
			_reset_pointer()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_back()
		elif event.keycode == KEY_H and playing and not menus.active():
			field.show_hint()
		return
	if event is InputEventScreenTouch:
		if event.canceled:
			if event.index == _finger:
				_reset_pointer()
		else:
			_pointer(event.index,event.position-position,event.pressed)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer(100,event.position-position,event.pressed)
	elif event is InputEventScreenDrag and event.index == _finger:
		_drag(event.position-position)
	elif event is InputEventMouseMotion and _finger == 100:
		_drag(event.position-position)


func _drag(pos: Vector2) -> void:
	if _down == "" and playing and not menus.active():
		field.drag(pos-field.position)


func _pointer(index: int, pos: Vector2, down: bool) -> void:
	var layer = menus if menus.active() else self
	if down:
		if _finger != -1:
			return
		_finger = index
		_down = ""
		for key in layer.targets:
			if layer.targets[key].has_point(pos):
				_down = key
				layer.pressed = key
				layer.queue_redraw()
				return
		if playing and not menus.active():
			field.press(pos-field.position)
	elif _finger == index:
		_finger = -1
		var action := _down
		_down = ""
		layer.pressed = ""
		layer.queue_redraw()
		if action != "":
			if layer.targets.has(action) and layer.targets[action].has_point(pos):
				_activate(action)
		elif playing and not menus.active():
			field.release(pos-field.position)


func _activate(action: String) -> void:
	if action not in ["hint","pause","guide","map","themes","settings","play","next","back","watch","home"]:
		audio.play("tap")
	if menus.active():
		menus.activate(action)
		return
	match action:
		"skip": _skip()
		"stop", "stop_replay": travel(_end_highlight,true)
		"play": travel(start.bind(profile.current))
		"themes_list": menus.open("themes")
		"settings", "guide", "map", "themes": menus.open(action)
		"pause": _pause()
		"undo": _undo()
		"hint": field.show_hint()


func _draw() -> void:
	targets.clear()
	if playing:
		_draw_game()
	else:
		_draw_home()
	if save_failed:
		text_at("Storage unavailable • progress kept in memory",Vector2(360,height-21),23,LIGHT,false,680,6)


func _draw_home() -> void:
	var h := height-top
	var light: Color = Styles.LIGHT[look]
	grad(Rect2(canvas.position.x,0,canvas.size.x,top+h*.48), Color(INK,.63 if look else .15),Color(INK,0))
	grad(Rect2(canvas.position.x,top+h*.55,canvas.size.x,canvas.size.y-top-h*.55),Color(INK,0),Color(INK,.94))
	var y := top+h*.238
	winged_sun(Vector2(360,y-122+sin(clock*1.4)*4),25,light)
	text_at("S A N D S",Vector2(360,y),99,PEARL,true,586,2)
	text_at("O F    R A",Vector2(360,y+106),77,light,true,532,2)
	for d in [-1,1]:
		lozenge(Vector2(360+219*d,y+106),38,1.45,light)
	var play_y := height-.214*h
	star_balance("themes",Vector2(103,top+67),profile.total_stars)
	icon_button("settings",Vector2(651,top+67),"settings",38)
	var action := "Continue" if profile.saved.get("moves",0)>0 else "Play"
	button("play",Vector2(360,play_y),"%s   ·   Level %d" % [action,profile.current],420,true,102,39)
	var row := play_y+146
	for i in 3:
		var pos := Vector2(177+i*183,row)
		if i == 1:
			disc(pos,36 if pressed=="themes_list" else 40,Styles.STONE[look],light)
			star(pos,56,roundi(smoothstep(0.,1.1,fposmod(clock,6.0))*32))
			targets["themes_list"] = Rect2(pos-Vector2(72,49),Vector2(144,136))
		else:
			var id := "map" if i==0 else "guide"
			icon_button(id,pos,"map" if i==0 else "help",40)
			targets[id] = Rect2(pos-Vector2(72,49),Vector2(144,136))
		text_at(["Journey","Themes","Guide"][i],pos+Vector2(0,66),26,PEARL,false,155,3)


func _draw_game() -> void:
	var light: Color = Styles.LIGHT[look]
	grad(Rect2(canvas.position.x,0,canvas.size.x,board_top),Color(INK,.74),Color(INK,0))
	var lower := height-board_end
	grad(Rect2(canvas.position.x,board_end-36,canvas.size.x,canvas.end.y-board_end+36),
		Color(INK,0),Color(INK,.97))
	var header_y := top+69
	var finished := board.won() and not watching and field.state==field.IDLE
	var rewarding := field.bonus_active() or (finished and bonus_score>0)
	var reveal := 1.0 if finished else smoothstep(0.,.33,field.bonus_age)
	var sub := "REPLAY" if watching else "LEVEL  %d    ·    %s" % [board.level,board.difficulty.to_upper()]
	text_at(sub,Vector2(360,header_y-19),24,light,false,430,3)
	text_at(board.shape_name,Vector2(360,header_y+27),45,PEARL,true,475,3)
	if watching:
		icon_button("stop",Vector2(653,header_y),"close")
	elif not rewarding:
		icon_button("pause",Vector2(67,header_y),"pause",39)
		icon_button("guide",Vector2(653,header_y),"help",39)
	if rewarding:
		_draw_bounty(light,reveal)
	else:
		_draw_goals()
	var tip_y := board_end+lower*0.247
	if rewarding:
		var info := "Powers unleashed" if field.firing_stock() else "Extra moves become blasts"
		if field.state in [field.FINISH,field.IDLE]:
			info = "All goals complete"
		text_at(info,Vector2(360,tip_y),29,Color(LIGHT,reveal),false,655,4)
	elif field.banner_time > 0:
		var appear := smoothstep(0,.18,field.banner_total-field.banner_time)
		var leave := smoothstep(0,.16,field.banner_time)
		var pulse := sin(appear*PI)
		if not profile.reduced:
			tip_y += 16*(leave-appear)
		var size := 36 if profile.reduced else roundi(36+pulse*4)
		text_at(field.banner,Vector2(360,tip_y),size,Color(field.banner_color,appear*leave),true,655,4)
	elif watching:
		text_at("Move %d" % field.board.moves,Vector2(360,tip_y),30,PEARL)
	else:
		text_at(_tip(),Vector2(360,tip_y),27,PEARL,false,655,3)
	var y := board_end+lower*0.645
	if watching:
		button("stop_replay",Vector2(360,y+7),"Back to results",416,true,90)
		return
	var hud := Rect2(31,y-66,658,150)
	glass(hud,54,Color("071629b0"),Color(light,.15))
	if rewarding:
		var rise := 0. if profile.reduced else 13.*(1.-reveal)
		button("skip",Vector2(360,y+9+rise),"See results",251,false,78,28)
	else:
		icon_button("undo",Vector2(289,y),"undo",39,not history.is_empty() and field.state == field.IDLE)
		icon_button("hint",Vector2(431,y),"hint",39,field.state == field.IDLE)
		text_at("Undo",Vector2(289,y+62),23,MUTED)
		text_at("Hint",Vector2(431,y+62),23,MUTED)
	var p := Vector2(132,y+8)
	field.move_origin = p-field.position
	var left := field.moves_display()
	if board.won() and field.state==field.IDLE:
		left = 0
	var tint := Color("ffac77") if left<=3 and not board.won() else light
	var arc := TAU*left/maxi(1,board.limit)
	draw_circle(p,60,Color(light,.13),false,4,true)
	if left>0:
		draw_arc(p,60,-PI*.5,-PI*.5+arc,72,tint,4,true)
	text_at(str(left),p-Vector2(0,11),47,PEARL,false,108)
	text_at("MOVES LEFT",p+Vector2(0,24),17,tint,false,94)
	text_at("SCORE",Vector2(605,y-16),21,light)
	text_at(str(field.score_display()),Vector2(605,y+24),41,PEARL,false,158)


func _draw_bounty(light: Color, progress: float) -> void:
	var center := Vector2(360,board_top-93)
	var old_width: float = [0,327,523,662][field.goals.size()]
	var fade := smoothstep(.32,1.,progress)
	if progress<.32:
		_draw_goals()
		glass(Rect2(center-Vector2(old_width*.5,54),Vector2(old_width,108)),36,Color(INK,smoothstep(0.,.32,progress)))
		return
	var size := Vector2(lerpf(old_width,490.,fade),108.+fade*4.)
	panel(Rect2(center-size*.5,size),lerpf(36.,46.,fade))
	var flare := sin(PI*fade) if not profile.reduced else 0.0
	for d in [-1,1]:
		if fade>.02:
			winged_sun(center+Vector2(d*(103.+52.*fade),1),12.*fade+flare*3.,Color(light,fade))
	text_at("RA’S BOUNTY",center-Vector2(0,25),23,Color(light,fade),false,205)
	var score := field.score_display()-(board.score-bonus_score)
	text_at("+%d" % score,center+Vector2(0,19),42,Color(PEARL,fade),false,179)


func _draw_goals() -> void:
	field.goal_targets.clear()
	var count := field.goals.size()
	var width: float = [0,327,523,662][count]
	var y := board_top-93
	var r := Rect2(360-width*0.5,y-54,width,106)
	panel(r,36)
	var step := (width-15.0)/count
	for i in count:
		var x := 360+step*(i-(count-1)*0.5)
		var g: Dictionary = field.goals[i]
		var done: bool = g.done>=g.need
		if i>0:
			draw_line(Vector2(x-step*0.5,y-33),Vector2(x-step*0.5,y+31),Color(Styles.LIGHT[look],0.30),1.5)
		var tx := x
		if g.kind == "collect":
			var destination := Vector2(x-step*0.26,y-8)
			field.goal_targets[g.color] = destination-field.position
			jewel(destination,g.color,55)
			tx += step*0.117
		elif g.kind == "sand":
			var mark := Vector2(x-step*0.285,y-8)
			rim(Rect2(mark-Vector2.ONE*21,Vector2.ONE*42),4,LIGHT,Color("d3873b"))
			for k in 3:
				lozenge(mark+Vector2(0,k*9-9),15-k*2,2.6,BRONZE)
			tx += step*0.11
		text_at(LABELS[g.kind],Vector2(tx,y-28),24,Styles.LIGHT[look],false,step*0.72)
		if done:
			glyph(Vector2(tx,y+9),"check",17,JADE)
		else:
			text_at("%s / %s" % [g.done,g.need],Vector2(tx,y+7),31,PEARL,false,step*0.78)
		var bar := Rect2(x-step*0.38,y+32,step*0.76,5)
		draw_rect(bar,Color("255267"))
		bar.size.x *= float(g.done)/g.need
		draw_rect(bar,JADE if done else Styles.LIGHT[look])


func _tip() -> String:
	if board.left()==1 and field.state==field.IDLE:
		return "One move left   ·   Hint and Undo are free"
	if board.moves == 0:
		match board.level:
			1: return "Swipe to line up three or more matching jewels."
			2: return "Tap the glowing ray to clear a column."
			3: return "Match on or beside the golden sand."
			5: return "Swipe the two powers together for a solar flare."
			7: return "Swipe the prism onto a color to clear it."
	if board.level == 1 and field.tiles.any(func(code): return code>=10):
		return "Tap a glowing jewel to fire its power."
	if field.hint.size()==2 and field.hint[0]==field.hint[1]:
		return "Tap the highlighted power."
	if board.level >= 6 and board.moves == 0:
		return "%d moves   ·   Three stars in %d" % [board.limit,board.par]
	for goal in field.goals:
		if goal.done < goal.need:
			return TIPS[goal.kind]
	return "All goals complete"
