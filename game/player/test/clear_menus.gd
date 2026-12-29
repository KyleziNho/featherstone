extends SceneTree
## The menu is the one in status/smooth.md: few choices, each thing in one place, every page and ending the same shape.
## Then a robot starts everything there is, pauses it, ends it, and goes on. In every frame: no words over other words.
## godot --headless --xr-mode off --fixed-fps 90 --path game -s res://player/test/clear_menus.gd -- --flat --mute --nosave --manual     then the same with --part=starts (it may be cut up with --only=mock,cars), and both again with --simvr for --flat, as in the headset     (--pics=<folder>: pictures, not headless)
## It writes and deletes a saved test: give it a spare HOME (Windows: APPDATA).
var main: Node
var pn: CardPanel
var bad := 0
var got := []
var over := {}                   ## [layer, layer] seen at the same place: how many frames
var frames := 0
var films := 0
## Every tab there is, card by card. A new card here is a decision, not a repair.
const RAIL := ["tab:tests", "tab:park", "tab:gears", "tab:rings", "tab:road", "tab:settings"]
const PAGES := {
	"tests": ["go:rio-10", "go:rio-5", "go:rio-6", "go:rio-8", "go:rio-9", "mock"],
	"park": ["go:park-reverse-bay", "go:park-parallel", "go:park-forward-bay", "go:park-pull-up-right"],
	"gears": ["go:gears-drill", "go:gears-move", "go:gears-hill", "go:gears-stop", "go:gears-roundabout", "go:gears-bend", "go:gears-gears"],
	"road": ["cars", "guide"],
	"settings": ["guidance", "voice", "traffic", "clutch", "parkhelp", "shade", "car", "fit:start", "first"]}
const IN_PLACE := ["guidance", "voice", "traffic", "clutch", "parkhelp", "shade", "car"]
## [what is pressed, the tab it leads back to]. "" = the tab that was open
const STARTS := [["first", ""], ["fit:start", ""], ["go:park-reverse-bay", "park"], ["go:park-parallel", "park"], ["go:park-forward-bay", "park"], ["go:park-pull-up-right", "park"], ["go:gears-move", "gears"], ["cars", "road"], ["guide", "road"], ["go:rio-5", "tests"], ["mock", "tests"]]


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
	if main.args.get("part", "pages") == "starts":      # two halves, so they can run side by side
		FirstMinute.remember(); main.settings.told = ["menu", "record", "reverse"]; await everything(); finish(); return
	await hint()
	await suggestions()
	await reach()
	await routes()
	await picks()
	await settings()
	await results()
	finish()


func finish() -> void:
	if main.args.get("part", "pages") == "starts" and (not main.args.has("only") or "cars" in main.args.only): ok("the parked cars film was seen beside its page", films > 30, films)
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
## The big button of an ending, or of the menu.
func hero() -> String:
	var i := pn.cards.find_custom(func(c): return c.look == "main")
	return pn.cards[i].id if i >= 0 else ""
func open(tab: String) -> void: await home(); main._chosen("tab:" + tab)
func inside() -> Array: return ids().filter(func(i): return not str(i).begins_with("tab:"))
func word_of(id: String) -> Array: return texts(pn.cards[ids().find(id)].back)


## What is true of every page: big cards, nothing said twice, all in the picture, and every card can be got at.
func page(n: String, most := 5) -> void:
	var big: int = pn.cards.filter(func(c): return c.big).size()
	ok("%s: %d big cards" % [n, big], pn.visible and big >= 1 and big <= most, ids())
	ok("  a way back or out", ids().any(func(i): return i in ["menu", "back", "resume", "report"] or str(i).begins_with("page:") or str(i).begins_with("tab:")), ids())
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
		if title().to_lower() in t and c.look != "tab": twice.append(title())
	ok("  nothing is said twice", twice.is_empty(), twice)
	var small: Array = pn.find_children("*", "Label3D", true, false).filter(func(l): return l.pixel_size * 72.0 < 0.0269).map(func(l): return [l.text, snappedf(l.pixel_size * 72.0, 0.0001)])
	ok("  no small letters", small.is_empty(), small)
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
	ok("  no arrow or tick is laid over a card", pn.find_children("Tick", "", true, false).is_empty())
	pn.index = from; pn._paint()
	await snap(n)


