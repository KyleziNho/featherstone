extends RefCounted
## Known tricky places on this route. Practice only: the real examiner gives no tips.
## Reads data/hotspots.json. A spot the sources disagree on, or only the learner reported, is never used.

var spots: Array = []            ## [{s, at, say, do, fault, id, name}]
var _said := {}
const FAMILY := ["junction", "position", "signals", "judge", "mirrors_direction"]


static func usable(h: Dictionary) -> bool:
	return str(h.get("confidence", "learner-only")) != "learner-only" and (h.get("conflicts", []).is_empty() or h.get("resolved", false)) and str(h.get("say", "")) != ""


func setup(world: Node, route: Dictionary) -> void:
	spots = []
	_said = {}
	var path := "res://data/hotspots.json"
	if not FileAccess.file_exists(path): path = ProjectSettings.globalize_path("res://").path_join("../data/hotspots.json")
	if not FileAccess.file_exists(path) or world == null or world.get("route_line") == null: return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary: return
	var line: DriveLine = world.route_line
	var c: Array = world.data.center
	for h in d.get("spots", []):
		if not usable(h) or not str(route.get("id", "")) in h.get("routes", []): continue
		var x := (float(h.lon) - float(c[1])) * 111320.0 * cos(deg_to_rad(float(c[0])))
		var y := (float(h.lat) - float(c[0])) * 111132.0
		var best := 45.0
		var at := -1.0
		for i in range(0, line.n, 3):
			var far := Vector2(line.x[i] - x, line.y[i] - y).length()
			if far < best and absf(angle_difference(line.dir(line.S[i]), deg_to_rad(float(h.heading)))) < deg_to_rad(40.0):
				best = far
				at = line.S[i]
		if at > 0.0: spots.append({"s": at, "at": float(h.sayAt), "say": h.say, "do": h.do, "fault": h.fault, "id": h.id, "name": h.name})
	spots.sort_custom(func(a, b): return a.s < b.s)


## The tip to speak now, once per drive, or "".
func tip(s: float) -> String:
	for h in spots:
		if _said.has(h.id) or s < h.s - h.at or s > h.s - minf(25.0, h.at * 0.5): continue
		_said[h.id] = true
		return h.say
	return ""


## What to do next time at this place, if the fault is the sort that happens there.
func fix(f: Dictionary) -> Dictionary:
	for h in spots:
		if float(f.get("s", -999.0)) < h.s - h.at or float(f.s) > h.s + 80.0: continue
		if f.heading == h.fault or (FAMILY.any(func(k): return str(f.heading).begins_with(k)) and FAMILY.any(func(k): return str(h.fault).begins_with(k))): return h
	return {}
