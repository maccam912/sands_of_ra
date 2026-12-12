extends Node2D
## Shared palette, lettering and gold inlay for the menus, HUD and board.

const GOLD := Color("f6ca70")
const LIGHT := Color("fff2bd")
const PEARL := Color("fff8e0")
const JADE := Color("67f2d3")
const MUTED := Color("aacbd5")
const INK := Color("06182a")
const BRONZE := Color("915329")
const TRIM := Color("bf914a")
const OCEAN := Color("0b3345")
const FACES := [Color("ff4353"), Color("31fff7"), Color("ffce35"), Color("d772ff"), Color("54f783"), Color("5d89ff")]
const BODY := preload("res://assets/fonts/Barlow-SemiBold.ttf")
const DISPLAY := preload("res://assets/fonts/Cinzel.ttf")
const JEWELS := preload("res://assets/art/jewels.png")
const VISTAS := preload("res://assets/art/landscapes.png")
const REGIONS := [
	Rect2(66, 63, 452, 418), Rect2(598, 10, 349, 489), Rect2(1032, 42, 444, 439),
	Rect2(36, 533, 474, 419), Rect2(553, 520, 425, 441), Rect2(1041, 540, 427, 420),
]
const POWERS := ["", "Sun ray", "Sun ray", "Nova", "Falcon", "Prism"]
const PLACES := ["Giza", "Philae", "The Lotus Court"]
const COMBOS := {
	"1+1": "Twin rays", "1+2": "Twin rays", "2+2": "Twin rays",
	"1+3": "Solar flare", "2+3": "Solar flare", "3+3": "Supernova",
	"1+4": "Sky sweep", "2+4": "Sky sweep", "3+4": "Starfall", "4+4": "Falcon flight",
	"1+5": "Sun storm", "2+5": "Sun storm", "3+5": "Firestorm",
	"4+5": "Flock of gold", "5+5": "Eclipse",
}

var heading := FontVariation.new()
var targets := {}
var pressed := ""
var clock := 0.0


func _init() -> void:
	heading.base_font = DISPLAY
	heading.variation_opentype = { 0x77676874: 700 }
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func text_at(s: String, p: Vector2, size: int, color := PEARL, fancy := false, limit := 695.0, shadow := 0, left := false) -> void:
	var font: Font = heading if fancy else BODY
	var width := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width > limit:
		size = maxi(12, floori(size * limit / width))
		width = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := p + Vector2(0.0 if left else -width / 2, (font.get_ascent(size) - font.get_descent(size)) / 2)
	if shadow > 0:
		draw_string_outline(font, baseline, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow, Color(INK, color.a * 0.94))
	draw_string(font, baseline, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func grad(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x,r.position.y), r.end, Vector2(r.position.x,r.end.y)]),
		PackedColorArray([top,top,bottom,bottom]))


func lozenge(p: Vector2, w: float, h: float, c: Color) -> void:
	if w < 0.001 or h < 0.001:
		return
	# Emit a quad directly. Near the end of a sparkle's fade, a subpixel
	# diamond can be too small for the generic polygon triangulator.
	draw_primitive(PackedVector2Array([p-Vector2(w,0),p-Vector2(0,h),p+Vector2(w,0),p+Vector2(0,h)]),
		PackedColorArray([c,c,c,c]), PackedVector2Array())


func separator(p: Vector2, w: float, c := TRIM) -> void:
	for side in [-1,1]:
		lozenge(p + Vector2(side*(w*0.25+6),0),w*0.25-6,1.3,c)
	lozenge(p,7,5,c)


func sparkle(p: Vector2, r: float, c: Color) -> void:
	if r < 0.005:
		return
	lozenge(p,r,r*0.16,c)
	lozenge(p,r*0.14,r*1.3,c)
	draw_circle(p,r*0.23,c)


func rim(r: Rect2, corner: float, top: Color, bottom: Color) -> void:
	var a := Vector2(corner,0)
	var b := Vector2(0,corner)
	var tr := Vector2(r.end.x,r.position.y)
	var bl := Vector2(r.position.x,r.end.y)
	draw_polygon(PackedVector2Array([r.position+a, tr-a, tr+b, r.end-b, r.end-a, bl+a, bl-b, r.position+b]),
		PackedColorArray([top,top,top,bottom,bottom,bottom,bottom,top]))


func panel(r: Rect2, cut := 19.0, top := OCEAN, base := INK) -> void:
	rim(Rect2(r.position+Vector2(0,6),r.size),cut,Color("02111d"),Color("030d1a"))
	rim(r,cut,LIGHT,BRONZE)
	rim(r.grow(-3),cut-1,Color("573927"),GOLD)
	rim(r.grow(-5),cut-2,top,base)


