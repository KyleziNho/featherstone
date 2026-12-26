extends SceneTree
## A simple robot learner drives each parking step through the real car, with imperfect timing.
var main; var D := "user://test-park-"
var pics := OS.get_cmdline_user_args().has("--pics"); var seen := {}
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()
func snap(n) -> void:
	if not pics: return
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(D + n + ".png")
func go() -> void:
	await create_timer(1.0).timeout
	if not ("rig" in main): print("MAIN BROKEN"); quit(1); return
	for id in ParkingGeo.IDS:
		for mode in (["show"] if pics else ["show", "quiz"]):
			main.start_level("park-" + id, {"mode": mode})
			while main._starting or main.state != 1: await process_frame
			var c = main.coach; var t := 0.0; var last := -1; var line := ""; var vis := {}
			while c.phase != "done" and t < 150.0:
				await physics_frame
				t += 1.0 / 90
				if c.phase == "ask": await create_timer(0.2).timeout; main._chosen("answer:%d" % (ParkingCoach.wheel_of(c.geo.segs[c.k]) + 1)); continue
				if c.phase == "leave": main.car.set_robot(leave_robot(c, main.car)); vis["left"] = true
				if c.phase != "move": continue
				var seg: Vector2 = c.geo.segs[c.k]
				if c.k != last:
					last = c.k
					var q := ParkingGeo.pose_of(main.car.global_transform); var o: Vector3 = c.geo.poses[c.k]
					if mode == "quiz": print("     step %d starts %.2f m and %.1f deg off" % [c.k + 1, Vector2(q.x - o.x, q.y - o.y).length(), rad_to_deg(angle_difference(o.z, q.z))])
					main.car.set_robot({"brake": 0.5, "steer": -signf(seg.y) * minf(1.0, absf(seg.y) * ParkingGeo.radius()), "reverse": seg.x < 0})
					await create_timer(1.2).timeout
					if pics: main.args.view = ParkingCoach.STEPS[id].mirror; await snap("%s-%d-a" % [id, c.k]); main.args.erase("view")
				var m: Array = c.measure()
				if mode == "show":
					var key = "%d" % c.k
					if not vis.has(key): vis[key] = [0, 0, false]
					vis[key][1] += 1; vis[key][0] += int(c.aim.get("seen", false)); vis[key][2] = c.aim.get("seen", false)
				var goal: float = clampf((m[0] - 0.05) * 1.2, 0.0, 1.0)
				var ctl := {"steer": -signf(seg.y) * minf(1.0, absf(seg.y) * ParkingGeo.radius()), "reverse": seg.x < 0}
				if main.car.gearbox: ctl.merge({"gear": -1 if seg.x < 0 else 1, "handbrake": false})
				if (mode == "show" and c._told_stop) or goal <= 0.0: ctl.brake = 0.5
				elif absf(main.car.speed) > goal: ctl.brake = 0.12
				else: ctl.throttle = 0.12
				main.car.set_robot(ctl)
				if pics and c._told_stop and c._still > 0.1 and not seen.has([id, c.k]):
					seen[[id, c.k]] = 1; main.args.view = ParkingCoach.STEPS[id].mirror; await snap("%s-%d-b" % [id, c.k]); main.args.erase("view")
			var e: Vector3 = ParkingGeo.pose_of(main.car.global_transform)
			var w: Vector3 = c.geo.poses[-1]
			var vv: Array = c.verdict()
			print(ParkingCoach.STEPS.has(id), " %-14s %-5s %s  redo %d touch %d  end off %.2f m %.1f deg  right %d stops %d  [%s]  verdict %s" % [id, mode, "DONE" if c.phase == "done" else "STUCK at %d %s" % [c.k, c.measure()], c.redo, c.touches, Vector2(e.x - w.x, e.y - w.y).length(), rad_to_deg(angle_difference(e.z, w.z)), c.right, c.stops, "%.0fs" % t, vv])
			print("     moved off again: ", vis.has("left"), "  ", c._parked); vis.erase("left")
			for k in vis: print("     step %d  arrow in mirror %3d%% of the time, at the stop: %s" % [int(k) + 1, 100 * vis[k][0] / vis[k][1], vis[k][2]])
			main.car.set_robot(null)
			await create_timer(0.3).timeout
	quit()

## A robot that moves off from the right: looks, then drives calmly back to the left.
static func leave_robot(c: ParkingCoach, car: PlayerCar) -> Dictionary:
	c.looked["shoulder_l"] = true
	var p := ParkingGeo.pose_of(car.global_transform)
	var want := PI + clampf((p.y - 1.8) * 0.12, -0.3, 0.35)
	var ctl := {"steer": -clampf(angle_difference(p.z, want) * 2.0, -1.0, 1.0), "reverse": false}
	if car.gearbox: ctl.merge({"gear": 1, "handbrake": false})
	ctl["throttle" if car.speed < 3.0 else "brake"] = 0.12
	return ctl
