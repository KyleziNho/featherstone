class_name ParkingCoach
extends Node
## Parking lessons. "show": you drive one step at a time with arrows and are told when to stop.
## "quiz": you choose the steering and when to stop, with no arrows. "drive": the whole thing alone.
## The reference points suit this car only: set your own with your instructor.

signal say(text: String)
signal finished(result: Dictionary)
signal ask(card: Dictionary)
signal lesson(d: Dictionary)          ## for the centre screen
signal moved                          ## the car was put back, so blink the view

const LAYER_UI := 1 << 19             ## seen by the driver, not by mirrors
const LAYER_MIRROR := 1 << 17         ## seen only in mirrors
const YELLOW := Color(1.0, 0.83, 0.0)
const NEAR := 0.45                    ## metres from the ideal spot that still counts
const NEAR_H := 7.0                   ## degrees
const TITLES := {"reverse-bay": "Reverse into a bay", "parallel": "Parallel park", "forward-bay": "Drive into a bay", "pull-up-right": "Pull up on the right"}
const WHEEL := ["left", "straight", "right"]

## aims: [what, label, height]. what = a point, a line [from, to], or a number for the kerb at that y.
## The first one that really shows in the mirror gets the arrow.
const STEPS := {
	"reverse-bay": {"mirror": "left", "steps": [
		{"do": "Drive past your bay, a metre from the lines.", "look": "Stop when the bay is just behind your shoulder.", "aims": [[Vector2(1.25, 0), "your bay starts here"]], "out": "Look over your left shoulder for this one"},
		{"do": "Full lock right. Creep forward to 45 degrees.", "look": "The near corner of your bay comes into the left mirror. Then a little more, to 45 degrees.", "aims": [[Vector2(-1.25, 0), "near corner"]]},
		{"do": "Wheels straight. Look all round, then reverse.", "look": "Aim the car at the bay. The corner comes closer in the mirror. Keep looking all round.", "aims": [[Vector2(-1.25, 0), "near corner"]]},
		{"do": "Full lock left. Reverse slowly.", "look": "Your back swings round that corner. Keep looking all round. Stop when you are parallel with the lines.", "aims": [[Vector2(-1.25, 0), "keep a gap here"], [[Vector2(-1.25, -4.9), Vector2(-1.25, -1.5)], "now parallel with this line"]]},
		{"do": "Wheels straight. Reverse in.", "look": "Keep the same gap to the line in both mirrors. Keep looking all round.", "aims": [[[Vector2(-1.25, -4.9), Vector2(-1.25, 0)], "even gap to this line"]]}]},
	"parallel": {"mirror": "left", "steps": [
		{"do": "Pull up level with the parked car, a metre away.", "look": "Stop when the two cars are side by side.", "aims": [[Vector2(2.04, 2.01), "its back corner", 0.7]], "out": "Look over your left shoulder for this one"},
		{"do": "Look all round. Full lock left, reverse to 45 degrees.", "look": "Your front swings out to the right, so check for traffic. Keep looking all round.", "aims": [[0.0, "kerb"]]},
		{"do": "Wheels straight. Reverse a little.", "look": "Stop once your front is clear of the parked car.", "aims": [[0.0, "kerb"]]},
		{"do": "Full lock right. Reverse until parallel.", "look": "Your front swings in behind the parked car. Watch its back corner. Keep looking all round.", "aims": [[0.0, "kerb runs level with you"]]}]},
	"forward-bay": {"mirror": "left", "steps": [
		{"do": "Stay wide and drive towards the bay.", "look": "Pick a bay with space either side.", "aims": [[Vector2(1.25, 0), "near corner"]], "out": "Look ahead for this one"},
		{"do": "Full lock left. Creep round.", "look": "Watch the near corner. Your back wheels cut in closer than the front.", "aims": [[Vector2(1.25, 0), "back wheels must clear this"]], "out": "Look left for it, out of the window"},
		{"do": "Wheels straight. Roll in.", "look": "Even gaps in both mirrors. Stop inside the lines.", "aims": [[[Vector2(1.25, -4.9), Vector2(1.25, 0)], "even gap to this line"]], "out": "Look out of the side windows for the lines"}]},
	"pull-up-right": {"mirror": "right", "steps": [
		{"do": "Mirrors, signal, then your right blind spot.", "look": "Only cross when nobody has to slow down.", "aims": [[Vector2(20, 3.65), "anyone behind?"]]},
		{"do": "Steer gently right.", "look": "Look well ahead for oncoming cars.", "aims": [[7.3, "right kerb"]], "out": "Look ahead now, not in the mirror"},
		{"do": "Straight across.", "look": "Aim far ahead, along the kerb.", "aims": [[7.3, "right kerb"]], "out": "Look ahead now, not in the mirror"},
		{"do": "Gently left to straighten up.", "look": "Finish close to the kerb without touching it.", "aims": [[7.3, "right kerb"]]},
		{"do": "Roll forward and stop.", "look": "Stop straight, close to the kerb.", "aims": [[7.3, "even gap to the kerb"]]},
		{"do": "Look all round. Reverse two car lengths.", "look": "Look mostly out of the back window. Keep glancing all round, and in the mirror for an even gap.", "aims": [[7.3, "keep this gap even"]]}]}}

