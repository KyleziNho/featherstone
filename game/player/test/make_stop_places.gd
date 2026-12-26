extends SceneTree
## Which stopping places on the routes are painted where the marking says they are? Writes player/stop_places.json,
## the only places stop_marks.gd ever points at. Run it again after the Mac exports a route:
## godot --headless --xr-mode off -s res://player/test/make_stop_places.gd      (add -- --check to compare and write nothing)

const FILE := "res://player/stop_places.json"
const FIT := 0.9                  ## metres between the paint and the place in the data

func _initialize() -> void:
	var out := {}
	for f in DirAccess.get_files_at("res://data"):
		if not f.begins_with("rio-") or f.get_extension() != "json": continue
		out[f.get_basename()] = places(f.get_basename())
	if OS.get_cmdline_user_args().has("--check"):
		var same: bool = JSON.stringify(out) == JSON.stringify(JSON.parse_string(FileAccess.get_file_as_string(FILE)))
		print("ok   the kept list is up to date" if same else "FAIL the routes changed: run make_stop_places.gd again")
		quit(0 if same else 1)
		return
	FileAccess.open(FILE, FileAccess.WRITE).store_string(JSON.stringify(out, "\t"))
	quit()


static func places(route: String) -> Array:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % route))
	var bin := DriveWorld.read_bin("res://data/" + route)
	var line := DriveLine.from_points(d.paths[0].P, d.route.v)
	var want := []
	for e in load("res://coach/coach.gd").with_lights(d.route):
		if not e.has("sLine") or StopMarks.kind_of(e) == "": continue
		var s := StopMarks.line_of(e)
		var p := line.at(s)
		want.append({"s": s, "at": Vector2(p.x, p.y), "dir": line.dir(s), "found": [], "bars": [], "kind": StopMarks.kind_of(e), "id": e.id})
	for part in d.mesh.parts:
		if part.mat != "paint": continue
		var mid := Vector2((float(part.cell[0]) + 0.5) * 150.0, (float(part.cell[1]) + 0.5) * 150.0)
		var v := PackedVector3Array()
		var ix := PackedInt32Array()
		for q in want:
			if v.is_empty():
				v = bin.slice(int(part.p), int(part.p) + int(part.nv) * 12).to_vector3_array()
				ix = bin.slice(int(part.i), int(part.i) + int(part.ni) * 4).to_int32_array()
			var o := Vector2(v[0].x, -v[0].z)
			if o.distance_to(q.at) > 450.0: continue
			var f := Vector2(sin(q.dir), cos(q.dir))
			for t in range(0, ix.size(), 3):
				var a: Vector3 = v[ix[t]]
				if absf(a.x - q.at.x) > 14.0 or absf(-a.z - q.at.y) > 14.0: continue
				var al := []; var la := []
				for k in 3:
					var w := Vector2(v[ix[t + k]].x, -v[ix[t + k]].z) - (q.at as Vector2)
					al.append(w.dot(f)); la.append(w.x * f.y - w.y * f.x)
				if al.max() - al.min() > 0.75: continue                       # along the road, not across it
				var wide: float = la.max() - la.min()
				if wide > 1.6 and la.min() < 0.3 and la.max() > -0.3: q.bars.append((al.max() + al.min()) * 0.5)
				# A stop bar, or the small pieces of a dashed line (which often curves with the bigger road).
				if wide > 1.6 and al.max() - al.min() < 0.55:
					for k in 3: if absf(al[k]) < 2.4: q.found.append(Vector2(clampf(la[k], -1.5, 1.5), al[k]))
				elif wide < 0.75:
					for k in 3: if absf(la[k]) < 1.5 and absf(al[k]) < 2.4: q.found.append(Vector2(la[k], al[k]))
	var out := []
	for q in want:
		var fit := _line(q.found)
		var before: Array = q.bars.filter(func(a): return a < -1.5 and a > -9.0)      # another line first: which one is meant is not certain
		var ok: bool = not fit.is_empty() and fit.off < 0.55 and absf(fit.a) < FIT and absf(fit.b) < 1.0 and before.is_empty()
		print("%-7s %-18s %-5s %s%s%s" % [route, q.id, q.kind, "no paint" if fit.is_empty() else "paint at %.2f, slant %.2f, spread %.2f" % [fit.a, fit.b, fit.off], "" if before.is_empty() else "  another at %.1f" % before[0], "" if ok else "   NOT USED"])
		if ok: out.append([snappedf(q.s, 0.01), snappedf(fit.a - fit.off, 0.01), snappedf(fit.b, 0.001)])
	return out


## The straight line through the paint across our lane: {a (metres past the place, in the middle of the lane), b (slant), off (how far the paint spreads from it)}
static func _line(P: Array) -> Dictionary:
	if P.size() < 4: return {}
	var n := float(P.size())
	var m := Vector2.ZERO
	for p in P: m += p / n
	var xx := 0.0
	var xy := 0.0
	var left := 0.0
	var right := 0.0
	for p in P:
		xx += (p.x - m.x) ** 2
		xy += (p.x - m.x) * (p.y - m.y)
		left = minf(left, p.x)
		right = maxf(right, p.x)
	if xx < 0.01 or left > -0.7 or right < 0.7: return {}          # it must cross the lane, not stand in one half of it
	var b := xy / xx
	var a := m.y - b * m.x
	var off := 0.0
	for p in P: off = maxf(off, absf(p.y - a - b * p.x))
	return {"a": a, "b": b, "off": off}