func hint() -> void:
	main.settings.told.erase("menu")
	await home(); ok("before the first choice: how to choose", ("Touch a card, or point and pull" if main.args.has("simvr") else "Arrows and Enter, or the mouse") in texts(pn), texts(pn))
	main._chosen("tab:tests"); await home()
	ok("after it: what the tab is for", Menus.LINES.tests in texts(pn), texts(pn))


## What stands above the rest, and what follows what. Nothing ever leads somewhere it does not name.
func suggestions() -> void:
	var s: Dictionary = main.settings
	main.report = {}
	if FileAccess.file_exists(FirstMinute.SEEN): DirAccess.remove_absolute(FirstMinute.SEEN)
	await open("tests"); await page("first-time", 7)
	ok("never done: the tutorial, on every tab but Settings", hero() == "first", hero())
	main._chosen("tab:park"); ok("  here too", hero() == "first" and pn.cards[pn.index].id == "tab:park", [hero(), pn.index]); main._chosen("tab:settings"); ok("  and there only in its own place", ids().count("first") == 1)
	s.did = {"gears": {"move": 1}}; await open("tests"); ok("not for somebody who has done lessons", hero() == "", hero()); s.did = {}
	FirstMinute.remember(); await open("tests"); ok("nor once it is done", hero() == "", hero())
	await open("park"); ok("the next lesson is marked", "Next" in word_of("go:park-reverse-bay") and pn.find_children("*", "Label3D", true, false).filter(func(l): return l.text == "Next").size() == 1)
	s.did = {"park": {"reverse-bay": 1}}; await open("park"); ok("  and then the one after it", "Next" in word_of("go:park-parallel") and not "Next" in word_of("go:park-reverse-bay"))
	# After a lesson: the next of the same kind, by its name, all the way round.
	for g in ["gears", "park"]:
		var all: Array = NextStep.all(g, "gears")
		s.did = {g: {}}
		for i in all.size():
			main.level = {"id": "%s-%s" % [g, all[i]]}; main.menus.step.mark(g, all[i])
			var to: Dictionary = main.menus.step.after()
			var name: String = (ManualCar.Lessons.TITLES if g == "gears" else ParkingCoach.TITLES)[to.id.trim_prefix("go:%s-" % g)] if to.id.begins_with("go:%s-" % g) else "?"
			ok("after %s: the next of its own kind, named" % main.level.id, to.title == "Next: " + name and to.id != "go:" + main.level.id and (i == all.size() - 1 or to.id == "go:%s-%s" % [g, all[i + 1]]), to)
	main.level = {"id": "rio-10"}; s.routes = {}
	var other: Dictionary = main.menus.step.after(); ok("after a test: another route, never the same one", other.id.begins_with("go:rio-") and other.id != "go:rio-10" and other.title == "Another route" and other.sub == main.menus.route_name(other.id.trim_prefix("go:")), other)
	main.level = {}; s.did = {}
	main.report = {"route": "rio-10", "seconds": 1800.0, "faults": [{"id": "f1", "show": "No look right", "retry_s": 900.0, "severity": "driving", "t": 5}], "worst_first": ["f1"]}
	await open("tests"); ok("a fault in the last test stands above the tests", hero() == "fix" and "No look right, from your last test" in word_of("fix"), word_of("fix")); await page("home-fault", 7)
	main._chosen("tab:park"); ok("  and not above the parking", hero() == "", hero())
	main.level = {"id": "rio-10", "from_s": 900.0}; main.menus.step.finished({}); main.level = {}; await open("tests")
	ok("until that bit has been tried again", hero() == "", hero())
	main._write(main.RESUME_FILE, {"route": "rio-10", "minutes": 12.4, "coach": {}})
	await open("tests"); ok("a test left half way comes first", hero() == "resume_test" and "Marsh Lane, 12 min in" in word_of("resume_test"), word_of("resume_test")); await snap("home-resume")
	DirAccess.remove_absolute(main.RESUME_FILE)
	main.report = {}; main.level = {}; s.did = {}; s.fixed = ""; await home()
	var was: Dictionary = s.routes
	s.routes = {}; ok("Surprise me: a route never driven first", main.menus.step.route() == main.routes[0].id)
	for i in main.routes.size(): s.routes[main.routes[i].id] = 1000.0 - i
	ok("then the one driven least lately", main.menus.step.route() == main.routes[-1].id, main.menus.step.route()); s.routes = was


