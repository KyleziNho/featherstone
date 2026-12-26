class_name GoodMoments
extends Node
## Three more things done well, taken from what the examiner itself measured: a bend at a good speed, slowing in
## good time, and the right lane at a roundabout. If the examiner could not judge it, nothing is said.
## Sent through the examiner's own `good` signal, so they are counted in exam conditions but never shown.

const GENTLE := 0.75             ## of the sideways force that would be marked
const SOFT_BRAKE := 3.0          ## m/s2
const SETTLE := 3.2              ## seconds after a bend, so a late fault still counts

var _coach: Node
var _bend := {}
var _near := {}                  ## junction id -> {fast, slow, hard}
var _v := -1.0


func begin(coach: Node) -> void:
	_coach = coach if coach and "detectors" in coach and coach.detectors else null
	_bend = {}
	_near = {}
	_v = -1.0
	if _coach: _coach.detectors.good.connect(_heard)


func _physics_process(dt: float) -> void:
	if _coach == null or not _coach.running or _coach.examiner.phase != "drive" or _coach.last_frame.is_empty(): return
	if "enabled" in _coach.car and not _coach.car.enabled: return
	step(_coach.last_frame, dt)


func step(f: Dictionary, dt: float) -> void:
	var det: RefCounted = _coach.detectors
	var v := absf(float(f.v))
	var slowing := (_v - v) / dt if _v >= 0.0 and dt > 0.0 else 0.0
	_v = v
	for id in det.act:
		var j: Dictionary = det.act[id]
		if not _near.has(id): _near[id] = {"fast": v, "slow": v, "hard": 0.0}
		if j.crossed: continue
		var n: Dictionary = _near[id]
		n.fast = maxf(n.fast, v)
		n.slow = v                         # as it crosses the line
		n.hard = maxf(n.hard, slowing)
	_bends(f, det, v)


func _bends(f: Dictionary, det: RefCounted, v: float) -> void:
	var id := "bend:%d" % int(det.hold.get("bend_id", 0.0))
	var on: bool = det.t - det._bend_t < 0.05
	if on and id != "bend:0" and _bend.get("id", "") != id:
		_bend = {"id": id, "t": det.t, "peak": 0.0, "slow": 99.0, "ok": det.act.is_empty() and det.stopping.is_empty() and det.estop.is_empty()}
	if _bend.is_empty(): return
	if on:
		_bend.peak = maxf(_bend.peak, absf(float(f.get("lat_accel", 0.0))))
		_bend.slow = minf(_bend.slow, v * 2.23694)
		if not det.act.is_empty() or float(f.get("wrong_side", 0.0)) > 0.3 or float(f.get("s", -1.0)) < 0.0 or not f.has("sensible"): _bend.ok = false
		elif _bend.slow < float(f.sensible) * 0.6: _bend.ok = false      # crawling round is safe, but not the skill
	elif det.t - det._bend_t > SETTLE:
		var b := _bend
		_bend = {}
		if b.ok and b.peak < det.th.lat_driving * GENTLE and not det._praised.has("corner/" + b.id) and not _trouble(b.t - 2.0):
			det._praised["corner/" + b.id] = true
			det.good.emit("corner", b.id)


## Anything at all marked, or about to be, since then.
func _trouble(since: float) -> bool:
	var led: RefCounted = _coach.ledger
	return led._wait.any(func(w): return w.last >= since) or led.faults.any(func(w): return w.last >= since)


## The examiner has just called a junction clean: which part of it was worth saying?
func _heard(kind: String, id: String) -> void:
	if not kind.begins_with("clean_"): return
	var led: RefCounted = _coach.ledger
	var n: Dictionary = _near.get(id, {})
	_near.erase(id)
	if not n.is_empty() and n.fast > 8.0 and n.slow < n.fast * 0.65 and n.hard < SOFT_BRAKE and _judged(led, "junction_speed", id): _coach.detectors.good.emit("slowed", id)
	if kind == "clean_roundabout" and _judged(led, "position_lane", id): _coach.detectors.good.emit("lane", id)


static func _judged(led: RefCounted, heading: String, id: String) -> bool:
	return led.chances.get(heading, {}).has(id) and not led.unsure.get(heading, {}).has(id) and not led.misses.get(heading, {}).has(id)