var car: PlayerCar
var mirrors: Mirrors
var in_vr := false
var id := ""
var mode := "show"
var k := 0
var geo := {}
var steps := []
var phase := "idle"                   ## ask, move, stop, free, leave, done, idle
var right := 0                        ## quiz answers right first time
var stops := 0                        ## quiz stops in the right place
var touches := 0
var redo := 0
var aim := {}                         ## {point, label, seen}
var looked := {}
var _from := Vector3.ZERO
var _len := 0.0
var _told_stop := false
var _told_look := false
var _told_gear := false
var _tried := false
var _still := 0.0
var _touched := ""
var _out: Array[String] = []
var _wait := 0.0
var _reversed := 0.0
var _parked: Array = []               ## the verdict, kept while they move off again
var _leave_from := Vector3.ZERO
var _arrow: MeshInstance3D
var _arrow_m: MeshInstance3D
var _label: Label3D
var _trail: MeshInstance3D
var _shown := 0
var hud: Hud                          ## the driving display
var marks: ParkMarks                  ## which way to steer, where to look, where to stop: park_marks.gd
var help := func() -> float: return 1.0      ## how much of the arrows is left, from Settings


func start(level: Dictionary, p_car: PlayerCar, _world: Node) -> void:
	car = p_car
	id = str(level.id).trim_prefix("park-")
	mode = str(level.get("mode", "show"))
	geo = ParkingGeo.lesson(id)
	steps = STEPS[id].steps
	if not car.kerb.is_connected(_on_kerb):
		car.kerb.connect(_on_kerb)
		car.bumped.connect(_on_bump)
	if _arrow == null: _build()
	marks.hush()
	k = 0; right = 0; stops = 0; touches = 0; redo = 0; _reversed = 0.0
	_out.clear(); _wait = 0.0; _touched = ""
	if mode == "drive":
		if car.gearbox: car.gearbox.want = 0
		_put(geo.poses[1 if id == "parallel" else 0])
		phase = "free"
		_still = 0.0
		_out.append("Your turn. Take it slowly.")
		if id == "pull-up-right": _out.append("Then reverse two car lengths.")
	else: _begin(0)


func _on_kerb(_s: float) -> void: _touched = "You touched the kerb."
func _on_bump(_o: Object, _v: float) -> void: _touched = "You touched the other car."


func _put(p: Vector3) -> void:
	var g: Node = car.gearbox
	var was: Array = [g.gear, g.handbrake] if g else []
	car.reset_to(ParkingGeo.car_at(p))
	car.hold = true
	marks.hush()
	if g and mode != "drive": g.put_back(was[0], was[1], _back())
	moved.emit()


