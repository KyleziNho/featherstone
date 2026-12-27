extends SceneTree
## A lesson in the headset rig when the level moves the clutch to L2: the lesson waits for the controls check.
## godot --headless --fixed-fps 90 -s res://gearbox/test/controls.gd -- --level=gears-bite --simvr --mute --nosave
var main; var bad := 0
func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); run()
func secs(t: float) -> void: for i in int(t * 90): await physics_frame
func run() -> void:
	var st := {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
	while main.coach == null or not main.coach.has_method("own_clutch"): await physics_frame
	main.rig.sim_state = st
	var gb = main.car.gearbox; var c = main.coach
	gb.settings.help = "gears"; gb.apply(); main.retry()
	await secs(0.5)
	check(gb.checking() and c.k == 0 and c.t == 0.0, "lesson waits: %s" % str(main.cockpit.screen.now.get("main", "")))
	for p in [["trigger", 0, 1.0, 0.0], ["stick", 1, Vector2(0, -1), Vector2.ZERO], ["trigger", 1, 1.0, 0.0]]:
		print("     ", gb.check_text())
		st[p[0]][p[1]] = p[2]; await secs(0.2)
		st[p[0]][p[1]] = p[3]; await secs(0.2)
	await secs(0.2)
	check(not gb.checking() and str(main.cockpit.screen.now.get("main", "")).begins_with("Clutch down"), "then goes on: %s" % str(main.cockpit.screen.now.get("main", "")))
	print("CONTROLS ", "PASS" if bad == 0 else "FAILED %d" % bad); quit(bad)
