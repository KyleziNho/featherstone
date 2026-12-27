extends "res://player/test/manual_route.gd"
## Which script eats the frame? Drives rio-10 and times every node's own _process and _physics_process, by calling
## them itself in the engine's order. No game code is changed for it. Script time only: drawing is not in here.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/hitches.gd -- --manual --mute --nosave --flat --from=0 --to=3000 [--worst=20] [--plain]
## Windows pauses a busy process now and then, which looks like a slow frame. So: --save=<file> on three runs, then --merge=<a>,<b>,<c>
## keeps the quickest reading of each part of each frame. The drive is the same every time.
## --density=light|normal|busy: how much traffic, where the traffic has that setting.
## --plain: whole frames only, the engine calls the nodes (to compare).   --simvr: with the headset's own scripts.
var ph: Array = []            ## nodes with _physics_process, in order
var pr: Array = []            ## nodes with _process, in order
var known := {}
var frame := {}               ## part: microseconds, this frame
var frames: Array = []        ## [total us, s, t, parts, whole frame us]
var totals := {}              ## part: [us of every frame it ran in]
var stale := true
var holding := false
var set_up := false
var about := 0                ## most vehicles on the road at once
var last := 0


func _initialize() -> void:
	for q in OS.get_cmdline_user_args(): if q.begins_with("--merge="): a.merge = q.trim_prefix("--merge="); _merge(); return
	super()
	physics_frame.connect(_physics_part)
	process_frame.connect(_process_part)
	node_added.connect(func(n): if n.get_script(): stale = true)


func _find() -> void:
	stale = false
	for n in root.find_children("*", "", true, false):
		if known.has(n.get_instance_id()) or n.get_script() == null: continue
		var p: bool = n.has_method("_physics_process") and n.is_physics_processing()
		var q: bool = n.has_method("_process") and n.is_processing()
		if not p and not q: continue
		known[n.get_instance_id()] = true
		var what: String = n.get_script().resource_path.get_file().get_basename()
		if p: ph.append([n, what, n.process_physics_priority, ph.size()])
		if q: pr.append([n, what, n.process_priority, pr.size()])
	var by := func(a, b): return a[2] < b[2] if a[2] != b[2] else a[3] < b[3]
	ph.sort_custom(by)
	pr.sort_custom(by)


func _run(list: Array, physics: bool, dt: float) -> void:
	var gone := false
	for e in list:
		if not is_instance_valid(e[0]) or not e[0].is_inside_tree(): gone = true; continue
		var n: Node = e[0]
		if physics and n.is_physics_processing(): n.set_physics_process(false)
		if not physics and n.is_processing(): n.set_process(false)
		if not n.can_process(): continue
		var t0 := Time.get_ticks_usec()
		if physics: n._physics_process(dt)
		else: n._process(dt)
		var us := Time.get_ticks_usec() - t0
		var k: String = e[1] + (".physics" if physics else ".draw")
		frame[k] = frame.get(k, 0) + us
	if gone:
		for i in range(list.size() - 1, -1, -1): if not is_instance_valid(list[i][0]) or not list[i][0].is_inside_tree(): list.remove_at(i)


## speed.gd measures other moments than the drive.
func _on() -> bool: return going and main.state == 1
func _counts() -> bool: return t > 1.0


func _physics_part() -> void:
	if a.has("plain"): return
	var on := _on()
	if on and a.has("density") and not set_up:
		set_up = true
		if w.traffic.has_method("set_density"): w.traffic.set_density(a.density)
	_take(on)
	if not on: return
	if stale: _find()
	_run(ph, true, 1.0 / Engine.physics_ticks_per_second)


func _take(on: bool) -> void:
	if on == holding: return
	holding = on
	if on: return
	for e in ph: if is_instance_valid(e[0]): e[0].set_physics_process(true)
	for e in pr: if is_instance_valid(e[0]): e[0].set_process(true)
	ph.clear(); pr.clear(); known.clear(); stale = true


