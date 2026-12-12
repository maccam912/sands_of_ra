extends "res://scripts/art.gd"
## An overlay stack preserves the board under the guide and pause menus.
const NILE := preload("res://assets/art/nile.png")
const TITLES := {"pause":"Paused", "settings":"Settings", "restart":"Start over?",
	"guide":"Power guide", "pairs":"Power pairs", "basics":"How to play", "win":"Level complete"}
const HEIGHTS := {"pause":865, "settings":780, "restart":448, "guide":1020, "pairs":993, "basics":935, "win":877}

var game
var stack: Array[String] = []
var chapter := 0
var _age := 0.0
var _frame := 0.0


func active() -> bool:
	return not stack.is_empty()


func hide_all() -> void:
	stack.clear()
	targets.clear()
	game.field.set_process(true)
	queue_redraw()


func open(page: String) -> void:
	if page == "map":
		chapter = (game.profile.current-1)/10
	stack.append(page)
	game.field.cancel_touch()
	game.field.set_process(false)
	_age = 0
	targets.clear()
	queue_redraw()


func back() -> void:
	if stack.back() == "win":
		game.home()
		return
	stack.pop_back()
	if not active():
		hide_all()
	targets.clear()
	queue_redraw()


func activate(action: String) -> void:
	var profile = game.profile
	match action:
		"back": back()
		"home": game.home()
		"continue": game.start(profile.current)
		"next": game.start(game.board.level+1)
		"again": game.start(game.board.level,true)
		"watch": game.watch_highlight()
		"settings", "guide", "restart", "map": open(action)
		"basics", "pairs", "powers":
			stack.pop_back()
			open("guide" if action=="powers" else action)
		"reduced", "haptics", "hints", "volume":
			if action == "volume":
				if profile.volume == 0:
					profile.volume = 0.28
				elif profile.volume < 0.4:
					profile.volume = 0.65
				elif profile.volume < 0.9:
					profile.volume = 1.0
				else:
					profile.volume = 0
			else:
				profile.set(action, not profile.get(action))
			game.apply_settings()
			game.flush()
			if action == "volume":
				game.audio.play("hint")
		"prev": chapter = maxi(0,chapter-1)
		"later": chapter = mini(chapter+1,(profile.current-1)/10)
		_:
			if action.begins_with("level_"):
				game.start(action.trim_prefix("level_").to_int())
	queue_redraw()


func _process(delta: float) -> void:
	if not active() or game.profile.reduced:
		return
	_age += delta
	clock += delta
	_frame += delta
	if _frame > 1.0/30 and (stack.back() in ["win","map","guide","pairs"] or _age < 0.3):
		_frame = 0
		queue_redraw()


func _draw() -> void:
	targets.clear()
	if not active():
		return
	var page: String = stack.back()
	if page == "map":
		_journey()
		return
	var h: float = HEIGHTS[page]
	var base: float = (game.height + game.top-h)*0.5
	var veil := 0.84
	if not game.profile.reduced:
		veil *= 0.66+0.34*smoothstep(0,0.18,_age)
	draw_rect(game.canvas,Color("020d1b",veil))
	var frame := Rect2(37,base,646,h)
	panel(frame,33,Color("10485a"),Color("071c2c"))
	for x in [61,659]:
		for y in [base+26,base+h-26]:
			lozenge(Vector2(x,y),9,10,GOLD)
			lozenge(Vector2(x,y),5,7,Color("00b9b7"))
	text_at(TITLES[page],Vector2(360,base+86),48,LIGHT,true,570)
	separator(Vector2(360,base+143),477)
	match page:
		"pause": _pause(base)
		"settings": _settings(base)
		"restart":
			text_at("This will reset your moves on this board.",Vector2(360,base+204),30)
			button("back",Vector2(220,base+324),"Keep playing",284,true,86,27)
			button("again",Vector2(513,base+324),"Restart",243,false,86,28)
		"win": _win(base)
		"guide": _guide(base)
		"pairs": _pairs(base)
		"basics": _basics(base)
	if page in ["guide","pairs","basics"]:
		button("back",Vector2(360,base+h-85),"Close",275,true)
		for side in [-1,1]:
			var list := ["basics","powers","pairs"]
			var i := list.find("powers" if page == "guide" else page)
			var target: String = list[posmod(i+side,3)]
			icon_button(target,Vector2(360+side*228,base+h-85),"prev" if side==-1 else "next")


