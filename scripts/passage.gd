extends ColorRect
## A full-screen front of wind-blown sand covers the cut. Its midpoint
## completely occludes both views, even on phones with wide safe insets.
var active := false
var _age := 0.0
var _duration := 0.56
var _switch: Callable
var _veil := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 100
	_veil.shader = preload("res://scripts/shaders/passage.gdshader")
	material = _veil
	visible = false
	set_process(false)


func travel(action: Callable, backward: bool, quiet: bool, hue: Color) -> void:
	if active:
		return
	_switch = action
	_duration = 0.33 if quiet else 0.60
	_age = 0
	_veil.set_shader_parameter("progress",0.0)
	_veil.set_shader_parameter("reverse",backward)
	_veil.set_shader_parameter("quiet",quiet)
	_veil.set_shader_parameter("gold",hue)
	visible = true
	active = true
	set_process(true)


func _process(delta: float) -> void:
	_age += delta
	var t := minf(1,_age/_duration)
	if _switch.is_valid() and t>=0.5:
		_switch.call()
		_switch = Callable()
		t = 0.5
		_age = _duration*0.5
	_veil.set_shader_parameter("progress",t)
	if t >= 1.0:
		visible = false
		active = false
		set_process(false)
