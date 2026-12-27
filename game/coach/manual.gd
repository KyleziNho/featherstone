extends RefCounted
## Marking for the manual car. Only runs when the frame has `manual` (INPUTS.md, "GEARBOX"), and only for the parts
## the chosen help level leaves to the learner: manual.learner {clutch, gears, handbrake, start}.
## Where a fault is written down follows DVSA DT1 12.02. How bad it is follows DT1 11. Our own numbers are labelled estimates.

const PARTS := {"control_clutch": ["clutch"], "control_gears": ["gears", "clutch"], "control_accelerator": ["clutch"], "control_parking_brake": ["handbrake"],
	"move_off_control": ["clutch", "handbrake", "gears"], "precautions": ["start"]}

var d: RefCounted                 ## detectors.gd
var m := {}
var mine := {}                    ## what the learner does: clutch, gears, handbrake, start
var gear := 0
var stalls := 0
var _set := "-"
var _first := true
var _still_t := -999.0            ## when we came to a stand
var _was_still := false
var _go := {}                     ## the move-off in progress
var _place := "stand:0"           ## one id per place we stopped at
var _n := 0
var _stall := {}                  ## the last one, until we are moving again
var _run := {}                    ## running timers
var _shift := {}                  ## the last gear change
var _coast_n := 0
var _gear_n := 0
var _roll := 0.0
var _fwd := 0.0
var _rolled_near := false
var _rolled_made := false
var _change_said := -99.0
var _bang := {}
var _hb := true
var _hand := {}                   ## the last time it drove against the handbrake: {t, e}
var _foot_t := -99.0              ## last time the foot brake was on
var _held_t := -99.0              ## last time a brake was on
var _est_t := -99.0               ## last time an emergency stop was on
var _down_lat := 0.0
var _knocked := false             ## a crash, or nobody driving, brought us to this stand: its gear and its stall are not a new mistake
var _down_t := -99.0              ## last time the head was down at the lever


func setup(det: RefCounted) -> void: d = det

## The car was on its own: whatever was under way is forgotten, and the gear it stopped in was not chosen.
func nobody_drove() -> void:
	_run.clear()
	_go = {}
	_shift = {}
	_stall = {}
	_bang = {}
	_hand = {}
	_roll = 0.0
	_fwd = 0.0
	_first = true
	_knocked = true

func _held(name: String, yes: bool) -> float:
	_run[name] = _run.get(name, 0.0) + d.f.dt if yes else 0.0
	return _run[name]

func _does(part: String) -> bool: return bool(mine.get(part, false))
func _num(k: String, other: float) -> float: return float(d.f.get(k, other))

## Holding up or endangering someone turns a control fault into a serious one (DT1: gears).
func _affects() -> bool:
	var b: Dictionary = d.f.get("behind", {})
	return not b.is_empty() and b.get("held", false) and float(b.gap) < maxf(d.v * 1.5, 4.0)

func _event() -> String:
	var j: Dictionary = d._junction()
	return j.e.id if not j.is_empty() else _place


func step() -> void:
	if not d.estop.is_empty(): _est_t = d.t
	m = d.f.get("manual", {})
	if m.is_empty(): return
	if m.get("checking", false):      # the controls check, not driving
		_run.clear()
		_go = {}
		_shift = {}
		_roll = 0.0
		_fwd = 0.0
		gear = int(m.gear)
		_hb = bool(m.get("handbrake", false))
		return
	mine = m.get("learner", {})
	if str(mine) != _set:
		_set = str(mine)
		d.led.set_car("manual", str(m.get("help", "")), mine, PARTS)
	if _first:
		_first = false
		gear = int(m.gear)
		_hb = bool(m.get("handbrake", false))
	var clutch := float(m.get("clutch", 0.0))             # 1 = pedal right down
	var hb := bool(m.get("handbrake", false))
	var vv := float(d.f.v)
	var still: bool = d.v < 0.15
	if still and not _was_still:
		_n += 1
		_place = "stand:%d" % _n
		_still_t = d.t
	if d.t - d._hit_t < 2.0: _knocked = true
	elif d.v > 3.0 or gear in [0, 1]: _knocked = false
	if _num("brake", 0.0) > 0.05: _foot_t = d.t
	_shifts(clutch)
	_starting(clutch)
	_stalling(still)
	_moving(clutch, hb, still, vv)
	_rolling(clutch, hb, vv)
	_brake(hb)
	_coasting(clutch, still)
	_wrong_gear(clutch)
	_unsuited(clutch)
	_revs(clutch, still)
	_was_still = still


