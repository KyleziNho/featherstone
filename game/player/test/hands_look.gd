extends SceneTree
## Pictures of the gloves in every pose, alone and on the real cockpit. No headset is used.
##   Godot --xr-mode off --path game --resolution 320x180 -s res://player/test/hands_look.gd -- <folder> [poses,wheel,lever,point,ghost,cost,size]
## <folder> must already exist.

const TILE := Vector2i(480, 400)
var out := ""
var view: SubViewport
var stage: Node3D
var cam: Camera3D
var hands: Array[HandModel] = []
var cockpit: Cockpit
var tube: MeshInstance3D


func _initialize() -> void: _run()


func _run() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	out = a[0]
	var jobs: PackedStringArray = a[1].split(",") if a.size() > 1 else PackedStringArray(["poses", "wheel", "lever", "point", "ghost", "cost", "size"])
	view = SubViewport.new()
	view.size = TILE
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	stage = Node3D.new()
	view.add_child(stage)
	_light()
	cam = Camera3D.new()
	cam.near = 0.02
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.add_child(cam)
	cam.current = true
	for i in 2:
		hands.append(HandModel.new(i))
		stage.add_child(hands[i])
	tube = MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.0155; c.bottom_radius = 0.0155; c.height = 0.2
	tube.mesh = c
	tube.basis = Basis(Vector3.RIGHT, PI / 2)
	tube.material_override = StandardMaterial3D.new()
	tube.material_override.albedo_color = Color(0.1, 0.1, 0.11)
	tube.visible = false
	stage.add_child(tube)
	if "size" in jobs: _size()
	if "poses" in jobs: await _poses()
	cockpit = Cockpit.new()
	stage.add_child(cockpit)
	cockpit.setup()
	for i in 6: await process_frame
	if "wheel" in jobs: await _wheel()
	if "lever" in jobs: await _lever()
	if "point" in jobs: await _point()
	if "ghost" in jobs: await _ghost()
	if "cost" in jobs: await _cost()
	quit()


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	stage.add_child(sun)
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	var w := WorldEnvironment.new()
	w.environment = e
	stage.add_child(w)


func snap() -> Image:
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


## A row for each thing, a column for each camera.
func sheet(id: String, rows: Array) -> void:
	var across: int = rows[0].size()
	var all := Image.create(TILE.x * across, TILE.y * rows.size(), false, Image.FORMAT_RGBA8)
	for r in rows.size():
		for c in across:
			var im: Image = rows[r][c]
			im.convert(Image.FORMAT_RGBA8)
			all.blit_rect(im, Rect2i(Vector2i.ZERO, TILE), Vector2i(c, r) * TILE)
	all.save_png("%s/%s.png" % [out, id])
	print("saved ", id)


func look(from: Vector3, to: Vector3, fov: float, up := Vector3.UP) -> void:
	cam.look_at_from_position(from, to, up)
	cam.fov = fov


func _poses() -> void:
	hands[0].visible = false
	var h := hands[1]
	# Wrist down, fingers up in the picture.
	var kinds := [[HandModel.Pose.RELAXED, 0.0], [HandModel.Pose.RELAXED, 1.0], [HandModel.Pose.POINT, 0.0], [HandModel.Pose.WHEEL, 0.0], [HandModel.Pose.WHEEL, 1.0], [HandModel.Pose.LEVER, 1.0]]
	for part in 2:
		var rows := []
		for k in kinds.slice(part * 3, part * 3 + 3):
			h.pose = k[0]
			h.curl(k[1], 0.0)
			h.snap()
			tube.visible = k[0] == HandModel.Pose.WHEEL
			var row := []
			var mid := Vector3(0.01, 0.02, -0.005)
			for from in [Vector3(1, -.15, -.15), Vector3(-1, -.1, -.2), Vector3(.1, -.1, -1), Vector3(-.45, -1, -.35)]:
				look(mid + from.normalized() * 0.5, mid, 28.0, Vector3.DOWN if absf(from.normalized().y) < 0.8 else Vector3.RIGHT)
				row.append(await snap())
			rows.append(row)
		await sheet("poses%d" % (part + 1), rows)
	tube.visible = false
	hands[0].visible = true


