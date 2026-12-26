class_name Rewards
extends Node
## Sounds, buzzes, ticks and words for good driving, and the first page of the report.
## The examiner decides (its `good` signal, from the same test as the marking); this only shows it.
## In exam conditions it is silent. The coach keeps the totals in `goods` either way.

const GREEN := Color(0.50, 0.95, 0.65)
const TICK_SECS := 0.45
const QUIET := 2.0               ## seconds between chimes, so they do not become noise
const WORDS := {
	"gave_way": ["Good waiting", "Nicely waited"],
	"rider": ["Plenty of room", "Good space for the rider"],
	"hazard": ["Well spotted", "Good reaction"],
	"hill_start": ["Smooth hill start", "No rolling back"],
	"clean_junction": ["Tidy junction", "Nice junction"],
	"clean_roundabout": ["Tidy roundabout", "Lovely roundabout"],
}

var main: Node
var helped := false              ## help was on during a marked test: the result says so
var paused := false              ## a fault pauses the streak, the next clean junction carries it on
var glance := Glance.new()       ## for the log and for which mirror gets the tick, never to judge
var _coach: Node
var _chimes: Array = []
var _warm: Array = []
var _last := {}
var _last_words := ""
var _wait := 0.0
var _praise := 0.0
var _t := -99.0
var _tick: Node3D
var _tick_left := 0.0
var _mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func setup(p_main: Node) -> void:
	main = p_main
	process_physics_priority = -5         # knows where the head is before the examiner judges this moment
	_rng.randomize()
	for n in [[659.3, 880.0], [587.3, 784.0], [698.5, 932.3], [784.0, 1046.5]]: _chimes.append(_player(_notes(n, 0.10, 0.42, 9.0), -23.0))
	for n in [[392.0, 493.9, 587.3], [349.2, 440.0, 523.3], [440.0, 554.4, 659.3]]: _warm.append(_player(_notes(n, 0.05, 1.0, 4.5), -21.0))
	_make_tick()
	glance.left_zone.connect(func(z: String, secs: float): if secs > 0.05: main._note("glance %s %.2f s" % [z, secs]))


## Call after coach.start(). saved: from a test that was carried on.
func begin(coach: Node, saved := {}) -> void:
	_coach = coach if coach and "goods" in coach else null
	paused = saved.get("paused", false)
	helped = saved.get("helped", false)
	glance.clear()
	_t = -99.0
	_hide_tick()
	_praise = 0.0
	if _coach:
		if not _coach.good.is_connected(_good): _coach.good.connect(_good)
		if not _coach.fault.is_connected(_fault): _coach.fault.connect(_fault)
	_dash()


func on() -> bool: return is_instance_valid(_coach) and not main.settings.exam


func state() -> Dictionary: return {"paused": paused, "helped": helped}


## Junctions and roundabouts with nothing marked, by the examiner's own count.
func streak() -> int:
	return int(_coach.goods.get("clean_junction", 0)) + int(_coach.goods.get("clean_roundabout", 0)) if is_instance_valid(_coach) else 0


func _fault(_f: Dictionary) -> void:
	paused = true                # what was earned stays
	_dash()


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_coach) or not main.car.enabled: return
	_t += dt
	var z: String = main.car.look_target
	if main.car.look_ok: glance.update(_t, dt, [z] if z != "" else [])
	else: glance.clear()


func _process(dt: float) -> void:
	_wait -= dt
	if _tick_left > 0.0:
		_tick_left -= dt
		_mat.albedo_color.a = clampf(_tick_left / 0.2, 0.0, 1.0)
		if _tick_left <= 0.0: _hide_tick()
	if _praise > 0.0:
		_praise -= dt
		if _praise <= 0.0: _dash()


func _good(kind: String, id: String) -> void:
	main._note("good %s %s" % [kind, id])
	if kind.begins_with("clean_"): paused = false
	if WORDS.has(kind): _well_done(_words(kind, id))
	else: _chime(kind)


