extends SceneTree
## Nothing is asked that was not asked for. Every way through the menus and into a drive, twice, with the game started
## afresh in between and real saves: the first time one card is allowed (which car), the second time none.
## It clears the saves, so it only runs with a spare APPDATA:   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_quiet.gd -- --flat --mute
var main: Node
var bad := 0
var extra := []                  ## cards nobody asked for
const PAGES := [["practise", "Practise"], ["park", "Parking"], ["practise", "Practise"], ["gears", "Manual gears"], ["gears:1", "Manual gears"], ["menu", "Featherstone Drive"], ["mock", "Mock test"], ["menu", "Featherstone Drive"],
	["more", "More"], ["how", "How it works"], ["buttons", "Manual car"], ["how", "How it works"], ["counts", "What counts"], ["how", "How it works"], ["more", "More"],
	["car_page", "Car"], ["clutch_page", "Clutch"], ["clutch:helped", "Clutch"], ["clutch:real", "Clutch"], ["clutch:gears", "Clutch"], ["car_page", "Car"], ["car:automatic", "Car"], ["car:manual", "Car"], ["options", "Settings"],
	["seat", "Seat"], ["seat_u", "Seat"], ["seat_d", "Seat"], ["seat_done", "Settings"], ["arrows", "Settings"], ["stick", "Settings"], ["exam", "Settings"], ["exam", "Settings"], ["options2", "More settings"], ["shade", "More settings"], ["voice", "More settings"], ["sharp", "More settings"],
	["stop_at_fail", "More settings"], ["stop_at_fail", "More settings"], ["options", "Settings"], ["menu", "Featherstone Drive"]]
const STARTS := ["first", "learn", "next_lesson", "lesson:reverse-bay", "lesson:parallel", "lesson:forward-bay", "lesson:pull-up-right", "go:gears-move", "go:gears-hill", "meet", "go:rio-10"]

func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func wait(s: float) -> void: await create_timer(s).timeout
func title() -> String:
	if not main.panel.visible: return ""
	for l in main.panel.find_children("*", "Label3D", true, false): return l.text
	return "?"
func _initialize() -> void: go()

func expect(what: String, after: String) -> void:
	var t := title()
	if t == what: return
	if not main.card_open.is_empty() and main.is_test():        # taken out by the buttons branch (9d66f92): said, not counted
		print("NOTE the examiner's tell-me question is still on in this branch, after " + after)
		main._chosen("answer:0"); return
	extra.append([after, t if t != "" else "nothing"])
	if main.state == main.State.MENU: main._menu()

func _clear() -> void:
	var d := DirAccess.open("user://")
	for f in d.get_files(): if not f.ends_with(".log"): d.remove(f)

func go() -> void:
	if not OS.get_user_data_dir().contains("scratchpad"):
		print("Not here: this clears the saves in " + OS.get_user_data_dir()); quit(2); return
	_clear()
	for turn in 2:
		extra = []
		main = load("res://main.tscn").instantiate(); root.add_child(main)
		while main.world == null or not main.panel.visible: await process_frame
		await wait(0.5)
		if title() == "Which car?":
			extra.append(["start", title()]); main._chosen("car:manual"); await wait(0.2)
		expect("Featherstone Drive", "the start")
		for q in PAGES: main._chosen(q[0]); await wait(0.05); expect(q[1], q[0])
		for id in STARTS:
			main._chosen(id)
			await process_frame
			while main._starting or main.state != main.State.DRIVE: await process_frame
			await wait(3.0); expect("", id)
			main._act("menu"); await process_frame; expect("Paused", id + ", Options")
			main._chosen("options"); expect("Settings", "pause, settings"); main._chosen("back"); expect("Paused", "back")
			main._act("menu"); await wait(0.5); expect("", id + ", carry on")
			main._act("menu"); main._chosen("menu"); await wait(0.1); expect("Featherstone Drive", id + ", menu")
		print("time %d, not asked for: %s" % [turn + 1, extra])
		if turn == 0: ok("a fresh start: which car, and nothing else", extra == [["start", "Which car?"]])
		else: ok("the second time: nothing at all", extra.is_empty())
		root.remove_child(main); main.free(); await process_frame
	_clear()
	print("BAD ", bad)
	quit(1 if bad else 0)
