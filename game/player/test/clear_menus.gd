extends SceneTree
## The menu is the one in status/smooth.md: few choices, each thing in one place, every page and ending the same shape.
## Then a robot starts everything there is, pauses it, ends it, and goes on. In every frame: no words over other words.
## godot --headless --xr-mode off --fixed-fps 90 --path game -s res://player/test/clear_menus.gd -- --flat --mute --nosave --manual     and again with --simvr for --flat, as in the headset     (--pics=<folder>: pictures, not headless)
## It writes and deletes a saved test: give it a spare HOME (Windows: APPDATA).
var main: Node
var pn: CardPanel
var bad := 0
var got := []
var over := {}                   ## [layer, layer] seen at the same place: how many frames
var frames := 0
var films := 0
## Every page there is, card by card. A new card here is a decision, not a repair.
const PAGES := {
	"Featherstone Drive": ["*", "practise", "mock", "options"],
	"Practise": ["park", "gears", "rings", "cars", "guide", "menu"],
	"Roundabouts": ["go:ring-vine-island", "practise"],
	"Parking": ["go:park-reverse-bay", "go:park-parallel", "go:park-forward-bay", "go:park-pull-up-right", "practise"],
	"Settings": ["guidance", "voice", "traffic", "clutch", "fit:start", "first", "parkhelp", "car", "shade", "back"]}
const IN_PLACE := ["guidance", "voice", "traffic", "clutch", "parkhelp", "car", "shade"]
const STARTS := ["first", "fit:start", "go:park-reverse-bay", "go:park-parallel", "go:park-forward-bay", "go:park-pull-up-right", "gears", "go:ring-vine-island", "cars", "guide", "mock"]