func _process_part() -> void:
	var now := Time.get_ticks_usec()
	var whole := now - last
	last = now
	if not _on(): return
	if holding: _run(pr, false, root.get_process_delta_time())
	about = maxi(about, w.traffic.cars.size())
	var sum := 0
	for k in frame:
		sum += frame[k]
		if not totals.has(k): totals[k] = PackedInt32Array()
		totals[k].append(frame[k])
	if _counts(): frames.append([sum, s, t, frame, whole, _riders()])
	frame = {}


## The test driver prints its last six seconds after every fault: up to 100 ms of printing that the game never does.
func _box() -> void: pass


## Cyclists and motorbikes within 100 m.
func _riders() -> int:
	var n := 0
	for c in w.traffic.cars: if c.get("kind") in ["cycle", "motorbike"] and absf(c.x - w.traffic.px) < 100.0 and absf(c.y - w.traffic.py) < 100.0: n += 1
	return n


func _done(how: String) -> void:
	_take(false)
	if a.has("save"): FileAccess.open(a.save, FileAccess.WRITE).store_var(frames)
	_table()
	print("MOST VEHICLES ", about)
	super(how)


func _merge() -> void:
	var sets := Array(a.merge.split(",")).map(func(p): return FileAccess.open(p, FileAccess.READ).get_var())
	var odd := 0
	for i in sets.map(func(x): return x.size()).min():
		var f: Array = sets[0][i]
		var parts := {}
		for x in sets:
			if absf(x[i][1] - f[1]) > 0.01: odd += 1
			f[4] = mini(f[4], x[i][4])
			for k in x[i][3]: parts[k] = mini(parts.get(k, 1 << 40), x[i][3][k])
		f[3] = parts
		f[0] = 0
		for k in parts:
			f[0] += parts[k]
			if not totals.has(k): totals[k] = PackedInt32Array()
			totals[k].append(parts[k])
		frames.append(f)
	print("MERGED ", sets.size(), " runs, frames that differ: ", odd)
	_table()
	quit()


func _table() -> void:
	var n := frames.size()
	var pick := func(list: Array, k: float) -> float: return list[mini(int(list.size() * k), list.size() - 1)] / 1000.0
	for j in [0, 4]:
		var x := frames.map(func(f): return f[j])
		x.sort()
		print("HITCH %s frames %d  middle %.2f  95%% %.2f  99%% %.2f  99.9%% %.2f  worst %.2f ms   over 4 ms: %d  over 8 ms: %d  over 11 ms: %d" % ["scripts" if j == 0 else "whole  ", n, pick.call(x, 0.5), pick.call(x, 0.95), pick.call(x, 0.99), pick.call(x, 0.999), pick.call(x, 1.0),
			x.filter(func(q): return q > 4000).size(), x.filter(func(q): return q > 8000).size(), x.filter(func(q): return q > 11100).size()])
	for near in [false, true]:
		var x := frames.filter(func(f): return (f[5] > 0) == near).map(func(f): return f[0])
		x.sort()
		if x.size() > 0: print("HITCH scripts, ", "rider near" if near else "no rider  ", " frames %d  middle %.2f  99%% %.2f  worst %.2f ms" % [x.size(), pick.call(x, 0.5), pick.call(x, 0.99), pick.call(x, 1.0)])
	var rows := []
	for k in totals:
		var x := Array(totals[k])
		x.sort()
		var sum := 0.0
		for q in x: sum += q
		rows.append([sum / n / 1000.0, k, pick.call(x, 0.5), pick.call(x, 0.99), pick.call(x, 1.0)])
	rows.sort_custom(func(p, q): return p[0] > q[0])
	for r in rows.slice(0, 22): print("PART %-28s mean %.3f  middle %.3f  99%% %.3f  worst %.3f ms" % [r[1], r[0], r[2], r[3], r[4]])
	frames.sort_custom(func(p, q): return p[0] > q[0])
	for f in frames.slice(0, int(a.get("worst", "20"))):
		var ks: Array = f[3].keys()
		ks.sort_custom(func(p, q): return f[3][p] > f[3][q])
		print("WORST %.2f ms at s=%d t=%.2f : %s" % [f[0] / 1000.0, f[1], f[2], ", ".join(ks.slice(0, 4).map(func(k): return "%s %.2f" % [k, f[3][k] / 1000.0]))])