func _pause(base: float) -> void:
	var b = game.board
	text_at("Level %d   ·   %s" % [b.level,PLACES[(b.level-1)/10%3]],Vector2(360,base+196),34)
	text_at("Par %d moves   ·   Take as many as you like." % b.par,Vector2(360,base+250),27,MUTED)
	var best: Dictionary = game.profile.record(b.level)
	if best.is_empty():
		text_at("Your progress saves after each move.",Vector2(360,base+301),26,JADE)
	else:
		text_at("Personal best   ·   %d moves   ·   %d points" % [best.moves,best.score],Vector2(360,base+301),26,JADE)
	for i in 5:
		button(["back","guide","settings","restart","home"][i],Vector2(360,base+409+93*i),
			["Resume","Guide","Settings","Restart","Title screen"][i],407,i==0,76)


func _settings(base: float) -> void:
	var profile = game.profile
	var volume := "Off"
	if profile.volume>0:
		volume = "Low" if profile.volume < 0.4 else ("Medium" if profile.volume < 0.9 else "Full")
	var rows := [
		["volume","Sound effects",volume],
		["haptics","Vibration","On" if profile.haptics else "Off"],
		["hints","Automatic hints","On" if profile.hints else "Off"],
		["reduced","Reduce motion","On" if profile.reduced else "Off"],
	]
	for i in rows.size():
		var y := base+221+i*103
		var row: Array = rows[i]
		text_at(row[1],Vector2(104,y),32,PEARL,false,285,0,true)
		button(row[0],Vector2(515,y),row[2],212,row[2]!="Off",74,26)
	text_at("Sound effects only. Enjoy your book.",Vector2(360,base+610),26,MUTED)
	button("back",Vector2(360,base+693),"Done",308,true)


func _win(base: float) -> void:
	var b = game.board
	var best: Dictionary = game.profile.record(b.level)
	var v := Vector2(360,base+251)
	for k in 22:
		var phase := fmod(clock*0.48+k*0.31,1)
		var p := Vector2.from_angle(k*2.4)*Vector2(200,72)*(0.52+phase)
		sparkle(v+p,sin(PI*phase)*8,Color(GOLD,sin(PI*phase)))
	for i in [-1,1]:
		jewel(v+Vector2(i*88,0),1,55)
	jewel(v,2,127+sin(clock*2.6)*3)
	var msg := "Level %d   ·   %d moves" % [b.level,b.moves]
	if b.moves <= b.par:
		msg += "   ·   Par met"
	text_at(msg,Vector2(360,base+368),31,JADE)
	text_at("%d points" % b.score,Vector2(360,base+430),42,LIGHT,true,530)
	text_at("Best cascade   ×%d" % b.best_chain,Vector2(360,base+485),27,PEARL)
	if not best.is_empty() and best.moves < b.moves:
		text_at("Fewest moves   %d" % best.moves,Vector2(360,base+530),25,MUTED)
	elif game.save_failed:
		text_at("Could not save to storage",Vector2(360,base+530),25,GOLD)
	button("next",Vector2(360,base+614),"Level %d" % (b.level+1),516,true,94,37)
	if not game.highlight.is_empty():
		var label := "Watch cascade  ×%d" % game.highlight.depth if game.highlight.depth > 1 else "Watch best move"
		button("watch",Vector2(360,base+715),label,516,false,77,29)
	button("map",Vector2(225,base+806),"Journey",249,false,72,27)
	button("again",Vector2(495,base+806),"Play again",249,false,72,26)


func _guide(base: float) -> void:
	var rows := [
		[10,"Sun ray","Four in a row or column","Clears that whole line."],
		[33,"Nova","T, L or cross","Blasts a 3 × 3 area."],
		[41,"Falcon","A 2 × 2 square","Hits neighbors and seeks a target."],
		[52,"Prism","Five or more in a line","Clears one color across the board."],
	]
	for i in rows.size():
		var y := base+234+i*151
		var row: Array = rows[i]
		jewel(Vector2(150,y),row[0],78)
		text_at(row[1],Vector2(232,y-41),33,LIGHT,true,407,0,true)
		text_at(row[2],Vector2(232,y+1),28,PEARL,false,409,0,true)
		text_at(row[3],Vector2(232,y+36),26,MUTED,false,410,0,true)
	text_at("Tap a power to fire it. Swipe to move and fire.",Vector2(360,base+797),27,JADE,false,557)
	text_at("Swipe two together to combine them.",Vector2(360,base+840),27,JADE)
	text_at("Basics",Vector2(132,base+875),22,GOLD)
	text_at("Pairs",Vector2(588,base+875),22,GOLD)