func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func ids() -> Array: return pn.cards.map(func(c): return c.id)
func wait(s: float) -> void: await create_timer(s).timeout
func texts(n: Node) -> Array: return n.get_children().filter(func(x): return x is Label3D and x.visible).map(func(x): return x.text)
func title() -> String: return texts(pn)[0] if pn.visible else ""
func snap(n: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pics="):
			await wait(0.3)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(a.trim_prefix("--pics=") + "/" + n.replace(":", "-") + ".png")
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()


func go() -> void:
	await wait(1.0)
	pn = main.panel
	process_frame.connect(layers)
	if FileAccess.file_exists(main.RESUME_FILE): DirAccess.remove_absolute(main.RESUME_FILE)
	await hint()
	await suggestions()
	await reach()
	await picks()
	await settings()
	await results()
	await everything()
	ok("the parked cars film was seen beside its page", films > 30, films)
	ok("never words over other words, in %d frames" % frames, over.is_empty(), over)
	print("BAD ", bad)
	quit(1 if bad else 0)


## The page, the starting line, the driving display and anything else with words in the car: each one is a layer.
func layers() -> void:
	frames += 1
	var cam: Camera3D = main.rig.camera
	var seen := {}
	for l in main.find_children("*", "Label3D", true, false):
		if l.text == "" or not l.is_visible_in_tree() or l.modulate.a < 0.1 or cam.is_position_behind(l.global_position): continue
		var top: Node = l
		while top.get_parent() and not (top.get_parent() in [main, main.car.body, main.rig, cam, main.world]): top = top.get_parent()
		if not top in [pn, main._sign, main.hud] and not main.car.body.is_ancestor_of(top): continue
		var box: AABB = l.get_aabb()
		var r := Rect2(cam.unproject_position(l.global_transform * box.get_center()), Vector2.ZERO)
		for i in 8:
			var p: Vector3 = l.global_transform * box.get_endpoint(i)
			if not cam.is_position_behind(p): r = r.expand(cam.unproject_position(p))
		if minf(r.size.x, r.size.y) > 3.0: seen[top] = seen.get(top, []) + [r.grow(-1.0)]
	# The parked cars film has painted words, and must stay clear of the whole page.
	var film: Node3D = main.coach.replay if main.coach is MeetingCoach else null
	if film and film.is_visible_in_tree() and pn.visible:
		films += 1
		var wide := MeetingReplay.WIDE * 0.5
		var high := wide * MeetingReplay.SIZE.y / MeetingReplay.SIZE.x
		var f := Rect2()
		for x in [-wide, wide]: for y in [-high, high]:
			var p: Vector3 = pn.global_transform.affine_inverse() * film.global_transform * Vector3(x, y, 0)
			f = Rect2(p.x, p.y, 0, 0) if f == Rect2() else f.expand(Vector2(p.x, p.y))
		if f.position.y < pn.top or pn.cards.any(func(c): return c.rect.intersects(f)): over["film + page"] = over.get("film + page", 0) + 1
	if pn.visible and main.coach is MeetingCoach and main.coach._label and main.coach._label.is_visible_in_tree() and main.state == main.State.RESULT: over["road words + page"] = over.get("road words + page", 0) + 1
	var tops := seen.keys()
	for i in tops.size(): for j in i:
		if seen[tops[i]].any(func(a): return seen[tops[j]].any(func(b): return a.intersects(b))):
			var k := "%s + %s, %s" % [tops[j].name, tops[i].name, main.level.get("id", "menu")]
			over[k] = over.get(k, 0) + 1


## A start that is under way is left to finish: that is what the game does too.
func home() -> void:
	while main._starting: await process_frame
	main._menu()
func hero() -> String: return pn.cards[0].id


## What is true of every page: big cards, nothing said twice, all in the picture, and every card can be got at.
func page(n: String, most := 4) -> void:
	var big: int = pn.cards.filter(func(c): return c.big).size()
	ok("%s: %d big cards" % [n, big], pn.visible and big >= 1 and big <= most, ids())
	ok("  a way back or out", ids().any(func(i): return i in ["menu", "back", "practise", "resume"] or str(i).begins_with("page:") or i == "report"), ids())
	var inside := true
	var apart := true
	for i in pn.cards.size():
		for j in i: apart = apart and not pn.cards[i].rect.intersects(pn.cards[j].rect)
		for l in pn.cards[i].back.get_children():
			if l is Label3D:
				var f: Font = l.font if l.font else ThemeDB.fallback_font
				inside = inside and (f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size <= pn.cards[i].rect.size.x or l.autowrap_mode != TextServer.AUTOWRAP_OFF)
	ok("  words fit, cards do not overlap", inside and apart)
	var twice := []
	for c in pn.cards:
		var t: Array = texts(c.back).map(func(x): return x.to_lower())
		for i in t.size(): for j in i: if t[i] == t[j]: twice.append(t[i])
		if title().to_lower() in t: twice.append(title())
	ok("  nothing is said twice", twice.is_empty(), twice)
	# Arrow keys and the pad's cross go through panel.move; a hand points or pokes, which is point_at.
	var from: int = pn.index
	var seen := {from: true}
	var todo := [from]
	while not todo.is_empty():
		var at: int = todo.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			pn.index = at
			if pn.move(d) and not seen.has(pn.index): seen[pn.index] = true; todo.append(pn.index)
	ok("  keys and pad reach every card", seen.size() == pn.cards.size(), [seen.size(), pn.cards.size()])
	var eye: Vector3 = main.car.body.global_transform * main.rig.eye()
	var hand := 0
	for i in pn.cards.size():
		var p: Vector3 = pn.global_transform * Vector3(pn.cards[i].rect.get_center().x, pn.cards[i].rect.get_center().y, 0.0)
		var hit: Variant = pn.point_at(eye, (p - eye).normalized())
		if hit and hit[1] and pn.index == i: hand += 1
	ok("  a hand reaches every card", hand == pn.cards.size(), hand)
	pn.index = from; pn._paint()
	await snap(n)


func hint() -> void:
	main.settings.told.erase("menu")
	await home(); ok("before the first choice: how to choose", ("Touch a card, or point and pull" if main.args.has("simvr") else "Arrows and Enter, or the mouse") in texts(pn), texts(pn))
	main._chosen("options"); await home()
	ok("after it: only the name", texts(pn).size() == 1, texts(pn))


func suggestions() -> void:
	var s: Dictionary = main.settings
	main.report = {}
	if FirstMinute.SEEN and FileAccess.file_exists(FirstMinute.SEEN): DirAccess.remove_absolute(FirstMinute.SEEN)
	await home(); await page("home")
	ok("never done: the tutorial", hero() == "first", hero())
	FirstMinute.remember(); await home()
	if true:
		main.level = {"id": "rio-10"}; DirAccess.remove_absolute(FirstMinute.SEEN); ok("not after a mock test", main.menus.step.next(true).id != "first", main.menus.step.next(true)); main.level = {}; FirstMinute.remember()
		s.did = {"gears": {"move": 1}}; DirAccess.remove_absolute(FirstMinute.SEEN); await home(); ok("nor for somebody who has done lessons", hero() != "first", hero()); s.did = {}; FirstMinute.remember(); await home()
	ok("then the next lesson: gears first, the test is in a manual", hero().begins_with("go:gears-"), hero())
	s.did = {"gears": {}}; for id in NextStep.all("gears"): s.did.gears[id] = 1
	await home(); ok("then a roundabout", hero() == "go:ring-vine-island", hero())
	s.did.rings = {"vine-island": 1}; await home(); ok("then parking", hero() == "go:park-reverse-bay", hero())
	s.did.park = {"reverse-bay": 1}; await home(); ok("the next one", hero() == "go:park-parallel", hero())
	s.did.park = {"reverse-bay": 1, "parallel": 1, "forward-bay": 1, "pull-up-right": 1}; await home(); ok("then parked cars", hero() == "cars", hero())
	s.did.cars = {}; for id in MeetingRoad.KINDS: s.did.cars[id] = 1
	await home(); ok("all done: a mock test", hero() == "mock", hero())
	main.report = {"route": "rio-10", "seconds": 1800.0, "faults": [{"id": "f1", "show": "No look right", "retry_s": 900.0, "severity": "driving", "t": 5}], "worst_first": ["f1"]}
	await home(); ok("a fault in the last test comes before a lesson", hero() == "fix" and "Fix: No look right" in texts(pn.cards[0].back), texts(pn.cards[0].back))
	main.level = {"id": "rio-10", "from_s": 900.0}; main.menus.step.finished({}); main.level = {}; await home()
	ok("until that bit has been tried again", hero() == "mock", hero())
	main._write(main.RESUME_FILE, {"minutes": 12.4, "coach": {}})
	await home(); ok("a test left half way comes before everything", hero() == "resume_test" and "Your test, 12 min in" in texts(pn.cards[0].back), texts(pn.cards[0].back)); await snap("home-resume")
	DirAccess.remove_absolute(main.RESUME_FILE)
	var long := []
	for g in NextStep.GROUPS: for id in NextStep.all(g):
		if main.menus.step.card(g, id).sub.split(" ").size() > 5: long.append(main.menus.step.card(g, id).sub)
	ok("the reason is at most five words", long.is_empty(), long)
	main.report = {}; main.level = {}; s.did = {}; s.fixed = ""; await home()
	var was: Dictionary = s.routes
	s.routes = {}; ok("mock test: a route never driven first", main.menus.step.route() == main.routes[0].id)
	for i in main.routes.size(): s.routes[main.routes[i].id] = 1000.0 - i
	ok("then the one driven least lately", main.menus.step.route() == main.routes[-1].id, main.menus.step.route()); s.routes = was


## Through every page from the first, as a player would.
func reach() -> void:
	var places := {}
	var been := {}
	var todo := [[]]
	while not todo.is_empty():
		var way: Array = todo.pop_front()
		await home()
		for w in way: main._chosen(w)
		var t := title()
		if been.has(t): continue
		been[t] = true
		if not way.is_empty(): await page("-".join(way), {"Settings": 6, "Practise": 5}.get(t, 4))
		var want: Array = PAGES.get(t, []).duplicate()
		if not want.is_empty() and want[0] == "*": want[0] = ids()[0]
		ok("%s is as decided" % t, ids() == want, ids())
		for i in ids():
			if i in ["menu", "back"] or i in IN_PLACE or way.is_empty() and i == hero(): continue
			if i in STARTS:
				if not places.has(i): places[i] = []
				places[i].append(way)
			else: todo.append(way + [i])
	ok("pages: %d" % been.size(), been.size() == PAGES.size(), been.keys())
	for i in STARTS: ok("in exactly one place, at most three presses: " + i, places.get(i, []).size() == 1 and places[i][0].size() <= 2, places.get(i))
	# With real keys and a real pad: home, Settings, back.
	for device in ["keys", "pad"]:
		await home(); await wait(0.3)
		await tap(device, "down"); await tap(device, "right"); await tap(device, "right"); await tap(device, "ok"); await wait(0.7)
		ok("%s: to Settings" % device, title() == "Settings", title())
		await tap(device, "back"); ok("%s: and back" % device, title() == "Featherstone Drive", title())


func tap(device: String, what: String) -> void:
	for down in [true, false]:
		var e: InputEvent
		if device == "keys":
			e = InputEventKey.new()
			e.physical_keycode = {"down": KEY_DOWN, "right": KEY_RIGHT, "ok": KEY_ENTER, "back": KEY_ESCAPE}[what]
		else:
			e = InputEventJoypadButton.new()
			e.button_index = {"down": JOY_BUTTON_DPAD_DOWN, "right": JOY_BUTTON_DPAD_RIGHT, "ok": JOY_BUTTON_A, "back": JOY_BUTTON_B}[what]
		e.pressed = down
		root.push_input(e)
	await process_frame


func look_of(i: int) -> Array:
	var b: MeshInstance3D = pn.cards[i].back
	var e: MeshInstance3D = b.get_node("Edge")
	return [b.material_override.get_shader_parameter("col"), e.visible, (e.mesh as QuadMesh).size.x - pn.cards[i].rect.size.x, b.position.z, b.has_node("Tick")]


func picks() -> void:
	var on := func(id): got.append(id)
	pn.chosen.connect(on)
	await home(); await wait(0.3)
	pn.point_to(1, 0.0); var lit := look_of(1)
	pn.point_to(1, 0.02); var pushed := look_of(1)
	var sounds := []
	var heard := func(id): sounds.append(id)
	pn.picked.connect(heard)
	ok("the press is taken", pn.press())
	ok("sound at once, action not yet", sounds == ["practise"] and got.is_empty())
	var chosen := look_of(1)
	ok("lit: thin edge, lifted, no tick", lit[1] and lit[2] < 0.015 and lit[3] > 0.02 and not lit[4], lit)
	ok("pressed: thick edge, pushed in", pushed[1] and pushed[2] > 0.02 and pushed[3] < lit[3] - 0.01, pushed)
	ok("chosen: tick, no edge, pushed in, another colour", not chosen[1] and chosen[4] and chosen[3] < lit[3] and not chosen[0].is_equal_approx(lit[0]), chosen)
	ok("white words are easy to read on all three", [lit[0], chosen[0], CardFace.SUGGESTED, CardPanel.CARD].all(func(q): return 1.05 / (q.srgb_to_linear().get_luminance() + 0.05) > 4.0))
	ok("the others fade", [0, 2, 3].all(func(i): return look_of(i)[0].a < 0.3 and pn.cards[i].back.get_children().filter(func(x): return x is Label3D).all(func(x): return x.modulate.a < 0.3)))
	ok("a second press does nothing", not pn.press() and not pn.move(Vector2i(1, 0)))
	pn.point_to(3, 0.02); ok("nor does moving on to another card", pn.index == 1)
	await wait(0.3); ok("still showing after 0.3 s", got.is_empty() and pn.pressing())
	await wait(0.35); ok("then it acts, once", got == ["practise"] and ids().has("park"), got)
	await home(); got.clear(); ok("a press on a page that has only just opened is not taken", not pn.press())
	await wait(0.3); pn.press(); await home(); await wait(0.8); ok("leaving the page cancels the pick", got.is_empty() and ids()[1] == "practise", got)
	got.clear()
	for k in 3: await tap("keys", "ok")
	await wait(0.62); ok("three quick Enters are one choice", got.size() == 1, got)
	pn.chosen.disconnect(on); pn.picked.disconnect(heard)
	main._menu(); ok("no page opens over something that is starting", main._starting and not pn.visible)
	while main._starting: await process_frame
	ok("straight in: no page first", not pn.visible and main.state == main.State.DRIVE)


func value(id: String) -> Array: return texts(pn.cards[ids().find(id)].back)


func settings() -> void:
	await home(); main._chosen("options")
	for id in IN_PLACE:
		await wait(0.25)
		pn.index = ids().find(id)
		var was := value(id)
		ok("setting %s: pressed" % id, pn.press())
		await wait(0.7)
		ok("  its value changes in front of you, on the same page", value(id) != was and title() == "Settings" and pn.index == ids().find(id), [was, value(id)])
		for i in 4: if value(id) != was: main._chosen(id)
	main.menus.practise(); ok("the guided drive is there in the manual", "guide" in ids(), ids())
	main.manual.set_on(false); main.menus.practise(); ok("  and not in the automatic, until the robot passes it", not "guide" in ids(), ids())
	main.manual.set_on(true)
	ok("all back as they were", main.settings.guidance and main.settings.voice and main.manual.on() and main.settings.vignette == 1)


func ending(n: String, extra: Array = []) -> void:
	if title() == "Not finished":
		ok("%s: Again, Carry on, Menu" % n, hero() == "retry" and ids()[2] == "menu" and ids().slice(3) == extra, ids())
		await page(n)
		return
	ok("%s: Carry on, Again, Menu" % n, ids().slice(1, 3) == ["retry", "menu"] and ("Carry on" in texts(pn.cards[0].back) or "Try that bit" in texts(pn.cards[0].back)) and ids().slice(3) == extra, ids())
	await page(n)


## Made-up results: the examiner's own verdict in his own words, and one thing to practise.
func results() -> void:
	var fs := []
	for i in 7: fs.append({"id": "f%d" % i, "severity": "driving", "name": "Mirrors", "show": "No mirror check", "say": "Check.", "t": 60.0 * i, "retry_s": 100.0, "place": "Marsh Lane"})
	var r := {"route": "rio-10", "faults": fs, "worst_first": fs.map(func(f): return f.id), "headings": [], "driving": 7, "serious": 0, "dangerous": 0, "seconds": 9.0, "goods": {"clean_junction": 5, "mirror": 12},
		"drove": "Manual car, with help", "car_note": "The clutch was made easier.", "notes": [{"text": "Could not tell which lane", "places": ["Vine Island"]}]}
	await home()
	main.level = {"id": "rio-10"}
	for q in [["pass", true, "Pass", "No serious faults, 7 driving faults."], ["fail", false, "Fail", "One serious fault."], ["unsure", false, "Not sure", "We cannot tell if a serious fault was yours."]]:
		main.report = r.merged({"verdict": q[0], "passed": q[1], "why": q[3], "doubt": "A car was hidden." if q[0] == "unsure" else ""})
		main._report_open()
		ok("the verdict is the title: " + q[2], title() == q[2], title())
		var all := " ".join(texts(pn))
		for w in ["Work on: no mirror check", "Practice marking, not official"] + (["7 driving faults. Clutch made easier"] if q[1] else []): ok("  it says: " + w, w in all, "" if w in all else all)
		ok("  no more than the title, two lines and the small one", texts(pn).size() == 4, texts(pn))
		ok("  the worst fault is next", hero() == "fix", hero())
		await ending("result-" + q[0], ["page:0"])
	main._chosen("page:0"); await page("result-faults"); ok("four faults, more, back", ids().slice(-2) == ["page:1", "report"], ids())
	ok("  and what the marking leaves out", "Not every fault is checked. The clutch was made easier.\nCould not tell which lane." in texts(pn), texts(pn))
	main._chosen("page:1"); await page("result-faults-2")
	main._chosen("fault:f6"); await page("result-fault"); ok("a fault has the button to try it", ids() == ["bit", "page:1", "menu"], ids())
	ok("  one heading, at most two lines, the rest small", texts(pn).size() <= 4 and texts(pn)[0] == "No mirror check" and texts(pn).any(func(t): return t == "Driving fault, 6:00, Marsh Lane"), texts(pn))
	main.menus.fault(fs[0].merged({"doubt": "A car was hidden.", "why": "They braked. Hard."})); ok("  a doubt is told", "We are not sure of this one" in texts(pn) and texts(pn).any(func(t): return t.contains("A car was hidden.")), texts(pn))
	main.menus.fault(fs[0].merged({"estimate": true, "severity": "serious", "doubt": "x", "why": "Missed 4 of 6. Game estimate."}, true)); ok("  an estimate is called one", "Missed 4 of 6" in texts(pn) and texts(pn).any(func(t): return t.contains("game estimate")), texts(pn))
	main.report = r.merged({"verdict": "pass", "passed": true, "why": "", "driving": 0, "faults": [], "worst_first": []}, true); main._report_open(); ok("no faults: the same page, and what is not checked still one press away", "No faults. Clutch made easier" in texts(pn) and "page:0" in ids(), texts(pn)); await snap("result-clean")
	main._chosen("page:0"); ok("  there", title() == "No faults seen" and texts(pn).any(func(t): return t.begins_with("Not every fault is checked.")) and ids() == ["report"], texts(pn)); await snap("result-faults-none")
	main.report = r.merged({"verdict": "unfinished", "passed": false, "km": [0.62, 12.1], "driving": 1, "serious": 1}, true); main._report_open(); ok("ended early: Again is the suggested one", hero() == "retry" and pn.cards[0].rect.size.x > 0.8 and texts(pn).slice(0, 3) == ["Not finished", "0.6 of 12.1 km", "2 faults so far, 1 serious"], texts(pn)); await snap("result-unfinished")
	main.level = {"id": "rio-10", "from_s": 100.0}; main.report = r; main._bit_done({"driving": 1}); await ending("end-bit", ["page:0"])
	main.report = {}; main.level = {}


## Everything that can be started is started, driven for three seconds, paused, carried on, ended.
func everything() -> void:
	for id in STARTS:
		await home(); main._chosen(id)
		ok("%s: starts" % id, main._starting and not pn.visible)
		var dark := 0.0
		var early := false
		while main._starting:
			dark = maxf(dark, main._fade)
			early = early or main._sign != null and main._sign.visible and dark < 1.0
			await process_frame
		ok("  black first, then the starting line, then the place", dark >= 1.0 and not early, dark)
		var asked := false
		for i in 270:
			await process_frame
			asked = asked or pn.visible and id != "fit:start"
		ok("  no page and no question on the way", not asked, title())
		main._act("menu"); await wait(0.1)
		var test: bool = id == "mock"
		ok("  pause: the same four%s" % (", and End the test" if test else ""), ids() == ["resume", "retry", "options", "menu"] + (["finish"] if test else []) and title() == "Paused", ids())
		if id in ["mock", "cars"]: await page("pause-" + id)
		main._chosen("options")
		ok("  Guidance is there%s" % (", off, not to be changed" if test else ""), pn.cards[0].id == "guidance" and pn.cards[0].off == test, value("guidance"))
		main._chosen("back"); ok("  back to the pause", title() == "Paused", title())
		main._act("menu"); await wait(0.4); ok("  carries on", main.state == main.State.DRIVE and (not pn.visible or id == "fit:start"))
		if id == "fit:start": continue
		main.coach.finished.emit({"good": "Parked", "fix": "Straight, and 30 cm from the kerb.", "verdict": "good"} if not test and not id.begins_with("go:ring") else main.coach.result())
		await wait(3.0)
		ok("  the small screen is back to the clock", main.step.is_empty() and main.cockpit.screen.now.is_empty(), main.step)
		if not pn.visible:
			ok("  an ending page", false, [main.state, main.coach])
			continue
		await ending("%s-%s" % ["result" if id in ["guide", "mock"] else "end", id], ids().slice(3))
		ok("  what is next is not the same again", id in ["guide", "mock", "cars", "go:ring-vine-island"] or hero() != id, hero())
	await home()