## Every tab: the same rail, its own cards, one press to start anything.
func reach() -> void:
	var places := {}
	for t in PAGES:
		await open(t); await page(t, 9)
		ok("%s: the rail, then what was decided" % t, ids().slice(0, RAIL.size()) == RAIL and inside() == PAGES[t], inside())
		ok("  its name is the heading, and its tab is the open one", title() == Menus.name_of(t) and main.menus.tab == t, title())
		for i in inside(): places[i] = places.get(i, 0) + 1
	ok("everything is in exactly one place", places.values().all(func(n): return n == 1), places)
	ok("nothing is deeper than its tab", inside().all(func(i): return i in IN_PLACE or i.begins_with("go:") or i in ["fit:start", "first"]))
	await open("park"); main._chosen("tab:rings"); ok("Roundabouts: seen, not open yet", main.menus.tab == "park" and pn.cards[RAIL.find("tab:rings")].off and "Soon" in word_of("tab:rings"), main.menus.tab)
	# With real keys and a real pad: down the rail, into the page, back to the first tab.
	for device in ["keys", "pad"]:
		await open("tests"); await wait(0.3)
		await tap(device, "down"); await tap(device, "ok"); await wait(0.4)
		ok("%s: to Parking" % device, title() == "Parking", title())
		await tap(device, "right"); ok("  right goes into the page", pn.cards[pn.index].id.begins_with("go:park-"), pn.cards[pn.index].id)
		await tap(device, "back"); ok("%s: and back" % device, title() == "Mock tests", title())


## The cards of the tests: every route has its own map and its real length, and shows how it went.
func routes() -> void:
	var cards: Dictionary = CardIcon.routes()
	for r in main.routes: ok("route %s: a map and a length" % r.id, cards.has(r.id) and cards[r.id].title == r.title and cards[r.id].pts.size() > 8 and cards[r.id].km > 5.0, cards.get(r.id, {}).get("title"))
	var was: Dictionary = main.settings.results
	main.settings.results = {"rio-5": "Pass", "rio-6": "Fail"}; await open("tests")
	ok("how it went is on the card", "7.5 miles" in word_of("go:rio-10") and [["go:rio-5", 2], ["go:rio-6", 2], ["go:rio-10", 1]].all(func(q): return pn.cards[ids().find(q[0])].back.get_children().filter(func(x): return x is MeshInstance3D and x.name != "Edge").size() == q[1]), word_of("go:rio-5"))
	main.settings.results = was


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
	return [b.material_override.get_shader_parameter("col"), b.get_node("Edge").visible, b.position.z]


func picks() -> void:
	var on := func(id): got.append(id)
	pn.chosen.connect(on)
	await open("park"); await wait(0.3)
	var at := RAIL.size()
	var plain := look_of(at)
	pn.point_to(at, 0.0); await wait(0.3); var lit := look_of(at)
	pn.point_to(at, 0.02); var pushed := [0, 0, pn.cards[at].z]      # where it glides to; with no real finger there it comes out again
	var sounds := []
	var heard := func(id): sounds.append(id)
	pn.picked.connect(heard)
	ok("the press is taken", pn.press())
	ok("sound at once, action not yet", sounds == ["go:park-reverse-bay"] and got.is_empty())
	await wait(0.15); var chosen := look_of(at)
	ok("under the hand: comes forward, lighter, thin edge", lit[1] and lit[2] > plain[2] + 0.01 and lit[0].get_luminance() > plain[0].get_luminance(), [plain, lit])
	ok("pressed: goes in", pushed[2] < lit[2] - 0.01, pushed)
	ok("chosen: in, another colour, nothing drawn over it", not chosen[1] and chosen[2] < lit[2] and not chosen[0].is_equal_approx(lit[0]), chosen)
	ok("white words are easy to read on all of them", [CardFace.lit(CardPanel.CARD), CardFace.CHOSEN, CardPanel.LIVE, CardFace.lit(CardPanel.LIVE), CardPanel.CARD, CardFace.NOW].all(func(q): return 1.05 / (q.srgb_to_linear().get_luminance() + 0.05) > 4.0))
	ok("the others step back", look_of(at + 1)[0].a < 0.7 and pn.cards[at + 1].back.get_children().filter(func(x): return x is Label3D).all(func(x): return x.modulate.a < 0.5))
	ok("a second press does nothing", not pn.press() and not pn.move(Vector2i(1, 0)))
	pn.point_to(at + 1, 0.02); ok("nor does moving on to another card", pn.index == at)
	await wait(0.3); ok("then it acts, once", got == ["go:park-reverse-bay"], got)
	while main._starting: await process_frame
	ok("straight in: no page first", not pn.visible and main.state == main.State.DRIVE)
	await home(); got.clear(); ok("a press on a page that has only just opened is not taken", not pn.press())
	ok("leaving a lesson leads back to its tab", main.menus.tab == "park", main.menus.tab)
	await wait(0.3); pn.index = at; pn.press(); await home(); await wait(0.8); ok("leaving the page cancels the pick", got.is_empty() and pn.visible, got)
	got.clear(); pn.index = at
	for k in 3: await tap("keys", "ok")
	await wait(0.4); ok("three quick Enters are one choice", got.size() == 1, got)
	pn.chosen.disconnect(on); pn.picked.disconnect(heard)
	main._menu(); ok("no page opens over something that is starting", main._starting and not pn.visible)
	while main._starting: await process_frame