func _pairs(base: float) -> void:
	var rows := [
		[10,21,"Two rays clear a cross."],
		[10,33,"A nova widens the cross to three lines."],
		[33,32,"Twin novas blast a 5 × 5 area."],
		[41,10,"A falcon carries a ray or nova to a target."],
		[41,43,"Two falcons seek out five targets."],
		[52,33,"A prism copies a power across its color."],
		[52,50,"Two prisms clear every jewel."],
	]
	for i in rows.size():
		var y := base+208+i*91
		var row: Array = rows[i]
		jewel(Vector2(117,y),row[0],52)
		jewel(Vector2(184,y),row[1],52)
		text_at(row[2],Vector2(236,y),26,PEARL,false,406,0,true)
	text_at("A power caught in a blast fires too.",Vector2(360,base+816),27,JADE)
	text_at("Powers",Vector2(132,base+845),22,GOLD)
	text_at("Basics",Vector2(588,base+845),22,GOLD)


func _basics(base: float) -> void:
	var lines := [
		["Swapping","Swipe a jewel or tap two neighbors to swap.","Line up at least three of one color, or form a square."],
		["Goals","Finish all the goals above the board to move on.","Match on or next to sand to remove a golden layer."],
		["Powers","Powers still match their original color.","Swipe a prism to pick a color. Tap for the most common."],
		["Cascades","When new jewels fall into a match, that's a cascade.","Each wave increases your score multiplier."],
		["Your pace","Moves are unlimited. Par is an optional target.","Hints and undo are free. Play as long as you like."],
	]
	for i in lines.size():
		var y := base+191+122*i
		var row: Array = lines[i]
		text_at(row[0],Vector2(360,y),29,GOLD,true)
		text_at(row[1],Vector2(360,y+36),26,PEARL,false,560)
		text_at(row[2],Vector2(360,y+68),26,MUTED,false,560)
	text_at("Pairs",Vector2(132,base+788),22,GOLD)
	text_at("Powers",Vector2(588,base+788),22,GOLD)


func _journey() -> void:
	var width: float = maxf(game.canvas.size.x,game.canvas.size.y*0.5625)
	var height: float = game.height-game.top
	var top: float = game.top
	draw_texture_rect(NILE,Rect2(360-width/2,(game.canvas.size.y-width*1.777)*0.5,width,width*1.777),false)
	draw_rect(game.canvas,Color(INK,0.63))
	text_at("Journey",Vector2(360,top+74),53,LIGHT,true,445,6)
	icon_button("back",Vector2(639,top+75),"close",37)
	var nameplate := Vector2(360,top+183)
	panel(Rect2(nameplate-Vector2(202,43),Vector2(404,86)),18)
	text_at(PLACES[chapter%3],nameplate,34,LIGHT,true)
	icon_button("prev",Vector2(92,nameplate.y),"prev",37,chapter>0)
	icon_button("later",Vector2(628,nameplate.y),"next",37,chapter<(game.profile.current-1)/10)
	var points := PackedVector2Array()
	# Leave room for the touch targets even at a bend on a short display.
	var path := [204,362,518,398,240,120,267,425,572,420]
	for i in 10:
		points.append(Vector2(path[i],top+height-227-i*(height-554)/9))
	for i in 9:
		var a := points[i]
		var b := points[i+1]
		draw_line(a,b,INK,13,true)
		draw_line(a,b,TRIM,4,true)
	for i in 10:
		var level := chapter*10+i+1
		var focus: bool = game.profile.current == level
		var unlocked: bool = game.profile.current >= level
		var complete := unlocked and not focus
		var p := points[i]
		var action := "level_%d" % level
		if focus:
			draw_circle(p,58+sin(clock*4)*3,Color(GOLD,0.68),false,3,true)
		if unlocked:
			targets[action] = Rect2(p-Vector2.ONE*49,Vector2.ONE*98)
		disc(p,40 if pressed==action else 46,Color("116e72") if complete else (GOLD if focus else INK),LIGHT if unlocked else Color("547582"))
		text_at(str(level),p,36,INK if focus else (PEARL if unlocked else MUTED),false,76)
		if complete:
			var record: Dictionary = game.profile.record(level)
			if not record.is_empty():
				var pos := p+Vector2(-133 if p.x>360 else 133,0)
				text_at("%d moves" % record.moves,pos,26,JADE,false,142,6)
	button("continue",Vector2(360,top+height-92),"Level %d" % game.profile.current,386,true,87)