func _back() -> bool: return geo.segs[k].x < 0.0


## What the gears still need before this step can start. "" = ready.
func _gear_words(back: bool) -> String:
	if car.gearbox: return car.gearbox.missing(back)
	return "" if car.reverse == back else "Press %s for %s" % ["Circle" if in_vr else "R", "reverse" if back else "forward"]


func _line(text: String) -> void: _out.append(text)


static func wheel_of(seg: Vector2) -> int:
	return 0 if seg.y == 0.0 else -1 if seg.y > 0.0 else 1


func _begin(n: int) -> void:
	if n > 0 and mode == "show": marks.done()
	k = n
	if car.gearbox: car.gearbox.want = -1 if _back() else 1
	_told_stop = false; _told_look = false; _told_gear = false; _tried = false; _still = 0.0; _touched = ""
	looked = {}
	var want: Vector3 = geo.poses[n]
	var now := ParkingGeo.pose_of(car.global_transform)
	if n == 0 or Vector2(now.x - want.x, now.y - want.y).length() > NEAR or absf(angle_difference(now.z, want.z)) > deg_to_rad(NEAR_H):
		if n > 0: _line("I have lined you up for the next part.")
		_put(want)
		now = want
	car.hold = true
	_from = now
	_measure_from()
	if mode == "quiz":
		phase = "ask"
		ask.emit({"id": "steer", "title": "Next you reverse" if geo.segs[n].x < 0.0 else "Next you go forward", "q": "Where does the wheel go?", "options": ["Steer left", "Straight", "Steer right"]})
	else:
		phase = "move"
		_line(steps[n].do)
		_tell_gear()
		_line(steps[n].look)


## The manual is told its gear with the step, not after: nothing moves without it.
func _tell_gear() -> void:
	if car.gearbox == null: return
	var w := _gear_words(_back())
	if w != "": _line(w)
	_told_gear = true


func answer(i: int) -> void:
	if phase != "ask": return
	var ok := i - 1 == wheel_of(geo.segs[k])
	if not _tried and ok: right += 1
	_tried = true
	if not ok:
		var back: bool = geo.segs[k].x < 0.0 and geo.segs[k].y != 0.0
		ask.emit({"id": "steer", "title": "Not that one", "q": "In reverse, the back goes the way you steer." if back else "Have another go.", "options": ["Steer left", "Straight", "Steer right"]})
		return
	phase = "move"
	_line("Yes. " + steps[k].do)
	_tell_gear()
	_line("You decide when to stop.")


func repeat_last() -> void:
	if phase == "move": _line(steps[k].do)
	elif phase == "leave": _line("Look all round. Signal if needed. Move off.")


## The step runs to its proper finish from wherever it really began, so small errors do not add up.
func _measure_from() -> void:
	var seg: Vector2 = geo.segs[k]
	var end: Vector3 = geo.poses[k + 1]
	if seg.y == 0.0: _len = (Vector2(end.x, end.y) - Vector2(_from.x, _from.y)).dot(Vector2(cos(_from.z), sin(_from.z))) * signf(seg.x)
	else: _len = angle_difference(_from.z, end.z) / seg.y * signf(seg.x) if absf(seg.x * seg.y) < 3.0 else absf(seg.x)
	_len = maxf(_len, 0.2)


## Where this step ends, from wherever it really began: the same place _measure_from and measure() count to.
func stop_pose() -> Vector3:
	var seg: Vector2 = geo.segs[k]
	return ParkingGeo.step(_from, _len * signf(seg.x), seg.y)


## Standing still at the end of the step: near enough for the coach to go on, and not past it.
func stopped_right() -> bool: return phase == "move" and car.speed_mph < 0.25 and absf(measure()[0]) < 0.45


