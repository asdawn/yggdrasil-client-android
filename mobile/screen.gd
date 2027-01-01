extends SubViewportContainer
## Keep the world, overlays and touch coordinates on the same 16:9 canvas.
const DESIGN := Vector2(1280, 720)
var previous := Rect2()

static func fitted(window: Rect2, safe: Rect2) -> Rect2:
	var area := window.intersection(safe)
	if not area.has_area():
		area = window
	var factor := minf(area.size.x / DESIGN.x, area.size.y / DESIGN.y)
	var extent := DESIGN * factor
	return Rect2(area.get_center() - extent * 0.5, extent)

func _ready() -> void:
	# Keep GUI routing independent of the outer window's handled touch.
	get_tree().root.gui_embed_subwindows = true
	$World.handle_input_locally = true
	get_viewport().size_changed.connect(layout)
	layout()

func _process(_delta: float) -> void:
	# Insets can change without a resize when the system bars reappear.
	if Engine.get_process_frames() % 8 == 0:
		layout()

func layout() -> void:
	var window := get_viewport().get_visible_rect()
	if not window.has_area():
		return
	var safe := window
	if OS.has_feature("android"):
		var cutout := Rect2(DisplayServer.get_display_safe_area())
		if cutout.has_area():
			safe = cutout
		var keyboard := DisplayServer.virtual_keyboard_get_height()
		if keyboard > 0:
			var top := DisplayServer.screen_get_size().y - keyboard
			safe.size.y = minf(safe.end.y, top) - safe.position.y
	var fit := fitted(window, safe)
	if fit.is_equal_approx(previous):
		return
	previous = fit
	var game := $World/Online
	if game.is_node_ready():
		game.cancel_gesture()
	size = DESIGN
	position = fit.position
	scale = Vector2.ONE * (fit.size.x / DESIGN.x)
