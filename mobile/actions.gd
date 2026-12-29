extends CanvasLayer

# Layout uses the shared 1280 × 720 canvas. Leave the bottom HUD, the
# party list and the minimap clear. All actions use the live PC handlers.
const BUTTONS := [
	[Vector2(1200, 562), 49.0, "普攻"],
	[Vector2(1095, 545), 42.0, "技能"],
	[Vector2(1196, 453), 39.0, "交互"]
]
const TIMEOUT_MS := 6000
var game
var armed := false
var expires := 0
var paint := Control.new()
var face := SystemFont.new()

func setup(owner_game) -> void:
	game = owner_game
	layer = 80
	face.font_names = PackedStringArray(["Noto Sans CJK SC", "Droid Sans Fallback", "Microsoft YaHei"])
	paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paint)
	paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paint.draw.connect(draw_buttons)
	visible = false

func refresh() -> void:
	var allowed: bool = game.active and not game.journey.modal() and not game.view.wardrobe.panel.visible
	if not allowed or (armed and Time.get_ticks_msec() >= expires):
		reset()
	visible = allowed

func reset() -> void:
	if armed:
		armed = false
		paint.queue_redraw()

func press(point: Vector2) -> bool:
	if not visible:
		return false
	for button in BUTTONS:
		if point.distance_to(button[0]) > button[1]:
			continue
		match button[2]:
			"普攻":
				reset()
				game.shell._server_attack()
			"技能":
				armed = not armed
				expires = Time.get_ticks_msec() + TIMEOUT_MS
				paint.queue_redraw()
				if armed:
					game.view.message("点选目标或地面施放技能")
			"交互":
				reset()
				game.journey.interact()
		return true
	return false

func consume(point: Vector2) -> bool:
	if not armed:
		return false
	reset()
	return visible and not game.journey.hud.captures(point) and not game.view.wardrobe.captures(point)

func draw_buttons() -> void:
	for button in BUTTONS:
		var center: Vector2 = button[0]
		var radius: float = button[1]
		var aiming: bool = armed and button[2] == "技能"
		var rim := Color("91e9ff") if aiming else Color("d7bc85")
		var label: String = "取消" if aiming else button[2]
		paint.draw_circle(center, radius, Color("0b101bdc"), true, -1.0, true)
		paint.draw_arc(center, radius - 2, 0, TAU, 64, rim, 2.0, true)
		paint.draw_arc(center, radius - 7, -2.6, 0.15, 36, Color(rim, .55), 1.5, true)
		paint.draw_string(face, center + Vector2(-radius, 8), label, HORIZONTAL_ALIGNMENT_CENTER, radius * 2, 22, rim)