## How far along the step the car is, and how far it has strayed: [metres left, metres off, degrees off].
func measure() -> Array:
	var seg: Vector2 = geo.segs[k]
	var p := ParkingGeo.pose_of(car.global_transform)
	var done := 0.0
	if seg.y == 0.0:
		done = (Vector2(p.x, p.y) - Vector2(_from.x, _from.y)).dot(Vector2(cos(_from.z), sin(_from.z))) * signf(seg.x)
	else:
		done = angle_difference(_from.z, p.z) / seg.y * signf(seg.x)
	var ideal := ParkingGeo.step(_from, clampf(done, 0.0, _len + 3.0) * signf(seg.x), seg.y)
	return [_len - done, Vector2(p.x - ideal.x, p.y - ideal.y).length(), rad_to_deg(absf(angle_difference(p.z, ideal.z)))]


func _again(why: String) -> void:
	redo += 1
	_out.clear()
	_line(why)
	_line("Let's do that part again.")
	_put(geo.poses[k])
	_from = geo.poses[k]
	_measure_from()
	_told_stop = false; _still = 0.0; _touched = ""
	looked = {}


func _physics_process(dt: float) -> void:
	if car == null or phase in ["idle", "done"] or not car.enabled: return      # says nothing while paused
	if not _out.is_empty():
		_wait -= dt
		if _wait <= 0.0:
			var t: String = _out.pop_front()
			_wait = 1.0 + t.length() * 0.062
			say.emit(t)
	if car.speed < 0.0: _reversed -= car.speed * dt
	if car.look_target != "": looked[car.look_target] = true
	_still = _still + dt if car.speed_mph < 0.25 else 0.0
	match phase:
		"move": _moving()
		"free": _free()
		"leave": _leaving()


func _moving() -> void:
	var seg: Vector2 = geo.segs[k]
	var back := seg.x < 0.0
	if _touched != "":
		touches += 1
		_again(_touched)
		return
	var m := measure()
	var left: float = m[0]
	var gone := _len - left
	if car.reverse != back and not _told_gear and (back or car.throttle > 0.05):
		_told_gear = true
		_line(_gear_words(back) + ".")
	if gone < -0.7:
		_again("That was the wrong way. Check the gear.")
		return
	if back and not _told_look and gone > 0.15:
		_told_look = true
		if not looked.has("shoulder_l") and not looked.has("shoulder_r"): _line("Look all round before you reverse.")
	if m[1] > 0.75 or m[2] > 13.0:
		_again("Keep the wheel straight here." if seg.y == 0.0 else "Turn the wheel first, then roll.")
		return
	if mode == "show" and not _told_stop and left < 0.03 + absf(car.speed) * 0.32:
		_told_stop = true
		_out.clear()
		_wait = 0.0
		_line("Stop.")
	if left < -1.3:
		_again("That was too far.")
		return
	if _still > (0.5 if mode == "show" else 1.0):
		if left < 0.45:
			if mode == "quiz":
				stops += 1
				_line("Good stop.")
			_next()
		elif mode == "quiz" and gone > _len * 0.45:
			_line("A bit early, by %.1f metres." % left)
			_next()


func _next() -> void:
	if k + 1 < steps.size():
		_begin(k + 1)
		return
	_parked = verdict()
	if id == "pull-up-right": _leave()
	else: _end()


## After stopping on the right comes moving off again. No marks and no steering help: the looking is the lesson.
func _leave() -> void:
	if mode == "show": marks.done()
	phase = "leave"
	looked = {}
	_told_look = false
	_touched = ""
	_leave_from = ParkingGeo.pose_of(car.global_transform)
	if car.gearbox: car.gearbox.want = 1
	_line("Now move off, back to the left when it is clear.")
	_line("Look all round. Signal if needed.")
	var w := _gear_words(false)
	if w != "": _line(w)


