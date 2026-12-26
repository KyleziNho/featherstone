class_name ParkMarks
extends Node3D
## Pictures for the "Show me" parking lessons, one at a time:
##   1 the wheel: a curved arrow over the dash, which way and how far, until the wheel is there
##   2 the look:  an eye and an arrow to the shoulder to check, before reversing
##   3 the stop:  the car's outline on the road where this step ends, and an arrow over it
## The stop is the coach's own finish for the step (ParkingCoach.stop_pose), and green is the coach's own test.
## In "Pull up on the right" there is no stop arrow while the car is out in the road: nobody should stop there.

const LAYERS := (1 << 19) | (1 << 17)        ## seen straight and in the mirrors
const DASH := Vector3(0.36, 1.175, -1.05)    ## just above the words. Only there while the wheel or the look is still to do
const WHEEL_OK := 0.10                       ## of full steer
const HOLD := 0.8                            ## seconds the green stays after a good stop
const ARROW_FROM := 1.6                      ## metres to go: from here a reversing step swaps the mirror arrow for the stop arrow

var coach: ParkingCoach
var stage := ""                              ## "", wheel, look, stop
var side := ""                               ## look: shoulder_l or shoulder_r
var stop: GuideMark
var _sign: Node3D
var _sign_id := ""
var _set := false                            ## the wheel has been there in this step
var _key := []
var _green := 0.0


func _init(c: ParkingCoach) -> void:
	coach = c
	stop = GuideMark.new(LAYERS)
	add_child(stop)


func _exit_tree() -> void: if is_instance_valid(_sign): _sign.queue_free()


## A finish in the road itself is only a joint between two steps, never a place to show as a stop.
static func lawful(id: String, k: int) -> bool: return id != "pull-up-right" or k >= 4


func hush() -> void:
	stage = ""
	_green = 0.0
	stop.visible = false
	_show_sign("")


## True while the coach's own mirror arrow may show: never two arrows at once.
func arrow_free() -> bool:
	return stage == "stop" and _green <= 0.0 and (not lawful(coach.id, coach.k) or (coach.geo.segs[coach.k].x < 0.0 and coach.measure()[0] > ARROW_FROM))


func update(dt: float, strength: float) -> void:
	if strength <= 0.02:
		hush()
		return
	var eye: Vector3 = coach.mirrors.camera.global_position
	# The last stop stays green for a moment, unless the car has been moved.
	if _green > 0.0:
		_green -= dt
		stop.show_to(eye, strength, true, 0.25, 0.9)
		if _green > 0.0: return
		stop.visible = false
	if coach.phase != "move":
		hush()
		return
	var seg: Vector2 = coach.geo.segs[coach.k]
	if _key != [coach.id, coach.k, coach._from]:
		_key = [coach.id, coach.k, coach._from]
		_set = false
		_place()
	var car := coach.car
	var gone: float = coach._len - coach.measure()[0]
	var want := clampf(-seg.y * ParkingGeo.radius(), -1.0, 1.0)
	var off := absf(car.steer - want)
	if off < WHEEL_OK: _set = true
	elif off > WHEEL_OK * 3.0 and gone < coach._len - 0.4: _set = false
	side = _look_wanted(seg, gone)
	if not _set:
		stage = "wheel"
		_show_sign("ahead" if want == 0.0 else "%s %d" % ["left" if want < 0.0 else "right", 1 if absf(want) < 0.6 else 2])
	elif side != "":
		stage = "look"
		_show_sign(side)
	else:
		stage = "stop"
		_show_sign("")
	stop.visible = false
	if stage == "stop" and lawful(coach.id, coach.k):
		stop.set_good(good_now())
		stop.show_to(eye, strength, not arrow_free(), 0.25, 0.9)
	if _sign: _tint(_sign, strength)


## The coach would take this as a good stop.
func good_now() -> bool: return coach.stopped_right()


## Called by the coach as a step ends well.
func done() -> void:
	if stage == "stop" and lawful(coach.id, coach.k) and good_now():
		stop.set_good(true)
		_green = HOLD


