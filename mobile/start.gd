extends "res://online.gd"

# The desktop stage owns login, wire protocol, inventory and 3D hit tests.
# Emulate a single pointer for the shared Control hierarchy. Do not pass
# the original touch through as a second tap, including on the login page.
const MobileActions = preload("res://mobile/actions.gd")
const SERVER_FILE := "user://mobile_server.cfg"
const POTION_HOLD_MS := 420
var mobile_actions := MobileActions.new()
var touch_id := -1
var button_held := MOUSE_BUTTON_NONE
var last_touch := Vector2.ZERO
var last_address := ""
var potion_title := ""
var potion_since := 0
var potion_world: Array = []
var skill_touch := false
var aim_started := false

func _ready() -> void:
	super()
	if shell == null:
		return
	get_tree().quit_on_go_back = false
	add_child(mobile_actions)
	mobile_actions.setup(self)
	var prefs := ConfigFile.new()
	if prefs.load(SERVER_FILE) == OK:
		last_address = str(prefs.get_value("network", "server", ""))
	if shell.host_edit.text == shell.DEFAULT_SERVER:
		shell.host_edit.text = last_address
	shell.host_edit.placeholder_text = "游戏服 IP 或域名:54321"
	shell.host_edit.virtual_keyboard_enabled = true

func _process(delta: float) -> void:
	super(delta)
	if shell == null:
		return
	if not potion_title.is_empty():
		update_potion(last_touch, false)
	if not active:
		journey.hud.picker.hide()
	mobile_actions.refresh()
	# Persist only the address of a successfully entered world.
	if active and shell.session_host != "" and shell.session_host != last_address:
		last_address = shell.session_host
		var prefs := ConfigFile.new()
		prefs.set_value("network", "server", last_address)
		prefs.save(SERVER_FILE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if touch_id >= 0:
			release_pointer(last_touch, true)
			mobile_actions.reset()
			journey.hud.picker.hide()
			return
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit:
			focus.release_focus()
			DisplayServer.virtual_keyboard_hide()
		elif mobile_actions.armed:
			mobile_actions.reset()
		elif active and journey.hud.picker.visible:
			journey.hud.picker.hide()
		elif active:
			journey.open_system()
		else:
			send_key(KEY_ESCAPE)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if touch_id >= 0:
			release_pointer(last_touch, true)
		if active:
			journey.hud.picker.hide()
		mobile_actions.reset()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if is_node_ready() and mobile_actions.is_inside_tree():
			mobile_actions.layout_buttons.call_deferred()

func send_key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		get_viewport().push_input(key, true)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.index == touch_id and (event.canceled or not event.pressed):
			release_pointer(event.position, event.canceled)
		elif event.pressed and not event.canceled and touch_id < 0:
			if not get_viewport().get_visible_rect().has_point(event.position):
				return
			touch_id = event.index
			last_touch = event.position
			if active and begin_potion(event.position):
				return
			if mobile_actions.press(event.position):
				skill_touch = mobile_actions.armed
				aim_started = false
				return
			if mobile_actions.armed:
				skill_touch = true
				aim_started = true
				mobile_actions.preview(event.position)
				return
			button_held = MOUSE_BUTTON_LEFT
			move_pointer(event.position, false)
			click_pointer(event.position, true, false)
		return
	if event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		if event.index == touch_id:
			if skill_touch:
				last_touch = event.position
				if mobile_actions.button_at(last_touch) != "技能":
					aim_started = true
				mobile_actions.preview(last_touch)
			elif not potion_title.is_empty():
				last_touch = event.position
				update_potion(last_touch, false)
			elif button_held != MOUSE_BUTTON_NONE:
				move_pointer(event.position, true)
		return
	super(event)

# A shortcut tap is committed on release. Never synthesize mouse-down first:
# the shared HUD consumes a bottle immediately on mouse-down.
func potion_at(point: Vector2) -> String:
	if not active or journey.modal() or view.wardrobe.panel.visible or journey.hud.blocked:
		return ""
	for title in ["生命药", "法力药"]:
		var tile: Control = journey.hud.controls[title]
		if tile.is_visible_in_tree() and tile.get_global_rect().has_point(point):
			return title
	return ""

func begin_potion(point: Vector2) -> bool:
	var title := potion_at(point)
	if title.is_empty():
		var picker := journey.hud.picker
		if picker.is_visible_in_tree() and not picker.get_global_rect().has_point(point):
			picker.hide()
			return true # Closing the picker must not attack or walk.
		return false # Picker rows use the normal shared GUI hit test.
	mobile_actions.reset()
	if shell.hp > 0 and not shell.collecting_people:
		potion_title = title
		potion_since = Time.get_ticks_msec()
		potion_world = mobile_actions.world_key()
	return true

func update_potion(point: Vector2, released: bool) -> void:
	if potion_at(point) != potion_title or shell.hp <= 0 or shell.collecting_people \
			or mobile_actions.world_key() != potion_world:
		potion_title = ""
		return
	var held := Time.get_ticks_msec() - potion_since >= POTION_HOLD_MS
	if not held and not released:
		return
	var title := potion_title
	potion_title = ""
	if held:
		journey.hud.picker.toggle(1 if title == "生命药" else 2)
	else:
		journey.hud.picker.hide()
		journey.menu(title)

func held_mask() -> MouseButtonMask:
	return MOUSE_BUTTON_MASK_RIGHT if button_held == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT

func move_pointer(point: Vector2, dragging: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = point - last_touch
	if dragging:
		motion.button_mask = held_mask()
	last_touch = point
	get_viewport().push_input(motion, true)

func click_pointer(point: Vector2, down: bool, cancelled: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = button_held
	if down:
		mouse.button_mask = held_mask()
	mouse.position = point
	mouse.global_position = point
	mouse.pressed = down
	mouse.canceled = cancelled
	get_viewport().push_input(mouse, true)

func release_pointer(point: Vector2, cancelled: bool) -> void:
	if skill_touch:
		skill_touch = false
		# A tap on the skill key leaves the next touch armed. Moving back
		# to the key after aiming cancels, even when the finger lifts there.
		var keep := not cancelled and not aim_started and mobile_actions.button_at(point) == "技能"
		var cast := not cancelled and aim_started and mobile_actions.can_target(point)
		aim_started = false
		if not keep:
			mobile_actions.reset()
		if cast:
			button_held = MOUSE_BUTTON_RIGHT
			move_pointer(point, false)
			click_pointer(point, true, false)
			click_pointer(point, false, false)
			button_held = MOUSE_BUTTON_NONE
			pointer = Vector2(-1, -1)
		touch_id = -1
		return
	if cancelled:
		potion_title = ""
	elif not potion_title.is_empty():
		update_potion(point, true)
	# Cancel the GUI drag before sending mouse-up. A background transition
	# must not equip an item over the last slot touched by the player.
	if cancelled and get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	if button_held != MOUSE_BUTTON_NONE:
		click_pointer(point, false, cancelled)
	touch_id = -1
	button_held = MOUSE_BUTTON_NONE