func left_m() -> float:
	var p := ParkingGeo.pose_of(car.global_transform)
	return Vector2(p.x - _leave_from.x, p.y - _leave_from.y).length()


func _leaving() -> void:
	if _touched != "":
		touches += 1
		_line(_touched)
		_touched = ""
	if not _told_look and car.speed > 0.3 and left_m() > 0.15:
		_told_look = true
		_parked.append(looked.has("shoulder_l") or looked.has("shoulder_r"))
		if not _parked[2]: _line("Look all round before you move off.")
	var p := ParkingGeo.pose_of(car.global_transform)
	if left_m() > 4.0 and p.y < 2.9 and absf(angle_difference(p.z, _leave_from.z)) < deg_to_rad(7.0) or left_m() > 60.0: _end()


func _end() -> void:
	phase = "done"
	car.enabled = false
	var v := _parked
	var fix := "Not straight on the day? Pull out a little and correct it."
	if id == "pull-up-right": fix = "You looked before moving off." if v.size() > 2 and v[2] else "Look all round before you move off."
	finished.emit({"good": "Parked" if v[0] else "Nearly", "fix": str(v[1]) + " " + (("Steering %d of %d. Stops %d of %d." % [right, steps.size(), stops, steps.size()]) if mode == "quiz" else fix), "mode": mode, "touches": touches, "redo": redo})


## Same words as the web lesson. [ok, words]
func verdict() -> Array:
	var p := ParkingGeo.pose_of(car.global_transform)
	var c := ParkingGeo.corners(p)
	if id.ends_with("bay"):
		var mid := (c[0] + c[1] + c[2] + c[3]) * 0.25
		var bay := roundf(mid.x / ParkingGeo.BAY_W) * ParkingGeo.BAY_W
		for q in c:
			if q.y > 0.05 or q.y < -5.05 or absf(q.x - bay) > ParkingGeo.BAY_W * 0.5: return [false, "Not inside the lines yet. Pull out a little and correct it."]
		return [true, "Parked. Inside the lines." if bay == 0.0 else "Inside the lines, one bay over."]
	var kerb := 0.0 if id == "parallel" else ParkingGeo.ROAD
	var d := 1e9
	var front := 1e9
	for q in c:
		d = minf(d, absf(q.y - kerb))
		front = minf(front, q.x)
	if d > 0.6: return [false, "You are %.1f metres from the kerb. Get closer." % d]
	if absf(sin(p.z)) > sin(deg_to_rad(5.0)): return [false, "Close to the kerb, but not straight."]
	if id == "parallel" and front < 2.04: return [false, "Level with the parked car. You need to be behind it."]
	if id == "parallel" and front > 2.04 + 8.2: return [false, "Neat, but too far back. Finish within two car lengths."]
	if id == "pull-up-right" and _reversed < 6.0: return [false, "Good. Now reverse about two car lengths."]
	return [true, "Good. Straight, and %d centimetres from the kerb." % roundi(d * 100)]


func _free() -> void:
	if _touched != "":
		touches += 1
		_line(_touched)
		_touched = ""
	if _still > 2.5 and _reversed + car.global_position.distance_to(ParkingGeo.car_at(geo.poses[0]).origin) > 2.0:
		if verdict()[0]: manoeuvre_done()


func manoeuvre_done() -> void:
	if phase != "free": return
	var v := verdict()
	if not v[0]:
		_line(v[1])
		return
	phase = "done"
	car.enabled = false
	finished.emit({"good": "Parked", "fix": v[1] + " " + ("No touches." if touches == 0 else "You touched something %d times." % touches if touches > 1 else "You touched something once."), "mode": mode, "touches": touches, "redo": 0})


# --- Arrows -------------------------------------------------------------------

