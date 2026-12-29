class_name RingTicks
extends RefCounted
## Mirrors, signal, lane, speed, look: how each went, in the order it is taught. Read from the examiner's own sheet and
## nothing else, so a tick and a mark can never say different things. What could not be judged gets no tick and no cross.

const ALL := [["Mirrors", ["mirrors_signal", "mirrors_direction", "mirrors_speed"]], ["Signal", ["signals_necessary", "signals_correctly", "signals_timed"]],
	["Lane", ["position_lane"]], ["Speed", ["junction_speed"]], ["Look", ["junction_obs"]]]


## [[name, true, false or null], ...]
static func of(ledger: RefCounted, id := "ring") -> Array:
	return ALL.map(func(q): return [q[0], _one(ledger, q[1], id)])


static func _one(ledger: RefCounted, heads: Array, id: String) -> Variant:
	# Only what belongs to the roundabout, and the changes of lane before it: not how the lane was kept on the road there.
	var some := func(d: Dictionary) -> bool: return heads.any(func(h): return d.get(h, {}).keys().any(func(k): return str(k).trim_suffix(":out") == id or str(k).begins_with("lane:")))
	if some.call(ledger.misses): return false
	if some.call(ledger.unsure) or not some.call(ledger.chances): return null
	return true


## The signal on the way in, when a go ends at the line: the examiner only marks it at the exit. His own notes, his own limits.
static func signal_in(det: RefCounted, e: Dictionary) -> Variant:
	var j: Dictionary = det.act.get(e.id, {})
	if j.is_empty() or not j.crossed: return null
	var want := str(e.signalOn)
	var other: Dictionary = j.on.get({"left": "right", "right": "left"}.get(want, ""), {})
	if want == "none": return j.at_line == 0 or j.on.get("left" if j.at_line < 0 else "right", {}).get("secs_near", 0.0) <= det.th.wrong_hold
	var on: Dictionary = j.on.get(want, {})
	if other.get("secs_near", 0.0) > det.th.wrong_hold or on.is_empty() or on.s > float(e.sLine) or on.last_s < float(e.sLine) - 6.0: return false
	return not (j.cross_t - on.t < det.th.signal_early_s and float(e.sLine) - on.s < det.th.signal_early_m)
