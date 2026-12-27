extends SceneTree
## Pictures of a parking lesson as a good driver sees it: seat, door mirror, over the shoulder, from above.
## godot --xr-mode off --resolution 1280x800 -s res://player/test/parking_pics.gd -- --mute --nosave --flat --onethread --out=<folder> (--only=parallel --manual --stray: turns the wrong way for a moment)
var main: Node
var a := {}
var top: Camera3D
var over: Camera3D


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	go()


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [a.out, name])


func views(name: String, back: bool) -> void:
	main.car.process_mode = Node.PROCESS_MODE_INHERIT
	paused = false
	for v in (["", "left", "shoulder_l"] if back else [""]):
		if v != "": main.args.view = v
		else: main.args.erase("view")
		if v == "shoulder_l":
			if over == null:
				over = Camera3D.new()
				over.fov = 80; over.near = 0.05
				over.cull_mask = main.rig.camera.cull_mask
				main.car.body.add_child(over)
			over.position = main.rig.eye()
			over.transform = Transform3D(Basis.looking_at(Vector3(-0.35, over.position.y - 0.35, 2.0) - main.rig.eye(), Vector3.UP), main.rig.eye())
			over.make_current()
		for i in 40: await process_frame
		await shot(name + ("-" + v if v != "" else "-seat"))
	main.args.erase("view")
	main.rig.camera.make_current()
	if top == null:
		top = Camera3D.new()
		top.cull_mask = 0xFFFFF & ~(1 << 17)
		main.add_child(top)
	var was := root.get_camera_3d()
	var p: Vector3 = main.car.global_position
	top.look_at_from_position(p + Vector3(0, 17, 3), p + Vector3(0, 0, 0), Vector3.FORWARD)
	top.make_current()
	for i in 4: await process_frame
	await shot(name + "-top")
	was.make_current()
	for i in 4: await process_frame


func go() -> void:
	await create_timer(1.0).timeout
	for id in ParkingGeo.IDS:
		if a.has("only") and a.only != id: continue
		main.start_level("park-" + id, {})
		while main._starting or main.state != 1: await process_frame
		var c: ParkingCoach = main.coach
		var car: PlayerCar = main.car
		var steer := 0.0
		var t := 0.0
		var done := {}
		while c.phase != "done" and t < 200.0:
			await physics_frame
			t += 1.0 / 90
			if c._asked > 0.8 and c.cue.get("main", "") == "Signal right": car.input.indicator = 1
			elif c._asked > 0.8: for l in ["left", "rear", "right", "shoulder_l", "shoulder_r"]: c._seen[l] = true
			c._no_look = 0.0
			var to: float = c.want
			if a.has("stray") and c.n == 0 and c.parts.size() == 1 and c.at > 1.0 and not done.has("strayed"): to = 1.0; if c._reversed + c._moved > 0 and c.bends > 1: done.strayed = true
			steer = move_toward(steer, to, 1.6 / 90)
			var dir: int = c.way()
			var d := {"steer": steer, "reverse": dir < 0}
			if car.gearbox: d.merge({"gear": dir, "handbrake": false})
			var m: String = c.cue.get("main", "")
			if m.begins_with("Look") or m.begins_with("Check") or m.ends_with("signal") or m.begins_with("Signal") or m.begins_with("Wait") or m == "Right blind spot" or m == "Stop" or c.phase == "rest" or c.parts.is_empty(): d.brake = 0.35
			elif car.speed * dir > 0.7: d.brake = 0.10
			elif car.speed * dir < 0.6: d.throttle = 0.14
			car.set_robot(d)
			if c.parts.is_empty(): continue
			var key := "%s-%d%s" % [id, c.n + 1, "r" if dir < 0 else "f"]
			var share: float = c.at / c.parts[0].len
			for q in [[0.0, "a"], [0.45, "b"], [0.85, "c"]]:
				if share < q[0] or done.has(key + q[1]) or t < 1.5 or q[1] == "a" and c._look_due().size() > 0 and (c._asked < 0.5 or c._look_due()[0] == "Check mirrors"): continue
				done[key + q[1]] = true
				car.set_robot(d.merged({"brake": 0.6, "throttle": 0.0}, true))
				await views(key + "-" + q[1], dir < 0)
				break
		car.set_robot(null)
		for i in 160: await process_frame
		await shot(id + "-end")
		main._menu()
	quit()
