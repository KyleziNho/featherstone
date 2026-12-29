extends SceneTree
## Nothing is asked that was not asked for. Every way through the menus and into a drive, twice, with the game started
## afresh in between and real saves: not one card on the way.
## It clears the saves, so it only runs with a spare APPDATA:   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_quiet.gd -- --flat --mute
var main: Node
var bad := 0
var extra := []                  ## cards nobody asked for
const PAGES := [["tab:park", "Parking"], ["tab:gears", "Gears"], ["tab:road", "On the road"], ["tab:rings", "On the road"], ["tab:tests", "Mock tests"], ["options", "Settings"], ["guidance", "Settings"], ["guidance", "Settings"], ["voice", "Settings"], ["voice", "Settings"], ["traffic", "Settings"],
	["clutch", "Settings"], ["clutch", "Settings"], ["clutch", "Settings"], ["car", "Settings"], ["car", "Settings"], ["shade", "Settings"], ["tab:tests", "Mock tests"]]
const STARTS := ["first", "go:park-reverse-bay", "go:park-parallel", "go:park-forward-bay", "go:park-pull-up-right", "go:gears-move", "go:gears-hill", "cars", "guide", "mock", "go:rio-5"]
const TAB := {"go:park-reverse-bay": "park", "go:park-parallel": "park", "go:park-forward-bay": "park", "go:park-pull-up-right": "park", "go:gears-move": "gears", "go:gears-hill": "gears", "cars": "road", "guide": "road", "mock": "tests", "go:rio-5": "tests"}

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
		expect("Mock tests", "the start")
		for q in PAGES: main._chosen(q[0]); await wait(0.05); expect(q[1], q[0])
		for id in STARTS:
			main._chosen(id)
			await process_frame
			while main._starting or main.state != main.State.DRIVE: await process_frame
			await wait(3.0); expect("", id)
			main._act("menu"); await process_frame; expect("Paused", id + ", Options")
			main._chosen("options"); expect("Settings", "pause, settings"); main._chosen("back"); expect("Paused", "back")
			main._act("menu"); await wait(0.5); expect("", id + ", carry on")
			main._act("menu"); main._chosen("menu"); await wait(0.1); expect(Menus.name_of(TAB.get(id, main.menus.tab)), id + ", leave")
		print("time %d, not asked for: %s" % [turn + 1, extra])
		ok("time %d: nothing at all" % (turn + 1), extra.is_empty())
		root.remove_child(main); main.free(); await process_frame
	_clear()
	print("BAD ", bad)
	quit(1 if bad else 0)
