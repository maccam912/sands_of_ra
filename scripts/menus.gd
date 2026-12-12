extends "res://scripts/art.gd"
## Slide cards around a common center. Keep the scrim separate so that
## browsing the gallery or the guide never exposes the underlying board.
const TITLES := {"pause":"Paused", "settings":"Settings", "restart":"Start over?",
	"guide":"Power guide", "pairs":"Power pairs", "basics":"How to play", "win":"Level complete", "loss":"Out of moves"}
const HEIGHTS := {"pause":962, "settings":780, "restart":448, "guide":1020, "pairs":993, "basics":1030, "win":1030, "loss":830}

var game
var stack: Array[String] = []
var chapter := 0
var theme := 0
var busy := false
var shade := ColorRect.new()
var preview := preload("res://scripts/scenery.gd").new()
var _age := 0.0
var _frame := 0.0
var _motion: Tween
var _chimes := 0
var _celebrate := false
var _ratings: Array[int] = []


func _ready() -> void:
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.color = Color(INK,0)
	add_child(preview)
	preview.visible = false
	preview.set_process(false)


func active() -> bool:
	return not stack.is_empty()


func hide_all() -> void:
	if _motion and _motion.is_running():
		_motion.kill()
	busy = false
	stack.clear()
	targets.clear()
	shade.color.a = 0
	preview.visible = false
	preview.set_process(false)
	game.field.set_process(true)
	game.field.grains.process_mode = PROCESS_MODE_INHERIT
	queue_redraw()


func resize() -> void:
	if active() and stack.back() in ["themes","map"]:
		var gallery: bool = stack.back()=="themes"
		preview.setup(game.canvas,0 if gallery else chapter+1,theme if gallery else 0,game.profile.reduced)


func _pose(t: float, direction: int, outside: bool) -> void:
	var a := smoothstep(0,0.95,t)
	var rest := 1.0-t
	var center := Vector2(360,(game.height+game.top)*0.5)
	if outside:
		shade.color.a = a*0.79
	modulate.a = a
	if game.profile.reduced:
		rest = 0
	var back := rest*rest*(2.65*rest-1.65)
	scale = Vector2.ONE*(1-0.092*back)
	var shift := Vector2(0,80) if direction==0 else Vector2(99*direction,12)
	position = center*(Vector2.ONE-scale)+shift*back


func _show_page(celebrate: bool) -> void:
	_age = 0
	_chimes = 0
	_celebrate = celebrate
	targets.clear()
	if stack.back()=="map":
		_ratings.clear()
		for i in 10:
			_ratings.append(game.profile.stars(chapter*10+i+1))
	preview.visible = stack.back() in ["themes","map"]
	preview.set_process(preview.visible)
	resize()
	queue_redraw()


func _change(change: Callable, direction := 1, celebrate := false) -> void:
	var first := not active()
	busy = true
	_motion = create_tween()
	if not first:
		_motion.tween_method(_pose.bind(-direction,false),1.,0.,0.135)
		_motion.tween_callback(change)
		_motion.tween_callback(_show_page.bind(celebrate))
	else:
		change.call()
		_show_page(celebrate)
		direction = 0
		_pose(0,0,true)
	_motion.tween_method(_pose.bind(direction,first),0.,1.,0.41 if celebrate else 0.27)
	_motion.tween_callback(func(): busy = false)


func open(page: String, celebrate := true) -> void:
	if busy:
		return
	if page == "map":
		chapter = (game.profile.current-1)/10
	if page == "themes":
		var reward := _reward() if active() and stack.back()=="win" else 0
		theme = reward if reward else game.profile.chosen
	if page not in ["win","loss"]:
		game.audio.play("open")
	game.field.cancel_touch()
	game.field.set_process(false)
	game.field.grains.process_mode = PROCESS_MODE_DISABLED
	_change(func(): stack.append(page),1,celebrate and page=="win")


func back() -> void:
	if not active() or busy:
		return
	if stack.back() in ["win","loss"]:
		game.travel(game.home,true)
		return
	game.audio.play("close")
	if stack.size()>1:
		_change(func(): stack.pop_back(),-1)
		return
	_dismiss()


func _dismiss(after := Callable()) -> void:
	busy = true
	_motion = create_tween()
	_motion.tween_method(_pose.bind(0,true),1.,0.,0.21)
	_motion.tween_callback(func():
		hide_all()
		if after.is_valid():
			after.call()
	)


