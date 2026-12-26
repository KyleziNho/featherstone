class_name RewardRules
extends RefCounted
## Decides what to praise. It never judges by itself: it reads the examiner's own detectors
## (coach/detectors.gd) just after they have run, and praises a look only when they can no longer
## mark that look as missed. If it is unsure, it says nothing.
##
## Each reward carries claims: {heading, event, at}. at = -1 means "never marked for this event";
## otherwise "not marked for the action that began at this time". test/rewards.gd checks them.
##
## Not praised, because the game cannot really see it: lane choice when the real arrows are not
## known, looking round while parking, driving past people at side roads. Speed is never praised.

signal look_good(side: String, claims: Array)       ## side: left, right or rear
signal praise(words: String, waited: bool)
signal changed

const SETTLE := 3.0              ## after a junction, so late marks arrive first
const GIVE_UP := 15.0
const WAITED := 1.5              ## seconds stopped for others that count as waiting

var det: RefCounted              ## the examiner's detectors, only read
var glance := Glance.new()
var looks := 0
var clean := 0
var junctions := 0
var waits := 0
var paused := false
var _t := -99.0
var _done := {}
var _used: Array = []            ## looks already rewarded
var _sig := {}
var _ind := 0
var _ind_t := -99.0
var _brk_t := -99.0
var _go_id := ""
var _lane := ""
var _seen := {}                  ## junctions in progress
var _pend: Array = []
var _last_words := ""
var _rng := RandomNumberGenerator.new()


func setup(detectors: RefCounted) -> void:
	det = detectors
	_rng.randomize()
	_done["lane:%d" % det._n] = true


func on_fault(_f: Dictionary) -> void:
	paused = true                # what was earned stays
	changed.emit()


## f: the same frame the detectors have just had.
func tick(f: Dictionary) -> void:
	if det == null or f.is_empty() or f.t <= _t or det.t != f.t: return
	_t = f.t
	if not f.get("look_ok", false): glance.clear()
	else: glance.update(_t, f.dt, zones(f, det.th.look_deg))
	_signal(f)
	_moving_off()
	_at_line()
	_direction(f)
	_slowing()
	_changing_lane(f)
	_follow(f)
	_settle()


## The mirror or shoulder from look.gd target(), and left or right by the examiner's own angle.
## A mirror look with a smaller turn is not used as a look along the road, though the examiner takes it.
static func zones(f: Dictionary, look_deg: float) -> Array:
	var out := []
	if str(f.get("look", "")) != "": out.append(f.look)
	var yaw := float(f.get("yaw", 0.0))
	if yaw > look_deg: out.append("R")
	if yaw < -look_deg: out.append("L")
	return out


# --- Looks -------------------------------------------------------------------

## A look both sides agree on: long enough here, seen by the examiner, and not rewarded before.
func _look(zone: String, since: float, by: float) -> Dictionary:
	if not det._trust(since) or not det._saw(zone, since): return {}
	var v := glance.find(zone, since, by)
	if v.is_empty(): return {}
	for u in _used: if v.from <= u.to and v.to >= u.from: return {}
	return v


func _reward(v: Dictionary, side: String, claims: Array) -> void:
	_used.append(v)              # still growing if the head has not come back yet
	if _used.size() > 12: _used.pop_front()
	looks += 1
	look_good.emit(side, claims)
	changed.emit()


func _signal(f: Dictionary) -> void:
	var now := int(f.get("ind", 0))
	if now != 0: _ind_t = _t
	if now == _ind: return
	_ind = now
	if now == 0: return
	var from: float = _t - det.th.mirror_before
	var mark: Dictionary = det._brk.get("sig", {})
	_sig = {"t": _t, "side": "left" if now < 0 else "right", "ok": det._any_look(from) and det._trust(from),
		"event": str(mark.event) if mark.get("t", -1.0) == _t else ""}


## Blind spot before moving off. Told as the car moves, because an old look does not count.
func _moving_off() -> void:
	var g: Dictionary = det._go
	if g.is_empty() or g.id == _go_id: return
	_go_id = g.id
	var over := "shoulder_r" if det.parked_side != "right" else "shoulder_l"
	var from: float = g.t - det.th.move_look
	if g.get("shoulder", -99.0) < from: return
	var v := _look(over, from, g.t)
	if not v.is_empty(): _reward(v, "right" if over == "shoulder_r" else "left", [{"heading": "move_off_safely", "event": g.id, "at": -1.0}])


