extends SceneTree
## Nothing of our own mirror housing may hide the glass or show in its picture. Works without a screen:
## the car's own shell is tested triangle by triangle, from many head places and from each eye.
## godot --headless --xr-mode off -s res://player/test/mirror_black.gd -- --flat --mute --nosave
var main: Node
var bad := 0
func ok(n: String, c: bool, x = "") -> void:
	print(("ok   " if c else "FAIL ") + n + "  " + str(x))
	if not c: bad += 1
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func go() -> void:
	await create_timer(1.0).timeout
	for manual in [false, true]:
		main.manual.set_on(manual)
		await create_timer(0.2).timeout
		print("--- ", "manual" if manual else "automatic")
		await one_car()
	print("BAD ", bad)
	quit(1 if bad else 0)

var parts := []                  ## [triangles, to its own space] of everything that is not glass
func meets(a: Vector3, b: Vector3, seen := 0xFFFFF) -> bool: return parts.any(func(q): return q[2] & seen and not q[0].intersect_segment(q[1] * a, q[1] * b).is_empty())

func one_car() -> void:
	main.set_process(false); main.rig.set_process(false); main.mirrors.set_process(false)
	var m: Mirrors = main.mirrors
	parts = []
	var faces := 0
	for s: MeshInstance3D in main.cockpit.art.find_children("*", "MeshInstance3D", true, false):
		if not s.is_visible_in_tree() or s.mesh == null or str(s.name).begins_with("Mirror") or str(s.name) in ["Glass", "Decals"]: continue
		var tri := s.mesh.generate_triangle_mesh()
		if tri == null: continue
		faces += tri.get_faces().size()
		parts.append([tri, s.global_transform.affine_inverse(), s.layers])
	ok("the car can be tested", faces > 3000, [parts.size(), faces])
	var heads: Array[Vector3] = [Vector3.ZERO]
	for a in 3: for s in [-0.15, 0.15]: heads.append(Vector3.ZERO + Vector3(s if a == 0 else 0.0, s if a == 1 else 0.0, s if a == 2 else 0.0))
	for x in [-0.12, 0.12]: for y in [-0.2, 0.2]: for z in [-0.3, 0.08]: heads.append(Vector3(x, y, z))      # the seat's own limits
	for dip in [false, true]:
		m.dip(dip)
		for id in ["left", "right", "rear"]:
			var g: Transform3D = m.glass[id].global_transform
			var half: Vector2 = main.cockpit.art.mirror_size(Mirrors.ART_NAMES[id]) * 0.5
			var hidden := 0; var dark := 0; var n := 0
			for h in heads:
				var head: Vector3 = main.car.body.global_transform * (main.rig.eye() + h)
				main.rig.camera.global_position = head
				m.aim(id)
				var cam: Camera3D = m.camera_of(id)
				var ch := Vector2(cam.size * m.aspect_of(id), cam.size) * 0.5
				for i in 15: for j in 11:
					var u := Vector2(i / 7.0 - 1.0, j / 5.0 - 1.0) * 0.97
					if pow(absf(u.x), 3.4) + pow(absf(u.y), 3.4) > 0.9: continue       # the rounded corners
					n += 1
					# Straight at the glass, from each eye: nothing of the housing within 3 cm in front of it.
					var at := g * Vector3(u.x * half.x, u.y * half.y, 0.0004)
					for e in [-0.0315, 0.0315]:
						var eye: Vector3 = head + main.car.body.global_basis.x * e
						var way := (eye - at).normalized()
						if meets(at + way * 0.03, at + way * 0.0003) and (eye - at).dot(g.basis.z) > 0.0: hidden += 1
					# In the picture: nothing of the housing in the first 12 cm from the glass (the picture starts 3 cm out).
					var near := Vector3(cam.frustum_offset.x + u.x * ch.x, cam.frustum_offset.y + u.y * ch.y, -cam.near)
					var from := cam.global_transform * near
					var to := from + (cam.global_basis * near).normalized() * 0.09
					if meets(from, to, cam.cull_mask): dark += 1
			var what := "%s mirror, %s" % [id, "tilted down" if dip else "normal"]
			ok(what + ": the glass is not hidden", hidden <= n * 0.002, "%.1f%% of %d" % [100.0 * hidden / (n * 2), n])
			ok(what + ": no housing in the picture", dark <= n * 0.002, "%.1f%%" % [100.0 * dark / n])
	# One sun each: the driver never sees the one that is only for mirrors, and the mirrors see no other.
	var suns := root.find_children("*", "DirectionalLight3D", true, false).filter(func(l): return l.is_visible_in_tree())
	for q in [["the driver", main.rig.camera], ["left mirror", m.camera_of("left")], ["rear mirror", m.camera_of("rear")], ["right mirror", m.camera_of("right")]]:
		var seen: Array = suns.filter(func(l): return l.layers & q[1].cull_mask).map(func(l): return str(l.name))
		ok(q[0] + " sees one sun", seen.size() == 1, seen)
	for id in ["left", "right", "rear"]:
		var gain: Variant = (m.glass[id].get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("gain")
		ok(id + " mirror: brightness is put back", gain != null and gain > 1.0 and m.camera_of(id).environment != null, gain)
		m.aim(id)
		ok(id + " mirror: the picture has the shape of the glass", absf(m.aspect_of(id) / main.cockpit.art.mirror_aspect(Mirrors.ART_NAMES[id]) - 1.0) < 0.02, m.aspect_of(id))
	# It must still tilt: the middle of the picture meets the road nearer.
	var near_at := {}
	main.rig.camera.global_position = main.car.body.global_transform * main.rig.eye()
	for dip in [false, true]:
		m.dip(dip); m.aim("left")
		var cam: Camera3D = m.camera_of("left")
		var low := (cam.global_basis * Vector3(cam.frustum_offset.x, cam.frustum_offset.y - cam.size * 0.4, -cam.near)).normalized()
		near_at[dip] = cam.global_position.y / maxf(-low.y, 0.001)
	ok("tilted down it shows the road much nearer", near_at[true] < near_at[false] * 0.65, near_at)
	ok("sharp pictures, but no bigger than needed", m._views.left.size.x == 384 and m._views.right.size.x == 384 and m._views.rear.size.x == 640, m._views.values().map(func(v): return v.size))
	var was := m.redraws
	m.set_process(true)
	for k in 10: await process_frame
	ok("one redraw a frame at most", m.redraws - was <= 11, m.redraws - was)
	main.set_process(true); main.rig.set_process(true)