func _build() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Unit arrow, tip at the origin, pointing down: black edge behind, yellow in front.
	for d in [[0.045, Color(0.05, 0.05, 0.05), 0.0], [0.0, YELLOW, 0.002]]:
		var e: float = d[0]
		st.set_color(d[1])
		for v in [Vector2(0, -e * 1.6), Vector2(-0.30 - e * 1.6, 0.40 + e), Vector2(0.30 + e * 1.6, 0.40 + e), Vector2(-0.12 - e, 0.38), Vector2(-0.12 - e, 1.0 + e), Vector2(0.12 + e, 1.0 + e), Vector2(-0.12 - e, 0.38), Vector2(0.12 + e, 1.0 + e), Vector2(0.12 + e, 0.38)]:
			st.add_vertex(Vector3(v.x, v.y, d[2]))
	var mesh := st.commit()
	_arrow = _sign(mesh, LAYER_UI)
	_arrow_m = _sign(mesh, LAYER_MIRROR)
	_label = Label3D.new()
	_label.font_size = 72
	_label.outline_size = 22
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.layers = LAYER_UI
	add_child(_label)
	marks = ParkMarks.new(self)
	marks.hud = hud
	add_child(marks)
	_trail = _sign(null, LAYER_UI)
	(_trail.material_override as StandardMaterial3D).no_depth_test = false


func _sign(mesh: Mesh, layer: int) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.layers = layer
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = 20
	m.material_override = mat
	m.visible = false
	add_child(m)
	return m


## Where a road point shows in the door mirror: Vector2 from -1 to 1 across and up, or null if it does not.
func in_mirror(p: Vector3) -> Variant:
	var cam: Camera3D = mirrors.camera_of(STEPS[id].mirror)
	var q := cam.global_transform.affine_inverse() * p
	if q.z > -cam.near * 1.05: return null
	var at := Vector2(q.x, q.y) * cam.near / -q.z - Vector2(cam.frustum_offset)
	var half := Vector2(cam.size * mirrors.aspect_of(STEPS[id].mirror), cam.size) * 0.5
	at /= half
	if absf(at.x) > 0.93 or absf(at.y) > 0.93: return null
	# Not hidden behind my own car or a parked one.
	var glass: Vector3 = mirrors.glass[STEPS[id].mirror].global_position
	var inv := car.body.global_transform.affine_inverse()
	if AABB(Vector3(-0.86, 0.22, -2.0), Vector3(1.72, 1.2, 4.0)).intersects_segment(inv * glass, inv * p): return null
	var ray := PhysicsRayQueryParameters3D.create(glass, p.lerp(glass, 0.03), 4)
	if not car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return null
	return at


func _pick() -> Dictionary:
	mirrors.aim(STEPS[id].mirror)
	var first := {}
	var g: Vector3 = mirrors.glass[STEPS[id].mirror].global_position
	for a in steps[k].aims:
		var pts: Array = [a[0]]
		if a[0] is float:
			pts = []
			for i in 50: pts.append(Vector2(g.x - 4.0 + i * 0.5, a[0]))
		elif a[0] is Array:
			pts = []
			for i in 21: pts.append(a[0][0].lerp(a[0][1], i / 20.0))
		var up: float = a[2] if a.size() > 2 else 0.11 if a[0] is float else 0.01
		var best: Variant = null
		var far := 1e9
		for p in pts:
			var w := ParkingGeo.to_world(p, up)
			var q: Variant = in_mirror(w)
			if q == null: continue
			var d: float = (q as Vector2).distance_to(Vector2(0, -0.2))
			if d < far:
				far = d
				best = {"point": w, "label": a[1], "seen": true, "at": q}
		if best: return best
		if first.is_empty():
			var p: Vector2 = a[0] if a[0] is Vector2 else a[0][1] if a[0] is Array else Vector2(g.x - 6.0, a[0])
			first = {"point": ParkingGeo.to_world(p, up), "label": a[1], "seen": false}
	return first


