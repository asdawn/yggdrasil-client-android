extends CanvasLayer

# 1366 × 768 landscape scales the shared 1280 × 720 HUD. Leave the bottom HUD, the
# party list and the minimap clear. All actions use the live PC handlers.
const BUTTONS := [
	[Vector2(1200, 510), 49.0, "普攻"],
	[Vector2(1090, 512), 43.0, "技能"],
	[Vector2(1200, 402), 41.0, "交互"]
]
const SAFE_MARGIN := 16.0
const TIMEOUT_MS := 6000
var game
var armed := false
var expires := 0
var aim_world: Array = []
var aim_slot := 0
var return_ready := false
var target := Vector2(-1, -1)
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
	get_viewport().size_changed.connect(layout_buttons)
	layout_buttons()

func layout_buttons() -> void:
	reset()
	# Safe-area pixels include any black bars. Work in the same logical
	# coordinates as the mouse hit tests and translate the entire cluster.
	var viewport := get_viewport()
	var bounds := viewport.get_visible_rect()
	var pixels := Rect2(DisplayServer.get_display_safe_area())
	if pixels.has_area():
		var logical := viewport.get_screen_transform().affine_inverse() * pixels
		var clipped := bounds.intersection(logical)
		if clipped.has_area():
			bounds = clipped
	var corner := Vector2.ZERO
	for button in BUTTONS:
		var center: Vector2 = button[0]
		var radius: float = button[1]
		corner = corner.max(center + Vector2.ONE * radius)
	paint.position = (bounds.end - corner - Vector2.ONE * SAFE_MARGIN).min(Vector2.ZERO)

func world_key() -> Array:
	# A portal or a change of floor can keep the same character session.
	var s = game.shell
	# Do not let an aim begun on one pin return to its replacement.
	var f = s.field_mouse
	var pin: int = f.pin_origin if f.bound == 5 and f.pin_left(s) else 0
	return [s.live_cid, s.live_scene, s.map_view.map_key, s.floor_id, s.map_view.maze_floor, pin]

func refresh() -> void:
	var allowed: bool = (game.active and game.shell.hp > 0 and not game.journey.modal()
			and not game.view.wardrobe.panel.visible and not game.journey.hud.picker.visible)
	if not allowed or (armed and (Time.get_ticks_msec() >= expires
			or world_key() != aim_world or game.shell.field_mouse.bound != aim_slot)):
		reset()
	var has_pin: bool = allowed and game.shell.field_mouse.ground_skill(game.shell) == 9005
	if return_ready != has_pin:
		return_ready = has_pin
		paint.queue_redraw()
	visible = allowed

func reset() -> void:
	if armed:
		armed = false
		target = Vector2(-1, -1)
		game.pointer = target
		paint.queue_redraw()

func button_at(point: Vector2) -> String:
	var local_point := point - paint.position
	for button in BUTTONS:
		if local_point.distance_to(button[0]) <= button[1]:
			return button[2]
	return ""

func press(point: Vector2) -> bool:
	# A menu or timeout may have changed since the last rendered frame.
	refresh()
	if not visible:
		return false
	match button_at(point):
		"普攻":
			reset()
			game.shell._server_attack()
		"技能":
			if armed:
				reset()
				return true
			armed = true
			aim_world = world_key()
			aim_slot = game.shell.field_mouse.bound
			expires = Time.get_ticks_msec() + TIMEOUT_MS
			game.pointer = target
			paint.queue_redraw()
			if return_ready:
				game.view.message("松在空地返回星钉，松在怪物上攻击。滑回取消")
			else:
				game.view.message("拖动瞄准，松手施放。滑回技能键取消")
		"交互":
			reset()
			game.journey.interact()
		_:
			return false
	return true

func can_target(point: Vector2) -> bool:
	refresh()
	if not armed or not get_viewport().get_visible_rect().has_point(point):
		return false
	var chart = game.journey.chart
	return (button_at(point).is_empty() and not game.journey.hud.captures(point)
			and not game.view.wardrobe.captures(point) and not game.view.wardrobe.options.get_popup().visible
			and not (chart.visible and chart.get_rect().has_point(point)) and game.journey.loot.hit(point) < 0)

func preview(point: Vector2) -> void:
	# The shared 3D stage uses this logical point for target and landing previews.
	target = point if can_target(point) else Vector2(-1, -1)
	game.pointer = target
	paint.queue_redraw()

func draw_buttons() -> void:
	if armed and target.x >= 0:
		var reticle := target - paint.position
		paint.draw_arc(reticle, 32, 0, TAU, 48, Color("061415"), 5.0, true)
		paint.draw_arc(reticle, 32, 0, TAU, 48, Color("91e9ff"), 2.0, true)
	for button in BUTTONS:
		var center: Vector2 = button[0]
		var radius: float = button[1]
		var aiming: bool = armed and button[2] == "技能"
		var rim := Color("91e9ff") if aiming else Color("d7bc85")
		var label: String = "取消" if aiming else button[2]
		if return_ready and button[2] == "技能" and not aiming:
			label = "返身"
			rim = Color("93ebff")
		paint.draw_circle(center, radius, Color("0b101bdc"), true, -1.0, true)
		paint.draw_arc(center, radius - 2, 0, TAU, 64, rim, 2.0, true)
		paint.draw_arc(center, radius - 7, -2.6, 0.15, 36, Color(rim, .55), 1.5, true)
		paint.draw_string(face, center + Vector2(-radius, 8), label, HORIZONTAL_ALIGNMENT_CENTER, radius * 2, 22, rim)