func value(id: String) -> Array: return texts(pn.cards[ids().find(id)].back)


func settings() -> void:
	await open("settings")
	for id in IN_PLACE:
		await wait(0.25)
		pn.index = ids().find(id)
		var was := value(id)
		ok("setting %s: pressed" % id, pn.press())
		await wait(0.7)
		ok("  its value changes in front of you, on the same page", value(id) != was and title() == "Settings" and pn.index == ids().find(id), [was, value(id)])
		for i in 4: if value(id) != was: main._chosen(id)
	await open("road"); ok("the coached drive is there in the manual", "guide" in ids(), ids())
	main.manual.set_on(false); await open("road"); ok("  and not in the automatic, until the robot passes it", not "guide" in ids(), ids())
	main.manual.set_on(true)
	ok("all back as they were", main.settings.guidance and main.settings.voice and main.manual.on() and main.settings.vignette == 1)


## Two lines at most, one big button that is not a riddle, Try again, and back to the tab it came from by its name.
func ending(n: String, tab: String, extra: Array = []) -> void:
	var other := ids().filter(func(i): return not i in ["retry", "menu"] and not i in extra)
	ok("%s: what is next, Try again, back" % n, ids().size() == 3 + extra.size() and "retry" in ids() and "menu" in ids() and other.size() == 1 and extra.all(func(e): return e in ids()), ids())
	ok("  the way back says where to: %s" % Menus.name_of(tab), tab == "" or Menus.name_of(tab) in word_of("menu"), word_of("menu"))
	ok("  the big button is lit", pn.cards[pn.index].look == "main", pn.index)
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
		ok("  its button is called what it does", "Practise that bit" in word_of("fix"), word_of("fix"))
		ok("  the worst fault is next", hero() == "fix", hero())
		await ending("result-" + q[0], "tests", ["page:0"])
	main._chosen("page:0"); await page("result-faults"); ok("four faults, more, back", ids().slice(-2) == ["page:1", "report"], ids())
	ok("  and what the marking leaves out", ["Not every fault is checked. The clutch was made easier.", "Could not tell which lane."].all(func(t): return t in texts(pn)), texts(pn))
	main._chosen("page:1"); await page("result-faults-2")
	main._chosen("fault:f6"); await page("result-fault"); ok("a fault has the button to practise it", ids() == ["bit", "page:1", "menu"], ids())
	ok("  one heading, at most two lines, the rest small", texts(pn).size() <= 4 and texts(pn)[0] == "No mirror check" and texts(pn).any(func(t): return t == "Driving fault, 6:00, Marsh Lane"), texts(pn))
	main.menus.fault(fs[0].merged({"doubt": "A car was hidden.", "why": "They braked. Hard."})); ok("  a doubt is told", "We are not sure of this one" in texts(pn) and texts(pn).any(func(t): return t.contains("A car was hidden.")), texts(pn))
	main.menus.fault(fs[0].merged({"estimate": true, "severity": "serious", "doubt": "x", "why": "Missed 4 of 6. Game estimate."}, true)); ok("  an estimate is called one", "Missed 4 of 6" in texts(pn) and texts(pn).any(func(t): return t.contains("game estimate")), texts(pn))
	main.report = r.merged({"verdict": "pass", "passed": true, "why": "", "driving": 0, "faults": [], "worst_first": []}, true); main._report_open(); ok("no faults: the same page, and what is not checked still one press away", "No faults. Clutch made easier" in texts(pn) and "page:0" in ids(), texts(pn)); await snap("result-clean")
	main._chosen("page:0"); ok("  there", title() == "No faults seen" and texts(pn).any(func(t): return t.begins_with("Not every fault is checked.")) and ids() == ["report"], texts(pn)); await snap("result-faults-none")
	main.report = r.merged({"verdict": "unfinished", "passed": false, "km": [0.62, 12.1], "driving": 1, "serious": 1}, true); main._report_open(); ok("ended early: Try again is the suggested one", hero() == "retry" and texts(pn).slice(0, 3) == ["Not finished", "0.4 of 7.5 miles", "2 faults so far, 1 serious"], texts(pn)); await snap("result-unfinished")
	main.level = {"id": "rio-10", "from_s": 100.0}; main.report = r; main._bit_done({"driving": 1}); await ending("end-bit", "tests", ["page:0"]); ok("  a fault again: Try again is the big one", hero() == "retry", hero())
	main._bit_done({}); ok("  none this time: on to another route", hero().begins_with("go:rio-"), hero())
	main.level = {"id": "park-parallel"}; main.menus.end("Nearly", "Over the kerb.", {}, [], CardPanel.INK, "", true); await ending("end-nearly", "park"); ok("  not parked: Try again is the big one", hero() == "retry", hero())
	main.report = {}; main.level = {}


