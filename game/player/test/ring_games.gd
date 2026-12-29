extends SceneTree
## Roundabouts: the pictures are of what is in the game now, "Which lane?" asks fairly and marks rightly, "Early lane" measures.
## Lanes are checked against data/lanes.json itself. Early lane driven by itself: test/ring_early.gd.
##   godot --headless --xr-mode off --fixed-fps 90 --path game -s res://player/test/ring_games.gd -- --flat --mute --nosave --manual     (--pics=<folder>: not headless)
var main: Node
var bad := 0
var a := {}


func ok(n: String, c: bool, x: Variant = "") -> void:
	print(("ok   " if c else "FAIL ") + n + ("" if c else "  " + str(x)))
	if not c: bad += 1


func wait(s: float) -> void: await create_timer(s).timeout
func ids() -> Array: return main.panel.cards.map(func(c): return c.id)
func texts() -> Array: return main.panel.find_children("*", "Label3D", true, false).map(func(l): return l.text)
func snap(n: String) -> void:
	if not a.has("pics"): return
	await wait(0.3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [a.pics, n])


func _initialize() -> void:
	for x in OS.get_cmdline_user_args(): var b := x.trim_prefix("--").split("=", true, 1); a[b[0]] = b[1] if b.size() > 1 else ""
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()


func go() -> void:
	while main.world == null or not main.panel.visible: await process_frame
	await wait(0.6)
	main.settings.told = ["menu", "record"]
	FirstMinute.remember()
	pictures()
	await quiz()
	await signs()
	print("BAD ", bad)
	quit(1 if bad else 0)


func pictures() -> void:
	var lanes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lanes.json"))
	for place in RingRounds.ids():
		var p: Dictionary = RingPic.all().get(place, {})
		ok("%s: its pictures are of the road as it is now (else run tools/ring_pics.gd)" % place, p.get("made_from") == RingPic.stamp(place) and RingPic.has(place), p.get("made_from"))
		for id in p.get("ways", {}):
			var w: Dictionary = p.ways[id]
			if not w.sure: continue
			var to: String = id.get_slice(">", 1)
			for l in lanes[place][w.from].lanes: ok("%s lane %d: right only if it is painted for it" % [id, l.n], w.allow[l.n - 1] == ((to in l.to) if l.certain == "seen" else null), w.allow)
			ok("  has a picture, and the way is on it", RingPic.has("%s-%s" % [place, w.from]) and w.pts.filter(func(q): return q[0] > 0 and q[0] < 1 and q[1] > 0 and q[1] < 1).size() > 12)
			ok("  the road in is at the bottom", w.pts[8][1] > 0.6, w.pts[8])


func quiz() -> void:
	var q: RingQuiz = main.menus.quiz
	main._chosen("tab:rings"); await snap("rings-tab")
	main._chosen("lanes")
	var total: int = RingQuiz.ways().size()
	ok("some ways can be asked", total > 0 and q.line.size() == total - 1, total)
	await snap("rings-lane")
	# The first one wrong: it says so, waits, and comes again at the end.
	var first: String = q.now[2]
	var wrong: int = q.now[1].allow.find(false)
	main._chosen("rq:%d" % wrong); await snap("rings-lane-wrong")
	ok("a wrong lane: told, with the words on the road", "Not this time" in texts() and texts().any(func(t): return t.begins_with("Look for ") or t.begins_with("C'SALL is")), texts())
	await wait(RingQuiz.ON + 0.5)
	ok("  it waits for a press", "rq-next" in ids(), ids())
	ok("  and comes again", q.line[-1][2] == first)
	main._chosen("rq-next"); await snap("rings-signal")
	ok("then the signal", ids().slice(0, 3) == ["rq:left", "rq:none", "rq:right"], ids())
	main._chosen("rq:" + q.now[1].signalOn); await snap("rings-signal-right")
	ok("a right one: yes", "Yes" in texts(), texts())
	await wait(RingQuiz.ON + 0.3)
	ok("  and the next by itself", q.part == "lane" and q.now[2] != first, q.now[2])
	var n := 0
	while q.here() or "rq-next" in ids():
		n += 1
		if n > 60: break
		var right: Array = q._buttons().filter(func(b): return b[3])
		main._chosen(right[-1][0]); q.go_on()
	ok("the end: one wrong of %d" % (total * 2), "%d of %d" % [total * 2 - 1, total * 2] in texts() and ids() == ["early", "lanes", "menu"], [texts(), ids()])
	await snap("rings-over")
	main._chosen("lanes"); main._chosen("rq:%d" % q.now[1].allow.find(true)); main._chosen("menu")
	await wait(RingQuiz.ON + 0.5)
	ok("Leave: the tab, and it stays gone", main.menus.is_home() and main.menus.tab == "rings", ids())


## In the dark: the picture of the place, nothing drawn beside it. And the end of a go.
func signs() -> void:
	main._chosen("early")
	while main._sign == null: await process_frame
	ok("while it loads: the real roundabout", main._sign.find_children("Icon", "MeshInstance3D", true, false).any(func(m): return m.material_override is ShaderMaterial and m.material_override.get_shader_parameter("pic") != null))
	if a.has("pics"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a.pics + "/rings-loading.png")
	while main._starting or not main.car.enabled: await process_frame
	ok("Early lane is on", main.ring is RingEarly and main.ring.on() and not main.ring_drive.on())
	await snap("rings-early")
	main._finished(main.coach.end_now()); await snap("rings-early-end")
	ok("its end: mirrors, signal, lane, speed, look", RingTicks.ALL.all(func(t): return t[0] in texts()), texts())
	ok("  what was not judged has no tick", main.ring.ticks().all(func(t): return t[1] != true), main.ring.ticks())
	main._chosen("menu"); await wait(1.0)
	main._chosen("go:ring-vine-island")
	while main._starting or not main.car.enabled: await process_frame
	ok("the whole drive is the other game", main.ring == main.ring_drive and not main.ring_early.on())
	main._chosen("menu"); await wait(0.5)