func button(id: String, p: Vector2, label: String, width: float, primary := false, height := 83.0, size := 32) -> void:
	var r := Rect2(p.x-width/2,p.y-height/2,width,height)
	targets[id] = r.grow(4)
	if pressed == id:
		r = r.grow(-4)
		r.position.y += 3
	var cut := minf(height*0.32,28.0)
	panel(r,cut,Color("ffe791") if primary else Color("145067"),Color("ec931b") if primary else Color("092535"))
	rim(Rect2(r.position+Vector2(9,8),Vector2(r.size.x-18,r.size.y*0.47)),cut*0.46, Color("fffcdc46"),Color("fff7b008"))
	var c := Color("54240d") if primary else LIGHT
	for sign_x in [-1,1]:
		var anchor := r.get_center()+Vector2(sign_x*(r.size.x/2-24),0)
		if width > 250:
			lozenge(anchor,7,11,Color("a55516") if primary else TRIM)
			lozenge(anchor,4,7,Color("13656a") if primary else JADE)
	text_at(label,r.get_center(),size,c,true,width-(86 if width>250 else 29))


func disc(p: Vector2, radius: float, body := OCEAN, edge := GOLD) -> void:
	draw_circle(p+Vector2(0,3),radius+2,Color("03101cc2"),true,-1,true)
	draw_circle(p,radius,edge,true,-1,true)
	draw_circle(p,radius-2.5,INK,true,-1,true)
	draw_circle(p,radius-5.0,body,true,-1,true)
	draw_arc(p,radius-5,-PI,-0.2,30,Color("ffffff3f"),2,true)


func icon_button(id: String, p: Vector2, symbol: String, radius := 39.0, enabled := true) -> void:
	if enabled:
		targets[id] = Rect2(p-Vector2.ONE*(radius+8),Vector2.ONE*(radius*2+16))
	if pressed == id:
		radius *= 0.92
	disc(p,radius,Color("156378") if pressed == id else OCEAN,GOLD if enabled else Color("546e73"))
	glyph(p,symbol,radius*0.46,LIGHT if enabled else Color("71929b"))


func glyph(p: Vector2, symbol: String, r: float, c: Color) -> void:
	draw_set_transform(p,0,Vector2.ONE)
	match symbol:
		"pause":
			for x in [-0.44,0.44]:
				_scaled_line(r,Vector2(x,-0.86),Vector2(x,0.86),c,0.44,true)
		"help":
			_scaled_arc(r,Vector2(0,-0.38),0.53,PI,7.58,24,c,0.26,true)
			_scaled_line(r,Vector2(0,0.04),Vector2(0,0.46),c,0.26,true)
			_scaled_circle(r,Vector2(0,0.86),0.17,c,true,-1,true)
		"settings":
			for i in 8:
				var v := Vector2.from_angle(TAU*i/8)
				_scaled_line(r,v*0.65,v*1.04,c,0.36,true)
			_scaled_circle(r,Vector2.ZERO,0.62,c,false,0.33,true)
		"undo":
			_scaled_arc(r,Vector2(0.04,0.19),0.76,-PI*0.5,PI*0.84,36,c,0.25,true)
			_scaled_line(r,Vector2(0.1,-0.57),Vector2(-0.74,-0.57),c,0.25,true)
			_scaled_polyline(r,PackedVector2Array([Vector2(-0.38,-1.06),Vector2(-0.95,-0.57),Vector2(-0.38,-0.07)]),c,0.25,true)
		"hint":
			_scaled_arc(r,Vector2(0,-0.32),0.65,2.15,7.27,32,c,0.2,true)
			for y in [0.39,0.72,1.02]:
				var w := 0.38 if y < 1.0 else 0.22
				_scaled_line(r,Vector2(-w,y),Vector2(w,y),c,0.18,true)
			sparkle(Vector2(0,-0.31)*r,0.31*r,c)
		"map":
			for i in 3:
				var x := i*0.7-1.05
				var rise := -0.22 if i == 1 else 0.22
				_scaled_polyline(r,PackedVector2Array([Vector2(x,-0.8-rise),Vector2(x+0.7,-0.8+rise),Vector2(x+0.7,0.8+rise),Vector2(x,0.8-rise),Vector2(x,-0.8-rise)]),c,0.15,true)
		"close":
			for d in [-1,1]:
				_scaled_line(r,Vector2(-0.65,d*0.65),Vector2(0.65,-d*0.65),c,0.25,true)
		"check":
			_scaled_polyline(r,PackedVector2Array([Vector2(-0.94,0),Vector2(-0.24,0.7),Vector2(1,-0.72)]),c,0.29,true)
		"next", "prev":
			var x := 0.47 if symbol == "next" else -0.47
			_scaled_polyline(r,PackedVector2Array([Vector2(-x,-0.86), Vector2(x,0), Vector2(-x,0.86)]),c,0.26,true)
	draw_set_transform(Vector2.ZERO)