func _look_wanted(seg: Vector2, gone: float) -> String:
	if gone > 0.15: return ""
	if coach.id == "pull-up-right" and coach.k == 0: return "" if coach.looked.has("shoulder_r") else "shoulder_r"
	if seg.x >= 0.0: return ""
	for s in (["shoulder_r", "shoulder_l"] if coach.id == "pull-up-right" else ["shoulder_l", "shoulder_r"]): if not coach.looked.has(s): return s
	return ""


func _place() -> void:
	var p := coach.stop_pose()
	var c := []
	for q in ParkingGeo.corners(p): c.append(ParkingGeo.to_world(q, 0.025))
	var front: bool = coach.geo.segs[coach.k].x > 0.0
	# Over the end that gets there first: the nose going forward, the tail going back.
	var tip := ParkingGeo.at(p, ParkingGeo.BASE + ParkingGeo.TAIL if front else -ParkingGeo.TAIL, 0.0)
	stop.put("stop", ParkingGeo.to_world(tip, 0.025), GuideMark.outline(c, 0.10), 1.0 + _low().y * 1.75 if front else 1.18)      # lower in the manual car, under its middle mirror. Reversing: high enough to show in that mirror


# --- The picture over the dash ----------------------------------------------------------

func _low() -> Vector3:
	var rig := coach.car.body.get_node_or_null("Rig") as VRRig
	return rig.low if rig else Vector3.ZERO


func _show_sign(id: String) -> void:
	if id == _sign_id: return
	_sign_id = id
	if is_instance_valid(_sign): _sign.queue_free()
	_sign = null
	if id == "" or coach.car == null: return
	_sign = Node3D.new()
	coach.car.body.add_child(_sign)
	_sign.position = DASH + _low()       # the manual car's seat and dash are lower
	_sign.basis = Basis.looking_at(DASH - VRRig.EYE, Vector3.UP).scaled(Vector3.ONE * 1.25)
	var look := id.begins_with("shoulder")
	_sign.add_child(CardPanel.plate(Vector2(0.25, 0.105), Color(0.03, 0.045, 0.06, 0.88), 0.03, 10))
	var pic := MeshInstance3D.new()
	var b := CardIcon.Pen.new()
	b.c = GuideMark.YELLOW
	if look:
		var s := -1.0 if id == "shoulder_l" else 1.0
		var eye := CardIcon.make("look", 0.085, Color.WHITE, 11)
		eye.position = Vector3(-0.055 * s, 0, 0.004)
		_sign.add_child(eye)
		b.path([Vector2(-0.30 * s, 0.10), Vector2(0.10 * s, 0.10), Vector2(0.24 * s, -0.04)], 0.16)
		b.head(Vector2(0.24 * s, -0.46), Vector2(0, -1), 0.44)
	elif id == "ahead":
		b.line(Vector2(0, -0.40), Vector2(0, 0.05), 0.18)
		b.head(Vector2(0, 0.48), Vector2(0, 1), 0.44)
	else:
		# An arrow round the wheel: a longer one means more turn.
		var s := -1.0 if id.begins_with("left") else 1.0
		var reach := PI * (0.42 if id.ends_with("1") else 0.80)
		var pts := []
		for i in 15:
			var a := PI / 2 - s * reach * (i / 14.0 - 0.5)
			pts.append(Vector2(cos(a), sin(a)) * 0.40)
		b.path(pts, 0.15)
		var way: Vector2 = pts[14] - pts[12]
		b.head(pts[14] + way.normalized() * 0.26, way, 0.40)
		_sign.add_child(CardIcon.make("wheel", 0.040, Color.WHITE, 11))
		_sign.get_child(1).position.z = 0.004
	pic.mesh = b.done()
	pic.material_override = CardIcon.make("go", 1.0, Color.WHITE, 11).material_override
	pic.layers = CardPanel.LAYER
	pic.scale = Vector3.ONE * 0.092
	pic.position = Vector3((0.062 if id == "shoulder_r" else -0.062) if look else 0.0, 0, 0.004)
	_sign.add_child(pic)


func _tint(n: Node, k: float) -> void:
	for m in n.get_children(): if m is MeshInstance3D and m.material_override is StandardMaterial3D: m.material_override.albedo_color.a = k