# --- Stalling ------------------------------------------------------------------------

func _stalling(still: bool) -> void:
	if not _stall.is_empty():
		# What came of it? Someone had to react, or people were held up for a long time.
		if d.t - _stall.t < 8.0:
			for c in d.f.get("conflicts", []): if float(c.get("decel", 0.0)) >= d.th.conflict_ignore and str(c.get("rule", "")) == "": _stall.bad = true
		if _held("stalled", still and d.f.get("behind", {}).get("held", false) and not d.f.get("blocked", false)) > d.th.stall_hold: _stall.bad = true
		if _stall.bad and not _stall.told:
			_stall.told = true
			d._mark(_stall.h, _stall.k, "serious", _stall.e, _stall.root, "Others were affected.")
		if d.v > 3.0: _stall = {}
	if not m.has("stall") or not _does("clutch"): return
	# Told to stop as fast as possible: the clutch is not what is being tested.
	if d.t - _est_t < 3.0: return
	# Nor when a crash stopped the car: that is one mistake, and it is marked as the crash.
	if d.t - d._hit_t < 3.0: return
	if not _bang.is_empty(): return
	stalls += 1
	var h := "move_off_control"
	var k := "stall"
	var e := _event()
	if not d.man.is_empty():
		h = d.MAN[d.man.get("type", "reverse_bay")] + "_control"
		e = str(d.man.get("id", e))
	elif not bool(m.stall.get("moving_off", still or not _go.is_empty())):
		h = "control_clutch"
		k = "stop"
	# Stalling again before getting away is another stall, not the same one.
	var root := "stall" if _stall.is_empty() else "stall%d" % stalls
	if not _stall.is_empty(): e = "%s:%d" % [e, stalls]
	# It drove against the handbrake and that killed it: one mistake, already marked under the same heading.
	if h == "move_off_control" and not _hand.is_empty() and d.t - _hand.t < 5.0:
		k = "handbrake"
		e = _hand.e
		root = "handbrake"
	d.led.chance(h, e)
	var many: bool = stalls >= int(d.th.stall_many)
	d._mark(h, k, "serious" if many else "driving", e, root, "%d stalls in one drive. DVSA says repeated stalling, the number is a game estimate." % stalls if many else "")
	_stall = {"t": d.t, "h": h, "k": k, "e": e, "root": root, "bad": false, "told": false}
	_held("stalled", false)
	_go = {}


## Starting the engine in gear with the clutch up (DT1: precautions).
func _starting(clutch: float) -> void:
	if not _bang.is_empty():
		if d.t - _bang.t > 2.0: _bang = {}
		elif d.v > 0.3 and not _bang.told:
			var j: Dictionary = d._junction()
			if float(d.f.get("lead", {}).get("gap", 99.0)) < 1.5 or (not j.is_empty() and j.crossed):
				_bang.told = true
				d._mark("precautions", "ingear", "serious", _bang.id, "start", "It jumped forward.")
	if not m.has("start") or not _does("start"): return
	_n += 1
	var id := "start:%d" % _n
	d.led.chance("precautions", id)
	if not bool(m.start.get("in_gear", gear != 0)) or bool(m.start.get("clutch_down", clutch > 0.7)): return
	_bang = {"t": d.t, "id": id, "told": false}
	d._mark("precautions", "ingear", "driving", id, "start")


# --- Moving off, rolling and the handbrake ------------------------------------------------

