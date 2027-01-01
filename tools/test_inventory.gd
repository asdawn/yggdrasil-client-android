extends SceneTree
var failures:=0
func test(ok:bool,name:String) -> void:
	if not ok:
		failures+=1
		push_error(name)

func _initialize() -> void:
	play.call_deferred()

func play() -> void:
	var screen=load("res://mobile/screen.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	await process_frame
	var app=screen.get_node("World/Online")
	var s=app.shell
	s.set_process(false)
	var server:=TCPServer.new()
	test(server.listen(0,"127.0.0.1")==OK,"test server")
	s.tcp.connect_to_host("127.0.0.1",server.get_local_port())
	for i in 100:
		s.tcp.poll()
		if server.is_connection_available() and s.tcp.get_status()==StreamPeerTCP.STATUS_CONNECTED: break
		await process_frame
	var peer:=server.take_connection()
	s.live_cid=77
	s.live_scene=1
	s.terrain_digest=app.digest
	s.map_view.here=Vector2i(48,28)
	s.hp=100
	s.max_hp=100
	for i in 3: await process_frame
	app.loading.started-=500
	for i in 3: await process_frame
	test(app.active and not app.loading.visible,"3D world")
	s.live_job=1
	s.live_level=10
	s.sized_bag=true
	s.char_rev=2
	s.map_view.journal.rev=2
	s._push_panel("背包")
	for i in 4: await process_frame
	var bag=s.satchel
	var item={"box":1,"slot":0,"iid":73,"tpl":2100030,"count":1,"qty":1,"level":0,"flags":0,"r1":0,"r2":0,"plus":0,"dur":1,"quality":0,"bound":0,"rev":1,"n":1}
	s.cells.append(item)
	s._sync_bag()
	for i in 3: await process_frame
	var origin:Vector2=bag.get_global_transform_with_canvas()*bag.rect_for(0).get_center()
	var dest:Vector2=bag.get_global_transform_with_canvas()*bag.Grid.pixels(bag.grid.cell_box(79)).get_center()
	test(not bag.can_sort(),"no carried sort")
	var viewport=app.get_viewport()
	for gesture in ["cancel","drag","fast"]:
		peer.poll()
		if peer.get_available_bytes():
			peer.get_data(peer.get_available_bytes())
		var down:=InputEventScreenTouch.new()
		down.position=origin
		down.pressed=true
		viewport.push_input(down,true)
		for i in 2: await process_frame
		if gesture!="fast":
			var motion:=InputEventScreenDrag.new()
			motion.position=dest
			motion.relative=dest-origin
			viewport.push_input(motion,true)
			for i in 2: await process_frame
		var up:=InputEventScreenTouch.new()
		up.position=dest
		up.canceled=gesture=="cancel"
		viewport.push_input(up,true)
		for i in 5: await process_frame
		peer.poll()
		var bytes:PackedByteArray=peer.get_data(peer.get_available_bytes())[1]
		if gesture=="cancel":
			test(bytes.is_empty(),"cancel must not move item")
		else:
			test(bytes.size()>7 and bytes.decode_u16(0)==0x5201 and bytes.decode_u16(5)==bytes.size()-7 and s._u32_of(bytes.slice(7),21)==79,"expected one move to slot 79: "+gesture)
	s._push_panel("商店")
	for i in 2: await process_frame
	for n in 3:
		var row:Dictionary=item.duplicate()
		row.box=3
		row.slot=n+4
		row.iid+=n+1
		row.tpl=2000003-n
		row.sell=10 if n<2 else 0
		row.bound=1 if n==2 else 0
		s.cells.append(row)
	bag.switch(4)
	for i in 3: await process_frame
	test(bag.trading() and bag.can_sort(),"shop locker")
	bag.sort_mode=1
	bag.arrange()
	for n in 3:
		var tap:=InputEventMouseButton.new()
		tap.button_index=MOUSE_BUTTON_LEFT
		tap.pressed=true
		tap.position=bag.rect_for(n).get_center()
		bag._gui_input(tap)
	test(bag.marked_sales().size()==2,"only sell unbound stacks")
	peer.poll()
	if peer.get_available_bytes(): peer.get_data(peer.get_available_bytes())
	bag.activate()
	for i in 5: await process_frame
	peer.poll()
	var sale:PackedByteArray=peer.get_data(peer.get_available_bytes())[1]
	test(sale.size()==67 and sale.decode_u16(0)==0x5206 and sale.decode_s64(19)==20,"direct locker sale")
	for name_ in ["paladin","swordswoman","archer","wizard","moon","assassin","lastiara"]:
		var actor=app.view.library.make(name_)
		root.add_child(actor)
		if not actor.has_method("dress"):
			test(false,"no dress")
			continue
		var wardrobe=app.view.wardrobe
		wardrobe.equipped={}
		wardrobe.gear_rows={}
		wardrobe.apply_snapshot(actor)
		var layer=actor.armour.underlayer
		if not layer:
			test(false,"no layer "+name_)
			continue
		test(layer.visible,"no fabric")
		wardrobe.equipped={4:1042001,5:1043001,6:1044001,7:1045001}
		wardrobe.apply_snapshot(actor)
		test(not layer.visible and actor.armour.mounts.has("Chest"),"missing chest")
		actor._process(.01)
		wardrobe.equipped={}
		wardrobe.apply_snapshot(actor)
		test(layer.visible and actor.armour.mounts.is_empty(),"strip")
		actor.free()
	peer.disconnect_from_host()
	server.stop()
	print("Inventory gesture, merchant and wardrobe failures: ",failures)
	quit(failures)
