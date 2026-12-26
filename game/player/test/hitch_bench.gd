extends "res://player/test/hitches.gd"
## What the test drive never does but a learner does: the save every 15 s, a spoken line, a log line, a caption, and the
## search for the way back after a wrong turn. Quickest and middle of 15 goes each, on the real route with real traffic.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/hitch_bench.gd -- --manual --nosave --flat --from=600 --to=700
var file: FileAccess


func _bench(what: String, f: Callable) -> void:
	var x := []
	for i in 15:
		var t0 := Time.get_ticks_usec()
		f.call()
		x.append((Time.get_ticks_usec() - t0) / 1000.0)
		await physics_frame
	x.sort()
	print("BENCH %-34s quickest %.2f  middle %.2f  slowest %.2f ms" % [what, x[0], x[7], x[14]])


func _done(_how: String) -> void:
	_take(false)
	var tr = w.track
	await _bench("save, collect", func(): coach.save_state())
	var d: Dictionary = coach.save_state()
	await _bench("save, write", func(): main._write("user://bench.dat", {"coach": d}))
	print("BENCH save size ", FileAccess.get_size("user://bench.dat"))
	await _bench("log line", func(): main._note("bench"))
	await _bench("print only", func(): print("GAME bench"))
	file = FileAccess.open("user://bench.log", FileAccess.WRITE)
	await _bench("store and flush", func(): file.store_line("bench"); file.flush())
	await _bench("store only", func(): file.store_line("bench"))
	main.voice.on = false
	await _bench("caption", func(): main.say("At the roundabout, take the second exit"))
	main.voice.on = true
	print("BENCH voice ", main.voice._voice != "")
	await _bench("caption and voice", func(): main.say("At the roundabout, take the second exit"))
	DisplayServer.tts_stop()
	await _bench("fault", func(): main._fault({"severity": "driving", "heading": "bench", "show": "bench"}))
	await _bench("dash redraw", func(): main.cockpit.redraw())
	await _bench("way back after a wrong turn", func(): tr._plan())
	await _bench("find the route, 160 m either way", func(): line.project(w.traffic.px, w.traffic.py, s, 160))
	await _bench("find the route, whole", func(): line.project(w.traffic.px, w.traffic.py))
	await _bench("road under the car", func(): w.road_at(w.traffic.px, w.traffic.py, 0.0))
	await _bench("menu in the drive", func(): main.panel.open("Paused", "", [{"id": "resume", "title": "Resume"}, {"id": "menu", "title": "Menu"}], 2))
	quit()
