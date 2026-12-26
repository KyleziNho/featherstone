extends SceneTree
## What drawing costs, place by place along rio-10, at the headset's number of pixels, with one thing changed at a time.
## Needs a window, so NEVER while the learner's game is running. The picture is one square view with as many pixels as
## both eyes together: the same pixel work as the headset, a little less work for the triangles.
##   godot --xr-mode off --resolution 640x360 -s res://player/test/draw_cost.gd -- --manual --mute --nosave --flat [--at=0,300,...] [--only=base,no_shadow,...] [--pic=<folder>]
const EYES := Vector2i(4458, 4547)          ## 2 x 3152 x 3216
var a := {}
var main
var view: SubViewport
var cam: Camera3D
var sun: DirectionalLight3D
var sums := {}


func _initialize() -> void:
	for q in OS.get_cmdline_user_args():
		var kv := q.trim_prefix("--").split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_go()


func _variants() -> Dictionary:
	var world: Node3D = main.world
	return {
		"base": [func(): pass, func(): pass],
		"no mirrors": [func(): main.mirrors.set_process(false), func(): main.mirrors.set_process(true)],
		"huge mirrors": [func(): for id in main.mirrors._views: main.mirrors._views[id].size *= 6, func(): for id in main.mirrors._views: main.mirrors._views[id].size /= 6],
		"old mirrors": [func(): _glass(false), func(): _glass(true)],
		"shadow 4 splits": [func(): _splits(4), func(): _splits(2)],
		"no shadow": [func(): sun.shadow_enabled = false, func(): sun.shadow_enabled = true],
		"msaa 2x": [func(): view.msaa_3d = Viewport.MSAA_2X, func(): view.msaa_3d = Viewport.MSAA_4X],
		"pixels 85%": [func(): view.size = Vector2i(Vector2(EYES) * 0.85), func(): view.size = EYES],
		"no car inside": [func(): cam.cull_mask &= ~(1 << 18), func(): cam.cull_mask |= 1 << 18],
		"no traffic": [func(): world.traffic.visible = false, func(): world.traffic.visible = true],
		"three riders": [func(): _riders(true), func(): _riders(false)],
		"no world": [func(): _world(false), func(): _world(true)],
	}


## Two cyclists and a motorbike 8, 14 and 22 m ahead, on the kerb side.
var _bikes := []
func _riders(on: bool) -> void:
	if on and _bikes.is_empty() and "bikes" in main.world.traffic:
		for k in ["cyclist_hivis", "cyclist", "motorbike"]: _bikes.append(main.world.traffic._make_kind(k, 1).node)
	for i in _bikes.size():
		_bikes[i].visible = on
		_bikes[i].global_transform = main.car.global_transform * Transform3D(Basis(), Vector3(-1.2, 0, [-8.0, -14.0, -22.0][i] - 2.0))


## The small mirror pictures from before Get comfortable, against the sharper ones of now.
var _sizes := {}
func _glass(sharp: bool) -> void:
	for id in main.mirrors._views:
		var v: SubViewport = main.mirrors._views[id]
		if not _sizes.has(id): _sizes[id] = [v.size, v.msaa_3d]
		var wide: int = 448 if id == "rear" else 320
		v.size = _sizes[id][0] if sharp else Vector2i(wide, roundi(wide * float(_sizes[id][0].y) / _sizes[id][0].x))
		v.msaa_3d = _sizes[id][1] if sharp else Viewport.MSAA_2X


## Four is what art.gd asks for, two is what main.gd makes of it.
func _splits(n: int) -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if n == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.05 if n == 4 else 0.14


var _was := {}
func _world(on: bool) -> void:
	for n in main.world.get_children():
		if not n is Node3D or n == main.world.traffic or n == sun.get_parent(): continue
		if not on: _was[n] = n.visible
		n.visible = _was.get(n, true) if on else false


func _measure(frames := 36) -> Array:
	for i in 8: await process_frame
	var gpu := []; var cpu := []; var whole := []; var mirror := []
	for i in frames:
		var t0 := Time.get_ticks_usec()
		await process_frame
		whole.append((Time.get_ticks_usec() - t0) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(view.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu())
		var m := 0.0
		for id in main.mirrors._views: m += RenderingServer.viewport_get_measured_render_time_gpu(main.mirrors._views[id].get_viewport_rid()) / 3.0
		mirror.append(m if main.mirrors.is_processing() else 0.0)
	var out := []
	for x in [gpu, mirror, cpu, whole]:
		x.sort()
		out.append(x[x.size() / 2])
	out.append(RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	out.append(RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	out.append(RenderingServer.viewport_get_render_info(view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 1000)
	return out


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await create_timer(1.0).timeout
	main.start_level("rio-10", {"from_s": 60.0, "seed": 3})
	while main._starting or main.state != 1: await process_frame
	if a.has("density") and main.world.traffic.has_method("set_density"): main.world.traffic.set_density(a.density)
	sun = main.world.find_children("Sun", "DirectionalLight3D", true, false)[0]
	view = SubViewport.new()
	view.size = EYES
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.add_child(cam)
	var eye: Camera3D = main.rig.camera
	cam.cull_mask = eye.cull_mask
	cam.near = eye.near; cam.far = eye.far; cam.fov = 100.0
	cam.current = true
	root.disable_3d = true
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	for id in main.mirrors._views: RenderingServer.viewport_set_measure_render_time(main.mirrors._views[id].get_viewport_rid(), true)
	process_frame.connect(func(): cam.global_transform = eye.global_transform)
	var only: Array = Array(a.only.replace("_", " ").split(",")) if a.has("only") else []
	var all := _variants()
	print("COST place  what              eyes gpu  mirror gpu  draw cpu   frame   draws  shadow draws  k-triangles")
	for place in str(a.get("at", "20,300,900,1700,2400,3000")).split(","):
		main.car.set_robot({"brake": 1.0})
		main.car.reset_to(main._pose_at(float(place)))
		main.world.traffic.clear_all()
		main.world.traffic._tick = 0
		await create_timer(1.6).timeout
		print("VEHICLES ", main.world.traffic.cars.size(), "  in view ", main.world.traffic.cars.filter(func(c): return eye.is_position_in_frustum(c.node.global_position)).size())
		# Forwards, then backwards, so that whatever comes first after the jump has no disadvantage.
		await _measure()
		var order: Array = all.keys().filter(func(x): return only.is_empty() or x in only)
		var back := order.duplicate()
		back.reverse()
		for k in order + back:
			all[k][0].call()
			var m: Array = await _measure()
			if a.has("pic") and k in ["base", "three riders"]: view.get_texture().get_image().save_jpg("%s/draw-%s-%s.jpg" % [a.pic, place, k.replace(" ", "-")], 0.9)
			all[k][1].call()
			print("COST %5s  %-16s %8.2f %10.2f %10.2f %9.2f %7d %10d %10d" % [place, k, m[0], m[1], m[2], m[3], m[4], m[5], m[6]])
			if not sums.has(k): sums[k] = []
			sums[k].append(m)
	for k in sums:
		var n: int = sums[k].size()
		var tot := [0.0, 0.0, 0.0, 0.0]
		for m in sums[k]: for i in 4: tot[i] += m[i] / n
		print("COST  mean  %-16s %8.2f %10.2f %10.2f %9.2f" % [k, tot[0], tot[1], tot[2], tot[3]])
	quit()