func free_hand(i: int, at: Vector3) -> Transform3D:
	# Holding a controller in front of you: thumb up and tipped forward.
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(35.0)) * Basis(Vector3.UP, deg_to_rad(8.0 if i == 0 else -8.0)), at)


## The hand on the rim at a clock angle in degrees, the way vr_rig.gd puts it there.
func on_rim(i: int, clock: float) -> Transform3D:
	var side := -1.0 if i == 0 else 1.0
	var o := Vector3(sin(deg_to_rad(clock)), cos(deg_to_rad(clock)), 0)
	var z := o.cross(Vector3.BACK) * side
	return cockpit.pivot.global_transform * Transform3D(Basis(Vector3.BACK.cross(z), Vector3.BACK, z), o * 0.178)


func _wheel() -> void:
	var rows := []
	for angles in [[-90, 90], [-60, 60], [-120, 30], [-20, 150]]:
		var row := []
		for i in 2:
			hands[i].pose = HandModel.Pose.WHEEL
			hands[i].curl(0.92, 0.0)
			hands[i].snap()
			hands[i].transform = on_rim(i, angles[i])
		var hub := cockpit.pivot.global_position
		var r := hands[1].global_position
		var l := hands[0].global_position
		look(VRRig.EYE, hub + Vector3(0, .02, 0), 52.0)
		row.append(await snap())
		look(VRRig.EYE + (r - VRRig.EYE) * 0.45, r, 40.0)
		row.append(await snap())
		look(l + Vector3(-.22, .10, .12), l, 45.0)
		row.append(await snap())
		look(r + Vector3(-.12, .10, -.20), r, 45.0)
		row.append(await snap())
		rows.append(row)
	await sheet("wheel", rows)
	view.size = Vector2i(1400, 900)
	for i in 2: hands[i].transform = on_rim(i, -75 if i == 0 else 75)
	look(VRRig.EYE, Vector3(.33, .98, -.5), 70.0)
	(await snap()).save_png(out + "/eye_wheel.png")
	view.size = TILE


func _lever() -> void:
	var rows := []
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		hands[1 - i].transform = on_rim(1 - i, -90 if i == 1 else 90)
		hands[1 - i].pose = HandModel.Pose.WHEEL
		hands[i].pose = HandModel.Pose.LEVER
		for j in 2:
			hands[j].curl(0.92, 0.0)
			hands[j].snap()
		var k := Vector3(-.010, .630, -.225 + .024) + Vector3(0, .012, .012)     # knob in D
		hands[i].transform = Transform3D(Basis(Vector3.UP * side, Vector3.BACK, Vector3(side, 0, 0)), k)
		var row := []
		for from in [VRRig.EYE, k + Vector3(-.3, .08, -.02), k + Vector3(.02, .12, -.32), k + Vector3(.3, .03, .0)]:
			look(from, k, 24.0 if from == VRRig.EYE else 42.0)
			row.append(await snap())
		rows.append(row)
	await sheet("lever", rows)


func _point() -> void:
	var rows := []
	var row := []
	var scr: Vector3 = cockpit.glass.global_transform * (cockpit.glass as MeshInstance3D).mesh.get_aabb().get_center() if cockpit.glass else Vector3(0, .95, -.55)
	for i in 2:
		hands[i].pose = HandModel.Pose.POINT if i == 0 else HandModel.Pose.RELAXED
		hands[i].curl(0.0, 0.0)
		hands[i].snap()
	# Finger straight at the glass, thumb up.
	var way := (scr - Vector3(.18, .92, -.1)).normalized()
	var y := -way
	var z := -(Vector3.UP - y * y.dot(Vector3.UP)).normalized()
	hands[0].transform = Transform3D(Basis(y.cross(z), y, z), Vector3.ZERO)
	hands[0].position = scr - hands[0].tip.global_position
	hands[1].transform = free_hand(1, Vector3(.58, .95, -.22))
	print("fingertip to glass centre ", snappedf(hands[0].tip.global_position.distance_to(scr) * 1000, 0.1), " mm")
	look(VRRig.EYE, scr + Vector3(.05, -.02, 0), 50.0)
	row.append(await snap())
	look(scr + Vector3(-.10, .08, .32), scr + Vector3(.05, -.01, .06), 45.0)
	row.append(await snap())
	look(VRRig.EYE, hands[1].position, 34.0)
	row.append(await snap())
	hands[1].curl(1.0, 0.0)
	row.append(await snap())
	rows.append(row)
	await sheet("point", rows)