## The mirror or shoulder looked at last, only to know where to draw the tick and which hand to buzz.
func side_of(kind: String) -> String:
	var side := ""
	var latest := _t - 8.0
	for z in (["shoulder_l", "shoulder_r"] if kind == "blind_spot" else ["left", "rear", "right"]):
		var v := glance.find(z, latest, _t)
		if v.is_empty(): continue
		latest = v.to
		side = {"shoulder_l": "left", "shoulder_r": "right"}.get(z, z)
	return side


func _chime(kind: String) -> void:
	if not on() or _wait > 0.0: return
	_wait = QUIET
	_play(_chimes, "chime")
	var side := side_of(kind) if kind in ["mirror", "blind_spot"] else ""
	if side in ["left", "right"]: main.rig.pulse(0 if side == "left" else 1, 160.0, 0.25, 0.04)
	else: main.rig.pulse_both(160.0, 0.18, 0.03)
	if not main.rig.active: main._pad_rumble(0.12, 0.05)
	if kind == "mirror" and side != "": _show_tick(side)


func _well_done(words: String) -> void:
	if not on(): return
	_wait = QUIET
	_play(_warm, "warm")
	_praise = 3.0
	_dash(words)


func _words(kind: String, id: String) -> String:
	var list: Array = WORDS[kind].duplicate()
	# The lane could not be judged there, so do not praise the whole roundabout.
	if kind == "clean_roundabout" and _coach.ledger.unsure.get("position_lane", {}).has(id): list = ["Good observation", "Well signalled"]
	list.erase(_last_words)
	_last_words = list[_rng.randi_range(0, list.size() - 1)]
	return _last_words

func _dash(words := "") -> void:
	var s: DashScreen = main.cockpit.screen
	if s == null: return
	s.praise = words if words != "" else s.praise if _praise > 0.0 else ""
	s.streak = streak() if on() else 0
	s.streak_paused = paused
	main.cockpit.redraw()


# --- Sound and tick -----------------------------------------------------------

