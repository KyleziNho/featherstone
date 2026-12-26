class_name Rewards
extends Node
## Sounds, buzzes, ticks and words for good driving, and the first page of the report.
## reward_rules.gd decides; this only shows it. In exam conditions it stays silent but keeps count.

const GREEN := Color(0.50, 0.95, 0.65)
const TICK_SECS := 0.45
const QUIET := 2.0               ## seconds between chimes, so they do not become noise

var main: Node
var rules: RewardRules
var _coach: Node
var _chimes: Array = []
var _warm: Array = []
var _last := {}
var _wait := 0.0
var _praise := 0.0
var _tick: Node3D
var _tick_left := 0.0
var _mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func setup(p_main: Node) -> void:
	main = p_main
	process_physics_priority = 20          # after the examiner has judged this moment
	_rng.randomize()
	for n in [[659.3, 880.0], [587.3, 784.0], [698.5, 932.3], [784.0, 1046.5]]: _chimes.append(_player(_notes(n, 0.10, 0.42, 9.0), -23.0))
	for n in [[392.0, 493.9, 587.3], [349.2, 440.0, 523.3], [440.0, 554.4, 659.3]]: _warm.append(_player(_notes(n, 0.05, 1.0, 4.5), -21.0))
	_make_tick()


## Call after coach.start(). saved: the counts from a test that was carried on.
func begin(coach: Node, saved := {}) -> void:
	_coach = coach
	rules = null
	_hide_tick()
	_praise = 0.0
	if coach == null or not "detectors" in coach or coach.detectors == null:
		_dash()
		return
	rules = RewardRules.new()
	rules.setup(coach.detectors)
	rules.look_good.connect(_look_good)
	rules.praise.connect(_well_done)
	rules.changed.connect(_dash)
	rules.glance.left_zone.connect(func(z: String, secs: float):
		if secs > 0.05 and not z in ["L", "R"]: main._note("glance %s %.2f s" % [z, secs]))
	if not coach.fault.is_connected(_fault): coach.fault.connect(_fault)
	if not saved.is_empty(): rules.load_state(saved)
	_dash()


func on() -> bool: return rules != null and not main.settings.exam


func _fault(f: Dictionary) -> void:
	if rules: rules.on_fault(f)


func _physics_process(_dt: float) -> void:
	if rules and is_instance_valid(_coach) and _coach.examiner.phase == "drive" and main.car.enabled: rules.tick(_coach.last_frame)


func _process(dt: float) -> void:
	_wait -= dt
	if _tick_left > 0.0:
		_tick_left -= dt
		_mat.albedo_color.a = clampf(_tick_left / 0.2, 0.0, 1.0)
		if _tick_left <= 0.0: _hide_tick()
	if _praise > 0.0:
		_praise -= dt
		if _praise <= 0.0: _dash()


func _look_good(side: String, claims: Array) -> void:
	main._note("good look %s %s" % [side, claims.map(func(c): return "%s@%s" % [c.heading, c.event])])
	if not on() or _wait > 0.0: return
	_wait = QUIET
	_play(_chimes, "chime")
	if side == "rear": main.rig.pulse_both(160.0, 0.18, 0.03)
	else: main.rig.pulse(0 if side == "left" else 1, 160.0, 0.25, 0.04)
	if not main.rig.active: main._pad_rumble(0.12, 0.05)
	_show_tick(side)


func _well_done(words: String, _waited: bool) -> void:
	main._note("praise " + words)
	if not on(): return
	_wait = QUIET
	_play(_warm, "warm")
	_praise = 3.0
	_dash(words)


func _dash(words := "") -> void:
	var s: DashScreen = main.cockpit.screen
	if s == null: return
	s.praise = words if words != "" else s.praise if _praise > 0.0 else ""
	s.streak = rules.clean if on() else 0
	s.streak_paused = rules != null and rules.paused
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
	var eye: Vector3 = VRRig.EYE + main.rig.seat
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

## What went well, best first. Only things that were really judged; never speed.
static func good_things(r: Dictionary) -> Array:
	var w: Dictionary = r.get("rewards", {})
	var out := []
	var n := int(w.get("clean", 0))
	if n > 0: out.append("%d clean junction%s" % [n, "" if n == 1 else "s"])
	n = int(w.get("waits", 0))
	if n > 0: out.append("Good waiting" + (", %d times" % n if n > 1 else ""))
	n = int(w.get("looks", 0))
	if n > 0: out.append("%d well-timed look%s" % [n, "" if n == 1 else "s"])
	if out.is_empty():
		var best := {}
		for h in r.get("headings", []):
			if h.get("detect") != "yes" or h.missed > 0 or h.get("unsure", 0) > 0 or h.id in ["speed", "junction_speed", "progress_speed"]: continue
			if best.is_empty() or h.chances > best.chances: best = h
		out.append("No faults: " + str(best.name).to_lower() if not best.is_empty() else "You got some practice in")
	return out


static func open_report(panel: CardPanel, r: Dictionary, worst: Array, tones: Dictionary) -> void:
	var good := good_things(r)
	var rows := []
	for g in good.slice(1): rows.append(["Also: " + g, ""])
	rows.append([str(r.get("why", "")), "", GREEN if r.get("passed", false) else tones.serious])
	var list := []
	if worst.is_empty(): rows.append(["No faults seen", "Not every fault is checked"])
	else:
		var f: Dictionary = worst[0]
		list.append({"id": "fault:" + str(f.id), "title": "Fix next: " + str(f.get("show", f.get("name"))), "sub": "See it, then try again"})
		list.append({"id": "page:0", "title": "All faults"})
	list.append({"id": "headings:0", "title": "By heading"})
	list.append({"id": "menu", "title": "Menu"})
	rows.append(["Practice marking, not an official result.", "", CardPanel.DIM])
	panel.open(good[0] if str(good[0]).begins_with("You") else "Went well: " + good[0], "", list, 2, 0, rows, GREEN)