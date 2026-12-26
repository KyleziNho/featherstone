extends SceneTree
## Few choices, nothing lost, a pick you can see, and never two for one press.
## godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_menus.gd -- --flat --mute --nosave     (--pics=<folder>: pictures, not headless)
var main: Node
var pn: CardPanel
var bad := 0
var got := []
const OLD := ["mock", "resume_test", "park", "learn", "how", "report", "options", "quit", "first", "counts", "stick", "shade", "voice", "sharp", "exam", "seat", "seat_c",
	"lesson:reverse-bay", "lesson:parallel", "lesson:forward-bay", "lesson:pull-up-right", "go:rio-10", "go:rio-5", "go:rio-6", "go:rio-8", "go:rio-9", "stop_at_fail", "meet"]

func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func ids() -> Array: return pn.cards.map(func(c): return c.id)
func wait(s: float) -> void: await create_timer(s).timeout
func snap(n: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			await wait(0.15)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(a.trim_prefix("--pics=") + "/menu-" + n + ".png")
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()


var pages := 0
func page(n: String) -> void:
	pages += 1
	var big: int = pn.cards.filter(func(c): return c.big).size()
	var words: Array = pn.cards.map(func(c): return c.back.get_children().filter(func(x): return x is Label3D).map(func(x): return x.text))
	ok("%s: at most four big cards" % n, pn.visible and big >= 1 and big <= 4, [big, ids()])
	ok("  and a small strip of at most three", pn.cards.size() - big <= 3)
	var inside := true
	var apart := true
	for i in pn.cards.size():
		for j in i: apart = apart and not pn.cards[i].rect.intersects(pn.cards[j].rect)
		for l in pn.cards[i].back.get_children():
			if l is Label3D:
				var f: Font = l.font if l.font else ThemeDB.fallback_font
				inside = inside and (f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size <= pn.cards[i].rect.size.x or l.autowrap_mode != TextServer.AUTOWRAP_OFF)
	ok("  words fit, cards do not overlap", inside and apart, words)
	await snap(n)


func go() -> void:
	await wait(1.0)
	pn = main.panel
	if FileAccess.file_exists(main.RESUME_FILE): DirAccess.remove_absolute(main.RESUME_FILE)      # APPDATA is a spare folder
	await suggestions()
	await reach()
	await picks()
	await settings()
	await in_a_run()
	print("%d pages checked" % pages)
	print("BAD ", bad)
	quit(1 if bad else 0)


func hero() -> String: return pn.cards[0].id
func home() -> void: main._menu()

func suggestions() -> void:
	main.report = {}
	home(); await page("home")
	ok("four choices, Carry on first and lit", ids() == ["next_lesson", "practise", "mock", "more"] and pn.index == 0, ids())
	ok("with an empty log it suggests the first parking lesson, shown", main.menus.next_lesson() == "reverse-bay" and main.menus.mode_for("reverse-bay") == "show")
	main.settings.learned = {"reverse-bay": 1.0}; home()
	ok("after that, the same lesson with no arrows", main.menus.next().sub == "Reverse into a bay: test me", main.menus.next())
	main.settings.learned = {"reverse-bay": 3, "parallel": 3}; home()
	ok("then the next lesson", main.menus.next_lesson() == "forward-bay")
	main.settings.learned = {"reverse-bay": 3, "parallel": 3, "forward-bay": 3, "pull-up-right": 3}; home()
	ok("all done: a mock test", hero() == "mock", hero())
	main.report = {"route": "rio-10", "seconds": 1800.0, "faults": [{"id": "f1", "show": "No look right", "retry_s": 900.0, "severity": "driving", "t": 5}], "worst_first": ["f1"]}
	home(); ok("a fault in the last test comes first", hero() == "fix_next" and main.menus.next().sub == "No look right", hero())
	main.level = {"id": "rio-10", "from_s": 900.0}; main.menus.finished({}); home()
	ok("until that bit has been tried again", hero() == "mock", hero())
	main._write(main.RESUME_FILE, {"minutes": 12.4})
	home(); ok("a test left half way comes before everything", hero() == "resume_test" and main.menus.next().sub == "Your test, 12 min in", main.menus.next()); await page("home-resume")
	DirAccess.remove_absolute(main.RESUME_FILE)
	main.report = {}; main.level = {}; main.settings.learned = {}; main.settings.fixed = ""
	main.args.simvr = "1"; DirAccess.remove_absolute(FirstMinute.SEEN); home()
	ok("new in the headset: the controls", hero() == "first", hero())
	FirstMinute.remember(); home(); ok("then the headset check", hero() == "learn", hero())
	DirAccess.remove_absolute(FirstMinute.SEEN); main.args.erase("simvr"); home()


## Goes through every page from the menu, as a player would, and collects what can be chosen.
func reach() -> void:
	main.report = {"route": "rio-10", "faults": [], "headings": [], "driving": 0, "serious": 0, "dangerous": 0, "why": "Pass", "passed": true}
	main._write(main.RESUME_FILE, {"minutes": 3.0})
	var seen := {}
	var todo := [[]]
	const GO_IN := ["practise", "more", "how", "park", "mock", "options", "options2", "seat", "report", "routes:3"]
	var been := {}
	while not todo.is_empty():
		var way: Array = todo.pop_front()
		home()
		for w in way: main._chosen(w)
		if not way.is_empty(): await page("-".join(way))
		for c in pn.cards:
			if c.off: continue
			seen[c.id] = " > ".join(way + [c.id])
			if c.id in GO_IN and not been.has(c.id):
				been[c.id] = true
				todo.append(way + [c.id])
	for id in OLD: ok("still reachable: " + id, seen.has(id), seen.get(id, ""))
	DirAccess.remove_absolute(main.RESUME_FILE)
	main.report = {}
	home(); main._chosen("more")
	ok("no report yet: that card is off", pn.cards[ids().find("report")].off)
	main._chosen("menu"); ok("Back goes home", ids()[1] == "practise")


func look_of(i: int) -> Array:
	var b: MeshInstance3D = pn.cards[i].back
	var e: MeshInstance3D = b.get_node("Edge")
	return [b.material_override.get_shader_parameter("col"), e.visible, (e.mesh as QuadMesh).size.x - pn.cards[i].rect.size.x, b.position.z, b.has_node("Tick")]

func picks() -> void:
	var on := func(id): got.append(id)
	pn.chosen.connect(on)
	home(); await wait(0.3)
	pn.point_to(1, 0.0); var lit := look_of(1); await snap("look-1-lit")
	pn.point_to(1, 0.02); var pushed := look_of(1); await snap("look-2-pressed")
	var sounds := []
	var heard := func(id): sounds.append(id)
	pn.picked.connect(heard)
	ok("the press is taken", pn.press())
	ok("sound at once, action not yet", sounds == ["practise"] and got.is_empty())
	var chosen := look_of(1); await snap("look-3-chosen")
	ok("lit: thin edge, lifted, no tick", lit[1] and lit[2] < 0.015 and lit[3] > 0.02 and not lit[4], lit)
	ok("pressed: thick edge, pushed in", pushed[1] and pushed[2] > 0.02 and pushed[3] < lit[3] - 0.01, pushed)
	ok("chosen: tick, no edge, pushed in, another colour", not chosen[1] and chosen[4] and chosen[3] < lit[3] and not chosen[0].is_equal_approx(lit[0]), chosen)
	# Told apart with no colour at all: clearly different edges and a tick, and white words stay easy to read.
	ok("white words are easy to read on all three", [lit[0], chosen[0], CardFace.SUGGESTED, CardPanel.CARD].all(func(q): return 1.05 / (q.srgb_to_linear().get_luminance() + 0.05) > 4.0))
	ok("the others fade", [0, 2, 3].all(func(i): return look_of(i)[0].a < 0.3 and pn.cards[i].back.get_children().filter(func(x): return x is Label3D).all(func(x): return x.modulate.a < 0.3)))
	ok("a second press does nothing", not pn.press() and not pn.move(Vector2i(1, 0)))
	pn.point_to(3, 0.02); ok("nor does moving on to another card", pn.index == 1)
	await wait(0.3); ok("still showing after 0.3 s", got.is_empty() and pn.pressing())
	await wait(0.35); ok("then it acts, once", got == ["practise"] and ids()[0] == "park", got)
	home(); got.clear(); ok("a press on a page that has only just opened is not taken", not pn.press())
	await wait(0.3); pn.press(); home(); await wait(0.8); ok("leaving the page cancels the pick", got.is_empty() and ids()[1] == "practise", got)
	# Real keys: three quick Enters are one choice.
	got.clear()
	for k in 3:
		for d in [true, false]:
			var e := InputEventKey.new(); e.physical_keycode = KEY_ENTER; e.pressed = d; root.push_input(e)
		await process_frame
	await wait(0.62); ok("three quick Enters are one choice", got.size() == 1, got)
	pn.chosen.disconnect(on); pn.picked.disconnect(heard)
	# What is starting is said in a few words.
	while main._starting or main.state != 1: await process_frame
	ok("then it says what is starting", main.menus.banner.visible and main.menus.banner.words == "Reverse into a bay", main.menus.banner.words); await snap("starting")
	ok("straight in: no page of modes first", main.coach.mode == "show" and not pn.visible)
	await wait(2.2); ok("and gets out of the way", not main.menus.banner.visible)


func value(id: String) -> Array:
	var c: Dictionary = pn.cards[ids().find(id)]
	return c.back.get_children().filter(func(x): return x is Label3D).map(func(x): return x.text)

func settings() -> void:
	home(); main._chosen("more"); main._chosen("options")
	for q in [["options", ["stick", "arrows", "exam"]], ["options2", ["shade", "voice", "sharp", "stop_at_fail"]]]:
		main._chosen(q[0])
		for id in q[1]:
			await wait(0.25)
			pn.index = ids().find(id)
			var was := value(id)
			ok("setting %s: pressed" % id, pn.press())
			await wait(0.25)
			ok("  its value changes in front of you, on the same page", value(id) != was and pn.visible and pn.index == ids().find(id), [was, value(id)])
	main.settings.merge({"stick": false, "sticky": false, "exam": false, "voice": true, "vignette": 1, "sharp": 1.0, "arrows": 2, "stop_at_fail": true}, true)
	main.rig.stick_only = false; main.rig.drive.sticky = false


func in_a_run() -> void:
	for m in ["show", "quiz", "drive"]:
		main.start_level("park-parallel", {"mode": m})
		while main._starting or main.state != 1: await process_frame
		main._act("menu"); await page("pause-lesson-" + m)
		ok("pause: carry on first", ids()[0] == "resume" and "menu" in ids() and "retry" in ids() and "options" in ids() and "park" in ids())
		if m == "drive": ok("  I have parked", "parked" in ids())
		main._act("menu")
		main.coach.finished.emit({"good": "Parked", "fix": "Good. Straight, and 30 centimetres from the kerb.", "mode": m})
		await wait(1.0); await page("end-" + m)
		ok("end: the next step first", ids()[0] == {"show": "mode:quiz", "quiz": "mode:drive", "drive": "next_lesson"}[m], ids())
		ok("  other ways and other lessons still there", "modes" in ids() and "park" in ids() and "retry" in ids() and "menu" in ids())
		main._chosen("modes"); await page("modes")
		ok("  all three ways", ids().slice(0, 3) == ["mode:show", "mode:quiz", "mode:drive"]); main._chosen("lesson_end")
	ok("three runs remembered", main.menus.learned("parallel") == 3, main.settings.learned)
	main.coach.finished.emit({})
	main.start_level("learn", {"mode": "first"}); await wait(0.5)
	main._act("menu"); await page("pause-first"); ok("pause: skip the controls", "skip" in ids())
	main.start_level("learn"); await wait(0.5)
	main.coach.finished.emit({"good": "Smooth driving, whole lap.", "fix": ""}); await wait(1.0); await page("end-check")
	main.menus.pause(false)
	# A made-up report, and a bit of a test.
	var fs := []
	for i in 7: fs.append({"id": "f%d" % i, "severity": "driving", "name": "Mirrors", "show": "No mirror check", "say": "Check.", "t": 60.0 * i, "retry_s": 100.0})
	main.report = {"route": "rio-10", "faults": fs, "worst_first": fs.map(func(f): return f.id), "headings": [], "driving": 7, "serious": 0, "dangerous": 0, "why": "Pass", "passed": true, "seconds": 9.0}
	main._report_open(); await page("report"); ok("report: by heading and not tested are there", "headings:0" in ids() and "untested" in ids())
	main._report_page(0); await page("report-faults"); ok("report: more faults, and back", "page:1" in ids() and "report" in ids())
	main._report_page(1); await page("report-faults-2")
	main._bit_done({}); await page("end-bit")
	main.menus.pause(true)