func activate(action: String) -> void:
	if busy or not active():
		return
	var profile = game.profile
	match action:
		"back": back()
		"home": game.travel(game.home,true)
		"continue": game.travel(game.start.bind(profile.current))
		"next": game.travel(game.start.bind(game.board.level+1))
		"again": game.travel(game.start.bind(game.board.level,true))
		"undo":
			if stack.back()=="loss" and not game.history.is_empty():
				_dismiss(game._undo)
		"watch": game.travel(game.watch_highlight,true)
		"settings", "guide", "restart", "map", "themes": open(action)
		"basics", "pairs", "powers":
			var page := "guide" if action=="powers" else action
			var order := ["basics","guide","pairs"]
			var d := posmod(order.find(page)-order.find(stack.back()),3)
			_change(func(): stack[-1] = page,1 if d==1 else -1)
		"equip":
			if profile.unlocked(theme):
				game.save_failed = not profile.equip(theme)
				game.apply_settings()
				game.audio.play("equip")
				preview.energy = 1.0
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
		"prev", "later":
			var d := -1 if action=="prev" else 1
			if stack.back()=="themes":
				_change(func(): theme = posmod(theme+d,Styles.NAME.size()),d)
			else:
				_change(func(): chapter = clampi(chapter+d,0,(profile.current-1)/10),d)
		_:
			if action.begins_with("level_"):
				game.travel(game.start.bind(action.trim_prefix("level_").to_int()))
	queue_redraw()


func _process(delta: float) -> void:
	if not active():
		return
	_age += delta
	if _celebrate and _chimes<game.board.stars() and _age>=0.54+_chimes*0.26:
		_chimes += 1
		game.audio.play("star%d" % _chimes)
	if game.profile.reduced:
		return
	clock += delta
	_frame += delta
	if stack.back() in ["win","loss","map","themes","guide","pairs"] and (_age < 1.6 or _frame > 1.0/45):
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
	if page == "themes":
		_gallery()
		return
	var h: float = HEIGHTS[page]
	var base: float = (game.height+game.top-h)*0.5
	var frame := Rect2(37,base,646,h)
	panel(frame,52)
	text_at(TITLES[page],Vector2(360,base+86),48,PEARL,true,570)
	if page!="win":
		separator(Vector2(360,base+143),405,Styles.LIGHT[look])
	match page:
		"pause": _pause(base)
		"settings": _settings(base)
		"restart":
			text_at("This will reset your moves on this board.",Vector2(360,base+204),30)
			button("back",Vector2(220,base+324),"Keep playing",284,true,86,27)
			button("again",Vector2(513,base+324),"Restart",243,false,86,28)
		"win": _win(base)
		"loss": _loss(base)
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
	text_at("Level %d   ·   %s" % [b.level,b.shape_name],Vector2(360,base+195),34)
	for i in 3:
		var p := Vector2(176+184*i,base+256)
		count_stars(p,32,3-i)
		text_at("%d moves" % [b.par,b.two_star_limit(),b.limit][i],p+Vector2(0,40),26,PEARL)
	var best: Dictionary = game.profile.record(b.level)
	var msg := "%d %s left   ·   Free retries" % [b.left(),"move" if b.left()==1 else "moves"]
	if not best.is_empty():
		msg = "Best   ·   %d moves   ·   %d points" % [best.moves,best.score]
	text_at(msg,Vector2(360,base+347),26,JADE)
	for i in 6:
		button(["back","guide","themes","settings","restart","home"][i],Vector2(360,base+435+88*i),
			["Resume","Guide","Themes","Settings","Restart","Title screen"][i],420,i==0,76)


func _loss(base: float) -> void:
	var b = game.board
	text_at("Level %d   ·   %s" % [b.level,b.shape_name],Vector2(360,base+200),34,PEARL,false,544)
	var width := minf(219.,552./b.goals.size())
	for i in b.goals.size():
		var g: Dictionary = b.goals[i]
		var p := Vector2(360+width*(i-(b.goals.size()-1)*.5),base+315)
		var done: bool = g.done==g.need
		var hue := JADE if done else LIGHT
		var extent := Vector2(width-8,148)
		glass(Rect2(p-extent*.5,extent),26,Color(hue,.06),Color(hue,.22),2)
		if g.kind=="collect":
			jewel(p-Vector2(0,31),g.color,52)
		else:
			text_at(game.LABELS[g.kind],p-Vector2(0,29),26,hue,false,width-26)
		if done:
			glyph(p+Vector2(0,19),"check",16,JADE)
		else:
			text_at("%s / %s" % [g.done,g.need],p+Vector2(0,16),30,PEARL,false,width-22)
		var r := Rect2(p.x-width*.36,p.y+48,width*.72,5)
		draw_rect(r,Color(hue,.13))
		r.size.x *= float(g.done)/g.need * (1. if game.profile.reduced else smoothstep(.10,.56,_age))
		draw_rect(r,hue)
	text_at("%d moves   ·   %d points" % [b.moves,b.score],Vector2(360,base+439),28,MUTED)
	button("again",Vector2(360,base+540),"Try again",504,true,90,36)
	if not game.history.is_empty():
		button("undo",Vector2(360,base+641),"Undo last move",504,false,79,30)
	button("guide",Vector2(229,base+739),"Guide",243,false,78,27)
	button("home",Vector2(491,base+739),"Title screen",243,false,78,27)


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


