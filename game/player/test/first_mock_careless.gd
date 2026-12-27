extends "res://player/test/first_mock.gd"
## A careless driver on the same route: makes one known mistake at a time, and checks that each one is marked and nothing else is.
##   ... -s res://player/test/first_mock_careless.gd -- --manual --mute --flat --go_on --out=<folder> [--set=clutch --help_level=helped]
## The list at the end: "marked", "NOT MARKED" or "never came up" for each mistake, then every mark that no mistake explains.
## [name, from, to, what the examiner should write, any one of these]
const PLAN := {
	"road": [["wrong_answer", -9, 99999, ["vehicle_checks/wrong"]],
		["no_look_moving_off", -9, 60, ["move_off_safely/none"]],
		["no_signal", 90, 192, ["signals_necessary/missing"]],
		["speeding", 1540, 1860, ["speed/limit"]],
		["wrong_signal", 1390, 1481, ["signals_correctly/wrong"]],
		["no_signal_off", 1924, 1984, ["signals_necessary/missing"]],
		["neutral", 2200, 2340, ["control_gears/coast"]],
		["no_mirrors_turning", 2520, 2720, ["mirrors_signal/none", "mirrors_speed/none", "mirrors_direction/none"]],
		["no_look_emerging", 3185, 3240, ["junction_obs/nolook"]],
		["harsh_brake", 3560, 3700, ["control_footbrake/harsh"]],
		["late_signal", 4035, 4107, ["signals_timed/late"]],
		["out_of_lane", 4420, 4600, ["position_normal/off", "position_normal/wrong"]],
		["hesitate", 4770, 4801, ["progress_hesitation/wait"]],
		["red_light", 5250, 7020, ["lights/red"]],
		["handbrake_on", 7090, 7400, ["move_off_control/handbrake"]],
		["stay_in_1st", 8574, 8900, ["control_gears/stayed"]],
		["off_in_3rd", 8940, 9010, ["move_off_control/highgear"]],
		["crawl", 9010, 9650, ["progress_speed/slow"]],
		["kerb", 9800, 9990, ["control_steering/kerb", "control_steering/mount", "position_normal/kerb"]],
		["too_high_gear", 10640, 10860, ["control_gears/high"]],
		
		["no_mirror_slowing", 2780, 2990, ["mirrors_speed/none"]]],
	"again": [["off_in_3rd", -9, 60, ["move_off_control/highgear"]],      # what the first drive made too short, or never got to
		["out_of_lane", 2030, 2560, ["position_normal/off", "position_normal/wrong"]],
		["no_mirror_slowing", 2780, 2990, ["mirrors_speed/none"]],
		["too_high_gear", 5390, 5610, ["control_gears/high"]],
		["harsh_brake", 6630, 6910, ["control_footbrake/harsh"]],
		["handbrake_on", 7090, 7400, ["move_off_control/handbrake"]],
		["stay_in_1st", 8574, 8900, ["control_gears/stayed"]],
		["crawl", 9010, 9650, ["progress_speed/slow"]]],
	"third": [["stay_in_1st", 2030, 2600, ["control_gears/stayed"]], ["too_high_gear", 4300, 4750, ["control_gears/high"]], ["handbrake_on", 7090, 7400, ["move_off_control/handbrake"]]],
	"fourth": [["stay_in_1st", -9, 145, ["control_gears/stayed"]], ["too_high_gear", 2030, 2600, ["control_gears/high"]]],
	"clutch2": [["stall_moving_off", -9, 60, ["move_off_control/stall"]],
		["revs", 3900, 5330, ["control_accelerator/revs"]],
		["too_high_gear", 5390, 5610, ["control_gears/high"]],
		["too_low_gear", 6630, 6910, ["control_gears/low"]],
		["handbrake_on", 7090, 7400, ["move_off_control/handbrake"]]],
	"clutch": [["clutch_coast", 2200, 2340, ["control_gears/coast"]],
		["stall_moving_off", 3000, 3400, ["move_off_control/stall"]],
		["revs", 3900, 5330, ["control_accelerator/revs"]],
		["handbrake_moving", 6200, 6420, ["control_parking_brake/moving"]],
		["stall_stopping", 7090, 7300, ["control_clutch/stop"]],
		["too_high_gear", 10640, 10860, ["control_gears/high"]],
		["too_low_gear", 11000, 11170, ["control_gears/low"]]]}
var tried := {}                  ## name -> [t, s] of the first moment
var spent := {}                  ## name -> seconds
var slow_ := false
var fin := {}                    ## name -> it is over


func press(k: Key) -> void:
	if k == KEY_ENTER and main.state == 1 and not main.card_open.is_empty() and _plan()[0][0] == "wrong_answer":
		main.panel.index = (int(coach.examiner._tell_right) + 1) % 3
		_did("wrong_answer")
		note("progress.txt", "answers the question wrong on purpose")
	await super(k)


