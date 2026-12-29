extends SceneTree
## Pictures of the real roundabouts of the game, from above: game/ui/rings/. One of the whole place, and one for each road in,
## with that road at the bottom as the driver comes along it. rings.json says where each way runs on its picture.
## Run it again after a roundabout or data/lanes.json has changed (test/ring_games.gd fails until then), from the folder above game:
##   godot --xr-mode off --path game --resolution 900x900 -s res://tools/ring_pics.gd -- [--place=vine-island]
const TILT := 60.0
const FAR := 225.0
const TOWARDS := 17.0            ## metres the picture leans to the road in, so its painted words are on it
const DIR := "res://ui/rings/"
var world: DriveWorld
var cam := Camera3D.new()


func _initialize() -> void: _go()


func _shoot(at: Vector2, up: Vector2, far: float, name: String) -> void:
	var t := Vector3(at.x, world.height_at(Vector3(at.x, 0, -at.y)), -at.y)
	var back := -Vector3(up.x, 0, -up.y).normalized()
	var a := deg_to_rad(TILT)
	cam.look_at_from_position(t + (back * cos(a) + Vector3.UP * sin(a)) * far, t, Vector3.UP)
	for i in 25: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_webp(ProjectSettings.globalize_path(DIR + name + ".webp"), true, 0.86)


## What is painted in each lane, from the left. "" = nobody could read it.
static func _words(place: String, arm: String) -> Array:
	return RingRounds._lanes(place)[arm].lanes.map(func(l): return " ".join(l.get("painted", [])) if l.get("certain", "") == "seen" else "")


## 0 to 1 from the top left corner
func _on_picture(x: float, y: float) -> Array:
	var p := cam.unproject_position(Vector3(x, world.height_at(Vector3(x, 0, -y)), -y)) / Vector2(root.size)
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001)]


func _go() -> void:
	var only := ""
	for x in OS.get_cmdline_user_args(): if x.begins_with("--place="): only = x.trim_prefix("--place=")
	var all: Dictionary = RingPic.all()
	cam.fov = 24.0
	cam.far = 900.0
	root.add_child(cam)
	for place in RingRounds.ids():
		if only != "" and place != only: continue
		world = DriveWorld.new()
		root.add_child(world)
		world.load_scene("ring-" + place)
		for i in 30: await process_frame
		world.traffic.want = 0
		world.traffic.clear_all()
		world.traffic.process_mode = Node.PROCESS_MODE_DISABLED
		world.traffic.hide()
		cam.make_current()
		var c := Vector2(world.data.rings[0].c[0], world.data.rings[0].c[1])
		await _shoot(c, Vector2(0, 1), FAR, place)
		var out := {"made_from": RingPic.stamp(place), "ways": {}}
		var arm := ""
		var rounds: Array = world.rounds.duplicate()
		rounds.sort_custom(func(a, b): return a.from < b.from)
		for r in rounds:
			var e: Dictionary = r.route.events[0]
			if r.from != arm:
				arm = r.from
				var q: Vector3 = r.line.at(float(e.sLine) - 25.0)
				var in_ := (c - Vector2(q.x, q.y)).normalized()
				await _shoot(c - in_ * TOWARDS, in_, FAR, "%s-%s" % [place, arm])
			var pts := []
			for s in range(int(e.sLine) - 60, int(e.sExit) + 26, 3):
				var q: Vector3 = r.line.at(float(s))
				pts.append(_on_picture(q.x, q.y))
			var x: Vector3 = r.line.at(float(e.sExit) + 9.0)
			var y: Vector3 = r.line.at(float(e.sExit) + 17.0)
			out.ways[r.id] = {"from": r.from, "road": r.road, "say": e.say, "turn": e.turn, "exit": e.exitNo, "signalOn": e.signalOn, "signalOff": e.signalOff, "sure": r.sure,
				"words": _words(place, r.from), "allow": e.ring.get("allow", []), "painted": r.painted, "moves_out": r.moves_out, "pts": pts, "out": [_on_picture(x.x, x.y), _on_picture(y.x, y.y)]}
		all[place] = out
		world.queue_free()
		await process_frame
		print("MADE ", place, " ", out.ways.size(), " ways")
	var f := FileAccess.open(ProjectSettings.globalize_path(DIR + "rings.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(all, "", true) + "\n")
	f.close()
	quit()
