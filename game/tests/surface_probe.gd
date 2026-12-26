extends SceneTree
## Slides a stand-in car along the whole route at several places across the lane, and asks the game's own
## code what the wheels stand on. Anything but tarmac inside the lane can become a false "Mounted the pavement".
##   godot --headless --xr-mode off --path game -s res://tests/surface_probe.gd
var w; var me := Node3D.new()

func _initialize() -> void: _go()

func _under(p: Vector3) -> String:
	var r := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN, 1)
	var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(r)
	if hit.is_empty(): return "nothing"
	var o: Object = hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))
	return "%s %.3f" % [o.name, hit.position.y]

func _go() -> void:
	w = load("res://world/world.gd").new()
	root.add_child(w)
	var id := "rio-10"
	for q in OS.get_cmdline_user_args(): if q.begins_with("--route="): id = q.substr(8)
	w.load_scene(id)
	root.add_child(me)
	for i in 4: await physics_frame
	var L: float = w.route_line.L
	for lat in [-0.8, -0.6, -0.3, 0.0, 0.3, 0.6, 0.8]:
		var runs := []
		var over := []
		var s := 3.0
		while s < L - 3.0:
			var p: Vector3 = w.route_line.at(s)
			var d: float = w.route_line.dir(s)
			me.global_transform = DriveWorld.pose(p.x + cos(d) * lat, p.y - sin(d) * lat, p.z, d)
			var f := {}
			w.track._kerbs(me, f)
			if f.wheels_up >= 2:
				if runs.is_empty() or s - runs[-1][1] > 2.5: runs.append([int(s), int(s), f.wheels_up])
				else: runs[-1][1] = int(s); runs[-1][2] = maxi(runs[-1][2], f.wheels_up)
			var road: Dictionary = w.road_at(p.x + cos(d) * lat, p.y - sin(d) * lat, p.z)
			if not road.is_empty() and not road.oneway and not road.ring and not road.service and int(road.lanes) != 1:
				var c := cos(angle_difference(float(road.dir), d))
				if absf(c) > 0.94 and road.over < 0.0:
					var side := Feel.HALF_WIDTH - float(road.off) * float(road.side) * signf(c)
					if side > 0.6:
						if over.is_empty() or s - over[-1][1] > 2.5: over.append([int(s), int(s), snappedf(side, 0.01)])
						else: over[-1][1] = int(s); over[-1][2] = maxf(over[-1][2], snappedf(side, 0.01))
			s += 1.0
		print("LAT %+.1f  two or more wheels off tarmac [from, to, wheels]: %s" % [lat, runs])
		print("LAT %+.1f  over the centre line by more than 0.6 m: %s" % [lat, over])
	for s in [3026.0, 3029.0, 3040.0, 3055.0, 3066.0, 3070.0]:
		var p: Vector3 = w.route_line.at(s)
		var d: float = w.route_line.dir(s)
		var row := []
		for x in [-4.0, -3.0, -2.0, -1.0, 0.0, 1.0, 2.0, 3.0, 4.0, 5.0]: row.append("%+.0f:%s" % [x, _under(DriveWorld.to3(p.x + cos(d) * x, p.y - sin(d) * x, p.z))])
		print("ACROSS s=%d road=%s | %s" % [s, w.road_at(p.x, p.y, p.z).get("name"), ", ".join(row)])
	# Traffic lines that turn right round in the road: a game car on one swings across the learner.
	var seen := {}
	for l in w.traffic.lines:
		var u := 14.0
		while u < l.L - 14.0:
			var turn := 0.0
			for k in 12: turn += angle_difference(l.dir(u - 6.0 + k), l.dir(u - 5.0 + k))
			if absf(turn) > 2.4:
				var c: Vector3 = l.at(u)
				var q: Vector3 = w.route_line.project(c.x, c.y)
				var island: bool = w.road_at(c.x, c.y, c.z).get("ring", false)
				if q.z < 12.0 and not island:
					var key := int(q.x / 25.0)
					if not seen.has(key): seen[key] = [int(q.x), 0, roundi(rad_to_deg(turn)), snappedf(q.z, 0.1)]
					seen[key][1] += 1
				u += 20.0
			u += 1.0
	print("U-TURNS near the route [s, how many lines, degrees in 12 m, m from the lane line]: ", seen.values())
	# The yard: bays, and the lane between them. Reference point as in test_centre.gd.
	var tc: Dictionary = w.data.testCentre
	for q in [["bay beside the lane", 8.2, -62.0, PI / 2], ["bay 8", 8.2, -45.2, PI / 2], ["west bay", -43.0, 25.0, -PI / 2], ["north bay", -30.0, 58.0, 0.0], ["end of route", 0, 0, 0]]:
		var p := Vector3(tc.x + q[1], tc.y + q[2], 0.0)
		var d: float = q[3]
		if q[0] == "end of route": p = w.route_line.at(L - 14.0); d = w.route_line.dir(L - 14.0)
		me.global_transform = DriveWorld.pose(p.x, p.y, p.z, d)
		var f := {}
		w.track._kerbs(me, f)
		print("YARD %s wheels_up=%s kerb_gap=%s under=%s" % [q[0], f.wheels_up, f.get("kerb_gap"), _under(me.global_position)])
	quit()
