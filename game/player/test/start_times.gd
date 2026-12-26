extends SceneTree
## How long from a press to driving, and the longest single frame on the way: while the view is black, and while it can be seen.
## In real time, with a window:   godot --xr-mode off --path game -s res://player/test/start_times.gd -- --flat --mute --nosave --manual
## The first round is with nothing loaded yet, the second as when going from one thing to the next.
var main: Node


func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()


func go() -> void:
	await create_timer(3.0).timeout
	for turn in 2:
		for id in ["learn", "park-reverse-bay", "gears-move", "meet-cars", "rio-10", "park-parallel", "rio-10"]:
			var how := {"mode": "first"} if id == "learn" else {}
			if not "step" in main.menus and id.begins_with("park-"): how = {"mode": "show"}      # an older game, to compare with
			if not "step" in main.menus and id == "meet-cars": id = "meet-guide"
			var t0 := Time.get_ticks_usec()
			var last := t0
			var dark := 0.0
			var seen := 0.0
			var ready := 0.0
			main.start_level(id, how)
			while true:
				await process_frame
				var now := Time.get_ticks_usec()
				var ms := (now - last) / 1000.0
				last = now
				if main._fade >= 0.99: dark = maxf(dark, ms)
				else: seen = maxf(seen, ms)
				if ready == 0.0 and not main._starting and main.state == 1: ready = (now - t0) / 1e6
				if ready > 0.0 and main._fade <= 0.0 and (now - t0) / 1e6 > ready + 0.5: break
			print("START round %d  %-17s driving after %.2f s   longest frame: black %4.0f ms, visible %4.0f ms" % [turn + 1, id, ready, dark, seen])
			await create_timer(0.5).timeout
	quit()