func _moving(clutch: float, hb: bool, still: bool, vv: float) -> void:
	if not d.man.is_empty() or d.f.get("reverse", false) or gear < 0:
		_go = {}
		return
	var gas := _num("throttle", 0.0)
	if _held("nogear", still and _does("gears") and gear == 0 and clutch < 0.3 and gas > 0.3 and m.get("running", true)) > d.th.no_gear:
		d.led.chance("move_off_control", _event())
		d._mark("move_off_control", "nogear", "driving", _event(), "nogear")
	# Gas and clutch up against the handbrake: the car hardly moves, but it is moving off with it on.
	# Waiting on the bite is right, so the car must creep or the clutch be right up.
	if _held("pushing", hb and _does("handbrake") and gear > 0 and vv < 1.0 and gas > 0.25 and m.get("running", true) and (vv > 0.05 or clutch < 0.2)) > d.th.hand_try:
		_hand = {"t": d.t, "e": _event()}
		d.led.chance("move_off_control", _hand.e)
		d._mark("move_off_control", "handbrake", "driving", _hand.e, "handbrake")
	if _go.is_empty():
		if _still_t > -900.0 and vv > 0.5 and gear > 0:
			_go = {"e": _event(), "up": _num("slope", 0.0), "hb": 0.0, "bad": false}
			d.led.chance("move_off_control", _go.e)
			if _does("gears") and gear >= int(d.th.high_start) and not _knocked: _off_bad("highgear")
		return
	if hb and vv > 0.5: _go.hb += d.f.dt
	if _go.hb > d.th.hand_on and _does("handbrake"):
		_hand = {"t": d.t, "e": _go.e}
		_off_bad("handbrake")
	if still: _go = {}
	elif d.mph > 8.0:
		var ok: bool = not _go.bad and _does("clutch") and _stall.is_empty() and not d.led.missed(_go.e, "roll") and not d.led.missed(_go.e, "stall") and not m.get("hill_hold", false)
		if ok and _go.up > d.th.hill: d.good.emit("hill_start", "hill:%d" % _n)
		_go = {}
		_still_t = -999.0


func _off_bad(kind: String) -> void:
	_go.bad = true
	d._mark("move_off_control", kind, "driving", _go.e, kind)


## Rolling with nothing holding the car: backwards in a forward gear or neutral, or forwards in neutral from a stand.
func _rolling(clutch: float, hb: bool, vv: float) -> void:
	if m.get("hill_hold", false) or not d.man.is_empty() or d.f.get("reverse", false) or gear < 0 or not (_does("clutch") or _does("handbrake")):
		_roll = 0.0
		_fwd = 0.0
		return
	var gas := _num("throttle", 0.0)
	if hb or _num("brake", 0.0) > 0.05: _held_t = d.t
	if vv < -0.02: _roll += -vv * d.f.dt
	elif vv > 0.1 or d.v < 0.02: _roll = 0.0
	if _roll > d.th.roll_back:
		var b: Dictionary = d.f.get("behind", {})
		var close: bool = float(b.get("gap", 99.0)) < d.th.roll_near
		# Only the one behind us can have reacted to it. Somebody braking elsewhere has another reason.
		var made: bool = not b.is_empty() and d.f.get("conflicts", []).any(func(c): return str(c.id) == str(b.get("id", "")) and str(c.get("rule", "")) == "")
		var near: bool = close or made
		# Trying to go is moving off. Just standing there means nothing was holding it.
		# So is letting the brakes off in gear a moment ago.
		var going: bool = gas > 0.05 or (gear > 0 and (clutch < 0.95 or d.t - _held_t < 2.5))
		var h := "move_off_control" if going or not _does("handbrake") else "control_parking_brake"
		d.led.chance(h, _event())
		d._mark(h, "rollback" if h == "move_off_control" else "roll", "serious" if near or _roll > d.th.roll_far else "driving", _event(), "roll")
		_rolled_near = _rolled_near or close
		_rolled_made = _rolled_made or made
		d.led.words[_event() + "/roll"] = "Rolled back %s%s" % [_far(_roll), ". The car behind had to react" if _rolled_made else " towards the car behind" if _rolled_near else ""]
	else:
		_rolled_near = false
		_rolled_made = false
	if _does("handbrake") and vv > 0.02 and d.v < 3.0 and gear == 0 and not hb and gas < 0.05 and _num("brake", 0.0) < 0.05 and _still_t > -900.0: _fwd += vv * d.f.dt
	else: _fwd = 0.0
	if _fwd > d.th.roll_forward:
		d.led.words[_event() + "/roll"] = "Rolled forward %s" % _far(_fwd)
		d._mark("control_parking_brake", "roll", "serious" if float(d.f.get("lead", {}).get("gap", 99.0)) < 1.0 else "driving", _event(), "roll")