func _reward() -> int:
	var profile = game.profile
	for i in range(1,Styles.NAME.size()):
		var cost: int = profile.COSTS[i]
		if profile.total_stars>=cost and profile.total_stars-profile.earned<cost:
			return i
	return 0


func _win(base: float) -> void:
	var b = game.board
	var profile = game.profile
	var rating: int = b.stars()
	var animate: bool = _celebrate and not profile.reduced
	for i in 3:
		var offset := i-1
		var p := Vector2(360+offset*148,base+219+abs(offset)*32)
		var diameter := 161.0 if i==1 else 131.0
		var t := _age-0.54-i*0.26 if animate else 3.0
		if i>=rating or t<0:
			star(p,diameter,0,Color("859ab164"))
		if i>=rating:
			continue
		var rise := smoothstep(-0.36,0,t)
		var bounce := 1.0+sin(maxf(t,0)*21)*0.25*exp(-maxf(t,0)*8.0)
		var center := p+Vector2(offset*-46,104)*(1.0-rise)
		var light := clampf(1-absf(t)*2,0,1)
		for k in 7:
			draw_circle(center,(diameter*.38+k*9)*rise,Color(GOLD,0.013+0.042*light))
		star(center,diameter*rise*bounce,roundi(rise*32))
		if t>0 and t<0.56:
			var burst := sqrt(t/0.56)
			for k in 13:
				var v := Vector2.from_angle(k*2.4)*(95+39*sin(k*14.0))
				sparkle(p+v*burst,11*(1-burst),Color(LIGHT,1-burst))
		if t>0:
			var shine := sin(clock*2.7+i*2.0)
			sparkle(p+Vector2(32,-28),6+shine*4,Color(PEARL,.72+.26*shine))
	var delta := "+%d   ·   " % profile.earned if profile.earned>0 else ""
	text_at("%s%d %s collected" % [delta,profile.total_stars,"star" if profile.total_stars==1 else "stars"],Vector2(360,base+355),32,LIGHT)
	text_at("Level %d   ·   %d of %d moves   ·   Cascade ×%d" % [b.level,b.moves,b.limit,b.best_chain],Vector2(360,base+409),27,MUTED,false,554)
	text_at("%d points" % b.score,Vector2(360,base+465),41,PEARL)
	if game.save_failed:
		text_at("Could not save to storage",Vector2(360,base+518),23,GOLD)
	elif game.bonus_score>0:
		var details := PackedStringArray()
		if b.left()>0:
			details.append("%d spare %s" % [b.left(),"move" if b.left()==1 else "moves"])
		if game.bonus_powers>0:
			details.append("%d %s" % [game.bonus_powers,"power" if game.bonus_powers==1 else "powers"])
		text_at("Includes +%d from %s" % [game.bonus_score," and ".join(details)],Vector2(360,base+518),26,JADE,false,556)
	else:
		text_at("Last move finish",Vector2(360,base+518),26,JADE)
	base += 54
	var reward := _reward()
	var label := "Unlocked   ·   %s" % Styles.NAME[reward] if reward and reward!=profile.chosen else "Themes"
	button("themes",Vector2(360,base+558),label,514,false,76,30)
	button("next",Vector2(360,base+670),"Level %d" % (b.level+1),518,true,97,38)
	if not game.highlight.is_empty():
		var replay := "Watch cascade  ×%d" % game.highlight.depth if game.highlight.depth > 1 else "Watch best move"
		button("watch",Vector2(360,base+781),replay,516,false,77,29)
	button("map",Vector2(225,base+878),"Journey",249,false,76,27)
	button("again",Vector2(495,base+878),"Play again",249,false,76,27)


