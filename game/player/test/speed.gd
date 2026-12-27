extends "res://player/test/hitches.gd"
## The short speed check: script time in the menu, a parking lesson and a piece of rio-10 with a roundabout, and what opening a
## page costs. test/speed.ps1 runs it three times and compares it with other commits. Drawing is not in here.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/speed.gd -- --manual --mute --nosave --flat --onethread --save=a.var
##   godot --headless -s res://player/test/speed.gd -- --merge=a.var,b.var,c.var
const FROM := 800.0
const TO := 960.0
const PAGES := ["practise", "options", "menu"]
var phase := ""
var got := {}                 ## phase: frames, as in hitches.gd
var pages := {}               ## page: quickest opening, us
var stick := 0                ## how long this computer takes for a fixed sum, us: puts a slow moment beside a quick one


func _on() -> bool: return phase != ""
func _counts() -> bool: return phase != ""
func _riders() -> int: return 0


func _yard() -> void:
	for k in 8:
		var t0 := Time.get_ticks_usec()
		var x := 0.0
		for i in 60000: x += sin(i * 0.01) * float(i % 7)
		var us := Time.get_ticks_usec() - t0
		stick = us if stick == 0 else mini(stick, us)


func _part(name_: String, until: Callable) -> void:
	frames = []
	totals = {}
	stale = true
	phase = name_
	while not until.call(): await process_frame
	phase = ""
	await process_frame
	got[name_] = frames.slice(10)       # the first few set things up


func _go() -> void:
	await wait(1.5)
	_yard()
	var n := [0]
	var count := func(k: int) -> bool: n[0] += 1; return n[0] > k
	await _part("menu", count.bind(200))
	for k in 4:
		for id in PAGES:
			var t0 := Time.get_ticks_usec()
			main._chosen(id)
			var us := Time.get_ticks_usec() - t0
			pages[id] = mini(pages.get(id, us), us)
			await wait(0.1)
	_yard()
	main.start_level("park-reverse-bay", {"mode": "show", "seed": 3})
	while main._starting or main.state != 1: await process_frame
	await wait(0.5)
	main.car.set_robot({"throttle": 0.12, "brake": 0.0, "steer": 0.0, "gear": 1})
	n[0] = 0
	await _part("parking", count.bind(500))
	main.car.set_robot(null)
	main.start_level("rio-10", {"from_s": FROM, "seed": 3})
	while main._starting or main.state != 1: await process_frame
	_hook()
	s = FROM
	going = true
	while t < 1.0: await process_frame
	await _part("drive", func() -> bool: return s > TO or t > 60.0 or main.state != 1)
	going = false
	_yard()
	if a.has("save"): FileAccess.open(a.save, FileAccess.WRITE).store_var({"got": got, "pages": pages, "stick": stick})
	print("SPEED DONE s=%d t=%.1f" % [s, t])
	quit()


func _merge() -> void:
	var sets := Array(a.merge.split(",")).map(func(p): return FileAccess.open(p, FileAccess.READ).get_var())
	var best: int = sets.map(func(x): return x.stick).min()
	print("SPEED stick ms %.3f" % (best / 1000.0))
	for p in sets[0].pages: print("SPEED page.%s ms %.3f" % [p, sets.map(func(x): return x.pages[p]).min() / 1000.0])
	for p in sets[0].got:
		var all := []
		var parts := {}
		var odd := 0
		for i in sets.map(func(x): return x.got[p].size()).min():
			var sum := 0
			var f: Array = sets[0].got[p][i]
			for x in sets: if absf(x.got[p][i][1] - f[1]) > 0.01: odd += 1
			for k in f[3]:
				var v: int = sets.map(func(x): return x.got[p][i][3].get(k, 1 << 30)).min()
				sum += v
				parts[k] = parts.get(k, 0) + v
			all.append(sum)
		all.sort()
		var n := all.size()
		if n == 0: continue
		var mean := 0.0
		for v in all: mean += v
		print("SPEED %s.mean ms %.3f" % [p, mean / n / 1000.0])
		print("SPEED %s.99%% ms %.3f" % [p, all[int(n * 0.99)] / 1000.0])
		print("SPEED %s.worst ms %.3f" % [p, all[-1] / 1000.0])
		for k in parts: if parts[k] / n > 20: print("SPEED %s:%s ms %.3f" % [p, k, float(parts[k]) / n / 1000.0])
		print("FRAMES %s %d, that differ between the runs %d" % [p, n, odd])
	quit()