func _player(w: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = db
	add_child(p)
	return p


static func _notes(notes: Array, gap: float, secs: float, fall: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(CarAudio.RATE * secs))
	for i in s.size():
		var t := float(i) / CarAudio.RATE
		for k in notes.size():
			var u := t - k * gap
			if u > 0.0: s[i] += (sin(TAU * notes[k] * u) + 0.25 * sin(TAU * notes[k] * 2.0 * u)) * minf(u / 0.008, 1.0) * exp(-u * fall) * 0.25
		s[i] *= minf((secs - t) / 0.05, 1.0)
	return CarAudio._wav(s, false)


## A different one each time, a little higher or lower.
func _play(list: Array, kind: String) -> void:
	var i := _rng.randi_range(0, list.size() - 1)
	if i == _last.get(kind, -1): i = (i + 1) % list.size()
	_last[kind] = i
	list[i].pitch_scale = _rng.randf_range(0.98, 1.02)
	list[i].play()


func _make_tick() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.disable_fog = true
	_mat.albedo_color = GREEN
	_tick = Node3D.new()
	for b in [[0.018, Vector3(-0.0095, -0.0045, 0), 45.0], [0.036, Vector3(0.0085, 0.0015, 0), -45.0]]:
		var m := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(0.007, b[0], 0.002)
		m.mesh = q
		m.material_override = _mat
		m.layers = main.LAYER_UI
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = b[1]
		m.rotation_degrees.z = b[2]
		_tick.add_child(m)
	_tick.visible = false
	main.car.body.add_child(_tick)


## Beside the glass, never over the road ahead: above the middle and left mirrors, under the right.
## Under the left mirror the door would hide it.
func _show_tick(side: String) -> void:
	var glass: Node3D = main.mirrors.glass.get(side)
	if glass == null: return
	var box := glass.global_transform * (glass as VisualInstance3D).get_aabb() if glass is VisualInstance3D else AABB(glass.global_position, Vector3.ZERO)
	var body: Transform3D = main.car.body.global_transform.affine_inverse()
	var at := body * box.get_center()
	at.y += (box.size.y * 0.5 + 0.028) * (-1.0 if side == "right" else 1.0)
	var eye: Vector3 = main.rig.eye()
	at += (eye - at).normalized() * 0.05
	_tick.position = at
	_tick.basis = Basis.looking_at(at - eye, Vector3.UP)
	_mat.albedo_color.a = 1.0
	_tick.visible = true
	_tick_left = TICK_SECS


func _hide_tick() -> void:
	_tick_left = 0.0
	if _tick: _tick.visible = false


# --- First page of the report ----------------------------------------------------

## What went well, best first, from the examiner's own totals. Never speed.
static func good_things(r: Dictionary) -> Array:
	var w: Dictionary = r.get("goods", {})
	var out := []
	for q in [["clean_roundabout", "%d clean roundabout%s"], ["clean_junction", "%d clean junction%s"], ["gave_way", "Gave way well, %d time%s"], ["rider", "Gave %d rider%s room"], ["hazard", "%d hazard%s spotted in time"],
			["hill_start", "%d good hill start%s"], ["gear_change", "%d smooth gear change%s"], ["blind_spot", "%d blind spot check%s"], ["junction", "Looked properly at %d junction%s"], ["mirror", "%d mirror check%s in time"], ["look_round", "Looked round before reversing"]]:
		var n := int(w.get(q[0], 0))
		if n > 0: out.append(q[1] % [n, "" if n == 1 else "s"] if "%" in q[1] else q[1])
	if out.is_empty():
		var best := {}
		for h in r.get("headings", []):
			if h.get("detect") != "yes" or h.missed > 0 or h.get("unsure", 0) > 0 or h.id in ["speed", "junction_speed", "progress_speed"]: continue
			if best.is_empty() or h.chances > best.chances: best = h
		out.append("No faults: " + str(best.name).to_lower() if not best.is_empty() else "You got some practice in")
	return out

## Pass or fail never stands alone: which car it was, and what this drive did not judge.
## Reports saved before the examiner recorded the car say so.
static func result_rows(r: Dictionary, tone: Color) -> Array:
	var why := str(r.get("why", ""))
	var known: bool = str(r.get("drove", "")) != ""
	if not known and not why.contains("Not a full manual test"): why += " Not a full manual test."
	var rows := []
	for q in [["With help on. Now try it with help off." if r.get("with_help", false) else "", CardPanel.INK], [why, tone], ["Car: " + str(r.drove) if known else "Car: not recorded (older report)", CardPanel.INK],
			[("Not sure: " + str(r.doubt)) if str(r.get("doubt", "")) != "" else "", CardPanel.INK], [str(r.get("car_note", "")) if known else "Not judged: not recorded. Do not count this as a manual test.", CardPanel.INK]]:
		var line := ""
		for word in str(q[0]).split(" ", false):
			if line.length() + word.length() > 56:
				rows.append([line, "", q[1]])
				line = "   "
			line += ("" if line.strip_edges() == "" else " ") + word
		if line.strip_edges() != "": rows.append([line, "", q[1]])
	return rows


static func open_report(panel: CardPanel, r: Dictionary, worst: Array, tones: Dictionary) -> void:
	var good := good_things(r)
	var rows := []
	for g in good.slice(1, 4): rows.append(["Also: " + g, ""])
	rows.append_array(result_rows(r, GREEN if r.get("passed", false) else tones.driving if r.get("verdict", "") == "unsure" else tones.serious))
	var list := []
	if worst.is_empty(): rows.append(["No faults seen", "Not every fault is checked"])
	else:
		var f: Dictionary = worst[0]
		list.append({"id": "fault:" + str(f.id), "title": "Fix next: " + str(f.get("show", f.get("name"))), "sub": str(f.get("spot", "See it, then try again"))})
		list.append({"id": "page:0", "title": "All faults"})
	list.append({"id": "headings:0", "title": "By heading"})
	list.append({"id": "untested", "title": "Not tested here"})
	list.append(Menus.small("menu", "Menu", "menu"))
	rows.append(["Practice marking, not an official result.", "", CardPanel.DIM])
	panel.open(good[0] if str(good[0]).begins_with("You") else "Went well: " + good[0], "", list, 2, 0, rows, GREEN)