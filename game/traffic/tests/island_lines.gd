extends Node
## Draws what traffic/islands.gd made: --scene=rio-10 --lanes=res://traffic/tests/lanes_test.json. Prints each line; --dump=file for a picture.
func _ready() -> void:
	var a := {}
	for q in OS.get_cmdline_user_args(): var kv := q.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w: Node = load("res://world/world.gd").new()
	add_child(w); w.load_scene(a.get("scene", "rio-10"))
	var t0 := Time.get_ticks_msec()
	var got: Array = load("res://traffic/islands.gd").read(w, w.traffic.lines)
	print("built in ms ", Time.get_ticks_msec() - t0)
	var dump := {}
	for i in got:
		dump[i.id] = {"c": [i.c.x, i.c.y], "r": i.r, "lines": []}
		for q in i.streams:
			var l: DriveLine = q.line
			var slow := 99.0; var worst := 0.0; var bend := 0.0
			for k in l.n:
				var o: float = i.over(Vector2(l.x[k], l.y[k]), l.h[k])
				if o > worst - 1.0: worst = o + 1.0
				if l.S[k] > q.ring - 5.0 and l.S[k] < q.out + 5.0: slow = minf(slow, l.v[k])
				bend = maxf(bend, absf(angle_difference(l.dir(l.S[k] - 1.0), l.dir(l.S[k] + 1.0))))
			print("%s>%s lane %d rate %.1f: %d m, line %.0f, out %.0f, ring v %.1f, off road by %.1f, sharpest %.0f deg in 2 m, winks %s, gives %s stops %d" % [q.from, q.to, q.lane, q.rate, l.L, q.ring, q.out, slow, worst - 1.0, rad_to_deg(bend), l.winks, l.gives.map(func(g): return [roundi(g.s), g.kind]), l.stops.size()])
			dump[i.id].lines.append({"name": "%s>%s %d" % [q.from, q.to, q.lane], "ring": q.ring, "out": q.out, "wink": q.signal_s, "P": range(l.n).map(func(k): return [snappedf(l.x[k], 0.01), snappedf(l.y[k], 0.01), snappedf(l.v[k], 0.1), snappedf(l.S[k], 0.1)])})
	if a.has("dump"): FileAccess.open(a.dump, FileAccess.WRITE).store_string(JSON.stringify(dump))
	get_tree().quit()
