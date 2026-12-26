extends SceneTree
## Follows the route and checks what is under the wheels: always tarmac, never a step.  GODOT --path game --headless -s tools/check_ground.gd -- rio-10
func _init() -> void: _go.call_deferred()
func _go() -> void:
	for n in OS.get_cmdline_user_args():
		var w: Node3D = load("res://world/world.gd").new()
		root.add_child(w)
		w.load_scene(n)
		for i in 3: await physics_frame
		var l: DriveLine = w.route_line
		var bad := []
		var steps := []
		var off := []
		var climb := 0.0
		var q := PhysicsRayQueryParameters3D.new()
		var space := w.get_world_3d().direct_space_state
		for side in [-0.75, 0.0, 0.75]:
			var last := 1e9
			var s := 1.0
			while s < l.L - 1.0:
				var p := l.at(s)
				var d := l.dir(s)
				var c := DriveWorld.to3(p.x + cos(d) * side, p.y - sin(d) * side, p.z)
				q.from = c + Vector3.UP * 1.2; q.to = c + Vector3.DOWN * 4.0; q.collision_mask = 1
				var hit := space.intersect_ray(q)
				if hit.is_empty(): bad.append([int(s), side, "nothing"])
				else:
					var k: Node = hit.collider.shape_owner_get_owner(hit.collider.shape_find_owner(hit.shape))
					if not str(k.name).begins_with("c_road"): bad.append([int(s), side, str(k.name)])
					if absf(hit.position.y - last) > 0.09 and last < 1e8: steps.append([int(s), side, snappedf(hit.position.y - last, 0.01)])
					if absf(hit.position.y - p.z) > 0.12: off.append([int(s), side, snappedf(hit.position.y - p.z, 0.01)])
					last = hit.position.y
				if side == 0.0: climb = maxf(climb, absf(l.at(minf(l.L, s + 5.0)).z - l.at(maxf(0, s - 5.0)).z) / 10.0)
				s += 0.5
		print("%s: %.0f m. Not tarmac: %d %s | steps over 9 cm: %d %s | road and line differ: %d %s | steepest %.0f %%" % [n, l.L, bad.size(), str(bad.slice(0, 8)), steps.size(), str(steps.slice(0, 8)), off.size(), str(off.slice(0, 8)), climb * 100.0])
		w.free()
	quit()
