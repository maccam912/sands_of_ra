extends Node2D
## Trace each exposed tile edge once, then round every turn. Outer islands
## and internal holes get the same bevel. The landscape fills the empty space.
const Styles := preload("res://scripts/styles.gd")
var cells: Array
var layers: Array
var w: int
var unit: float
var style: int
var rails: Array[PackedVector2Array] = []


func setup(width: int, size: float, pieces: Array, sand: Array, look: int) -> void:
	w = width
	unit = size
	cells = pieces
	layers = sand
	style = look
	_trace()
	queue_redraw()


func _trace() -> void:
	var links := {}
	var directions := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
	rails.clear()
	for i in cells.size():
		if cells[i]<0:
			continue
		var corner := Vector2i(i%w, i/w)
		for k in 4:
			var q: Vector2i = Vector2i(i%w,i/w)+directions[(k+3)%4]
			if q.x<0 or q.x>=w or q.y<0 or q.y*w>=cells.size() or cells[q.y*w+q.x]<0:
				if not links.has(corner):
					links[corner] = []
				links[corner].append(corner+directions[k])
			corner += directions[k]
	while not links.is_empty():
		var first: Vector2i = links.keys()[0]
		var p := first
		var loop := PackedVector2Array()
		var prev := Vector2i.ZERO
		while true:
			loop.append(Vector2(p)*unit)
			var choices: Array = links[p]
			# At a diagonal touch turn clockwise to stay on this island.
			var pick := choices.find(p+Vector2i(-prev.y,prev.x))
			var next: Vector2i = choices.pop_at(maxi(0,pick))
			if choices.is_empty():
				links.erase(p)
			prev = next-p
			p = next
			if p == first:
				break
		var rounded := PackedVector2Array()
		for j in loop.size():
			var c := loop[j]
			var a := c.lerp(loop[j-1],0.235)
			var b := c.lerp(loop[(j+1)%loop.size()],0.235)
			for k in 7:
				var t := k/6.0
				rounded.append(a.lerp(c,t).lerp(c.lerp(b,t),t))
		rounded.append(rounded[0])
		rails.append(rounded)


func _draw() -> void:
	if cells.is_empty():
		return
	var ink: Color = Styles.STONE[style]
	var gold: Color = Styles.LIGHT[style]
	for points in rails:
		draw_polyline(points,Color("04082236"),32,true)
		draw_polyline(points,Color("03071f6a"),22,true)
		draw_polyline(points,ink.darkened(0.55),15,true)
		draw_polyline(points,Color(gold,0.7),10,true)
		draw_polyline(points,ink.darkened(.35),7,true)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(roundi(unit*0.16))
	box.corner_detail = 6
	box.anti_aliasing = true
	for i in cells.size():
		if cells[i]<0:
			continue
		var p := Vector2(i%w,i/w)*unit
		var r := Rect2(p,Vector2.ONE*unit)
		draw_rect(r.grow(0.45),ink.darkened(.35))
		var pale := (i%w+i/w)%2 == 0
		box.bg_color = ink if pale else ink.darkened(0.155)
		if layers[i] > 0:
			box.bg_color = Color("d28c4b") if layers[i]==1 else Color("ffcb72")
		draw_style_box(box,r.grow(-1.25))
		draw_line(p+Vector2(.2,.04)*unit,p+Vector2(.8,.04)*unit,Color(1,1,1,.06),1,true)
		if layers[i] > 0:
			for j in 20:
				var a := p+unit*Vector2(0.07+fmod(j*.62,.86),0.08+fmod(j*.47,.86))
				draw_circle(a,1.8,Color("ffde94"))
			if layers[i] > 1:
				draw_rect(r.grow(-6),Color("af632d"),false,2,true)
