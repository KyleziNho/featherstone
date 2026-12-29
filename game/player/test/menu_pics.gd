extends SceneTree
## A picture of every page of the menu and every ending, to look at. Starts no drive, so it is quick.
## godot --xr-mode off --path game --resolution 1000x760 -s res://player/test/menu_pics.gd -- --flat --mute --nosave --manual --pics=<folder>     It writes and deletes a saved test: spare HOME.
var main: Node
var to := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): to = a.trim_prefix("--pics=")
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()


func snap(n: String) -> void:
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(to + "/" + n + ".png")


func go() -> void:
	while main.world == null or not main.panel.visible: await process_frame
	await create_timer(0.8).timeout
	var s: Dictionary = main.settings
	var m: Menus = main.menus
	s.told = ["menu", "record"]
	if FileAccess.file_exists(FirstMinute.SEEN): DirAccess.remove_absolute(FirstMinute.SEEN)
	main._menu(); await snap("01-first-time")
	FirstMinute.remember()
	s.did = {"park": {"reverse-bay": 1}, "gears": {"drill": 2, "move": 1}, "cars": {}}
	s.results = {"rio-10": "Pass", "rio-6": "Fail"}
	var n := 2
	for t in ["tests", "park", "gears", "rings", "road", "settings"]:
		main._chosen("tab:" + t); await snap("%02d-%s" % [n, t]); n += 1
	main._chosen("tab:park"); main.panel.point_to(main.panel.cards.find_custom(func(c): return c.id == "go:park-forward-bay"), 0.0); await snap("07-under-the-hand")
	main.panel.press(); await process_frame; await create_timer(0.1).timeout; await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(to + "/08-chosen.png")
	main._menu()
	var fs := []
	for i in 6: fs.append({"id": "f%d" % i, "severity": ["serious", "driving"][mini(i, 1)], "name": "x", "show": ["No look right", "No mirror check", "Too fast into the bend"][i % 3], "why": "You did not look right.", "t": 60.0 * i + 40, "retry_s": 100.0, "heading": "junction_obs", "kind": "look", "place": "Marsh Lane"})
	var r := {"route": "rio-10", "faults": fs, "worst_first": fs.map(func(f): return f.id), "driving": 5, "serious": 1, "dangerous": 0, "seconds": 9.0, "goods": {"clean_junction": 5}, "drove": "Manual car", "car_note": "Not judged: clutch and stalling.", "verdict": "fail", "passed": false}
	main.state = main.State.RESULT
	main.level = {"id": "park-reverse-bay"}; main.state = 3
	m.end("Parked", "Inside the lines and straight. Next time: look all round before you reverse."); await snap("10-parked")
	m.end("Nearly", "Not inside the lines. Next time: correct it before you finish.", {}, [], CardPanel.INK, "", true); await snap("11-nearly")
	main.level = {"id": "gears-move"}; m.end("2 of 3 clean", "Clutch down for a long time: that is coasting. Leave it up until about 10 mph"); await snap("12-gears")
	main.level = {"id": "rio-10"}; main.report = r; m.report(); await snap("13-fail")
	m.faults(); await snap("14-faults"); m.fault(fs[0]); await snap("15-fault")
	main.report = r.merged({"verdict": "pass", "passed": true, "serious": 0, "driving": 0, "faults": [], "worst_first": []}, true); m.report(); await snap("16-pass")
	main.report = r.merged({"verdict": "unfinished", "km": [0.62, 12.1]}, true); m.report(); await snap("17-not-finished")
	main.report = r; main.test_over.over = fs[0]; main.test_over.show_page(); await snap("18-test-over"); main.test_over.over = {}
	main.state = main.State.PAUSE; m.pause(true); await snap("19-pause-test"); m.options(); await snap("20-pause-settings")
	main.level = {"id": "park-parallel"}; m.pause(false); await snap("21-pause")
	main.level = {}; main.state = main.State.MENU; main._write(main.RESUME_FILE, {"route": "rio-10", "minutes": 12.4, "coach": {}}); m.tab = "tests"; m.home(); await snap("22-saved-test")
	DirAccess.remove_absolute(main.RESUME_FILE)
	m.home(); await snap("23-fault-to-practise")
	quit()
