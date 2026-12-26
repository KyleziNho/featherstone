extends SceneTree
## Lists the lines the game can say, for make-voice.ps1: user://voice/lines.txt, one a line, directions first.
## Taken from the game's own scripts and routes, so a changed line is a changed list. Lines with a number or name put in while
## playing are not here: Voice notes them in heard.txt the first time, and they are added.
##   godot --headless --xr-mode off -s res://ui/voice_lines.gd
const SPEAKERS := ["coach/script.gd", "coach/ledger.gd", "player/main.gd", "player/learn_coach.gd", "player/parking_coach.gd", "player/first_minute.gd", "player/controller_watch.gd",
	"player/manual_car.gd", "player/manual_gearbox.gd", "gearbox/gearbox.gd", "gearbox/gear_lessons.gd"]
const OUT := "user://voice/lines.txt"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://voice")
	# Nothing changed since the last time: done.
	var stamp := ""
	for f in _sources() + ["user://voice/heard.txt"]: stamp += "%s %d %d\n" % [f, FileAccess.get_modified_time(f), FileAccess.get_size(f) if FileAccess.file_exists(f) else 0]
	stamp = stamp.md5_text()
	if FileAccess.file_exists(OUT) and FileAccess.get_file_as_string(OUT + ".stamp") == stamp: print("LINES unchanged"); quit(); return
	var all := collect()
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string("\n".join(all) + "\n")
	f.close()
	FileAccess.open(OUT + ".stamp", FileAccess.WRITE).store_string(stamp)
	print("LINES ", all.size())
	quit()


static func _routes() -> Array: return Array(DirAccess.get_files_at("res://data")).filter(func(q): return q.begins_with("rio-") and q.ends_with(".json")).map(func(q): return "res://data/" + q)
static func _sources() -> Array: return SPEAKERS.map(func(q): return "res://" + q) + _routes() + ["res://data/hotspots.json", "res://ui/voice_lines.gd"]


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
	var spots: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/hotspots.json")) if FileAccess.file_exists("res://data/hotspots.json") else null
	if spots is Dictionary: for h in spots.get("spots", []): got[str(h.get("say", ""))] = true
	for q in FileAccess.get_file_as_string("user://voice/heard.txt").split("\n", false) if FileAccess.file_exists("user://voice/heard.txt") else []: got[q] = true
	# Every sentence written in the scripts that speak. A few are only shown, never said: that costs a little disk, no more.
	var find := RegEx.create_from_string("\"((?:[^\"\\\\\\n]|\\\\.)*)\"")
	for path in SPEAKERS:
		for row in FileAccess.get_file_as_string("res://" + path).split("\n"):
			if row.strip_edges().begins_with("#"): continue
			for m in find.search_all(row):
				var t := m.get_string(1).c_unescape()
				if t.length() < 4 or t.length() > 160 or not t.contains(" ") and not t.ends_with("!") or t[0] == t[0].to_lower() or t.contains("\n") or t.contains("%") or t.contains("//"): continue
				got[t] = true
	got.erase("")
	return got.keys()