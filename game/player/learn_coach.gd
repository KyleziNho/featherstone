class_name LearnCoach
extends Node
## Headset check: hold the wheel, glance at each mirror, go, keep left, stop in the cones, reverse.
## The glances are measured, so later marking of observation fits this player's own head turns.
## Same interface as the main coach, but built in so the headset test stands alone.

signal say(text: String)
signal finished(result: Dictionary)
signal noted(text: String)

const GLANCES := [
	["", "Parked. Now look straight ahead."],
	["left", "Turn your head to the left mirror."],
	["rear", "Now the middle mirror."],
	["right", "Now the right mirror."],
	["shoulder_l", "Look over your left shoulder."],
	["shoulder_r", "Look over your right shoulder."],
]
const LOOK_STAGE := 10            ## stages 10 to 15 are the glances
const STEADY := 0.55              ## seconds of still head
const GIVE_UP := 11.0

var car: PlayerCar
var world: TestPad
var in_vr := false
var stage := -1
var t := 0.0
var total := 0.0
var kerbs := 0
var wide_time := 0.0
var hard_brakes := 0
var stop_error := -1.0
var overshot := false
var done := false
var progress := 0.0
var _last_s := 0.0
var _still := 0.0
var _back_from := 0.0
var _reminded := false
var _hard := false
var look: Look
var _steady := 0.0
var _ref := Vector2.ZERO
var _ahead := Vector2.ZERO
var _pause := 0.0
var _intro := false
var _asked_again := false
var _found := {}                  ## angles from this run, kept only if they make sense together


func start(_level: Dictionary, p_car: PlayerCar, p_world: Node) -> void:
	car = p_car
	world = p_world
	stage = -1; t = 0.0; total = 0.0; kerbs = 0; wide_time = 0.0; hard_brakes = 0
	stop_error = -1.0; overshot = false; done = false; _still = 0.0
	_intro = false; _asked_again = false; _found = {}
	_last_s = world.locate(car.global_position).x
	progress = _last_s
	if not car.kerb.is_connected(_on_kerb): car.kerb.connect(_on_kerb)
	_next(0 if in_vr else 1)


func _on_kerb(_s: float) -> void:
	if not done: kerbs += 1


func _next(n: int) -> void:
	stage = n
	t = 0.0
	_reminded = false
	_steady = 0.0
	car.enabled = n < LOOK_STAGE        # never freeze the car without saying so
	if n >= LOOK_STAGE:
		_intro = n == LOOK_STAGE
		say.emit("I see head turns, not eyes." if _intro else GLANCES[n - LOOK_STAGE][1])      # said once, here only
		_pause = 3.8 if _intro else 0.8
		return
	match n:
		0: say.emit("Hold the wheel with L1 and R1. Pull R2 to go.")
		1: say.emit("Pull the right trigger gently. Get to 15." if in_vr else "Hold W to go. Get to 15.")
		2: say.emit("Good. Stay in the left lane round the bend.")
		3: say.emit("Slow a little before the left bend.")
		4: say.emit("Stop between the cones ahead.")
		5: say.emit("Now press Circle for reverse. Creep back." if in_vr else "Now press R for reverse. Creep back.")


func _physics_process(dt: float) -> void:
	if car == null or done or stage < 0: return
	t += dt
	total += dt
	var here := world.locate(car.global_position)
	progress += wrapf(here.x - _last_s, -world.length * 0.5, world.length * 0.5)
	_last_s = here.x
	if car.speed > 1.0 and (here.y > -Feel.HALF_WIDTH + 0.1 or here.y < -TestPad.HALF + 0.4): wide_time += dt
	var hard := car.accel < -5.0
	if hard and not _hard: hard_brakes += 1
	_hard = hard
	if stage >= LOOK_STAGE:
		_glance(dt)
		return
	match stage:
		0:
			if (car.input.vr_wheel_live and t > 1.5) or t > 12.0 or car.speed_mph > 3.0: _next(1)
		1:
			if car.speed_mph > 14.0: _next(2)
			elif t > 9.0 and car.speed_mph < 6.0 and not _reminded:
				_reminded = true
				say.emit("It rolls by itself. Squeeze more to speed up.")
		2:
			if progress > world.length * 0.40: _next(3)
		3:
			if progress > world.length - 85.0: _next(4)
		4:
			_still = _still + dt if car.speed_mph < 0.3 else 0.0
			var nose := progress + Feel.HALF_LENGTH
			if _still > 0.8 and nose > world.stop_from - 6.0:
				stop_error = maxf(0.0, maxf(world.stop_from + 3.6 - nose, nose - world.stop_to))
				_back_from = progress
				_next(5)
			elif progress > world.stop_to + 6.0:
				overshot = true
				_finish()
		5:
			if _reminded or (car.reverse and _back_from - progress > 4.0):
				if not _reminded:
					_reminded = true
					say.emit("Lovely. Now stop.")
					t = 0.0
				if car.speed_mph < 0.3 or t > 9.0: _drive_done()
			elif t > 30.0: _drive_done()


