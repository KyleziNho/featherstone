extends SceneTree
## The kept seat, and "Sit back" before the first drive. --headless ... -s res://player/test/seat.gd -- --simvr --mute --nosave
var main: Node
var bad := 0
func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func ids() -> Array: return main.panel.cards.map(func(c): return c.id)
func snap(n: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			for k in 20: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(a.trim_prefix("--pics=") + "/seat-" + n + ".png")
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func go() -> void:
	await create_timer(1.0).timeout
	var rig = main.rig
	rig.camera.transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.3, 1.0, 0.4)); rig.recentre()
	var eyes := func() -> Vector3: return rig.origin.transform * rig.camera.position
	ok("centred on the driver's eyes", eyes.call().distance_to(VRRig.EYE) < 0.001, eyes.call())
	main.settings.seat = [0.0, 0.02, -0.06]; ok("kept seat is read back", main._saved_seat().is_equal_approx(Vector3(0, 0.02, -0.06)))
	for junk in [null, [1, 2], ["a", 0, 0], 5]:
		main.settings.seat = junk; ok("a damaged seat is ignored", main._saved_seat() == Vector3.ZERO)
	main.settings.seat = [0, 9, 9]; ok("a silly seat is limited", main._saved_seat() == Vector3(0, 0.2, 0.08))
	# The first drive with the headset on: no card, only a wait for a still head while the car stands.
	main._seated = false; main._sit_quietly()
	ok("waits for a still head, with no card", rig.seat_watch.asked and not main._seated and "seat_skip" not in ids())
	rig.pose_ready.emit(); await process_frame; ok("then centred", main._seated and not rig.seat_watch.asked and not rig.seat_watch.away)
	main._seated = false; main._sit_quietly(); main._act("recentre"); ok("Triangle does it too", main._seated and not main._sitting)
	main._seated = false; main._sit_quietly(); main.car.speed = 3.0; main.car.speed_mph = 6.0; main._touch(0.01); ok("driving off ends the wait: the view never jumps on the move", not rig.seat_watch.asked and not main._sitting and not main._seated)
	main.car.speed = 0.0; main._sit_quietly(); main._menu(); rig.pose_ready.emit(); await process_frame; ok("going back to the menu cancels it", not main._seated)
	print("BAD ", bad); quit(bad)