## Looking before the line: right at a roundabout, both ways when joining a road.
func _at_line() -> void:
	for id in det.act:
		var j: Dictionary = det.act[id]
		var e: Dictionary = j.e
		if e.kind == "crossing" or j.crossed or j.t30 < 0.0 or _done.has("line:" + id) or not _must_look(e): continue
		var r := _look("R", j.t30, _t)
		if r.is_empty(): continue
		var side := "right"
		if e.kind != "roundabout":
			var l := _look("L", j.t30, _t)
			if l.is_empty(): continue
			if l.from > r.from:
				r = l
				side = "left"
		_done["line:" + id] = true
		_reward(r, side, [{"heading": "junction_obs", "event": id, "at": -1.0}])


static func _gives(e: Dictionary) -> bool:
	return e.kind == "roundabout" or str(e.get("control", "none")) in ["giveway", "stop"]


static func _must_look(e: Dictionary) -> bool:
	return (_gives(e) or e.get("emerge", false)) and str(e.get("control", "none")) != "signals" and e.kind != "signals"


## Mirror, then signal, on the side you are going to. Once on the way in and once on the way out.
func _direction(f: Dictionary) -> void:
	if _sig.is_empty() or int(f.get("ind", 0)) == 0 or not _sig.ok: return
	var j: Dictionary = det._junction()
	var want := "left"
	var ev := ""
	var from := -99.0
	var turning := false         # the examiner also wants a mirror for the turn itself
	if j.is_empty():
		if det.stopping.is_empty(): return
		ev = "stop:" + str(det.stopping.id)
	else:
		var e: Dictionary = j.e
		var round: bool = e.kind == "roundabout"
		var on := str(e.get("signalOn", "none")) if round else str(e.get("turn", "ahead"))
		if not j.crossed:
			want = on
			ev = e.id
			if not round:
				if j.t60 < 0.0: return
				from = j.t60
				turning = true
		elif round and not e.get("mini", false) and e.get("signalOff", "left") == "left" and on != "left" and j.has("t_prev"):
			ev = e.id + ":out"
			from = j.t_prev - 2.0
			turning = true
		else: return
	if want != _sig.side or _done.has("dir:" + ev): return
	var v := _look(want, maxf(from, _sig.t - det.th.mirror_before), _t)
	if v.is_empty(): return
	_done["dir:" + ev] = true
	var claims := []
	if _sig.event != "": claims.append({"heading": "mirrors_signal", "event": _sig.event, "at": _sig.t})
	if turning: claims.append({"heading": "mirrors_direction", "event": ev, "at": -1.0})
	_reward(v, want, claims)


## Middle mirror, then brake.
func _slowing() -> void:
	var b: Dictionary = det._brk.get("on", {})
	if b.is_empty() or b.t == _brk_t: return
	_brk_t = b.t
	var v := _look("rear", b.t - det.th.mirror_before, b.t)
	if not v.is_empty(): _reward(v, "rear", [{"heading": "mirrors_speed", "event": b.event, "at": b.t}])


## The examiner has just judged a lane change. It must also have been signalled, so that a change
## in the map's lane count is not taken for one.
func _changing_lane(f: Dictionary) -> void:
	var was := _lane
	_lane = str(f.get("lane", ""))
	var id := "lane:%d" % det._n
	if _done.has(id) or not det.led.chances.get("mirrors_direction", {}).has(id): return
	_done[id] = true
	var order := ["left", "middle", "right"]
	if not was in order or not _lane in order or was == _lane: return
	var side := "right" if order.find(_lane) > order.find(was) else "left"
	if _sig.get("side", "") != side or _t - _ind_t > 4.0: return
	var from: float = _t - det.th.mirror_before - 2.0
	var v := _look(side, from, _t)
	if v.is_empty(): v = _look("shoulder_" + side[0], from, _t)
	if not v.is_empty(): _reward(v, side, [{"heading": "mirrors_direction", "event": id, "at": -1.0}])


# --- Whole junctions -----------------------------------------------------------

