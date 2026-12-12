extends Node2D
## GPU light over the landscape, small foreground elements with independent paths.
const Styles := preload("res://scripts/styles.gd")
var art := Sprite2D.new()
var surface := ShaderMaterial.new()
var area := Rect2()
var look := 0
var place := 0
var speed := 0.0
var energy := 0.0
var reduced := false
var _frame := 0.0


func _init() -> void:
	show_behind_parent = true
	surface.shader = preload("res://scripts/shaders/sky.gdshader")
	art.material = surface
	art.show_behind_parent = true
	art.region_enabled = true
	art.centered = false
	add_child(art)


func setup(r: Rect2, level: int, choice: int, quiet: bool) -> void:
	area = r
	look = choice
	place = Styles.scene(level,choice)
	reduced = quiet
	art.texture = Styles.texture(place)
	var region := Styles.crop(place,area.size)
	art.region_rect = region
	art.scale = area.size/region.size
	art.position = r.position
	var uv := Rect2(region.position/art.texture.get_size(),region.size/art.texture.get_size())
	surface.set_shader_parameter("window",Vector4(uv.position.x,uv.position.y,uv.size.x,uv.size.y))
	surface.set_shader_parameter("shade",0.85 if level>0 else 0.02)
	surface.set_shader_parameter("current",float(place))
	surface.set_shader_parameter("waterline",[0.78,1.1,0.59,0.59,0.8,1.1,0.49][place])
	surface.set_shader_parameter("accent",Styles.LIGHT[look])
	surface.set_shader_parameter("pulse",0.0)
	energy = 0
	queue_redraw()


func _process(delta: float) -> void:
	if reduced:
		return
	speed += delta
	if energy > 0:
		energy = maxf(0,energy-1.4*delta)
		surface.set_shader_parameter("pulse",energy)
	surface.set_shader_parameter("tempo",speed)
	_frame += delta
	if _frame >= 1.0/50:
		_frame = 0
		queue_redraw()


func _draw() -> void:
	var accent: Color = Styles.LIGHT[look]
	var elapsed := speed if not reduced else 0.0
	for i in (34 if look==0 else 52):
		var v := elapsed*(0.024+0.004*(i%5))
		var phase := fposmod(i*0.683+v,1.0)
		var drift := 0.5+sin(elapsed*0.65+i*2.7)*0.05
		var pos := area.position+area.size*Vector2(fposmod(drift+i*0.518+v*0.31,1),1.0-phase)
		var c := Color(accent,sin(phase*PI)*(0.38+0.26*sin(i+elapsed*2)))
		var rad := 1.1+1.6*fposmod(i*0.462,1)
		match look:
			3:
				pos.y = area.end.y-pos.y
				var axis := Vector2.from_angle(6.28*phase+i)
				var cross := axis.orthogonal()*(0.6+0.36*cos(i+elapsed*3.4))
				c = Color(Color("ffb7da") if i%2 else Color("ffe2e6"),c.a)
				draw_primitive(PackedVector2Array([pos-axis*rad*4,pos-cross*rad*2,pos+axis*rad*2,pos+cross*rad*2]),PackedColorArray([c,c,c,c]),PackedVector2Array())
			4:
				var axis := Vector2.from_angle(i+elapsed)
				draw_line(pos-axis*rad*1.7,pos+axis*rad*1.7,c,rad*1.3,true)
			5:
				draw_circle(pos,rad*3.9,c,false,1.15,true)
				draw_arc(pos,rad*3.1,3.7,4.7,7,c,1.65,true)
			6:
				pos.x += cos(phase*TAU+i)*61
				draw_line(pos-Vector2(rad*2,0),pos+Vector2(rad*2,0),c,1.5,true)
				draw_line(pos-Vector2(0,rad*2),pos+Vector2(0,rad*2),c,1.5,true)
			_:
				draw_circle(pos,rad,c,true,-1,true)
				draw_circle(pos,rad*2.4,Color(c,c.a*.16))
				if look==2:
					draw_line(pos,pos+Vector2(-5,rad*7),Color(c,c.a*.41),rad,true)
	if look==1 or (place in [0,2,5] and look==0):
		for i in 3:
			var f := fposmod(i*0.353+elapsed*0.116,1.0)*6.0
			if f>=1.0:
				continue
			var a := Vector2(780-425*f,55+i*119+160*f)
			for j in 13:
				var c := Color(accent,sin(f*PI)*(1.-j/13.)*0.9)
				draw_line(a+Vector2(9,-3.4)*j,a+Vector2(9,-3.4)*(j+1),c,2,true)