## Waits for the head to turn the right way and then hold still, and keeps that angle.
func _glance(dt: float) -> void:
	_pause -= dt
	if _pause > 0.0: return
	if _intro:
		_intro = false
		say.emit(GLANCES[0][1])
		_pause = 0.8
		t = 0.0
		return
	var id: String = GLANCES[stage - LOOK_STAGE][0]
	var now := Vector2(car.head_yaw, car.head_pitch)
	if now.distance_to(_ref) > 4.0:
		_ref = now
		_steady = 0.0
	_steady += dt
	var from := now - _ahead
	var right_way := true
	match id:
		"left": right_way = from.x < -12.0 and from.x > -75.0
		"rear": right_way = from.x < -5.0 and from.x > -45.0
		"right": right_way = from.x > 8.0 and from.x < 65.0
		"shoulder_l": right_way = from.x < -45.0
		"shoulder_r": right_way = from.x > 45.0
	# Wrong way, or an angle no head has for that mirror: keep waiting, never keep the number.
	if right_way and Look.plausible(id, now.x, now.y) and _steady > STEADY:
		if id == "": _ahead = now
		else: _found[id] = now
		noted.emit("look %s yaw %.1f pitch %.1f" % ["ahead" if id == "" else id, now.x, now.y])
		_glance_next()
	elif t > GIVE_UP:
		noted.emit("look %s not seen, head at yaw %.1f pitch %.1f" % ["ahead" if id == "" else id, now.x, now.y])
		if id != "": _glance_next()
		elif not _asked_again:
			_asked_again = true
			t = 0.0
			say.emit("Look ahead, then press Triangle.")
		else: _finish()            # every other angle is measured from this one


## The glances come last, with the car parked, so driving is the first thing that works.
func _drive_done() -> void:
	if in_vr: _next(LOOK_STAGE)
	else: _finish()


func _glance_next() -> void:
	if stage - LOOK_STAGE < GLANCES.size() - 1:
		_next(stage + 1)
		return
	if look:
		var bad := Look.odd(_found)
		if not bad.is_empty(): noted.emit("looks not kept: " + ", ".join(bad))
		look.learn_all(_found)
		look.save()
	_finish()


func _finish() -> void:
	done = true
	var score := 100.0 - kerbs * 8.0 - wide_time * 3.0 - hard_brakes * 6.0
	score -= 35.0 if overshot else maxf(stop_error, 0.0) * 8.0
	score = clampf(score, 5.0, 100.0)
	var faults: Array = []
	if kerbs > 0: faults.append("Touched the kerb")
	if wide_time > 2.0: faults.append("Drifted out of the left lane")
	if hard_brakes > 0: faults.append("Braked hard")
	if overshot: faults.append("Drove past the cones")
	var fix := "Nothing to fix. The headset check is done."
	if overshot: fix = "Start braking earlier for the cones."
	elif kerbs > 0: fix = "Look further ahead to miss the kerb."
	elif wide_time > 2.0: fix = "Keep the centre line on your right."
	elif hard_brakes > 0: fix = "Squeeze the brake, do not stab it."
	elif stop_error > 0.3: fix = "Stop with the whole car between the cones."
	if in_vr and look and not look.complete(): fix = "Some looks were missed. Try again."
	var good := "You steered, stopped and reversed." if not overshot else "You drove a full lap."
	if faults.is_empty(): good = "Smooth driving, whole lap."
	finished.emit({"score": roundi(score), "stars": 3 if score >= 85 else 2 if score >= 65 else 1 if score >= 35 else 0, "good": good, "fix": fix, "faults": faults})