## Everything that can be started is started, driven for three seconds, paused, carried on, ended, and left.
func everything() -> void:
	for q in STARTS:
		var id: String = q[0]
		if main.args.has("only") and not id in main.args.only.split(","): continue
		await open("settings" if q[1] == "" else q[1]); main._chosen(id)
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
		var test: bool = q[1] == "tests"
		ok("  pause: the same four%s" % (", and End test" if test else ""), ids() == ["resume", "retry", "options", "menu"] + (["finish"] if test else []) and title() == "Paused", ids())
		if id in ["mock", "cars"]: await page("pause-" + id)
		main._chosen("options")
		ok("  Guidance is there%s" % (", off, not to be changed" if test else ""), pn.cards[0].id == "guidance" and pn.cards[0].off == test and ids().slice(-1) == ["back"], value("guidance"))
		main._chosen("back"); ok("  back to the pause", title() == "Paused", title())
		main._act("menu"); await wait(0.4); ok("  keeps going", main.state == main.State.DRIVE and (not pn.visible or id == "fit:start"))
		if id == "fit:start": continue
		main.coach.finished.emit({"good": "Parked", "ok": true, "fix": "Straight, and 30 cm from the kerb.", "verdict": "good"} if not test else main.coach.result())
		await wait(3.0)
		ok("  the small screen is back to the clock", main.step.is_empty() and main.cockpit.screen.now.is_empty(), main.step)
		if not pn.visible:
			ok("  an ending page", false, [main.state, main.coach])
			continue
		await ending("%s-%s" % ["result" if id == "guide" or test else "end", id.replace(":", "-")], q[1], ["page:0"] if test else [])
		ok("  what is next is not the same again", hero() != id or id == "cars", hero())
		ok("  and is of the same kind", {"park": hero().begins_with("go:park-"), "gears": hero().begins_with("go:gears-"), "road": hero() in ["cars", "go:park-reverse-bay", "guide_again"] or hero().begins_with("go:rio-"), "tests": hero() in ["fix", "retry"] or hero().begins_with("go:rio-")}.get(q[1], true), hero())
		main._chosen("menu"); await wait(0.1); ok("  the way back leads there", main.menus.is_home() and (q[1] == "" or main.menus.tab == q[1]), main.menus.tab)
	await home()