func _follow(f: Dictionary) -> void:
	for id in det.act:
		var j: Dictionary = det.act[id]
		var e: Dictionary = j.e
		var zebra: bool = e.kind == "crossing" and str(e.get("type", "")) == "zebra"
		if e.kind == "crossing" and not zebra: continue
		if not _seen.has(id): _seen[id] = {"e": e, "t0": _t, "crossed": false, "still": 0.0, "zebra": zebra, "gap": null}
		var r: Dictionary = _seen[id]
		r.j = j
		var d: float = float(e.get("sLine", e.s)) - det.s
		if d >= 60.0: r.t0 = _t
		if j.crossed:
			if not r.crossed:
				r.crossed = true
				if zebra: r.free = f.get("peds", {}).get(id, "none") == "none"
			continue
		if f.has("gap"): r.gap = f.gap.get("clear", false)
		var held: bool = f.get("peds", {}).get(id, "none") != "none" if zebra else _gives(e) and r.gap == false
		if held and d < 12.0 and det.v < det.th.stop_mph * det.MS: r.still += f.dt
	for id in _seen.keys():
		if det.act.has(id): continue
		var r: Dictionary = _seen[id]
		_seen.erase(id)
		var past: float = det.s - float(r.e.get("sExit", float(r.e.get("sLine", r.e.s)) + 8.0))
		if det.s < 0.0 or past < 0.0 or past > 30.0 or not r.crossed: continue      # wrong turn: nothing is said
		if r.zebra and (r.still < WAITED or not r.free): continue
		if not r.zebra and not (_gives(r.e) or r.e.get("emerge", false) or str(r.e.get("turn", "")) in ["left", "right"]): continue
		if not r.zebra: junctions += 1
		_pend.append({"id": id, "r": r, "t": _t})


func _settle() -> void:
	for p in _pend.duplicate():
		if _t - p.t < SETTLE: continue
		if _dirty(p) or _t - p.t > GIVE_UP:
			_pend.erase(p)
			continue
		if not det._conf.is_empty() or det._left_on >= 0.0: continue      # something is still being judged
		_pend.erase(p)
		var waited: bool = p.r.still >= WAITED
		if waited: waits += 1
		if not p.r.zebra:
			clean += 1
			paused = false
		if det._next_event(30.0).is_empty(): praise.emit(_words(p, waited), waited)
		changed.emit()


## Any mark at this junction, or anything about it the examiner could not tell.
func _dirty(p: Dictionary) -> bool:
	var ids := [p.id, p.id + ":out"]
	var t0: float = p.r.t0
	for w in det.led.faults + det.led._wait:
		if w.event in ids or (w.t >= t0 and (w.t <= p.t or w.root == "signal_after")): return true
	if det.blind_t >= t0: return true
	for h in det.led.unsure:
		if h == "position_lane": continue
		for i in ids: if det.led.unsure[h].has(i): return true
	# Going when the traffic test said no is not marked unless someone reacts, but it is not praised.
	if not p.r.zebra and _gives(p.r.e) and p.r.gap != true: return true
	return p.r.gap == false and not p.r.zebra


func _words(p: Dictionary, waited: bool) -> String:
	var e: Dictionary = p.r.e
	var list := ["Good waiting", "Nicely waited"]
	if not waited:
		if e.kind != "roundabout": list = ["Nice %s turn" % e.turn, "Tidy %s turn" % e.turn] if str(e.get("turn", "")) in ["left", "right"] else ["Good observation"]
		elif str(e.get("lane", "")) == "single" or det.led.chances.get("position_lane", {}).has(p.id):
			list = ["Lovely roundabout", "Great roundabout", "Tidy roundabout"]
		# The lane was not judged, so praise only what was.
		else: list = ["Good observation"] if e.get("mini", false) else ["Good observation", "Well signalled"]
	if list.size() > 1: list.erase(_last_words)
	_last_words = list[_rng.randi_range(0, list.size() - 1)]
	return _last_words


func summary() -> Dictionary:
	return {"looks": looks, "clean": clean, "junctions": junctions, "waits": waits, "paused": paused}


func load_state(d: Dictionary) -> void:
	looks = int(d.get("looks", 0)); clean = int(d.get("clean", 0)); junctions = int(d.get("junctions", 0)); waits = int(d.get("waits", 0))
	paused = d.get("paused", false)
	changed.emit()