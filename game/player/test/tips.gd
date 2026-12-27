extends SceneTree
## Every fault the examiner can give has a tip of its own, about that fault, wherever a tip is shown.
## godot --headless --xr-mode off --path game -s res://player/test/tips.gd -- --flat --mute --nosave
const WIDE := 0.838            ## one line on the page, in the smallest letters a line may have (ui/panel.gd)
## Headings that may share words: the same mistake in another manoeuvre. All others may not say the same.
const ALIKE := {"reverse_right_control": "man", "reverse_park_control": "man", "forward_park_control": "man", "reverse_right_obs": "obs", "reverse_park_obs": "obs", "forward_park_obs": "obs"}
## What a tip has to be about: at least one of these words. A new heading or kind needs a line here too.
const ABOUT := {
	"vehicle_checks/wrong": "show me", "vehicle_checks/control": "eyes on the road", "controlled_stop/slow": "brake", "controlled_stop/weak": "brake", "controlled_stop/swerve": "straight",
	"*/stall": "clutch|bite", "*/shunts": "slower", "*/line": "mirrors", "*/outside": "mirrors", "*_control/kerb": "kerb", "*_control/mount": "kerb", "*/far": "kerb", "*/long": "turning", "*/contact": "slower",
	"*_obs/none": "look", "*_obs/gaps": "looking", "*_obs/late": "look", "reverse_*/conflict": "wait for them", "forward_*/conflict": "wait for them",
	"control_accelerator/*": "gas", "control_clutch/*": "clutch", "control_gears/coast": "clutch", "control_gears/high": "change down", "control_gears/low": "slow down first", "control_gears/stayed": "change up", "control_gears/looked": "eyes",
	"control_footbrake/*": "brake", "control_parking_brake/*": "handbrake", "control_steering/kerb": "kerb", "control_steering/mount": "kerb", "control_steering/hands": "hands", "precautions/*": "neutral",
	"move_off_safely/*": "blind spot", "move_off_control/rollback": "bite", "move_off_control/handbrake": "handbrake", "move_off_control/nogear": "first gear", "move_off_control/highgear": "first",
	"mirrors_signal/*": "mirrors before you signal", "mirrors_direction/*": "mirror before you move across", "mirrors_speed/*": "mirror before you brake", "signals_*/*": "signal",
	"junction_speed/*": "slow down", "junction_obs/conflict": "gap", "junction_obs/nolook": "look both ways", "junction_obs/hook": "rider", "junction_right/*": "centre", "junction_left/*": "left", "junction_cut/*": "turn right",
	"judge_overtaking/conflict": "stay behind", "judge_overtaking/rider": "pass", "judge_overtaking/cutoff": "cyclist", "judge_meeting/*": "hold back|coming", "judge_crossing/*": "gap",
	"position_normal/off": "lane", "position_normal/kerb": "kerb", "position_normal/wrong": "your side", "position_normal/cutting": "roundabout", "position_lane/*": "lane|move over",
	"pedestrian_crossings/crossing": "stop if someone", "pedestrian_crossings/waiting": "ready to stop", "pedestrian_crossings/stopped_on": "before the crossing", "normal_stop/place": "place", "normal_stop/illegal": "zigzags",
	"awareness/ped": "people", "awareness/*": "ahead", "clearance/*": "room", "following/*": "drop back", "speed/limit": "speed signs", "speed/bend": "bend", "speed/view": "see", "progress_*/*": "clear",
	"signs/stop": "stop fully", "signs/breach": "sign", "markings/box": "way out", "markings/solid": "solid line", "lights/red": "red", "lights/amber": "amber", "lights/over": "behind the white line", "lights/bikebox": "first white line", "road_users/*": "other drivers", "eta/*": "room"}
var bad := 0
var main: Node


func ok(what: String, good: bool, more: Variant = "") -> void:
	if not good: bad += 1
	print("ok   " if good else "FAIL ", what, "" if good else "   " + str(more))


func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()


func about(id: String) -> String:
	if ABOUT.has(id): return ABOUT[id]
	for k in ABOUT: if "*" in k and id.match(k): return ABOUT[k]
	return ""


