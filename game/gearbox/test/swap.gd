extends SceneTree
## In the whole game: automatic, then manual (Celica), then back. Needs the patch.
## godot --headless -s res://gearbox/test/swap.gd -- --flat --mute --nosave [--pics=folder]
var main; var bad := 0
func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1
func shot(id: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			await create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(a.get_slice("=", 1).path_join(id + ".png"))
func look_here() -> bool: return main.mirrors.art == main.cockpit.art and main.rig.wheel_pivot == main.cockpit.pivot
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); run()
func run() -> void:
	await create_timer(0.5).timeout
	main.settings.manual = false; main.manual.set_on(false)
	await create_timer(0.3).timeout
	var y0: float = main.rig.camera.position.y
	check(main.car.gearbox == null and main.cockpit.kind == "automatic" and main.cockpit.art.model.has_node("Selector"), "automatic: no gearbox, old cockpit")
	await main.start_level("gears-roundabout")
	await create_timer(0.5).timeout
	check(main.car.gearbox != null and main.cockpit.kind == "celica" and look_here(), "gear lesson: Celica cockpit, mirrors and wheel follow")
	check(absf(main.rig.camera.position.y - 1.085) < 0.02, "eye height %.3f" % main.rig.camera.position.y)
	main.car.gearbox.handbrake = false
	await shot("lesson")
	main.car.global_position.z = -205.0; main.world.send_other(); await create_timer(1.2).timeout
	await shot("roundabout")
	await main.start_level("gears-hill"); await shot("hill")
	await main.start_level("gears-bend"); await shot("bend")
	main._menu(); await shot("menu")
	main.manual.set_on(false)
	await create_timer(0.3).timeout
	check(main.car.gearbox == null and main.cockpit.kind == "automatic" and look_here() and main.cockpit.art.model.get_node("Selector").visible, "back to the automatic")
	check(absf(main.rig.camera.position.y - y0) < 0.001, "eye height back to %.2f" % y0)
	main.start_level("learn", {"mode": "first"}); main.car.input.throttle = 0.0
	await process_frame
	while main._starting: await process_frame
	check(main.coach != null and main.car.gearbox == null, "the tutorial still starts: coach %s, gearbox %s" % [main.coach, main.car.gearbox])
	print("SWAP ", "PASS" if bad == 0 else "FAILED %d" % bad)
	quit(bad)
