extends SceneTree
## Lists the lines the game can say, for make-voice.ps1: user://voice/lines.txt, one a line, directions first.
## Taken from the game's own scripts and routes, so a changed line is a changed list. Lines with a distance or a speed put in
## while playing are not here: Voice notes them in heard.txt the first time, and they are added.
##   godot --headless --xr-mode off -s res://ui/voice_lines.gd
## Scripts that speak are found by themselves. These only hold the words for one that does.
const WORDS := ["ledger.gd", "meeting_rules.gd", "manual_car.gd", "parking_geo.gd"]
const OUT := "user://voice/lines.txt"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://voice")
	var all := collect()
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("\n".join(all) + "\n")
	f.close()
	print("LINES ", all.size())
	quit()


static func _routes() -> Array: return Array(DirAccess.get_files_at("res://data")).filter(func(q): return q.begins_with("rio-") and q.ends_with(".json")).map(func(q): return "res://data/" + q)


static func _speakers() -> Array:
	var says := RegEx.create_from_string("\\b(say|say_caption|line|speak|tell)(\\.emit)?\\(")
	var out := []
	for d in ["coach", "gearbox", "player", "setup"]:
		for q in DirAccess.get_files_at("res://" + d):
			if q.ends_with(".gd") and (q in WORDS or says.search(FileAccess.get_file_as_string("res://%s/%s" % [d, q]))): out.append("%s/%s" % [d, q])
	return out


## The place tips, where coach/hotspots.gd looks for them.
static func _spots() -> String:
	if FileAccess.file_exists("res://data/hotspots.json"): return "res://data/hotspots.json"
	return ProjectSettings.globalize_path("res://").path_join("../data/hotspots.json")


static func collect() -> Array:
	var got := {}
	var script: RefCounted = load("res://coach/script.gd").new()
	for path in _routes():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not d is Dictionary: continue
		for e in d.get("route", {}).get("events", []):
			if e.kind in script.MINOR: continue
			for lit in [false, true]:                 # the coach adds which junctions have lights
				var q: Dictionary = e.duplicate()
				if lit: q.control = "signals"
				for m in ["examiner", "satnav"]:
					script.mode = m
					var t: String = script.words(q)
					if t == "": continue
					got[t] = true
					if m == "satnav": got["In 200 yards, " + t[0].to_lower() + t.substr(1)] = true
	for k in script.SHOW:
		got["When it's safe, show me how you'd " + script.SHOW[k] + "."] = true
		got["Once more, please. Show me how you'd " + script.SHOW[k] + "."] = true
	var spots: Variant = JSON.parse_string(FileAccess.get_file_as_string(_spots())) if FileAccess.file_exists(_spots()) else null
	if spots is Dictionary: for h in spots.get("spots", []): got[str(h.get("say", ""))] = true
	if FileAccess.file_exists("user://voice/heard.txt"):
		for q in FileAccess.get_file_as_string("user://voice/heard.txt").split("\n", false): got[q] = true
	# Every sentence written in the scripts that speak. A few are only shown, never said: that costs a little disk, no more.
	var find := RegEx.create_from_string("\"((?:[^\"\\\\\\n]|\\\\.)*)\"")
	for path in _speakers():
		for row in FileAccess.get_file_as_string("res://" + path).split("\n"):
			if row.strip_edges().begins_with("#"): continue
			var last := ""
			var said := []
			for m in find.search_all(row):
				var t := m.get_string(1).c_unescape()
				var after_do := last == "do"
				last = t
				if t.length() < 4 or t.length() > 160 or not t.contains(" ") and not t.ends_with("!") or t[0] == t[0].to_lower() or t.contains("\n") or t.contains("%") or t.contains("//"): continue
				got[t] = true
				if t.ends_with("."):                    # what to do and why stand in one row, and are said as one line
					for q in said: got[q + ". " + t] = true
				elif not t.ends_with("?") and not t.ends_with("!"): said.append(t)
				if after_do and path.ends_with("parking_coach.gd"): got["Yes. " + t] = true
	_put_together(got)
	got.erase("")
	return got.keys()


## Lines put together while playing, where there are only a few of them.
static func _put_together(got: Dictionary) -> void:
	for q in ["P", "R", "N", "D"]: got["Slide the lever to %s." % q] = true
	for q in ["reverse", "neutral", "1st", "2nd", "3rd", "4th", "5th"]:
		for w in [q, q.capitalize(), "That was " + q, "Now " + q, "Off the gas, clutch down, " + q]: got[w] = true
	for q in ["3rd", "4th", "5th"]: got["Still in %s at the line. 2nd is usual here" % q] = true
	for v in range(5, 45, 5): for q in ["2nd", "3rd"]: got["%s at about %d" % [q, v]] = true
	for q in ["Yes", "Press PS on both controllers.", "Press PS on the left controller.", "Press PS on the right controller."]: got[q] = true
	for q in ["Circle", "R"]: for w in ["reverse", "forward"]: got["Press %s for %s." % [q, w]] = true
	for w in ["left", "right"]:
		for v in ["forward", "back"]:
			got["Push %s, then %s: R" % [w, v]] = true
			got["Lift, push %s, then %s: R" % [w, v]] = true
	# Parked cars: [on show, next, why] is said as one line (meeting_coach.gd, _show).
	if ResourceLoader.exists("res://player/meeting_coach.gd"):
		var all: Dictionary = load("res://player/meeting_coach.gd").get_script_constant_map()
		var sets := []
		for q in all.values(): sets += q.values() if q is Dictionary else [q]
		for w in sets:
			if w is Array and w.size() == 3 and w.all(func(x): return x is String) and w[2] != "": got[w[0] + (" " if w[0].ends_with("?") else ". ") + w[2]] = true
	# Parking: how to do it is added the first time (parking_coach.gd, _speak_cue, with manual_gearbox.gd, missing).
	for q in ["Click right stick until R", "Press B: reverse", "Push left, then forward: R", "Push left, then back: R", "Push right, then forward: R", "Push right, then back: R",
			"Lift, push left, then forward: R", "Lift, push left, then back: R", "Lift, push right, then forward: R", "Lift, push right, then back: R"]: got["Reverse gear. " + q] = true
	for q in ["Push right stick up: 1st", "Push left, then forward: 1st", "Press full stop: 1st"]: got["First gear. " + q] = true
	for q in ["Press Circle: handbrake off", "Press J: handbrake off"]: got["Handbrake off. " + q] = true
	for w in ["left", "right"]: got["Press " + w] = true
	for q in ["up", "down"]: for w in ["left", "right"]: got["Push stalk %s: %s" % [q, w]] = true
	for q in [["A little gas", 1500], ["A bit more gas", 2000]]: got["%s. Hold it at about %d on the rev dial." % q] = true
	for q in ["Stop", "Parked", "Good", "Nearly"]: got[q] = true
	for w in ["left", "right"]: for q in ["Full lock ", "A little "]: got[q + w] = true
	for q in ["Circle", "R"]: for w in ["reverse", "forward"]: got["Press %s: %s" % [q, w]] = true
	for w in ["kerb", "other car"]: got["That was the %s. Never mind, steer away from it and carry on." % w] = true
