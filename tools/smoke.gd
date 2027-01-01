extends SceneTree

var bad := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		bad += 1
		push_error(label)

func touch(pos: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = pressed
	event.position = pos
	root.push_input(event, true)

func _initialize() -> void:
	go.call_deferred()

func tap(panel, pos: Vector2, hold := false) -> void:
	var physical:Vector2 = panel.position + pos * panel.scale
	touch(physical,true)
	await process_frame
	if hold:
		panel.get_node("World/Online").quick_since -= 500
		await process_frame
	touch(physical,false)
	await process_frame
	await process_frame

func world(panel, app, s) -> void:
	# A loopback sink records protocol intents without accessing any account.
	var listener := TCPServer.new()
	check(listener.listen(0,"127.0.0.1") == OK,"loopback")
	s.set_process(false)
	s.tcp.connect_to_host("127.0.0.1",listener.get_local_port())
	for i in 100:
		s.tcp.poll()
		if listener.is_connection_available() and s.tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			break
		await process_frame
	var peer := listener.take_connection()
	check(peer!=null,"test socket")
	s.live_cid=7
	s.live_scene=1
	s.live_job=1
	s.live_level=10
	s.terrain_digest=app.digest
	s.map_view.here=Vector2i(48,28)
	s.max_hp=0
	await process_frame
	await process_frame
	check(app.loading.visible and not s.visible,"atlas covers pending snapshot")
	s.hp=100
	s.max_hp=100
	s.max_mp=100
	s.mp=100
	s.entrance.hide()
	await process_frame
	await process_frame
	app.loading.started -= 500
	await process_frame
	await process_frame
	check(app.active and app.mobile_actions.visible and not app.loading.visible, "world + actions")
	var journey=app.journey
	var bar=journey.hud
	await tap(panel,bar.quick["系统"].get_center())
	check(journey.system_menu.visible, "system")
	await tap(panel,journey.buttons["继续游戏"].get_global_rect().get_center())
	check(not journey.modal(), "resume")
	for name in ["角色","背包"]:
		await tap(panel,bar.quick[name].get_center())
		check(not s.focus_stack.is_empty() and s.focus_stack.back().get_meta("title")==name, name)
		await tap(panel,bar.quick[name].get_center())
		check(s.focus_stack.is_empty(),"close "+name)
	await tap(panel,bar.quick["任务"].get_center())
	check(journey.mode=="任务", "journal")
	journey.close()
	await process_frame
	await tap(panel, bar.strip.get_global_rect().get_center())
	check(bar.choices.visible,"skills")
	await tap(panel,bar.choices.get_child(0).get_global_rect().get_center())
	check(journey.box.visible and not bar.choices.visible,"combo")
	journey.close()
	await process_frame
	for n in 4:
		await tap(panel,bar.quick[bar.Belt.KEYS[n]].get_center(),true)
		check(bar.belt.pick.visible and bar.belt.editing==n, "belt slot "+str(n))
		bar.collapse()
		await process_frame
	await tap(panel,Vector2(1090,512))
	check(app.mobile_actions.armed, "arm skill")
	await tap(panel,Vector2(1090,512))
	check(not app.mobile_actions.armed,"cancel skill")
	var before:int = s.action_seq
	await tap(panel,Vector2(1200,510))
	check(s.action_seq == before + 1, "one basic attack")
	before = s.action_seq
	var floor_point:Vector2 = app.view.camera.unproject_position(app.view.grid.world(Vector2(49.5,28.5)))
	await tap(panel,floor_point)
	check(s.action_seq == before + 1, "one move")
	check(peer!=null and peer.get_available_bytes()>0, "protocol traffic")
	s.tcp.disconnect_from_host()
	listener.stop()
	s.live_cid=0
	print("World input checks complete, failures ",bad)



func go() -> void:
	var panel = load("res://mobile/screen.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	await process_frame
	var app = panel.get_node("World/Online")
	var s = app.shell
	check(s.host_edit.text.ends_with(":54321"),"default server")
	for dims in [Vector2i(1280,720),Vector2i(2400,1080),Vector2i(2340,1080),Vector2i(1920,1080),Vector2i(2048,1536),Vector2i(960,540),Vector2i(2560,1080),Vector2i(1366,768),Vector2i(1280,800)]:
		root.size = dims
		await process_frame
		panel.layout()
		await process_frame
		var area := Rect2(Vector2.ZERO,Vector2(dims))
		var rect:Rect2 = panel.previous
		check(area.grow(0.1).encloses(rect) and is_equal_approx(rect.size.aspect(),16.0/9.0),"fit "+str(dims))
		var clipped:Rect2 = panel.fitted(area,area.grow_individual(-73,-24,-36,-49))
		check(area.grow_individual(-72,-23,-35,-48).encloses(clipped),"safe area "+str(dims))
		var field:LineEdit = s.host_edit
		check(field.is_visible_in_tree(),"server field hidden")
		var pt:Vector2 = panel.position + panel.scale * field.get_global_rect().get_center()
		touch(pt,true)
		await process_frame
		check(app.touch_id == 0, "touch did not arrive "+str(dims))
		check(app.last_touch.distance_to(field.get_global_rect().get_center()) < 1.0, "touch offset "+str(dims))
		touch(pt,false)
		await process_frame
		check(app.touch_id < 0 and field.has_focus(), "focus failure "+str(dims))
		field.release_focus()
		for expected in [1,0]:
			var button:Button = s.entrance.secondary
			var hit:Vector2 = panel.position + panel.scale * button.get_global_rect().get_center()
			touch(hit,true)
			await process_frame
			check(button.is_pressed(),"button down "+str(dims))
			touch(hit,false)
			await process_frame
			check(s.entrance.page == expected, "registration/login switch "+str(dims))
		print("Tested ",dims," canvas ",rect," input ",app.last_touch)
	await tap(panel,s.entrance.primary.get_global_rect().get_center())
	check(s.entrance.hint.text.contains("账号"),"login form")
	await world(panel,app,s)
	var count := 0
	for path in ["res://models/field","res://models/coins","res://art/3d"]:
		for file in DirAccess.get_files_at(path):
			if file.ends_with(".glb"):
				var packed = load(path+"/"+file)
				var node = packed.instantiate()
				check(node.find_children("*","MeshInstance3D",true,false).size()>0,file)
				node.free()
				count += 1
	check(count == 100,"models")
	print("Checked models ",count," failures ",bad)
	panel.queue_free()
	await process_frame
	quit(1 if bad else 0)