func _plan() -> Array: return PLAN[a.get("set", "road")]


func _did(n: String) -> void:
	if tried.has(n): return
	tried[n] = [coach.detectors.t, s]
	note("progress.txt", "MISTAKE %s t=%.1f s=%.0f %.0f mph" % [n, coach.detectors.t, s, car.speed_mph])


func _blind() -> void:
	car.look_target = ""
	car.head_yaw = 0.0


## Room to the car in front: a planned mistake must not end in a crash that nobody planned.
func _room() -> bool:
	var l: Dictionary = coach.last_frame.get("lead", {})
	return l.is_empty() or l.gap > 6.0 + car.speed * 2.0 + maxf(car.speed - l.v / 2.23694, 0.0) * 2.0


func _nobody_coming() -> bool:
	for c in w.traffic.cars:
		if Vector2(c.x - car.global_position.x, c.y + car.global_position.z).length() < 130.0 and cos(angle_difference(c.dir, -car._yaw)) < 0.0: return false
	return true


## A foot that holds this many mph. With a car close in front the careful driver's feet stay in charge.
func _fast(r: Dictionary, mph: float) -> void:
	if not _room(): return
	var v := mph / 2.23694
	r.brake = 0.0
	r.clutch = 0.0
	r.handbrake = false
	r.throttle = clampf(_hold(v) + (v - car.speed) * 0.35, 0.0, 0.9)
	if car.gearbox.gear == 0: r.gear = 1


func _spoil(r: Dictionary) -> void:
	a.erase("lift")
	off_in = 1
	var v: float = car.speed
	var mph: float = car.speed_mph
	for m in _plan():
		var n: String = m[0]
		if fin.has(n) or s < m[1] or s > m[2]: continue
		var dt := 1.0 / 90.0
		var on := true
		match n:
			"no_look_moving_off":
				_blind()
				on = v > 0.5
			"no_signal", "no_signal_off", "late_signal": r.indicator = 0
			"wrong_signal": r.indicator = -1
			"speeding":
				_fast(r, float(coach.last_frame.get("limit", 30)) + 3.8)
				on = mph > float(coach.last_frame.get("limit", 30)) + 2.0
			"neutral":
				on = mph > 12.0 or tried.has(n)
				if on:
					r.gear = 0
					r.throttle = 0.0
			"clutch_coast":
				on = mph > 12.0 or tried.has(n)
				if on:
					r.clutch = 1.0
					r.throttle = 0.0
			"no_mirrors_turning": _blind()
			"no_look_emerging":            # the middle mirror only
				car.look_target = "rear"
				car.head_yaw = -20.0
			"harsh_brake":
				on = mph > 20.0 or tried.has(n)
				if on:
					r.throttle = 0.0
					r.brake = 1.0
					if mph < 6.0: fin[n] = true
			"out_of_lane":
				on = _nobody_coming() and mph > 15.0
				if on: a.lift = "1.3"
			"hesitate":
				var clear: bool = not w.track._gap.is_empty() and w.track._gap.clear
				on = v < 0.3 and clear
				r.throttle = 0.0
				if nose_gap() < 6.0: r.brake = maxf(r.brake, 0.35 if v < 1.5 or nose_gap() < 2.5 else 0.2)
			"red_light":
				on = false
				for q in line.stops:
					var g: float = q.s - s - 2.1
					if g > -6.0 and g < 25.0 and (w.signal_state(q.id) == "red" and mph > 5.0 or tried.has(n)):
						on = true
						_fast(r, 20.0)
				if tried.has(n) and not on: fin[n] = true
			"handbrake_on":
				on = step in ["pull", "go"] and coach.detectors.t - coach.detectors._off_t < 4.0 and v > 0.2
				if on:
					r.handbrake = true
					r.throttle = 1.0
					if r.has("gear"): r.gear = 1
			"stay_in_1st":
				on = tried.has(n) or absf(float(coach.last_frame.get("slope", 0.0))) < 0.02 and v > 2.0 and _room()      # a steep hill excuses it
				if on:
					_fast(r, 25.0)
					r.gear = 1
			"off_in_3rd":
				off_in = 3
				on = car.gearbox.gear == 3 and v > 0.2 and mph < 6.0
			"crawl":
				on = mph < 14.0
				if mph < 13.0 and r.brake <= 0.0: _fast(r, 11.0)
				elif r.brake <= 0.0: r.throttle = 0.0; r.brake = 0.15
			"kerb":
				a.lift = "-1.7"
				if coach.last_frame.has("kerb") or int(coach.last_frame.get("wheels_up", 0)) > 0: fin[n] = true
			"too_high_gear":
				on = car.gearbox.gear == 5
				if not _room(): continue
				if mph < 11.0: slow_ = true            # then a steady foot on the gas
				r.brake = 0.0 if slow_ else 0.2
				r.throttle = 0.45 if slow_ else 0.0
				r.gear = 5
				r.clutch = 0.0 if on else 1.0
			"no_mirror_slowing":
				_blind()
				on = s > 2885.0 and (mph > 20.0 or tried.has(n))
				if on:
					r.throttle = 0.0
					r.brake = 0.30
					if mph < 10.0: fin[n] = true
			"stall_moving_off":
				on = step in ["bite", "pull"] and v < 0.5
				if stalls > 0:
					fin[n] = true
					on = false
				if on:
					r.clutch = 0.0
					r.throttle = 0.0
					r.handbrake = false
					if not car.gearbox.running: fin[n] = true
			"revs":
				on = v < 0.05 and step in ["stand"]
				if on:
					r.throttle = 0.9
					r.gear = 0
			"handbrake_moving":
				on = mph > 10.0 or tried.has(n)
				if on: r.handbrake = true
			"stall_stopping":
				on = v < 2.2 and v > 0.1 and r.brake > 0.0
				if on: r.clutch = 0.0
				if tried.has(n) and not car.gearbox.running: fin[n] = true
			"too_low_gear":
				on = mph > 24.0 or tried.has(n)
				if on:
					r.gear = 1
					r.throttle = 0.0
					r.brake = 0.0
					r.clutch = 1.0 if car.gearbox.gear != 1 else 0.0
		if not on: continue
		_did(n)
		if a.has("why") and int(spent.get(n, 0.0) + dt) > int(spent.get(n, 0.0)): _why(n)
		spent[n] = spent.get(n, 0.0) + dt
		var most: float = {"neutral": 6.0, "clutch_coast": 6.0, "out_of_lane": 9.0, "hesitate": 6.5, "handbrake_on": 6.0, "crawl": 45.0, "too_high_gear": 14.0, "revs": 4.0, "handbrake_moving": 0.6, "speeding": 7.0, "stay_in_1st": 14.0, "too_low_gear": 2.0, "kerb": 6.0}.get(n, 999.0)
		if spent[n] >= most: fin[n] = true
	car.set_robot(r)