static func _far(m: float) -> String: return "%d cm" % (roundi(m * 10.0) * 10) if m < 0.95 else "%.1f m" % m


func _brake(hb: bool) -> void:
	if hb and not _hb and _does("handbrake"):
		_n += 1
		var id := "hand:%d" % _n
		d.led.chance("control_parking_brake", id)
		if d.v > d.th.hand_early: d._mark("control_parking_brake", "moving", "serious" if _affects() else "driving", id, "hand")
	_hb = hb


# --- Gears and clutch on the move ------------------------------------------------------------

func _shifts(clutch: float) -> void:
	var g := int(m.gear)
	if _num("pitch", 0.0) < -d.th.look_down and d.f.get("look_ok", false):
		if d.t - _down_t > 0.5: _down_lat = _num("lat", 0.0)      # where the car was when the eyes went down
		_down_t = d.t
	if g != gear:
		if g == 0: _shift = {"t": d.t, "via": gear, "live": false}
		else:
			_gear_n += 1
			# Through neutral is part of the same change.
			var from: int = int(_shift.get("via", 0)) if gear == 0 and d.t - _shift.get("t", -99.0) < 4.0 else gear
			_shift = {"t": d.t, "from": from, "to": g, "id": "gear:%d" % _gear_n, "hurt": false, "peak": 0.0, "up": -1.0, "mph": d.mph, "live": d.v > 2.0 and from > 0 and g > 0}
			if _shift.live: d.led.chance("control_gears", _shift.id)
		gear = g
	if not _shift.get("live", false): return
	# Eyes on the lever while the car wanders across the lane.
	if _does("gears") and d.t - _shift.t < 2.0 and _down_t >= _shift.t - 1.0 and d.f.has("lat") and absf(float(d.f.lat) - _down_lat) > d.th.look_drift and absf(float(d.f.lat)) > d.th.map_error \
		and d._next_event(40.0, 15.0).is_empty() and d.t - maxf(d._parked_t, d._ride_t) > 4.0: d._mark("control_gears", "looked", "driving", _shift.id, "gearlook")
	if _shift.up < 0.0:
		if clutch < 0.3: _shift.up = d.t
		elif d.t - _shift.t > 6.0: _shift.live = false
		return
	# The moment the clutch is back up.
	var push := _num("accel", 0.0)
	if d.t - _shift.up < 0.8:
		_shift.hurt = _shift.hurt or _affects()
		# Slowing left over from the foot brake is not the gear.
		if d.t - _foot_t > 0.3: _shift.peak = maxf(_shift.peak, -push if push < 0.0 else push - 1.5)
		return
	_shift.live = false
	d.led.chance("control_clutch", _shift.id)
	# When the clutch works itself its roughness is not the learner's. Too low is about 12 mph for each gear (estimate).
	var theirs: bool = _does("clutch") or _shift.to > _shift.from or _shift.mph > 12.0 * _shift.to
	if _shift.peak > d.th.jolt and theirs:
		if _shift.to < _shift.from and _does("gears"): d._mark("control_gears", "low", "serious" if _shift.hurt else "driving", _shift.id, "gear", "The gear slowed you suddenly.")
		elif _does("clutch"): d._mark("control_clutch", "jerk", "driving", _shift.id, "gear")
	elif _does("clutch") and _does("gears") and _shift.to > _shift.from and _suits() and _down_t < _shift.t - 1.0 and d.t - _change_said > 25.0:
		_change_said = d.t
		d.good.emit("gear_change", _shift.id)


func _lug() -> float: return float(m.get("lug_rpm", d.th.lug_rpm))
func _high() -> float: return float(m.get("high_rpm", d.th.high_rpm))
func _suits() -> bool: return float(m.get("rpm", 2000.0)) > _lug() * 1.1 and float(m.get("rpm", 2000.0)) < _high()


