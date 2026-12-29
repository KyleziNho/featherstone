extends SceneTree
## Lists the lines the game can say, for make-voice.ps1: user://voice/lines.txt, one a line, directions first.
## Taken from the game's own scripts and routes, so a changed line is a changed list. Lines with a distance or a speed put in
## while playing are not here: Voice notes them in heard.txt the first time, and they are added.
##   godot --headless --xr-mode off -s res://ui/voice_lines.gd
const SPEAKERS := ["coach/script.gd", "coach/ledger.gd", "coach/coach.gd", "player/main.gd", "player/parking_coach.gd", "player/parking_geo.gd", "player/first_minute.gd", "player/touch_areas.gd", "player/guide.gd", "player/guide_plan.gd", "player/ring_practice.gd", "player/meeting_coach.gd", "player/spare_brake.gd", "player/controller_watch.gd",
	"player/manual_car.gd", "player/manual_gearbox.gd", "gearbox/gearbox.gd", "gearbox/gear_lessons.gd"]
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
	for path in SPEAKERS:
		for row in FileAccess.get_file_as_string("res://" + path).split("\n"):
			if row.strip_edges().begins_with("#"): continue
			var last := ""
			for m in find.search_all(row):
				var t := m.get_string(1).c_unescape()
				var after_do := last == "do"
				last = t
				if t.length() < 4 or t.length() > 160 or not t.contains(" ") and not t.ends_with("!") or t[0] == t[0].to_lower() or t.contains("\n") or t.contains("%") or t.contains("//"): continue
				got[t] = true
				if after_do and path.ends_with("parking_coach.gd"): got["Yes. " + t] = true
	_put_together(got)
	# A line is also played sentence by sentence (Voice.sentences), so each sentence once is enough.
	for t in got.keys(): for q in Voice.sentences(t): got[q] = true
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
	for q in ["Stop", "Straight back", "Straight ahead", "Drive on when you are ready."]: got[q] = true
	for w in ["left", "right"]:
		for t in ["A little %s", "Full lock %s", "Press %s", "See %s mirror", "Push stalk down: %s", "Push stalk up: %s"]: got[t % w] = true
		for v in ["forward", "back"]:
			got["%s, then %s" % [w.capitalize(), v]] = true
			got["Push %s, then %s: R" % [w, v]] = true
			got["Lift, push %s, then %s: R" % [w, v]] = true