## --why: the marking's own timers, once a second during a mistake.
func _why(n: String) -> void:
	var f: Dictionary = coach.last_frame
	var det = coach.detectors
	print("WHY %s t=%.1f s=%.0f mph=%.1f v=%.2f accel=%.2f slope=%.3f sensible=%.0f blocked=%s lead=%s next=%s crawl=%.1f ride=%.1f parked=%.1f meet=%.1f haz=%.1f manual=%s run=%s go=%s" % [n, det.t, s, car.speed_mph, car.speed, f.get("accel", 0.0), f.get("slope", 0.0), f.get("sensible", 0.0), f.get("blocked"), f.get("lead", {}), str(det._next_event(150.0, 80.0)).left(80), det.hold.get("crawl", 0.0), det.t - det._ride_t, det.t - det._parked_t, det.t - det._meet_t, det.t - det._haz_t, f.get("manual"), det.manual._run if "manual" in det else "?", det.manual._go if "manual" in det else "?"])


## Metres from the nose to the next give-way line.
func nose_gap() -> float: return line.gives[give].s - nose if give < line.gives.size() else 999.0


func _done(how: String) -> void:
	var rest_: Array = coach.ledger.faults.duplicate()
	var bad := 0
	for m in _plan():
		if not tried.has(m[0]):
			note("careless.txt", "never came up  %s" % m[0])
			continue
		var at: Array = tried[m[0]]
		var got: Array = rest_.filter(func(f): return not f.estimate and "%s/%s" % [f.heading, f.kind] in m[3] and f.t > at[0] - 12.0 and (f.t < at[0] + 45.0 or m[0] == "wrong_answer"))
		if got.is_empty():
			bad += 1
			note("careless.txt", "NOT MARKED     %s at t=%.0f s=%.0f, expected %s" % [m[0], at[0], at[1], m[3]])
		else:
			rest_.erase(got[0])
			note("careless.txt", "marked         %s -> %s %s/%s t=%.0f s=%.0f %s" % [m[0], got[0].severity, got[0].heading, got[0].kind, got[0].t, got[0].s, got[0].why])
	for f in rest_: note("careless.txt", "%s  %s %s/%s t=%.0f s=%.0f %s | sure %s" % ["repeat rule   " if f.estimate else "NOT MEANT     ", f.severity, f.heading, f.kind, f.t, f.s, f.why, f.get("sure", true)])
	note("careless.txt", "missed %d, not meant %d" % [bad, rest_.filter(func(f): return not f.estimate).size()])
	super(how)