func _gallery() -> void:
	var profile = game.profile
	var top: float = game.top
	var bottom: float = game.height
	var y := bottom-382
	var light: Color = Styles.LIGHT[theme]
	var r: Rect2 = game.canvas
	grad(Rect2(r.position.x,0,r.size.x,top+256),Color(INK,.93),Color(INK,0))
	grad(Rect2(r.position.x,y-238,r.size.x,470),Color(INK,0),INK)
	draw_rect(Rect2(r.position.x,y+232,r.size.x,r.end.y-y-232),INK)
	text_at("Themes",Vector2(360,top+76),47,PEARL,true,330,4)
	star_balance("",Vector2(105,top+75),profile.total_stars)
	icon_button("back",Vector2(639,top+75),"close",37)
	for j in 3:
		var p := Vector2(360+(j-1)*99,y-83+abs(j-1)*19+sin(clock*2.5+j)*6)
		disc(p,56 if j==1 else 43,Styles.STONE[theme],light)
		jewel(p,[1,52,3][j],97 if j==1 else 77)
	text_at(Styles.NAME[theme],Vector2(360,y+44),47,light,true,446,3)
	text_at(Styles.NOTE[theme],Vector2(360,y+112),29,PEARL,false,576,3)
	icon_button("prev",Vector2(92,y+43),"prev")
	icon_button("later",Vector2(628,y+43),"next")
	for i in Styles.NAME.size():
		draw_circle(Vector2(360+(i-3)*29,y+173),6 if i==theme else 4,light if i==theme else Color(MUTED,.5),true,-1,true)
	if theme==profile.chosen:
		glyph(Vector2(276,y+248),"check",16,light)
		text_at("In use",Vector2(386,y+248),31,light)
	elif profile.unlocked(theme):
		button("equip",Vector2(360,y+248),"Use theme",385,true)
	else:
		text_at("Unlocks at %d stars" % profile.COSTS[theme],Vector2(360,y+248),32,LIGHT)
	text_at("Stars unlock themes permanently.",Vector2(360,y+329),25,MUTED)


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
		["Moves","Finish before you run out. Retry or undo for free.","Check the pause menu for each star target."],
		["Ra’s bounty","On a win, all your remaining powers fire.","Each unused move adds a blast for extra points."],
	]
	for i in lines.size():
		var y := base+189+119*i
		var row: Array = lines[i]
		text_at(row[0],Vector2(360,y),29,GOLD,true)
		text_at(row[1],Vector2(360,y+36),26,PEARL,false,560)
		text_at(row[2],Vector2(360,y+68),26,MUTED,false,560)
	text_at("Pairs",Vector2(132,base+881),22,GOLD)
	text_at("Powers",Vector2(588,base+881),22,GOLD)


func _journey() -> void:
	var height: float = game.height-game.top
	var top: float = game.top
	draw_rect(game.canvas,Color(INK,0.54))
	grad(Rect2(game.canvas.position.x,0,game.canvas.size.x,top+257),Color(INK,.82),Color(INK,0))
	star_balance("",Vector2(105,top+75),game.profile.total_stars)
	text_at("Journey",Vector2(360,top+74),53,LIGHT,true,445,6)
	icon_button("back",Vector2(639,top+75),"close",37)
	var nameplate := Vector2(360,top+183)
	panel(Rect2(nameplate-Vector2(202,43),Vector2(404,86)),18)
	text_at("Levels %d – %d" % [chapter*10+1,chapter*10+10],nameplate,33,Styles.LIGHT[look])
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
		var v := Vector2(0,(b.y-a.y)*0.56)
		var segment := PackedVector2Array()
		for j in 15:
			segment.append(a.bezier_interpolate(a+v,b-v,b,j/14.0))
		var lit: bool = chapter*10+i+1 < game.profile.current
		draw_polyline(segment,Color(INK,.66),10,true)
		draw_polyline(segment,GOLD if lit else Color(MUTED,.55),3.5,true)
		if lit:
			sparkle(a.bezier_interpolate(a+v,b-v,b,fposmod(clock*.52,1)),7,LIGHT)
	for i in 10:
		var level := chapter*10+i+1
		var focus: bool = game.profile.current == level
		var unlocked: bool = game.profile.current >= level
		var complete := unlocked and not focus
		var p := points[i]
		if not game.profile.reduced:
			p.y += 41*(1-smoothstep(0,0.32,_age-i*0.026))
		var action := "level_%d" % level
		if focus:
			draw_circle(p,58+sin(clock*4)*3,Color(GOLD,0.68),false,3,true)
		if unlocked:
			targets[action] = Rect2(p-Vector2.ONE*49,Vector2.ONE*98)
		disc(p,40 if pressed==action else 46,Color("116e72") if complete else (GOLD if focus else INK),LIGHT if unlocked else Color("547582"))
		text_at(str(level),p,36,INK if focus else (PEARL if unlocked else MUTED),false,76)
		if complete:
			count_stars(p+Vector2(0,41),28,_ratings[i])
	var difficulty := game.Board.Levels.difficulty_for(game.profile.current) as String
	button("continue",Vector2(360,top+height-92),"Level %d   ·   %s" % [game.profile.current,difficulty],425,true,87)
