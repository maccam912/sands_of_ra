extends "res://scripts/art.gd"

const Board := preload("res://scripts/board.gd")
const Profile := preload("res://scripts/profile.gd")
const Refresh := preload("res://scripts/refresh.gd")
const NILE := preload("res://assets/art/nile.png")
const LOGO := preload("res://assets/art/title.png")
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
var history := []
var highlight := {}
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
	add_child(audio)
	add_child(field)
	add_child(menus)
	field.visible = false
	field.audio = audio
	field.request.connect(_move)
	field.hud_changed.connect(queue_redraw)
	field.settled.connect(_settled)
	menus.game = self
	apply_settings()
	_layout()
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
	if playing:
		var available := height-top
		var pitch := minf(648.0 / board.w,(available-516.0)/board.h)
		var slack := available-pitch*board.h
		board_top = top+slack*0.565
		board_end = board_top+pitch*board.h
		field.layout(Vector2(360-pitch*board.w/2,board_top),pitch)
	queue_redraw()
	menus.queue_redraw()


func apply_settings() -> void:
	audio.volume = profile.volume
	audio.haptics = profile.haptics
	field.reduced = profile.reduced
	field.auto_hint = profile.hints
	if not profile.hints:
		field.hint = []
		field.queue_redraw()
	queue_redraw()


func flush() -> void:
	save_failed = not profile.flush()


func _save_board() -> void:
	if board.level == profile.current:
		profile.saved = board.save_state()
		profile.highlight = highlight
		flush()


func start(level: int, fresh := false) -> void:
	if level > profile.current or level < 1:
		return
	playing = true
	highlight = {}
	watching = false
	_pending_pause = false
	history.clear()
	if fresh or level != profile.current or not board.restore(profile.saved):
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
	menus.hide_all()
	_pending_pause = false
	queue_redraw()


func _move(a: int,b: int) -> void:
	if not playing or watching or field.state != field.IDLE or menus.active():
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
			save_failed = not profile.finish(board)
		else:
			_save_board()
	field.play(a,b,waves)
	queue_redraw()


func _settled() -> void:
	if watching:
		_end_highlight()
		return
	if board.won():
		audio.play("win")
		menus.open("win")
	elif _pending_pause:
		menus.open("pause")
	_pending_pause = false
	queue_redraw()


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
	menus.open("win")
	queue_redraw()


func _undo() -> void:
	if history.is_empty() or field.state != field.IDLE or board.won():
		return
	var entry: Array = history.pop_back()
	if board.restore(entry[0]):
		highlight = entry[1]
		_save_board()
		field.attach(board,false)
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
	if watching:
		_end_highlight()
	elif menus.active():
		menus.back()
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
	if action != "hint":
		audio.play("tap")
	if menus.active():
		menus.activate(action)
		return
	match action:
		"stop", "stop_replay": _end_highlight()
		"play": start(profile.current)
		"settings", "guide", "map": menus.open(action)
		"pause": _pause()
		"undo": _undo()
		"hint": field.show_hint()


func _draw() -> void:
	targets.clear()
	draw_rect(canvas,INK)
	if playing:
		_draw_game()
	else:
		_draw_home()
	if save_failed:
		text_at("Storage unavailable • progress kept in memory",Vector2(360,height-21),23,LIGHT,false,680,6)


func _draw_home() -> void:
	var extent := Vector2(941,1672)
	var factor := maxf(canvas.size.y/extent.y,canvas.size.x/extent.x)
	var size := extent*factor
	draw_texture_rect(NILE,Rect2(Vector2(360,canvas.size.y*0.5)-size*0.5,size),false)
	var h := height-top
	grad(Rect2(canvas.position.x,top+h*0.69,canvas.size.x,canvas.size.y-top-h*0.69),Color(INK,0),Color(INK,0.86))
	var p := Vector2(360,top+h*0.226+sin(clock*1.4)*4)
	draw_texture_rect(LOGO,Rect2(p-Vector2(281,187.33),Vector2(562,374.67)),false)
	for i in 35:
		var phase := fmod(i*0.618+clock*(0.07+0.009*(i%4)),1.0)
		var q := Vector2(fmod(i*239.3+sin(clock*0.8+i)*11+20,720),height-h*phase*0.82)
		sparkle(q,2.1+2.4*sin(phase*PI),Color(LIGHT,sin(phase*PI)*0.7))
	for star in [Vector2(-198,-120),Vector2(128,-34),Vector2(-12,92)]:
		var intensity := pow(maxf(0,cos(clock*1.9+star.y)),9)
		sparkle(p+star,intensity*21,Color(PEARL,intensity))
	var play_y := height-0.208*h
	text_at("Level %d" % profile.current,Vector2(360,play_y-95),39,PEARL,true,540,8)
	button("play",Vector2(360,play_y),"Continue" if profile.saved.get("moves",0)>0 else "Play",392,true,106,49)
	for i in 3:
		var pos := Vector2(207+i*153,play_y+137)
		icon_button(["map","guide","settings"][i],pos,["map","help","settings"][i],39)
		text_at(["Journey","Guide","Settings"][i],pos+Vector2(0,65),26,PEARL,false,140,6)


