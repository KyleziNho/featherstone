class_name DriveRecorder
extends RefCounted
## Ten lines a second of what the hands did, so a bad drive can be looked into afterwards.
## user://drive-trace.csv, and the one before it as drive-trace-old.csv. Never more than about
## 5 MB in all, roughly an hour and a half. It stays on this computer.
##
## grip, trigger and sticks are the biggest seen since the last line, so a quick squeeze is not missed.
## rim_* is metres from hand to rim, -1 when the hand cannot be seen. held: 0 no, 1 with L1 or R1,
## 2 by itself because no grip ever arrived.
##
## Reading it. grip_l and grip_r stay 0.00 for the whole drive: the buttons never arrive (SteamVR binding).
## grip above 0.35 with held 0 and rim over 0.20: squeezed, but out of reach. held 1 and wheel_deg moving
## with it: it did hold, and the player could not tell.

const PATH := "user://drive-trace.csv"
const OLD := "user://drive-trace-old.csv"
const MAX_BYTES := 2500000
const HEAD := "t,mph,wheel_deg,steer,go,brake,source,grip_l,grip_r,trig_l,trig_r,lx,ly,rx,ry,rim_l,rim_r,held_l,held_r"

var path := PATH
var old := OLD
var max_bytes := MAX_BYTES
var _f: FileAccess
var _t := 0.0
var _wait := 0.0
var _max := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
var _held := ["0", "0"]


func update(dt: float, car: PlayerCar, grab: WheelGrab, grips: Array[float], triggers: Array[float], sticks: Array[Vector2], pos: Array[Vector3], seen: Array[bool], auto := false) -> void:
	_t += dt
	_wait += dt
	var now := [grips[0], grips[1], triggers[0], triggers[1], sticks[0].x, sticks[0].y, sticks[1].x, sticks[1].y]
	for i in 8: if absf(now[i]) > absf(_max[i]): _max[i] = now[i]
	var changed := false
	for i in 2:
		var h := "0" if not grab.held[i] else "2" if auto else "1"
		changed = changed or h != _held[i]
		_held[i] = h
	if _wait < 0.1 and not changed: return      # taking hold and letting go get their own line
	_wait = 0.0
	if not _open(): return
	var l := PackedStringArray(["%.2f" % _t, "%.1f" % car.speed_mph, "%.1f" % grab.angle, "%.3f" % car.steer, "%.2f" % car.throttle, "%.2f" % car.brake, car.input.source])
	for x in _max: l.append("%.2f" % x)
	for i in 2: l.append("%.3f" % grab.rim_distance(pos[i]) if seen[i] else "-1")
	l.append_array(PackedStringArray(_held))
	_f.store_line(",".join(l))
	_max.fill(0.0)
	if int(_t) % 5 == 0: _f.flush()


func _open() -> bool:
	if _f and _f.get_position() < max_bytes: return true
	if _f == null and FileAccess.file_exists(path):
		_f = FileAccess.open(path, FileAccess.READ_WRITE)       # carry on after the last drive
		if _f: _f.seek_end()
	if _f and _f.get_position() >= max_bytes:
		_f.close()
		_f = null
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(old))
	if _f == null: _f = FileAccess.open(path, FileAccess.WRITE)
	if _f == null: return false
	_f.store_line("# drive " + Time.get_datetime_string_from_system())
	_f.store_line(HEAD)
	return true