func _coasting(clutch: float, still: bool) -> void:
	# Clutch down just before stopping is right. So is the moment of a change.
	var stopping: bool = _num("brake", 0.0) > 0.05 and d.mph < d.th.coast_stop
	var free: bool = (clutch > 0.8 and _does("clutch")) or (gear == 0 and _does("gears"))
	var on: bool = free and not still and d.mph > d.th.coast_mph and not stopping and d.estop.is_empty() and d.man.is_empty()
	if on and _run.get("coast", 0.0) == 0.0: _coast_n += 1
	if _held("coast", on) > d.th.coast_s: d._mark("control_gears", "coast", "driving", "coast:%d" % _coast_n, "coast")


func _wrong_gear(clutch: float) -> void:
	var r := float(m.get("rpm", 0.0))
	var on: bool = _does("gears") and gear > 0 and clutch < 0.3 and d.v > 1.5 and r > 0.0 and d.man.is_empty() and d.estop.is_empty()
	# Struggling: gas on in too high a gear.
	# When the clutch works itself it slips and hides the struggle, so go by the gears that suit the speed.
	var low: bool = r < _lug() if _does("clutch") else gear > int(m.get("sensible", [1, 9])[1]) + 2
	if _held("lug", on and gear >= 2 and low and _num("throttle", 0.0) > 0.3) > d.th.gear_hold: d._mark("control_gears", "high", "serious" if _affects() else "driving", "gear:%d" % _gear_n, "gear", "The engine was struggling." if _does("clutch") else "Too high for this speed.")
	# Plenty of gas and still losing speed: a lower gear would pull. (Small engines do this well above labouring revs.)
	if _held("fade", on and gear >= 3 and r < d.th.pull_rpm and _num("throttle", 0.0) > 0.7 and _num("accel", 0.0) < -0.1 and _num("brake", 0.0) < 0.05) > d.th.gear_hold: d._mark("control_gears", "high", "serious" if _affects() else "driving", "gear:%d" % _gear_n, "gear", "It lost speed uphill. A lower gear pulls better." if _num("slope", 0.0) > 0.02 else "It lost speed. A lower gear pulls better.")
	# Screaming along at a steady speed. A steep hill or a strong pull explains it.
	var why: bool = absf(_num("slope", 0.0)) > d.th.hill or _num("accel", 0.0) > d.th.still_pulling or gear >= int(m.get("gears", 6))
	if _held("high", on and not why and r > minf(_high(), d.th.high_rpm)) > d.th.gear_hold * 2.0: d._mark("control_gears", "stayed", "driving", "gear:%d" % _gear_n, "gear")


## Clearly the wrong gear, though the engine copes: fifth at 16 mph on a little gas, or first long after second would do.
func _unsuited(clutch: float) -> void:
	var on: bool = _does("gears") and gear > 0 and clutch < 0.3 and d.man.is_empty() and d.estop.is_empty() and _num("brake", 0.0) < 0.05 and absf(_num("slope", 0.0)) < d.th.hill
	var top := int(m.get("sensible", [1, 9])[1])
	if _held("toohigh", on and d.v > 1.5 and gear >= top + 3 and _num("throttle", 0.0) > 0.03) > d.th.gear_long: d._mark("control_gears", "high", "serious" if _affects() else "driving", "gear:%d" % _gear_n, "gear", "Too high for this speed.")
	var slow: bool = not d._next_event(60.0, 15.0).is_empty() or float(d.f.get("lead", {}).get("gap", 99.0)) < 15.0 or d.f.get("reverse", false)
	if _held("first", on and gear == 1 and d.mph > d.th.first_mph and not slow and _num("throttle", 0.0) > 0.03) > d.th.first_s: d._mark("control_gears", "stayed", "driving", "gear:%d" % _gear_n, "gear")


## Revving hard with nothing connected.
func _revs(clutch: float, still: bool) -> void:
	if not _does("clutch") or not still: return
	d.led.chance("control_accelerator", _place)
	if _held("revs", m.get("running", true) and float(m.get("rpm", 0.0)) > _high() and (gear == 0 or clutch > 0.8)) > 1.0: d._mark("control_accelerator", "revs", "driving", _place, "revs")