func _ghost() -> void:
	var rows := []
	for kind in 2:
		var row := []
		for i in 2:
			hands[i].pose = HandModel.Pose.RELAXED
			hands[i].curl(0.0, 0.0)
			hands[i].faded = kind == 0
			hands[i].highlight = float(kind)
			hands[i].snap()
			hands[i].transform = free_hand(i, Vector3(.22 + i * .28, .95, -.22))
		look(VRRig.EYE, Vector3(.36, .93, -.25), 62.0)
		row.append(await snap())
		look(VRRig.EYE, hands[1].position, 32.0)
		row.append(await snap())
		look(VRRig.EYE, hands[0].position, 32.0)
		row.append(await snap())
		look(hands[1].position + Vector3(-.3, .02, .1), hands[1].position, 38.0)
		row.append(await snap())
		rows.append(row)
	for i in 2:
		hands[i].faded = false
		hands[i].highlight = 0.0
		hands[i].snap()
	await sheet("ghost", rows)


## The skin where the bones really put it, in the space of the hand.
func skinned(h: HandModel) -> PackedVector3Array:
	var a := h.mesh.mesh.surface_get_arrays(0)
	var s: Skeleton3D = h.mesh.get_parent()
	var move: Array[Transform3D] = []
	for b in s.get_bone_count(): move.append(s.get_bone_global_pose(b) * s.get_bone_global_rest(b).affine_inverse())
	var l := PackedVector3Array()
	for i in a[Mesh.ARRAY_VERTEX].size():
		var p := Vector3.ZERO
		for k in 4: p += move[a[Mesh.ARRAY_BONES][i * 4 + k]] * a[Mesh.ARRAY_VERTEX][i] * a[Mesh.ARRAY_WEIGHTS][i * 4 + k]
		l.append(p)
	return l


## `tip` must be the end of the finger you see: menus and dash buttons are pressed with it.
func _size() -> void:
	for h in hands:
		for kind in [["open", false, 0.0], ["pointing, fist open", true, 0.0], ["pointing, fist shut", true, 1.0], ["shut", false, 1.0]]:
			h.pointing = kind[1]
			h.curl(kind[2], 0.0)
			h.snap()
			var way := -h.tip.basis.y
			var far := -1.0
			for p in skinned(h):
				if p.distance_to(h.tip.position) < 0.012: far = maxf(far, (p - h.tip.position).dot(way))
			print("%s %s: finger ends %.2f mm past tip" % [h.name, kind[0], far * 1000.0])
		h.pointing = false
		h.curl(0.0, 0.0)
		h.snap()
	print("wrist to end of middle finger %.0f mm" % ((0.102 - HandModel.KNUCKLE[1].y + HandModel.BONES[1].x + HandModel.BONES[1].y + HandModel.BONES[1].z + 0.0082) * 1000.0))


func _drawn() -> Vector2i:
	for i in 4: await process_frame
	return Vector2i(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))


func _cost() -> void:
	cockpit.visible = false
	look(VRRig.EYE, Vector3(.36, .93, -.25), 70.0)
	for i in 2: hands[i].transform = free_hand(i, Vector3(.22 + i * .28, .95, -.22))
	var with := await _drawn()
	for h in hands: h.faded = true; h.snap()
	var pale := await _drawn()
	for h in hands: h.visible = false
	var none := await _drawn()
	print("both hands: %s draws, %s triangles; faded: %s draws, %s triangles" % [with.x - none.x, with.y - none.y, pale.x - none.x, pale.y - none.y])
	var t := Time.get_ticks_usec()
	for n in 2000: hands[n % 2].curl(fmod(n * 0.013, 1.0), 0.0)
	print("one curl() ", (Time.get_ticks_usec() - t) / 2000.0, " microseconds")