func jewel(p: Vector2, code: int, size: float, tint := Color.WHITE, stretch := Vector2.ONE) -> void:
	if code < 0 or size < 0.5:
		return
	var idx := code % 10
	var region: Rect2 = REGIONS[idx]
	var dims := region.size * (size / region.size[region.size.max_axis_index()]) * stretch
	if idx == 1:
		dims.x *= 1.19
		dims.y *= 1.06
	if idx == 5:
		dims *= 0.91
	var bounds := Rect2(p-dims*0.5,dims)
	var power := code / 10
	if power:
		var r := size*0.54
		var gold := Color(LIGHT,tint.a)
		for i in 3:
			draw_circle(p,r*(1.18-i*0.1),Color(GOLD,tint.a*0.13))
		for i in 3:
			var a := i*TAU/3+clock*1.6
			draw_arc(p,r,a,a+1.55,20,gold,2.4,true)
			sparkle(p+Vector2.from_angle(a)*r,size*0.12,gold)
	draw_texture_rect_region(JEWELS,Rect2(bounds.position+Vector2(0,size*0.055),dims),region,Color(0,0,0,tint.a*0.62))
	draw_texture_rect_region(JEWELS,bounds,region,tint)
	if power:
		power_mark(p,power,size,tint.a)


func power_mark(p: Vector2, power: int, size: float, opacity: float) -> void:
	var dark := Color("382232",opacity)
	var white := Color("fffbe1",opacity)
	var gold := Color("ffcd42",opacity)
	draw_set_transform(p,PI/2 if power==2 else 0.0,Vector2.ONE)
	match power:
		1,2:
			for pass_i in 2:
				var c := white if pass_i else dark
				_scaled_line(size,Vector2(-0.52,0),Vector2(0.52,0),c,0.096 if pass_i else 0.165,true)
				for d in [-1,1]:
					_scaled_polyline(size,PackedVector2Array([Vector2(d*0.34,-0.19),Vector2(d*0.54,0),Vector2(d*0.34,0.19)]),c,0.10 if pass_i else 0.165,true)
		3:
			for i in 8:
				var v := Vector2.from_angle(i*PI/4)
				_scaled_line(size,v*0.24,v*0.55,dark,0.115,true)
				_scaled_line(size,v*0.24,v*0.55,white,0.064,true)
			_scaled_circle(size,Vector2.ZERO,0.22,dark)
			_scaled_circle(size,Vector2.ZERO,0.18,gold)
			sparkle(Vector2.ZERO,0.13*size,white)
		4:
			for d in [-1,1]:
				for i in 3:
					var a := Vector2(0.09*d,i*0.12-0.1)
					var b := Vector2(d*(0.55-i*0.1),i*0.18-0.29)
					_scaled_line(size,a,b,dark,0.165,true)
					_scaled_line(size,a,b,white,0.097,true)
			lozenge(Vector2.ZERO,0.13*size,0.24*size,dark)
			lozenge(Vector2.ZERO,0.075*size,0.16*size,gold)
		5:
			_scaled_circle(size,Vector2.ZERO,0.34,dark)
			for i in 6:
				_scaled_arc(size,Vector2.ZERO,0.234,i*PI/3+clock,(i+1)*PI/3+clock,9,Color(FACES[i],opacity),0.143,true)
			sparkle(Vector2.ZERO,0.16*size,white)
	draw_set_transform(Vector2.ZERO)


# Scale vertices before drawing so Godot's antialiasing stays one pixel wide.
func _scaled_line(s: float, a: Vector2, b: Vector2, c: Color, width: float, aa: bool) -> void:
	draw_line(a*s,b*s,c,width*s,aa)


func _scaled_polyline(s: float, points: PackedVector2Array, c: Color, width: float, aa: bool) -> void:
	for i in points.size():
		points[i] *= s
	draw_polyline(points,c,width*s,aa)


func _scaled_arc(s: float, p: Vector2, r: float, start: float, end: float, n: int, c: Color, width: float, aa: bool) -> void:
	draw_arc(p*s,r*s,start,end,n,c,width*s,aa)


func _scaled_circle(s: float, p: Vector2, r: float, c: Color, fill := true, width := -1.0, aa := true) -> void:
	draw_circle(p*s,r*s,c,fill,-1.0 if fill else width*s,aa)
