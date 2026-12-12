extends RefCounted


## Ask Android to match our render target on startup and after surface recreation.
## The OS still chooses a supported refresh rate and honors power-saving limits.
static func request_120() -> void:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	var version = JavaClassWrapper.wrap("android.os.Build$VERSION")
	if not version or version.SDK_INT < 30:
		return
	var runtime = Engine.get_singleton("AndroidRuntime")
	var activity = runtime.getActivity()
	if not activity:
		return
	var request := func() -> void:
		if activity.isDestroyed():
			return
		var godot = activity.getGodot()
		if not godot or not godot.getRenderView():
			return
		var surface = godot.getRenderView().getView().getHolder().getSurface()
		if surface and surface.isValid():
			# FRAME_RATE_COMPATIBILITY_DEFAULT allows seamless changes for games.
			surface.setFrameRate(120.0, 0)
	activity.runOnUiThread(runtime.createRunnableFromGodotCallable(request))