func _draw_game() -> void:
	var area := (board.level-1)/10%3
	var edge := board_top-12
	var extent := maxf(canvas.size.x,edge*1.84)
	var header := Rect2(360-extent/2,0,extent,edge)
	draw_texture_rect_region(VISTAS,header,Rect2(0,512*area+1,1024,509))
	grad(Rect2(header.position,Vector2(extent,edge*0.43)),Color(INK,0.53),Color(INK,0))
	grad(Rect2(header.position.x,edge*0.44,extent,edge*0.56),Color(INK,0),INK)
	var lower := height-board_end
	grad(Rect2(canvas.position.x,edge,canvas.size.x,canvas.size.y-edge),INK,Color("0e3846"))
	var header_y := top+63
	if watching:
		text_at("Replay",Vector2(360,header_y),49,LIGHT,true,456,9)
		icon_button("stop",Vector2(653,header_y),"close")
	else:
		icon_button("pause",Vector2(67,header_y),"pause",39)
		icon_button("guide",Vector2(653,header_y),"help",39)
		text_at("Level %d" % board.level,Vector2(360,header_y),49,LIGHT,true,456,9)
	_draw_goals()
	var tip_y := board_end+lower*0.255
	if field.banner_time > 0:
		text_at(field.banner,Vector2(360,tip_y),36,field.banner_color,true,655)
	elif watching:
		text_at("Move %d" % field.board.moves,Vector2(360,tip_y),30,PEARL)
	else:
		text_at(_tip(),Vector2(360,tip_y),27,PEARL,false,670)
	var y := board_end+lower*0.645
	if watching:
		button("stop_replay",Vector2(360,y+7),"Back to results",416,true,90)
		return
	separator(Vector2(360,y-64),615,Color("b180495c"))
	icon_button("undo",Vector2(289,y),"undo",39,not history.is_empty() and field.state == field.IDLE)
	icon_button("hint",Vector2(431,y),"hint",39,field.state == field.IDLE)
	text_at("Undo",Vector2(289,y+62),24,MUTED)
	text_at("Hint",Vector2(431,y+62),24,MUTED)
	for j in 2:
		var x := 111+498*j
		text_at(["MOVES","SCORE"][j],Vector2(x,y-24),23,GOLD)
		text_at(str([board.moves,field.shown_score][j]),Vector2(x,y+19),42,PEARL,false,165)


func _draw_goals() -> void:
	field.goal_targets.clear()
	var count := field.goals.size()
	var width: float = [0,327,523,662][count]
	var y := board_top-92
	var r := Rect2(360-width*0.5,y-54,width,106)
	panel(r,18,Color("103e51f5"),Color("051d30f8"))
	var step := (width-15.0)/count
	for i in count:
		var x := 360+step*(i-(count-1)*0.5)
		var g: Dictionary = field.goals[i]
		var done: bool = g.done>=g.need
		if i>0:
			draw_line(Vector2(x-step*0.5,y-33),Vector2(x-step*0.5,y+31),Color("926e44"),1.5)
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
		text_at(LABELS[g.kind],Vector2(tx,y-28),23,GOLD,false,step*0.72)
		if done:
			glyph(Vector2(tx,y+9),"check",17,JADE)
		else:
			text_at("%s / %s" % [g.done,g.need],Vector2(tx,y+7),31,PEARL,false,step*0.78)
		var bar := Rect2(x-step*0.38,y+32,step*0.76,5)
		draw_rect(bar,Color("255267"))
		bar.size.x *= float(g.done)/g.need
		draw_rect(bar,JADE if done else GOLD)


func _tip() -> String:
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
	for goal in field.goals:
		if goal.done < goal.need:
			return TIPS[goal.kind]
	return "All goals complete"
