extends "res://online.gd"

# The desktop stage owns login, wire protocol, inventory and 3D hit tests.
# Emulate a single pointer for the shared Control hierarchy. Do not pass
# the original touch through as a second tap, including on the login page.
const MobileActions = preload("res://mobile/actions.gd")
const SERVER_FILE := "user://mobile_server.cfg"
const HOLD_MS := 420
var mobile_actions := MobileActions.new()
var touch_id := -1
var gesture_epoch := 0
var loading := preload("res://mobile/loading.gd").new()
var button_held := MOUSE_BUTTON_NONE
var last_touch := Vector2.ZERO
var last_address := ""
var quick_title := ""
var quick_since := 0
var quick_world: Array = []
var skill_touch := false
var aim_started := false
var bag_press := -1
var bag_origin := Vector2.ZERO
var pressed_bag: WeakRef
var drag_started := false
var bag_item := -1

func _ready() -> void:
	super()
	if shell == null:
		return
	get_tree().quit_on_go_back = false
	# Poll the pending join before deciding which scene to display.
	shell.process_priority = process_priority - 1
	add_child(loading)
	add_child(mobile_actions)
	mobile_actions.setup(self)
	var prefs := ConfigFile.new()
	if prefs.load(SERVER_FILE) == OK:
		last_address = str(prefs.get_value("network", "server", ""))
	if shell.host_edit.text == shell.DEFAULT_SERVER:
		shell.host_edit.text = last_address if last_address != "" else ProjectSettings.get_setting("application/config/game_server", "")
	shell.host_edit.placeholder_text = "游戏服 IP 或域名:54321"
	shell.host_edit.virtual_keyboard_enabled = true

func _process(delta: float) -> void:
	super(delta)
	if shell == null:
		return
	loading.update_scene(self)
	if not quick_title.is_empty():
		update_quick(last_touch, false)
	if not active:
		journey.hud.collapse()
	mobile_actions.refresh()
	# Persist only the address of a successfully entered world.
	if active and shell.session_host != "" and shell.session_host != last_address:
		last_address = shell.session_host
		var prefs := ConfigFile.new()
		prefs.set_value("network", "server", last_address)
		prefs.save(SERVER_FILE)

func cancel_gesture() -> void:
	gesture_epoch += 1
	if touch_id >= 0:
		release_pointer(last_touch, true)
	mobile_actions.reset()

func _notification(what: int) -> void:
	if not is_node_ready() or shell == null:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if loading.visible:
			if shell.live_cid and not active:
				shell._on_leave()
			return
		if touch_id >= 0:
			release_pointer(last_touch, true)
			mobile_actions.reset()
			journey.hud.collapse()
			return
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit:
			focus.release_focus()
			DisplayServer.virtual_keyboard_hide()
		elif mobile_actions.armed:
			mobile_actions.reset()
		elif active and (journey.hud.picker.visible or journey.hud.belt.pick.visible or journey.hud.choices.visible):
			journey.hud.collapse()
		elif active:
			journey.open_system()
		else:
			send_key(KEY_ESCAPE)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		cancel_gesture()
		if active:
			journey.hud.collapse()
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

func handle_touch(event: InputEvent, epoch: int) -> void:
	if epoch != gesture_epoch or loading.visible:
		return
	if event is InputEventScreenTouch:
		if event.index == touch_id and (event.canceled or not event.pressed):
			# Android can coalesce every move before the release into one event.
			if not event.canceled and button_held==MOUSE_BUTTON_LEFT and last_touch!=event.position:
				drag_pointer(event.position)
			release_pointer(event.position, event.canceled)
		elif event.pressed and not event.canceled and touch_id < 0:
			if not get_viewport().get_visible_rect().has_point(event.position):
				return
			touch_id = event.index
			drag_started=false
			last_touch = event.position
			if active and begin_quick(event.position):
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
			var control := get_viewport().gui_get_hovered_control()
			if is_instance_valid(control) and control.get_script() == preload("res://ui/satchel.gd") and control.items.has(control.hover):
				bag_press = Time.get_ticks_msec()
				bag_origin = event.position
				pressed_bag = weakref(control)
				bag_item = control.hover
		return
	if event is InputEventScreenDrag:
		if event.index == touch_id:
			if skill_touch:
				last_touch = event.position
				if mobile_actions.button_at(last_touch) != "技能":
					aim_started = true
				mobile_actions.preview(last_touch)
			elif not quick_title.is_empty():
				last_touch = event.position
				update_quick(last_touch, false)
			elif button_held != MOUSE_BUTTON_NONE:
				drag_pointer(event.position)

func drag_pointer(point: Vector2) -> void:
	if point.distance_to(bag_origin)>8:
		bag_press=-1
	# Give the GUI a motion near the original slot to start dragging,
	# then a distinct motion at the destination for its drop hit-test.
	if not drag_started and point.distance_to(last_touch)>12.:
		drag_started=true
		move_pointer(last_touch.move_toward(point,11.),true)
	move_pointer(point,true)

