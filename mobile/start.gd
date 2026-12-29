extends "res://online.gd"

# The desktop stage owns login, wire protocol, inventory and 3D hit tests.
# Emulate a single pointer for the shared Control hierarchy. Do not pass
# the original touch through as a second tap, including on the login page.
const MobileActions = preload("res://mobile/actions.gd")
const SERVER_FILE := "user://mobile_server.cfg"
var mobile_actions := MobileActions.new()
var touch_id := -1
var button_held := MOUSE_BUTTON_NONE
var last_touch := Vector2.ZERO
var last_address := ""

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
			return
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit:
			focus.release_focus()
			DisplayServer.virtual_keyboard_hide()
		elif mobile_actions.armed:
			mobile_actions.reset()
		elif active:
			journey.open_system()
		else:
			send_key(KEY_ESCAPE)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if touch_id >= 0:
			release_pointer(last_touch, true)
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
			if mobile_actions.press(event.position):
				return
			button_held = MOUSE_BUTTON_RIGHT if mobile_actions.consume(event.position) else MOUSE_BUTTON_LEFT
			last_touch = event.position
			move_pointer(event.position, false)
			click_pointer(event.position, true, false)
		return
	if event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		if event.index == touch_id and button_held != MOUSE_BUTTON_NONE:
			move_pointer(event.position, true)
		return
	super(event)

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
	# Cancel the GUI drag before sending mouse-up. A background transition
	# must not equip an item over the last slot touched by the player.
	if cancelled and get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	if button_held != MOUSE_BUTTON_NONE:
		click_pointer(point, false, cancelled)
	touch_id = -1
	button_held = MOUSE_BUTTON_NONE
