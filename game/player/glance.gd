class_name Glance
extends RefCounted
## Counts quick looks. A look counts when the head has been in one zone for about 0.15 s.
## It does not have to be still. (The 0.55 s in learn_coach.gd is only for measuring angles.)

const LONG := 0.15               ## seconds. Tune with the "glance" lines in headset-test.log
const KEEP := 6                  ## visits remembered for each zone

signal left_zone(zone: String, secs: float)

var visits := {}                 ## zone -> [{from, to}] that were long enough, oldest first
var _now := {}                   ## zone -> {from, to} going on


func clear() -> void:
	visits.clear()
	_now.clear()


## zones: everything the head points at in this tick. t is the end of the tick, dt its length.
func update(t: float, dt: float, zones: Array) -> void:
	for z in _now.keys():
		if zones.has(z): continue
		left_zone.emit(z, _now[z].to - _now[z].from)
		_now.erase(z)
	for z in zones:
		if not _now.has(z): _now[z] = {"from": t - dt, "to": t, "ok": false}
		var v: Dictionary = _now[z]
		v.to = t
		if not v.ok and v.to - v.from >= LONG - 0.001:
			v.ok = true
			if not visits.has(z): visits[z] = []
			visits[z].append(v)
			if visits[z].size() > KEEP: visits[z].pop_front()


## The latest counted look at a zone that was still going at `since` and had begun by `by`. {} if none.
func find(zone: String, since: float, by: float) -> Dictionary:
	var list: Array = visits.get(zone, [])
	for i in range(list.size() - 1, -1, -1):
		if list[i].to >= since and list[i].from <= by: return list[i]
	return {}