func _input(event: InputEvent) -> void:
	if loading.visible and event is InputEventFromWindow:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		handle_touch.call_deferred(event, gesture_epoch)
		return
	super(event)

# Defer the entire belt gesture so a long press never spends an item.
func quick_at(point: Vector2) -> String:
	if not active or journey.modal() or view.wardrobe.panel.visible or journey.hud.blocked:
		return ""
	var bar = journey.hud
	if bar.strip.is_visible_in_tree() and bar.strip.get_global_rect().has_point(point):
		return "技能栏"
	for title in bar.Belt.KEYS:
		var tile: Control = bar.controls[title]
		if tile.is_visible_in_tree() and tile.get_global_rect().has_point(point):
			return title
	return ""

func begin_quick(point: Vector2) -> bool:
	var title := quick_at(point)
	if title.is_empty():
		return false
	mobile_actions.reset()
	if shell.hp > 0 and not shell.collecting_people:
		quick_title = title
		quick_since = Time.get_ticks_msec()
		quick_world = mobile_actions.world_key()
	return true

func update_quick(point: Vector2, released: bool) -> void:
	if quick_at(point) != quick_title or shell.hp <= 0 or shell.collecting_people or mobile_actions.world_key() != quick_world:
		quick_title = ""
		return
	var held := Time.get_ticks_msec() - quick_since >= HOLD_MS
	if not held and not released:
		return
	quick_title = ""
	button_held = MOUSE_BUTTON_RIGHT if held else MOUSE_BUTTON_LEFT
	move_pointer(point, false)
	click_pointer(point, true, false)
	click_pointer(point, false, false)
	button_held = MOUSE_BUTTON_NONE

func held_mask() -> MouseButtonMask:
	return MOUSE_BUTTON_MASK_RIGHT if button_held == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT

# An attached SubViewport cannot update the hovered control on its own.
# Route pointer events through the outer window, including the letterbox
# offset, so the engine resolves hover, button activation and drag targets.
func route_pointer(event: InputEventMouse) -> void:
	var display := get_viewport().get_parent() as SubViewportContainer
	var transform := display.get_global_transform_with_canvas()
	get_tree().root.push_input(event.xformed_by(transform), true)

func move_pointer(point: Vector2, dragging: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = point - last_touch
	if dragging:
		motion.button_mask = held_mask()
	last_touch = point
	route_pointer(motion)

func click_pointer(point: Vector2, down: bool, cancelled: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = button_held
	if down:
		mouse.button_mask = held_mask()
	mouse.position = point
	mouse.global_position = point
	mouse.pressed = down
	mouse.canceled = cancelled
	route_pointer(mouse)

# A SubViewport can lose the GUI drop on synthetic mouse-up. Resolve the
# hovered inventory target while the drag payload is still available, then
# end the engine drag first so the synthetic release cannot submit it twice.
func finish_inventory_drag(point: Vector2) -> void:
	var viewport:=get_viewport()
	if not viewport.gui_is_dragging():
		return
	var data=viewport.gui_get_drag_data()
	if not data is Dictionary or not data.has("inventory"):
		return
	var target:=viewport.gui_get_hovered_control()
	viewport.gui_cancel_drag()
	while is_instance_valid(target):
		var local:=target.get_global_transform_with_canvas().affine_inverse()*point
		if target.is_visible_in_tree() and Rect2(Vector2.ZERO,target.size).has_point(local) and target.has_method("_can_drop_data") and target._can_drop_data(local,data):
			target._drop_data(local,data)
			return
		if target.mouse_filter==Control.MOUSE_FILTER_STOP:
			break
		target=target.get_parent_control()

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
		quick_title = ""
	elif not quick_title.is_empty():
		update_quick(point, true)
	# Cancel the GUI drag before sending mouse-up. A background transition
	# must not equip an item over the last slot touched by the player.
	if cancelled and get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	if button_held != MOUSE_BUTTON_NONE:
		if cancelled:
			move_pointer(Vector2(-64,-64), true)
			point = Vector2(-64,-64)
		var bag = pressed_bag.get_ref() if pressed_bag else null
		var activate := not cancelled and not drag_started and bag_press >= 0 and Time.get_ticks_msec() - bag_press >= HOLD_MS and point.distance_to(bag_origin) <= 8 and not get_viewport().gui_is_dragging()
		bag_press = -1
		pressed_bag = null
		if not cancelled:
			finish_inventory_drag(point)
		click_pointer(point, false, cancelled)
		if activate and is_instance_valid(bag) and bag.is_visible_in_tree() and bag == get_viewport().gui_get_hovered_control() and bag.hover == bag_item and bag.selected == bag_item and not bag.storing():
			bag.activate()
	touch_id = -1
	button_held = MOUSE_BUTTON_NONE