func texts() -> Array: return main.panel.get_children().filter(func(x): return x is Label3D).map(func(x): return x.text)


func go() -> void:
	await create_timer(1.0).timeout
	var heads: Array = JSON.parse_string(FileAccess.get_file_as_string("res://coach/marking.json")).headings
	var all := {}
	for h in heads: for k in h.get("kinds", {}): all["%s/%s" % [h.id, k]] = h.kinds[k]
	ok("%d kinds of fault are read" % all.size(), all.size() > 90)
	var missing: Array = all.keys().filter(func(id): return str(Tips.NEXT.get(id, "")) == "")
	ok("each has a tip of its own", missing.is_empty(), missing)
	ok("no tip is left over", Tips.NEXT.keys().all(func(id): return all.has(id)), Tips.NEXT.keys().filter(func(id): return not all.has(id)))
	var said := {}
	var shared := []
	for id in Tips.NEXT:
		var group: String = ALIKE.get(id.get_slice("/", 0), id.get_slice("/", 0))
		if said.get(Tips.NEXT[id], group) != group: shared.append([id, said[Tips.NEXT[id]]])
		said[Tips.NEXT[id]] = group
	ok("none is shared with another group", shared.is_empty(), shared)
	var off := []
	for id in all:
		var words := about(id)
		var tip: String = str(Tips.NEXT.get(id, "")).to_lower()
		if words == "" or not Array(words.split("|")).any(func(w): return w in tip): off.append([id, tip, words])
	ok("each is about its own fault", off.is_empty(), off)
	var long: Array = Tips.NEXT.values().filter(func(t): return CardPanel.wide_of(t, CardPanel.LINE_MIN) >= WIDE)
	ok("each fits on one line", long.is_empty(), long)
	# As the learner sees them: a fault at a tricky place, whose own advice is about something else.
	main.level = {"id": "rio-10"}
	var wrong := []
	for id in all:
		var f := {"id": "f1", "heading": id.get_slice("/", 0), "kind": id.get_slice("/", 1), "severity": "serious", "show": all[id].show, "say": all[id].say, "name": "x", "why": "", "t": 5.0, "retry_s": 1.0, "fix": ["ADVICE FOR THE PLACE"], "spot": "Vine Island", "place": "", "estimate": false, "sure": true}
		main.report = {"route": "rio-10", "faults": [f], "worst_first": ["f1"], "driving": 0, "serious": 1, "dangerous": 0, "passed": false, "verdict": "fail", "drove": "Manual car, with help", "car_note": "", "seconds": 9.0}
		main.menus.fault(f)
		var page := texts()
		main.test_over.over = f; main.test_over.show_page()
		var over := texts()
		main.test_over.over = {}; main.menus.report()
		var result := texts()
		var show: String = all[id].show
		if page[0] != show or not Tips.NEXT.get(id, "?") in page or not Tips.NEXT.get(id, "?") in over or not show in over or not ("Work on: " + show.left(1).to_lower() + show.substr(1)) in result: wrong.append(id)
		if str([page, over, result]).contains("ADVICE FOR THE PLACE"): wrong.append(id + " place")
	ok("the fault page, Test over and the result all say its own words", wrong.is_empty(), wrong)
	# The longest thing the examiner says about a fault, and every doubt, stay on one line.
	for show in ["Rolled back 90 cm towards the car behind", "Rolled back 150 cm. The car behind had to react"]:
		var line: String = Rewards.lines({"serious": 1, "verdict": "fail"}, {"show": show})[1]
		ok("one line: " + line, CardPanel.wide_of(line, CardPanel.LINE_MIN) < WIDE)
	var doubts := RegEx.create_from_string("doubt = \"([^\"]+)\"").search_all(FileAccess.get_file_as_string("res://coach/detectors.gd"))
	ok("the doubts are found", not doubts.is_empty())
	for m in doubts: ok("one small line: " + m.get_string(1), CardPanel.wide_of(m.get_string(1), 0.027) < 0.62)
	print("BAD ", bad)
	quit(1 if bad else 0)
