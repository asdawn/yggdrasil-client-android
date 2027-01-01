extends CanvasLayer
## Keep the legacy world hidden from selection until the 3D camera is ready.
const ATLAS := preload("res://world_map.gd")
var paper := TextureRect.new()
var caption := Label.new()
var first_frame := -1
var started := 0
var scene_id := 0

func _ready() -> void:
	layer = 95
	hide()
	paper.texture = preload("res://reliquia.png")
	paper.size = Vector2(1280,720)
	paper.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(paper)
	var box := StyleBoxFlat.new()
	box.bg_color = Color("20160def")
	box.border_color = Color("c29c59")
	box.set_border_width_all(2)
	box.set_corner_radius_all(9)
	caption.add_theme_stylebox_override("normal", box)
	caption.add_theme_font_size_override("font_size",19)
	caption.add_theme_color_override("font_color",Color("ffe5a7"))
	caption.position = Vector2(363,646)
	caption.size = Vector2(554,48)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	paper.add_child(caption)

func update_scene(game) -> void:
	var s = game.shell
	if s.road.room or (not s.enter_cid and not s.live_cid):
		if not game.active:
			s.show()
		hide()
		first_frame = -1
		scene_id = 0
		return
	if game.active and not visible and scene_id == s.live_scene:
		return
	if not visible:
		game.cancel_gesture()
		started = Time.get_ticks_msec()
		first_frame = -1
		show()
	s.hide()
	if game.active:
		scene_id = s.live_scene
		if first_frame < 0:
			first_frame = Engine.get_process_frames()
		elif Engine.get_process_frames() > first_frame and Time.get_ticks_msec() - started >= 360:
			hide()
			return
	else:
		first_frame = -1
	var at := ATLAS.MAPS.find(s.map_view.map_key)
	var place: String = ATLAS.TITLES[at] if at >= 0 and s.live_cid else "世界"
	var dots := "·".repeat(1 + int(Time.get_ticks_msec() / 340) % 3)
	caption.text = "正前往 " + place + "    " + dots
	if not game.active and Time.get_ticks_msec() - started > 10000:
		caption.text = "正在等待场景数据，按返回键返回选角"
