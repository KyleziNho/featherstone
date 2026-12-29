class_name RingTicks
extends RefCounted
## Mirrors, signal, lane, speed, look: how each went, in the order it is taught. Read from the examiner's own sheet and
## nothing else, so a tick and a mark can never say different things. What could not be judged is left out.

const ORDER := [["mirrors", "Mirrors"], ["signals", "Signal"], ["lane", "Lane"], ["speed", "Speed"], ["look", "Look"], ["go", "Go"]]
const MIRRORS := ["mirrors_signal", "mirrors_direction", "mirrors_speed"]


## {name: true or false}. What did not come up is not in it.
static func judged(ledger: RefCounted, id := "ring") -> Dictionary:
	var got := {}
	for c in ledger.checks(id): got[c.id] = c.ok
	# The changes of lane on the way there are marked under names of their own. Their mirrors belong here too.
	for h in MIRRORS: if ledger.misses.get(h, {}).keys().any(func(k): return str(k).begins_with("lane:")): got.mirrors = false
	return got


## [[name, true or false], ...] as taught, for the page.
static func row(got: Dictionary) -> Array: return ORDER.filter(func(q): return got.get(q[0]) != null).map(func(q): return [q[1], got[q[0]]])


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