func _process(dt: float) -> void:
	if car == null or _arrow == null: return
	var left: float = help.call()
	var on := mode == "show" and phase == "move"
	marks.update(dt, left if mode == "show" else 0.0)
	for n in [_arrow, _arrow_m, _label, _trail]: n.visible = on and left > 0.0
	if on:
		aim = _pick()
		var eye: Vector3 = mirrors.camera.global_position
		var p: Vector3 = aim.point
		var to := Vector3(eye.x - p.x, 0, eye.z - p.z)
		_arrow.global_transform = Transform3D(Basis.looking_at(-to.normalized(), Vector3.UP).scaled(Vector3.ONE * clampf(to.length() * 0.16, 0.5, 1.6)), p)
		_label.global_position = p + Vector3.UP * (_arrow.scale.y + 0.18)
		_label.pixel_size = clampf(to.length(), 2.0, 14.0) * 0.00042
		_label.text = aim.label
		_arrow_m.visible = aim.seen and left > 0.0
		if aim.seen:
			# Flat to the glass and a fixed size in it, tip on the reflected point.
			var cam: Camera3D = mirrors.camera_of(STEPS[id].mirror)
			var deep := -(cam.global_transform.affine_inverse() * p).z
			var b := cam.global_basis
			if aim.at.y > 0.15: b = b * Basis(Vector3.BACK, PI)          # near the top: point up at it instead
			_arrow_m.global_transform = Transform3D(b.scaled(Vector3.ONE * 0.36 * cam.size * deep / cam.near), p)
		_draw_trail()
		if not marks.arrow_free():           # one marker at a time
			for n in [_arrow, _arrow_m, _label]: n.visible = false
	_shown += 1
	if _shown % 6 == 0: lesson.emit(_screen())


func _screen() -> Dictionary:
	var d := {"title": TITLES[id], "steer": car.steer, "want": null, "do": "", "look": "", "note": ""}
	if phase == "free":
		d.do = "On your own"
		d.look = "Pause and choose 'I have parked' for a verdict." if _reversed > 1.0 else "No arrows this time."
	elif phase == "leave":
		d.do = "Look all round. Signal if needed. Move off."
		d.look = "Back to the left when it is clear."
		d.note = _gear_words(false)
	elif phase in ["move", "ask"]:
		d.title += "   %d of %d" % [k + 1, steps.size()]
		var back: bool = geo.segs[k].x < 0.0
		if phase == "ask": d.do = "Which way?"
		else:
			d.do = steps[k].do
			if mode == "show":
				d.want = clampf(-geo.segs[k].y * ParkingGeo.radius(), -1.0, 1.0)
				d.look = steps[k].look
				d.note = ("Arrow is in the %s mirror: %s" % [STEPS[id].mirror, aim.get("label", "")]) if aim.get("seen", false) else str(steps[k].get("out", "Not in the mirror yet"))
			var gears := _gear_words(back)
			if gears != "": d.note = gears
	return d


## Where the back wheels will run in this step.
func _draw_trail() -> void:
	var seg: Vector2 = geo.segs[k]
	var key := [k, _from, id]
	if _trail.get_meta("key", []) == key: return
	_trail.set_meta("key", key)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	im.surface_set_color(Color(YELLOW, 0.85))
	var n := maxi(4, ceili(absf(seg.x) / 0.22))
	for l in [-0.75, 0.75]:
		for i in range(0, n, 2):
			var a := ParkingGeo.step(_from, seg.x * i / n, seg.y)
			var b := ParkingGeo.step(_from, seg.x * (i + 1) / n, seg.y)
			var v := [ParkingGeo.at(a, 0, l - 0.05), ParkingGeo.at(b, 0, l - 0.05), ParkingGeo.at(b, 0, l + 0.05), ParkingGeo.at(a, 0, l + 0.05)]
			for j in [0, 1, 2, 0, 2, 3]: im.surface_add_vertex(ParkingGeo.to_world(v[j], 0.02))
	im.surface_end()
	_trail.mesh = im
	_trail.global_transform = Transform3D.IDENTITY
