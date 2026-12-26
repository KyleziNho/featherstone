class_name ParkMarks
extends Node3D
## Pictures for the "Show me" parking lessons, one at a time:
##   1 the wheel: a curved arrow in the driving display (ui/hud.gd), which way and how far, until the wheel is there
##   2 the look:  an eye and an arrow to the shoulder to check, before reversing
##   3 the stop:  the car's outline on the road where this step ends, and an arrow over it
## The stop is the coach's own finish for the step (ParkingCoach.stop_pose), and green is the coach's own test.
## In "Pull up on the right" there is no stop arrow while the car is out in the road: nobody should stop there.

const LAYERS := (1 << 19) | (1 << 17)        ## seen straight and in the mirrors
const SIGNS := {"ahead": ["Wheel straight", "wheel"], "left 1": ["Turn the wheel left", "wheel-left-1"], "left 2": ["Lots of left", "wheel-left-2"],
	"right 1": ["Turn the wheel right", "wheel-right-1"], "right 2": ["Lots of right", "wheel-right-2"],
	"shoulder_l": ["Look: left shoulder", "shoulder-left"], "shoulder_r": ["Look: right shoulder", "shoulder-right"]}
const WHEEL_OK := 0.10                       ## of full steer
const HOLD := 0.8                            ## seconds the green stays after a good stop
const ARROW_FROM := 1.6                      ## metres to go: from here a reversing step swaps the mirror arrow for the stop arrow

var coach: ParkingCoach
var stage := ""                              ## "", wheel, look, stop
var side := ""                               ## look: shoulder_l or shoulder_r
var stop: GuideMark
var hud: Hud                                 ## none in tests without the game
var _sign_id := ""
var _set := false                            ## the wheel has been there in this step
var _key := []
var _green := 0.0


func _init(c: ParkingCoach) -> void:
	coach = c
	stop = GuideMark.new(LAYERS)
	add_child(stop)


func _exit_tree() -> void: if is_instance_valid(hud): hud.drop("guide"); hud.keep = []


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
	_update(dt, strength)
	if hud: hud.keep = _must_see() if stop.visible else []


## The end of the outline, and the arrow over it.
func _must_see() -> Array:
	var p := coach.stop_pose() if coach.phase == "move" else ParkingGeo.pose_of(coach.car.global_transform)
	var side_: Vector3 = ParkingGeo.to_world(ParkingGeo.at(p, 0.0, 0.92), 0.0) - ParkingGeo.to_world(ParkingGeo.at(p, 0.0, 0.0), 0.0)
	var arrow := []
	for e in [-0.4, 0.4]: for h in [0.0, 1.0]: arrow.append(stop.at + side_ * e * stop.size + Vector3.UP * (stop.up + stop.size * h))
	return [[stop.at - side_, stop.at + side_], arrow]


func _update(dt: float, strength: float) -> void:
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


# --- The picture in the driving display ---------------------------------------------------

func _low() -> Vector3:
	var rig := coach.car.body.get_node_or_null("Rig") as VRRig
	return rig.low if rig else Vector3.ZERO


func _show_sign(id: String) -> void:
	if id != "" and coach._gear_words(coach._back()) != "": id = ""        # the gear comes first: ui/step_words.gd shows it
	if id == _sign_id and (id == "" or hud == null or hud.has("guide")): return
	_sign_id = id
	if hud == null: return
	hud.drop("guide")
	if id != "": hud.show_cue("guide", SIGNS[id][0], SIGNS[id][1], 0.0)
