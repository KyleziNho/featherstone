extends Node3D
## The game: puts you in the car, shows the cards, starts and restarts levels.
##
## Command line after `--`:
##   --level=<id>        learn, or a place in game/data          --robot=<file.json>  timed inputs
##   --shot=<png>        save a picture (at --shot-at=s)   --quit-after=<s>     stop
##   --flat              no headset                        --simvr              headset logic, poses from code
##   --log=<csv>         speed, steering, body motion      --view=left|right|rear   hold a look
##   --from=<s>          start this many metres along the route    --card=menu|report|fault  open that card
##   --first             offer the first minute, as on the very first start    --mode=first with --level=learn starts it
##   --manual            the manual car, whatever was saved
##   --plain             built-in cockpit instead of the art one     --scale=<x>   load test

enum State { MENU, DRIVE, PAUSE, RESULT }
const RESUME_FILE := "user://resume.dat"
const REPORT_FILE := "user://last-report.dat"

const PANEL_AT := Vector3(0.35, 1.155, -0.66)      ## inside the windscreen, so no pillar covers it
const PANEL_SCALE := 0.62
const PANEL_NEAR := 0.62           ## in a headset: this share of the distance and size, so a finger reaches it
const LAYER_UI := 1 << 19

var args := {}
var state := State.MENU
var car: PlayerCar
var rig: VRRig
var cockpit: Cockpit
var mirrors: Mirrors
var audio: CarAudio
var voice: Voice
var rewards := Rewards.new()
var manual := ManualCar.new(self)      ## the car with a gear lever: manual_car.gd
var look := Look.new()
var panel: CardPanel
var caption: Label3D
var caption_back: MeshInstance3D
var veil: MeshInstance3D
var world: Node
var world_name := ""
var coach: Node
var routes: Array = []            ## [{id, title}]
var level := {}
var report := {}
var picked := {}                  ## the fault being looked at
var page := 0
var card_open := {}               ## the examiner's tell-me card
var settings := {"stick": false, "sticky": false, "rest": true, "vignette": 1, "voice": true, "sharp": 1.0, "exam": false, "checks": false, "manual": false, "car_asked": false, "told": [], "seat": [0.0, 0.0, 0.0]}
var _save_wait := 0.0
const CAPTION_WIDE := 0.60        ## metres of words that fit between the pillars from the driver's seat
const HANDS_SAY := 0.7            ## seconds with no hand on the wheel before "Hold the wheel" is said
const HANDS_TIME := 3.0           ## and then before it can start to count
var _loose := 0.0
const COUNT := 3.0                ## seconds to take the wheel again after a pause on the move
var _count := 0.0
var _card_age := 0.0
var _last_event := -1
var menu_hands: MenuHands
var dash_hands: DashHands
var control_keys: ControlKeys
var look_yaw := 0.0
var look_pitch := 0.0
var clock := 0.0
var _cap_left := 0.0
var _fade := 0.0
var _script: Array = []
var _script_t := 0.0
var _log: FileAccess
var _shot_done := false
var _dot: MeshInstance3D
var _beam: MeshInstance3D
var _frame_ms := PackedFloat32Array()
var _gpu_ms := PackedFloat32Array()
var _status_wait := 0.0
var _starting := false
var _cap: Node3D
var _notes: FileAccess
var _last_status := ""
var _beat := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_note("start %s args %s" % [Time.get_datetime_string_from_system(), args])
	if args.has("shot") or args.has("robot") or args.has("simvr"):
		get_window().set_flag(Window.FLAG_NO_FOCUS, true)      # a test must not take typed keys
	_load()
	look.keep = not (args.has("nosave") or args.has("simvr") or args.has("robot"))
	if look.ignored != "": _note("saved look angles not used: " + look.ignored)
	var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
	car = PlayerCar.new()
	add_child(car)
	rig = VRRig.new()
	rig.name = "Rig"
	car.body.add_child(rig)
	rig.seat = _saved_seat()
	rig.sharp = settings.sharp
	rig.setup(car, args.has("simvr"), args.has("flat") or args.has("simvr"))
	rig.stick_only = settings.stick
	rig.drive.sticky = settings.sticky
	if args.get("hands") == "squeeze": settings.rest = false      # tests
	if rig.controls: rig.controls.rest = settings.rest
	cockpit = Cockpit.new()
	cockpit.name = "Cockpit"
	car.body.add_child(cockpit)
	cockpit.setup("celica" if settings.manual or args.has("manual") else "automatic")
	rig.cockpit = cockpit
	mirrors = Mirrors.new()
	car.body.add_child(mirrors)
	mirrors.setup(rig.camera, cockpit.art)
	mirrors.adjust(rig.eye())
	audio = CarAudio.new()
	add_child(audio)
	audio.setup(car)
	voice = Voice.new()
	add_child(voice)
	voice.on = settings.voice and not args.has("mute")
	car.body_scale = Feel.BODY_VR if rig.active else 1.0
	_ui()
	add_child(rewards)
	rewards.setup(self)
	add_child(ControllerWatch.new(self))
	add_child(LostController.new(self))
	add_child(HeadsetOff.new(self))
	add_child(manual)
	manual.set_on(settings.manual or args.has("manual"))
	rig.action.connect(_act)
	rig.status_changed.connect(_show_status)
	rig.pose_ready.connect(func(): _fade = 1.0; mirrors.adjust(rig.eye()); _seat_found())
	control_keys = ControlKeys.new(_control, func() -> bool: return manual != null and manual.on())
	add_child(control_keys)
	cockpit.controls.hazard_tick.connect(func(on: bool): audio.play("tick" if on else "tock"))
	cockpit.tick.connect(func(on: bool):
		audio.play("tick" if on else "tock")
		if on: rig.pulse(0 if car.indicator < 0 else 1, 220.0, 0.12, 0.012))
	car.kerb.connect(func(k: float):
		audio.play("kerb", k)
		rig.pulse_both(70.0, clampf(k, 0.35, 1.0), 0.09)
		_pad_rumble(k, 0.12))
	car.bumped.connect(func(_o, v: float):
		audio.play("bump", clampf(v / 6.0, 0.2, 1.0))
		rig.pulse_both(50.0, 1.0, 0.2)
		_pad_rumble(1.0, 0.25))
	car.indicator_cancelled.connect(func(): audio.play("pick"))
	car.gear_refused.connect(func():
		say("Stop first, then change gear.")
		if rig.controls and not rig.controls.holding("selector"): rig.pulse_both(45.0, 1.0, 0.18))
	car.gear_needed.connect(func(g: String):
		say("Slide the lever to %s." % g)
		rig.controls.hint = "selector")
	car.gear_changed.connect(func(g: String):
		if g != "P": rig.lever_wanted = is_test()
		if rig.controls and rig.controls.hint == "selector": rig.controls.hint = "")
	if rig.controls:
		rig.controls.moved.connect(func(_i, _v): audio.play("pick"))
		rig.controls.noted.connect(_note)
		rig.controls.grabbed.connect(func(item, _i):
			audio.play("grab")
			if item == "wheel": cockpit.flash_rim(true))
		rig.controls.released.connect(func(item, _i):
			audio.play("drop")
			if item == "wheel": cockpit.flash_rim(false))
		menu_hands = MenuHands.new()
		menu_hands.setup(rig, panel, _dot, _beam)
		dash_hands = DashHands.new()
		dash_hands.setup(rig, cockpit)
		dash_hands.pressed.connect(_control)
		rig.presence.fell_asleep.connect(func(words: String): if state == State.DRIVE and not coach is FirstMinute: say(words + "."))      # that lesson says how to go on
	if args.has("scale"): get_viewport().scaling_3d_scale = float(args.scale)      # load tests
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if args.has("robot"): _script = _read_script(args.robot)
	if args.has("log"):
		_log = FileAccess.open(args.log, FileAccess.WRITE)
		_log.store_line("t,x,y,z,yaw,mph,steer,throttle,brake,accel,lat,pitch,roll,body_pitch,body_roll,cam_x,cam_y,cam_z,cam_yaw")
	routes = _find_routes()
	if args.has("level"):
		start_level(args.level, {"from_s": float(args.from)} if args.has("from") else {"mode": args.mode} if args.has("mode") else {})
	else:
		await _load_world("learn")
		report = _read(REPORT_FILE)
		if args.get("card") == "report" and not report.is_empty(): _report_open()
		else:
			_menu()
			manual.welcome()
	if xr and rig.active: _note("eye picture size %s" % xr.get_recommended_target_size())
	_show_status()


## Cards and captions sit in front of this car's driver.
func _place_ui() -> void:
	panel.position = (VRRig.EYE + (PANEL_AT - VRRig.EYE) * PANEL_NEAR if rig.origin else PANEL_AT) + rig.low
	_cap.position = Vector3(0.36, 1.045, -1.05) + rig.low


func _ui() -> void:
	panel = CardPanel.new()
	car.body.add_child(panel)
	panel.basis = Basis.looking_at(PANEL_AT - VRRig.EYE, Vector3.UP).scaled(Vector3.ONE * PANEL_SCALE)
	if rig.origin: panel.scale = Vector3.ONE * PANEL_SCALE * PANEL_NEAR
	panel.chosen.connect(_chosen)
	var cap := Node3D.new()
	_cap = cap
	car.body.add_child(cap)
	_place_ui()
	cap.basis = Basis.looking_at(cap.position - VRRig.EYE - rig.low, Vector3.UP)
	caption_back = CardPanel.plate(Vector2(0.74, 0.064), Color(0.03, 0.045, 0.06, 0.82), 0.02, 2)
	cap.add_child(caption_back)
	caption = CardPanel.text("", 0.030)
	caption.position.z = 0.003
	cap.add_child(caption)
	caption_back.visible = false
	_dot = CardPanel.plate(Vector2(0.018, 0.018), Color(1, 1, 1), 0.009, 9)
	_dot.top_level = true
	_dot.visible = false
	add_child(_dot)
	_beam = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.003, 0.003, 1.0)
	_beam.mesh = b
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.6, 0.85, 1.0, 0.55)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam.material_override = bm
	_beam.layers = LAYER_UI
	_beam.top_level = true
	_beam.visible = false
	add_child(_beam)
	# Comfort shade at the edge of view, and a quick fade when the car is moved for you.
	veil = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4, 4)
	veil.mesh = q
	var sh := Shader.new()
	sh.code = "shader_type spatial;
render_mode unshaded, depth_test_disabled, shadows_disabled, fog_disabled, cull_disabled;
uniform float edge = 0.0;
uniform float fade = 0.0;
void fragment() {
	float a = acos(clamp(-normalize(VERTEX).z, 0.0, 1.0));
	float open = mix(1.35, 0.52, edge);
	ALBEDO = vec3(0.0);
	ALPHA = max(fade, smoothstep(open, open + 0.22, a) * step(0.01, edge));
}"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 100
	veil.material_override = m
	veil.position.z = -0.25
	veil.layers = LAYER_UI
	veil.visible = false
	rig.camera.add_child(veil)


# --- Starting a drive --------------------------------------------------------

## Mock test routes are the files in game/data that hold a whole route.
func _find_routes() -> Array:
	var out := []
	for f in DirAccess.get_files_at("res://data"):
		if f.get_extension() != "json": continue
		var top := FileAccess.open("res://data/" + f, FileAccess.READ).get_buffer(600).get_string_from_ascii()
		var id := f.get_basename()
		if not id.begins_with("rio-"): continue
		var m := RegEx.create_from_string("\"title\":\\s*\"([^\"]*)\"").search(top)
		out.append({"id": id, "title": m.get_string(1) if m else id})
	return out


func _title(id: String) -> String:
	for r in routes: if r.id == id: return r.title
	return id


## extra: {} for a new test, {resume, pose} to carry on, {from_s} to try one bit again.
func start_level(id: String, extra := {}) -> void:
	if _starting: return
	if rig.active and (not _seated or rig.seat_watch.away):
		_sit_first(start_level.bind(id, extra))
		return
	_starting = true
	panel.clear()
	level = {"id": id, "seed": Time.get_ticks_usec() % 100000, "controls": CarControls.SHOW if _checks_on() else []}
	level.merge(extra, true)
	_note("level %s %s" % [id, extra.keys()])
	if id.begins_with("gears-"): _set_manual(true)
	if world_name != id:
		say_caption("Loading the road...")
		await get_tree().process_frame
		await get_tree().process_frame
	await _load_world(id)
	_hide_caption()
	_make_coach()
	mirrors.dip(is_lesson())
	_starting = false
	retry()


func is_test() -> bool:
	return str(level.get("id")) != "learn" and not is_lesson() and not is_gears()


func is_gears() -> bool:
	return str(level.get("id")).begins_with("gears-")


## Manual or automatic, with its own cockpit, mirrors and seat height.
func _set_manual(on: bool) -> void: manual.set_on(on)
func _pick_gears() -> void: manual.lessons(0)


func is_lesson() -> bool:
	return str(level.get("id")).begins_with("park-")


## Moves the car back and starts again. The road stays loaded, so this is instant.
func retry() -> void:
	if level.is_empty() or world == null: return
	state = State.DRIVE
	card_open = {}
	_freeze(false)
	panel.clear()
	rig.menu_open = false
	_fade = 1.0
	voice.hush()
	_last_event = -1
	car.reset_to(_start_pose())
	if world.has_method("car_moved"):      # tells the route tracker where the car went
		var at := float(level.get("from_s", 0.0))
		if level.has("resume"): at = float(level.resume.get("s", -1.0))
		world.car_moved(at)
	manual.begin()
	car.hold = is_test()
	rig.lever_wanted = is_test()
	rig.grab.reset()
	cockpit.controls.reset()
	car.enabled = true
	_script_t = 0.0
	_save_wait = 0.0
	if cockpit.screen:
		cockpit.screen.face = "test" if is_test() else "lesson" if is_lesson() or is_gears() else "status"
		cockpit.screen.hide_counts = settings.exam
		cockpit.screen.nav = {}
		cockpit.screen.counts = {"driving": 0, "serious": 0, "dangerous": 0, "last": ""}
		cockpit.redraw()
	if not _checks_on() and level.has("resume") and level.resume.get("examiner", {}).get("show_state", "done") != "done": level.resume.examiner.merge({"show_state": "skip", "wrong": 0}, true)
	if coach: coach.start(level, car, world)
	rewards.begin(coach, level.get("resume", {}).get("rewards", {}))
	if level.has("resume"):
		level.erase("resume")       # "Start again" after a resume is a fresh test
		level.erase("pose")


func _start_pose() -> Transform3D:
	if level.has("pose"): return level.pose
	if level.has("from_s"): return _pose_at(float(level.from_s))
	var spot: Variant = world.spawn("")
	return spot if spot is Transform3D else Transform3D.IDENTITY


## A point on the test route, s metres from the start. The route path has a point every metre.
func _pose_at(s: float) -> Transform3D:
	if world.has_method("spawn_at"): return world.spawn_at(s)
	var paths: Array = world.data.get("paths", []) if "data" in world else []
	if paths.is_empty(): return world.spawn("")
	var pts: Array = paths[0].P
	var step := float(world.data.get("route", {}).get("L", pts.size() - 1)) / (pts.size() - 1)
	var i := clampi(roundi(s / step), 0, pts.size() - 4)
	var p: Array = pts[i]
	var q: Array = pts[i + 3]
	return Transform3D(Basis(Vector3.UP, -atan2(q[0] - p[0], q[1] - p[1])), Vector3(p[0], p[2] if p.size() > 2 else 0.0, -p[1]))


func _load_world(want: String) -> void:
	if world and world_name == want: return
	if coach:                      # it must not run on without its road
		remove_child(coach)
		coach.queue_free()
		coach = null
	if world:
		remove_child(world)
		world.queue_free()
		world = null
	world_name = want
	if want.begins_with("park-"): world = ParkingLot.new()
	elif want.begins_with("gears-"): world = load("res://gearbox/gear_road.gd").new()
	elif want != "learn":
		for path in ["res://world/world.tscn", "res://world/world.gd"]:
			if world == null and ResourceLoader.exists(path):
				var r: Resource = load(path)
				world = r.instantiate() if r is PackedScene else r.new()
	if world == null:
		if want != "learn": push_warning("No world for '%s', using the practice road" % want)
		world = TestPad.new()
	add_child(world)
	car.world = world
	var ready_now := [false]
	if world.has_signal("ready_to_drive"): world.connect("ready_to_drive", func(): ready_now[0] = true, CONNECT_ONE_SHOT)
	else: ready_now[0] = true
	world.load_scene(want)
	var waited := 0.0
	while not ready_now[0] and waited < 30.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await get_tree().physics_frame
	await get_tree().physics_frame
	car.reset_to(world.spawn(""))


func _make_coach() -> void:
	if coach:
		remove_child(coach)
		coach.queue_free()
		coach = null
	if world is ParkingLot:
		coach = ParkingCoach.new()
		coach.in_vr = rig.active or args.has("simvr")
		coach.mirrors = mirrors
		coach.moved.connect(func(): _fade = 1.0; rig.grab.reset())
		coach.lesson.connect(_lesson)
	elif is_gears():
		coach = load("res://gearbox/gear_lessons.gd").new()
		coach.in_vr = rig.active or args.has("simvr")
		coach.moved.connect(func(): _fade = 1.0; rig.grab.reset())
		coach.lesson.connect(_lesson)
	elif world is TestPad and level.get("mode") == "first":
		coach = FirstMinuteManual.new() if manual.on() else FirstMinute.new()
		coach.game = self
		coach.noted.connect(_note)
	elif world is TestPad and level.get("mode") == "find":
		coach = FindControls.new()
		coach.game = self
	elif world is TestPad:
		coach = LearnCoach.new()
		coach.in_vr = rig.active or args.has("simvr")
		coach.look = look
		coach.noted.connect(_note)
	else:
		for path in ["res://coach/coach.tscn", "res://coach/coach.gd"]:
			if coach == null and ResourceLoader.exists(path):
				var r: Resource = load(path)
				coach = r.instantiate() if r is PackedScene else r.new()
	if coach == null: return
	coach.name = "Coach"
	add_child(coach)
	coach.connect("say", say)
	coach.connect("finished", _finished)
	if coach.has_signal("ask") and (_checks_on() or not is_test()): coach.connect("ask", _ask)      # nobody listening: the examiner asks nothing
	if coach.has_signal("counters"): coach.connect("counters", _counters)
	if coach.has_signal("fault"): coach.connect("fault", _fault)


func say_caption(text: String) -> void:
	var was := voice.on
	voice.on = false
	say(text)
	voice.on = was


func say(text: String) -> void:
	text = manual.words(text)
	caption.text = text
	# Fit the plate to the words.
	var f := caption.font if caption.font else ThemeDB.fallback_font
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, caption.font_size).x * caption.pixel_size
	var high := 0.0
	if w > CAPTION_WIDE:        # two even lines, so no word ends up behind the windscreen pillar
		w = clampf(w * 0.56, CAPTION_WIDE * 0.6, CAPTION_WIDE)
		high = f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, w / caption.pixel_size, caption.font_size).y * caption.pixel_size - f.get_height(caption.font_size) * caption.pixel_size
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD if high > 0.0 else TextServer.AUTOWRAP_OFF
	caption.width = w / caption.pixel_size
	var s := Vector2(w + 0.07, 0.064 + high)
	(caption_back.mesh as QuadMesh).size = s
	(caption_back.material_override as ShaderMaterial).set_shader_parameter("size", s)
	caption_back.visible = true
	_cap_left = maxf(3.5, 1.6 + text.length() * 0.075)
	voice.speak(text)


func _lesson(d: Dictionary) -> void:
	if cockpit.screen == null or cockpit.screen.lesson.hash() == d.hash(): return
	cockpit.screen.lesson = d
	cockpit.redraw()


func _counters(c: Dictionary) -> void:
	if cockpit.screen == null: return
	cockpit.screen.counts = c
	cockpit.redraw()


## One soft sound and the words on the dash. Nothing covers the road.
func _fault(f: Dictionary) -> void:
	_note("FAULT %s %s: %s" % [f.get("severity"), f.get("heading"), f.get("show")])
	if settings.exam: return
	audio.play("mark")


## The examiner's question before moving off.
## "Show me, tell me" in the test: only when switched on under How it works > More.
func _checks_on() -> bool: return settings.checks or args.has("checks")


## Switched off, that heading was left out on purpose, so the report must not say it did not come up.
func _leave_out(r: Dictionary) -> void:
	r.checks = _checks_on()
	if not r.checks: for h in r.get("couldnt_tell", []): if h.name == "Show me, tell me": h.why = NOT_INCLUDED


func _ask(card: Dictionary) -> void:
	card_open = card
	_card_age = 0.0
	car.hold = true
	rig.menu_open = true
	_show_ask()


func _show_ask() -> void:
	var list := []
	for i in card_open.options.size(): list.append({"id": "answer:%d" % i, "title": card_open.options[i]})
	panel.open(card_open.get("title", "Tell me"), card_open.q, list, 3 if is_lesson() else 1)


func _answer(i: int) -> void:
	card_open = {}
	panel.clear()
	rig.menu_open = false
	coach.answer(i)


func _finished(r: Dictionary) -> void:
	if state == State.RESULT: return
	state = State.RESULT
	car.enabled = false
	audio.play("good")
	if is_test(): _leave_out(r)
	_note("RESULT " + JSON.stringify(r.duplicate()).left(1500))
	if not is_test():
		await get_tree().create_timer(0.7).timeout
		if state != State.RESULT: return
		_hide_caption()
		rig.menu_open = true
		if is_gears():
			manual.lesson_done(r)
			return
		if is_lesson():
			var next: Array = {"show": ["quiz", "Now test me"], "quiz": ["drive", "Now on your own"]}.get(r.mode, ["show", "Show me again"])
			panel.open(r.good, r.fix, [{"id": "mode:" + next[0], "title": next[1]}, {"id": "retry", "title": "Again"}, {"id": "park", "title": "Other lessons"}, {"id": "menu", "title": "Menu"}], 2, 0, [["Set your own reference points with your instructor.", "", CardPanel.DIM]])
			return
		panel.open(str(r.get("good", "Done")), str(r.get("fix", "")), r.get("cards", [{"id": "retry", "title": "Again"}, {"id": "menu", "title": "Menu"}]), 2)
		return
	var whole := not level.has("from_s")
	r = r.duplicate(true)
	r.route = level.id
	r.whole = whole
	if whole:
		report = r
		if not _testing():
			_write(REPORT_FILE, r)
			DirAccess.remove_absolute(RESUME_FILE)
	await get_tree().create_timer(2.5).timeout
	if state != State.RESULT: return
	_hide_caption()
	if whole: _report_open()
	else: _bit_done(r)


func _testing() -> bool:
	return args.has("robot") or args.has("nosave") or args.has("simvr") or car.input.has_robot()


# --- Report -----------------------------------------------------------------

const NOT_INCLUDED := "Not included"
const TONE := {"driving": Color(1.0, 0.80, 0.36), "serious": Color(1.0, 0.48, 0.40), "dangerous": Color(1.0, 0.36, 0.36)}
const SEVERITY := {"driving": "Driving fault", "serious": "Serious", "dangerous": "Dangerous"}


func _ranked() -> Array:
	var by := {}
	for f in report.get("faults", []): by[f.id] = f
	return report.get("worst_first", by.keys()).map(func(i): return by[i])


static func _when(f: Dictionary) -> String:
	var t := int(f.get("t", 0.0))
	return "%d:%02d" % [t / 60, t % 60]


## First page: what went well, then the one thing to fix.
func _report_open() -> void:
	state = State.RESULT
	rig.menu_open = true
	car.enabled = false
	Rewards.open_report(panel, report, _ranked(), TONE)


func _report_page(n: int) -> void:
	state = State.RESULT
	rig.menu_open = true
	car.enabled = false
	page = n
	var ok: bool = report.get("passed", false)
	var list := _ranked()
	var pages := maxi(1, ceili(list.size() / 4.0))
	page = clampi(page, 0, pages - 1)
	var cards_ := []
	for f in list.slice(page * 4, page * 4 + 4):
		cards_.append({"id": "fault:" + str(f.id), "title": str(f.get("show", f.get("name"))), "tone": TONE.get(f.severity, CardPanel.INK), "sub": "%s, %s" % [SEVERITY.get(f.severity, ""), _when(f)]})
	if cards_.size() % 2 == 1: cards_.append({"id": "none", "title": "", "off": true})
	if page + 1 < pages: cards_.append({"id": "page:%d" % (page + 1), "title": "More faults"})
	elif page > 0: cards_.append({"id": "page:0", "title": "First faults"})
	cards_.append_array([{"id": "headings:0", "title": "By heading"}, {"id": "untested", "title": "Not tested here"}, {"id": "menu", "title": "Menu"}])
	var sub := "%d driving, %d serious, %d dangerous" % [report.get("driving", 0), report.get("serious", 0), report.get("dangerous", 0)]
	var tone: Color = Color(0.50, 0.95, 0.65) if ok else TONE.serious
	panel.open("Pass" if ok else "Fail", sub + (". Pick a fault to try it again." if not list.is_empty() else ""), cards_, 2, 0, Rewards.result_rows(report, tone) + [["Practice marking, not an official result.", "", CardPanel.DIM]] + ([] if report.get("checks", true) else [["Show me, tell me: not included", "", CardPanel.DIM]]), tone)


func _fault_card(id: String) -> void:
	for f in report.faults: if str(f.id) == id: picked = f
	var rows := [[SEVERITY.get(picked.severity, ""), _when(picked)], [str(picked.get("name", "")), str(picked.get("place", ""))]]
	var why := str(picked.get("why", ""))
	# A known tricky place: what to do there next time.
	if picked.has("fix"):
		rows.append([str(picked.get("spot", "")), "next time"])
		for i in picked.fix.size(): rows.append(["%d. %s" % [i + 1, picked.fix[i]], "", Rewards.GREEN])
	panel.open(str(picked.get("show", "")), str(picked.get("say", "")) + ((" " + why) if why != "" else ""), [{"id": "bit", "title": "Retry this bit", "sub": "From just before"}, {"id": "page:%d" % page, "title": "Back"}], 2, 0, rows, TONE.get(picked.severity, CardPanel.INK))


func _headings(n: int) -> void:
	var all: Array = report.get("headings", []).duplicate()
	all.sort_custom(func(a, b): return a.missed > b.missed)
	var pages := maxi(1, ceili(all.size() / 8.0))
	n = n % pages
	var rows := []
	for h in all.slice(n * 8, n * 8 + 8):
		var right := "%d of %d missed" % [h.missed, maxi(h.chances, h.missed)] if h.missed > 0 else "all %d fine" % h.chances
		if h.get("unsure", 0) > 0: right += ", %d unsure" % h.unsure
		rows.append([h.name, right, TONE.driving if h.missed > 0 else null])
	if rows.is_empty(): rows = [["Nothing to show yet.", ""]]
	panel.open("By heading", "", [{"id": "headings:%d" % (n + 1), "title": "More", "off": pages < 2}, {"id": "page:%d" % page, "title": "Back"}], 2, 1, rows)


func _untested() -> void:
	var rows := []
	if str(report.get("car_note", "")) != "": rows.append([str(report.car_note), "", TONE.driving])
	if not report.get("checks", true): rows.append(["Show me, tell me", "not included"])
	for h in report.get("not_tested", []): rows.append([h.name, "ask your instructor"])
	for h in report.get("couldnt_tell", []):
		if rows.size() < 12 and h.why != NOT_INCLUDED: rows.append([h.name, "didn't come up" if str(h.why).begins_with("It did not") else "couldn't tell"])
	panel.open("Not tested here", "", [{"id": "page:%d" % page, "title": "Back"}], 1, 0, rows)


func _bit_done(r: Dictionary) -> void:
	rig.menu_open = true
	panel.open("End of this bit", "%d driving, %d serious, %d dangerous" % [r.get("driving", 0), r.get("serious", 0), r.get("dangerous", 0)], [{"id": "retry", "title": "Again"}, {"id": "report", "title": "Full report"}, {"id": "menu", "title": "Menu"}], 3)


# --- Cards ----------------------------------------------------------------

func _menu() -> void:
	_after_seat = Callable()
	rig.seat_watch.asked = false
	_autosave()
	state = State.MENU
	car.enabled = false
	card_open = {}
	_freeze(true)
	rig.menu_open = true
	voice.hush()
	_hide_caption()
	var saved := _read(RESUME_FILE)
	var headset: bool = rig.active or args.has("simvr")
	var first: bool = headset and not look.complete()
	var list := [
		{"id": "mock", "title": "Mock test", "sub": "Do the headset check first" if first else "About 30 minutes" if routes.size() != 1 else routes[0].title, "off": routes.is_empty()},
		{"id": "resume_test", "title": "Resume", "sub": "%d minutes in" % int(saved.minutes) if not saved.is_empty() else "Nothing saved", "off": saved.is_empty()},
		{"id": "park", "title": "Parking lesson", "sub": "Four ways to park, step by step"},
		{"id": "gears", "title": "Manual gears", "sub": "Short lessons"},
		{"id": "learn", "title": "Headset check", "sub": "Two minutes"},
		{"id": "how", "title": "How it works", "sub": "Controls, and what counts"},
		{"id": "report", "title": "Last report", "sub": "" if not report.is_empty() else "None yet", "off": report.is_empty()},
		{"id": "options", "title": "Options"},
		{"id": "quit", "title": "Quit"}]
	panel.open("Featherstone Drive", ("No controllers. Press PS on both, or use arrows and Enter. C recentres" if rig.no_controllers() else "Touch a card, or point and pull") if headset else "Arrows and Enter, or the mouse", list, 2, 4 if first or routes.is_empty() else 1 if not saved.is_empty() else 0)


func _pick_route() -> void:
	if routes.size() == 1:
		start_level(routes[0].id)
		return
	var list := []
	for r in routes: list.append({"id": "go:" + r.id, "title": r.title})
	list.append({"id": "back", "title": "Back"})
	panel.open("Pick a route", "Practice routes, not official ones", list, 1)


func _pick_lesson() -> void:
	var list := []
	for id in ParkingGeo.IDS: list.append({"id": "lesson:" + id, "title": ParkingCoach.TITLES[id]})
	list.append({"id": "menu", "title": "Back"})
	panel.open("Parking lesson", "The reference points suit this car. Set your own with your instructor.", list, 1)


func _pick_mode(id: String) -> void:
	picked = {"lesson": "park-" + id}
	panel.open(ParkingCoach.TITLES[id], "", [
		{"id": "mode:show", "title": "Show me", "sub": "Step by step, with arrows"},
		{"id": "mode:quiz", "title": "Test me", "sub": "No arrows"},
		{"id": "mode:drive", "title": "On my own", "sub": "The whole thing"},
		{"id": "park", "title": "Back"}], 2)


func _pause(why := "") -> void:
	_autosave()
	if state == State.DRIVE and car.gear != "P" and car.speed_mph < 0.5: rig.lever_wanted = false      # carrying on needs no lever
	state = State.PAUSE
	_count = 0.0
	car.enabled = false
	_freeze(true)
	rig.menu_open = true
	voice.hush()
	_hide_caption()
	var kept := is_test() and not level.has("from_s") and FileAccess.file_exists(RESUME_FILE)
	var list := [{"id": "resume", "title": "Carry on"}, {"id": "retry", "title": "Try it again" if level.has("from_s") or not is_test() else "Start again"}, {"id": "options", "title": "Options"}]
	if level.has("from_s"): list.append({"id": "report", "title": "Full report"})
	elif is_test(): list.append({"id": "finish", "title": "End the test"})
	list.append({"id": "menu", "title": "Menu"})
	if is_lesson():
		list.append({"id": "park", "title": "Other lessons"})
		if coach and coach.mode == "drive": list.insert(1, {"id": "parked", "title": "I have finished"})
	elif coach and "examiner" in coach and coach.examiner and "_man" in coach.examiner and not coach.examiner._man.is_empty():
		list.insert(1, {"id": "parked", "title": "I have finished parking"})
	if coach is FirstMinute: list.append({"id": "skip", "title": "Skip this"})
	if list.size() % 2 == 1: list.append({"id": "recentre", "title": "Recentre view"})
	panel.open("Paused", why if why != "" else "Your test is saved. Pausing is not a fault." if kept else "", list, 2)


## After a pause on the move. Everything stays still, steering as it was, until this has run out.
func _count_down(dt: float) -> void:
	if _count <= 0.0: return
	var was := ceili(_count)
	if not rig.grab.any_held(): rig.grab.follow(Feel.steer_to_wheel(car.steer, car.speed))
	_count -= dt
	# A foot on the brake is somebody driving again: go at once.
	if car.input.vr_brake > 0.3 or Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_SPACE): _count = 0.0
	if _count <= 0.0:
		_hide_caption()
		_freeze(false)
		car.enabled = true
	elif ceili(_count) != was or caption.text == "": say_caption("Hands on the wheel. %d" % ceili(_count))


## Stops everything while a menu is up, the car as well, so a pause at speed loses no road.
func _freeze(on: bool) -> void:
	car.set_physics_process(not on)
	if not on: _count = 0.0
	if world == null or world is TestPad: return
	world.set_physics_process(not on)
	world.set_process(not on)
	if "traffic" in world and world.traffic: world.traffic.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


## Keeps the test on disk, so it can be carried on later or after a crash.
func _autosave() -> void:
	if state != State.DRIVE or coach == null or not is_test() or level.has("from_s") or not card_open.is_empty(): return
	if not coach.has_method("save_state") or _testing(): return
	if "examiner" in coach and coach.examiner and coach.examiner.phase != "drive": return
	var d: Dictionary = coach.save_state()
	d.rewards = rewards.state()
	_write(RESUME_FILE, {"route": level.id, "seed": level.seed, "pose": Transform3D(Basis(Vector3.UP, car._yaw), car.global_position), "minutes": float(d.get("t", 0.0)) / 60.0, "manual": manual.on(), "coach": d})


func _resume_test() -> void:
	var d := _read(RESUME_FILE)
	if d.is_empty(): return
	_set_manual(d.get("manual", manual.on()))        # in the car it was started in
	start_level(d.route, {"resume": d.coach, "pose": d.pose, "seed": d.seed})


static func _write(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_var(d)


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var v: Variant = FileAccess.open(path, FileAccess.READ).get_var()
	return v if v is Dictionary else {}


func _options(at := 0) -> void:
	var shade: String = ["Off", "Light", "Strong"][settings.vignette]
	var sharp := "%d%%" % roundi(settings.sharp * 100)
	panel.open("Options", "", [
		{"id": "stick", "title": "Hands", "sub": "Rest on the wheel and gear stick" if settings.rest else "Squeeze L1 and R1 to hold"},
		{"id": "shade", "title": "Comfort shade", "sub": shade},
		{"id": "voice", "title": "Voice", "sub": "On" if settings.voice else "Off"},
		{"id": "sharp", "title": "Sharpness", "sub": sharp + " (next start)"},
		{"id": "exam", "title": "Mode", "sub": "Exam: nothing until the end" if settings.exam else "Practice: sounds and counter"},
		{"id": "seat", "title": "Seat", "sub": "Closer, further, higher, lower"},
		{"id": "car_page", "title": "Car", "sub": manual.summary()},
		{"id": "back", "title": "Back"}], 2, at)


# --- Seat ---------------------------------------------------------------------

var _seated := false             ## has sat back and been centred since the game started
var _after_seat := Callable()    ## what to do once that has happened


## Once per start, before the first drive. The headset's place when it was being put on is no guide.
func _sit_first(then: Callable) -> void:
	_after_seat = then
	rig.menu_open = true
	panel.open("Sit back, look ahead", "Hold still for 2 seconds", [{"id": "seat_skip", "title": "Skip"}], 1)
	rig.seat_watch.ask()


func _seat_found() -> void:
	if not _after_seat.is_valid(): return
	var then := _after_seat
	_after_seat = Callable()
	rig.seat_watch.asked = false
	rig.seat_watch.away = false
	_seated = true
	audio.play("pick")
	then.call_deferred()


func _seat(at := 0) -> void:
	var ahead := roundi(-rig.seat.z * 100.0)
	var up := roundi(rig.seat.y * 100.0)
	panel.open("Seat", "%d cm %s, %d cm %s" % [absi(ahead), "closer" if ahead >= 0 else "further", absi(up), "higher" if up >= 0 else "lower"], [
		{"id": "seat_f", "title": "Closer"},
		{"id": "seat_b", "title": "Further"},
		{"id": "seat_u", "title": "Higher"},
		{"id": "seat_d", "title": "Lower"},
		{"id": "seat_c", "title": "Centre me", "sub": "Sit back, look ahead first"},
		{"id": "seat_done", "title": "Done"}], 2, at)


func _nudge_seat(d: Vector3, at: int) -> void:
	rig.move_seat(d)
	mirrors.adjust(rig.eye())
	_save()
	_seat(at)


func _saved_seat() -> Vector3:
	var a: Variant = settings.get("seat")
	if not (a is Array and a.size() == 3 and a.all(func(x): return x is float or x is int)): return Vector3.ZERO
	return Vector3(a[0], a[1], a[2]).clamp(VRRig.SEAT_MIN, VRRig.SEAT_MAX)


func _chosen(id: String) -> void:
	audio.play("pick")
	if rig.hints and menu_hands.used: rig.hints.use("pick0"); rig.hints.use("pick1")
	var bits := id.split(":", true, 1)
	match bits[0]:
		"go": start_level(bits[1])
		"answer": _answer(int(bits[1]))
		"tell": TellMe.open(panel, bits[1])
		"page": _report_page(int(bits[1]))
		"fault": _fault_card(bits[1])
		"headings": _headings(int(bits[1]))
		"lesson": _pick_mode(bits[1])
		"car": manual.pick(bits[1])
		"clutch": manual.clutch(bits[1])
		"lever": manual.lever(bits[1])
		"gears": manual.lessons(int(bits[1]) if bits.size() > 1 else 0)
		"mode": start_level(level.id if state == State.RESULT and is_lesson() else picked.lesson, {"mode": bits[1]})
	match id:
		"mock": _pick_route()
		"park":
			if state != State.MENU: _menu()
			_pick_lesson()
		"clutch_next": manual.next_help()
		"learn": start_level("learn")
		"first", "not_now":
			if not _testing(): FirstMinute.remember()
			if id == "first": start_level("learn", {"mode": "first"})
			else: _menu()
		"find": start_level("learn", {"mode": "find"})
		"more": WhatCounts.more(panel, settings.checks)
		"checks": settings.checks = not settings.checks; _save(); WhatCounts.more(panel, settings.checks)
		"how": WhatCounts.choose(panel, manual.on())
		"counts": WhatCounts.open(panel, car.gearbox.settings.help if manual.on() else "")
		"buttons": manual.buttons()
		"car_page": manual.page()
		"clutch_page": manual.clutch_page()
		"gear_page": manual.gear_page()
		"skip":
			_resume()
			coach.skip()
		"resume_test": _resume_test()
		"report": _report_open()
		"untested": _untested()
		"bit": start_level(report.route, {"from_s": float(picked.retry_s)})
		"parked":
			_resume()
			coach.manoeuvre_done()
		"finish":
			_resume()
			if coach.has_method("finish_now"): coach.finish_now()
		"exam":
			settings.exam = not settings.exam
			if coach and "exam" in coach: coach.exam = settings.exam
			if cockpit.screen:
				cockpit.screen.hide_counts = settings.exam
				rewards._dash()
			_save(); _options(4)
		"quit": get_tree().quit()
		"retry": retry()
		"menu": _menu()
		"resume": _resume()
		"options": _options()
		"back": _back()
		"recentre": _act("recentre_now")
		"seat": _seat()
		"seat_f": _nudge_seat(Vector3(0, 0, -0.03), 0)
		"seat_b": _nudge_seat(Vector3(0, 0, 0.03), 1)
		"seat_u": _nudge_seat(Vector3(0, 0.02, 0), 2)
		"seat_d": _nudge_seat(Vector3(0, -0.02, 0), 3)
		"seat_c": _act("recentre_now")
		"seat_done": mirrors.adjust(rig.eye()); _save(); _options(5)
		"seat_skip": _seat_found()
		"stick":
			settings.rest = not settings.rest
			settings.stick = false
			settings.sticky = false
			rig.stick_only = false
			rig.drive.sticky = false
			if rig.controls:
				rig.controls.let_go()
				rig.controls.rest = settings.rest
				rig.hints.drive = HandHints.wanted(settings.rest, manual.on())
			if car.gearbox: car.gearbox.apply()
			_save(); _options(0)
		"shade": settings.vignette = (settings.vignette + 1) % 3; _save(); _options(1)
		"voice":
			settings.voice = not settings.voice
			voice.on = settings.voice
			_save(); _options(2)
		"sharp":
			settings.sharp = {1.0: 0.85, 0.85: 0.7, 0.7: 1.2}.get(settings.sharp, 1.0)
			_save(); _options(3)


## count: always count them in, standing still too.
func _resume(count := false) -> void:
	state = State.DRIVE
	_freeze(false)
	panel.clear()
	rig.menu_open = false
	car.hold = car.hold or car.speed_mph < 0.5
	if car.speed_mph < 0.5 and (not count or not card_open.is_empty()): car.enabled = true
	else:                          # on the move: time to take the wheel again before anything moves
		_count = COUNT
		_freeze(true)
	if not card_open.is_empty():
		rig.menu_open = true
		_show_ask()


## One button starts a practice bit again, but never throws away a whole test without asking.
func _ask_restart() -> void:
	if state == State.MENU: return
	if not is_test() or level.has("from_s") or state == State.RESULT:
		retry()
		return
	if state == State.DRIVE: _pause()
	panel.open("Start the test again?", "Everything marked so far will be lost.", [{"id": "resume", "title": "Carry on"}, {"id": "retry", "title": "Start again"}], 2)


func _back() -> void:
	if state == State.PAUSE: _pause()
	elif state == State.RESULT and not report.is_empty() and is_test(): _report_page(page)
	else: _menu()


func _act(what: String) -> void:
	_note("button " + what)
	match what:
		"ind_left": if state == State.DRIVE: car.input.signal_toggle(-1)
		"ind_right" when manual.crossed(): pass
		"ind_right": if state == State.DRIVE: car.input.signal_toggle(1)
		"reverse": if state == State.DRIVE: car.toggle_reverse(); audio.play("pick")
		"recentre", "recentre_now":
			if what == "recentre_now": rig.recentre()
			mirrors.adjust(rig.eye())
			_seat_found()
		"menu":
			if state == State.DRIVE: _pause()
			elif state == State.PAUSE: _resume()
		"retry": _ask_restart()
		"repeat" when manual.clicked(): pass
		"repeat": if state == State.DRIVE and coach and coach.has_method("repeat_last"): coach.repeat_last()
		"ok": if panel.visible: panel.press()
		"back": if panel.visible: _back()


## Car controls: by hand (dash_hands.gd), keys H, 4 to 9 and 0, or the pad (control_keys.gd).
func _control(id: String) -> void:
	if id == "" or state != State.DRIVE: return
	_note("control " + id)
	audio.play({"horn": "horn", "wash_front": "wash", "wash_rear": "wash", "window": "window"}.get(id, "pick"))
	var counts := cockpit.controls.use(id) or id == "skip" or car.input.has_robot()      # the test driver presses once
	if coach and coach.has_method("control_used") and counts: coach.control_used(id)
	elif coach is FindControls: coach.half_done(id)


## A fingertip on the screen, or a palm on the middle of the wheel for the horn.
func _touch() -> void:
	if dash_hands: dash_hands.update(state == State.DRIVE and not panel.visible)


## Next turn for the sat-nav face, only while the examiner has asked for it.
func _navigate() -> void:
	if cockpit.screen == null or cockpit.screen.face != "test": return
	var now := {}
	if coach and "examiner" in coach and coach.examiner and coach.examiner.mode == "satnav" and coach.last_frame.has("s"):
		var s: float = coach.last_frame.s
		for e in world.data.route.events:
			if not e.get("kind") in ["turn", "roundabout", "ahead", "loop"] or (e.get("turn") == null and e.get("exitNo") == null): continue
			var m := float(e.sLine) - s
			if m < -4.0: continue
			var shown := roundf(m / 10.0) * 10.0 if m < 180.0 else roundf(m / 45.0) * 45.0
			now = {"turn": e.turn if e.get("turn") != null else "ahead", "exit": int(e.exitNo) if e.get("exitNo") != null else 0, "metres": maxf(shown, 0.0), "name": e.name if e.get("name") != null else ""}
			break
	if now.hash() != cockpit.screen.nav.hash():
		cockpit.screen.nav = now
		cockpit.redraw()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_Q: _act("ind_left")
			KEY_E: _act("ind_right")
			KEY_R when car.gearbox: car.gearbox.lever.send(-1)
			KEY_R: _act("reverse")
			KEY_T, KEY_BACKSPACE: _act("retry")
			KEY_C: _act("recentre_now")
			KEY_F: _act("repeat")
			KEY_H: _control("horn")
			KEY_4: _control("wash_front")
			KEY_5: _control("wash_rear")
			KEY_6: _control("lights")
			KEY_7: _control("demist_front")
			KEY_8: _control("demist_rear")
			KEY_9: _control("window")
			KEY_ESCAPE: _act("back" if state == State.RESULT or state == State.MENU else "menu")
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: if panel.visible: _act("ok")
			KEY_LEFT, KEY_A: panel.move(Vector2i(-1, 0))
			KEY_RIGHT, KEY_D: panel.move(Vector2i(1, 0))
			KEY_UP, KEY_W: panel.move(Vector2i(0, -1))
			KEY_DOWN, KEY_S: panel.move(Vector2i(0, 1))
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_LEFT_SHOULDER: _act("ind_left")
			JOY_BUTTON_RIGHT_SHOULDER: _act("ind_right")
			JOY_BUTTON_B: _act("back" if panel.visible else "reverse")
			JOY_BUTTON_A: _act("ok")
			JOY_BUTTON_Y: _act("retry")
			JOY_BUTTON_START: _act("menu")
			JOY_BUTTON_BACK: _act("repeat")
			JOY_BUTTON_LEFT_STICK: _control("horn")
			JOY_BUTTON_DPAD_LEFT: panel.move(Vector2i(-1, 0))
			JOY_BUTTON_DPAD_RIGHT: panel.move(Vector2i(1, 0))
			JOY_BUTTON_DPAD_UP: panel.move(Vector2i(0, -1))
			JOY_BUTTON_DPAD_DOWN: panel.move(Vector2i(0, 1))
	elif panel.visible and not rig.active and (e is InputEventMouseMotion or e is InputEventMouseButton):
		var cam := rig.camera
		var hit: Variant = panel.point_at(cam.project_ray_origin(e.position), cam.project_ray_normal(e.position))
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and hit and hit[1]: panel.press()


func _pad_rumble(k: float, secs: float) -> void:
	for id in Input.get_connected_joypads(): Input.start_joy_vibration(id, k * 0.5, k, secs)


# --- Every frame ------------------------------------------------------------

func _process(dt: float) -> void:
	clock += dt
	_look(dt)
	_point()
	_comfort(dt)
	_count_down(dt)
	cockpit.update(car, rig.grab.angle if rig.origin else Feel.steer_to_wheel(car.steer, car.speed), dt)
	if _cap_left > 0.0:
		_cap_left -= dt
		if _cap_left <= 0.0: _hide_caption()
	_touch()
	if not card_open.is_empty() and state == State.DRIVE:
		_card_age += dt
		if car.input.has_robot() and _card_age > 1.0: _answer(0)      # the test driver has no hands
	if state == State.DRIVE:
		_save_wait += dt
		if _save_wait > 15.0:
			_save_wait = 0.0
			_autosave()
	_status_wait -= dt
	if int(clock * 4.0) != int((clock - dt) * 4.0): _navigate()
	if _status_wait <= 0.0:
		_status_wait = 1.0
		_show_status()
	_beat += dt
	if _beat > 5.0:
		_beat = 0.0
		_heartbeat()
	if clock > 3.0 and _frame_ms.size() < 20000:
		_frame_ms.append(dt * 1000.0)
		_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	if args.has("shot") and not _shot_done and clock >= float(args.get("shot-at", "3")):
		_shot_done = true
		_shot(args.shot)
	if args.has("quit-after") and clock >= float(args["quit-after"]):
		_report()
		get_tree().quit()


func _physics_process(dt: float) -> void:
	if not _script.is_empty() and state == State.DRIVE:
		_script_t += dt
		var now: Variant = null
		for f in _script:
			if float(f.get("t", 0)) <= _script_t: now = f
		car.set_robot(now)
	if _log:
		var p := car.global_position
		var c := rig.camera.global_transform
		_log.store_csv_line(PackedStringArray([clock, p.x, p.y, p.z, car._yaw, car.speed_mph, car.steer, car.throttle, car.brake, car.accel, car.lateral_accel, car._pitch, car._roll, car._body.x, car._body.y, c.origin.x, c.origin.y, c.origin.z, c.basis.get_euler().y].map(func(v): return "%.5f" % v)))


func _read_script(path: String) -> Array:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if j is Dictionary: j = j.get("frames", [])
	return j if j is Array else []


func _look(dt: float) -> void:
	if not rig.active and not args.has("simvr"):
		var yaw := 0.0
		var pitch := 0.0
		var far := Input.is_key_pressed(KEY_SHIFT)
		if Input.is_physical_key_pressed(KEY_1) or args.get("view") == "left": yaw = 95.0 if far else 48.0; pitch = -8.0
		elif Input.is_physical_key_pressed(KEY_2) or args.get("view") == "rear": yaw = 24.0; pitch = 8.0
		elif Input.is_physical_key_pressed(KEY_3) or args.get("view") == "right": yaw = -95.0 if far else -38.0; pitch = -12.0
		for id in Input.get_connected_joypads():
			var x := Input.get_joy_axis(id, JOY_AXIS_RIGHT_X)
			var y := Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)
			if absf(x) > 0.2: yaw = -x * 100.0
			if absf(y) > 0.3: pitch = -y * 25.0
		var k := 1.0 - exp(-dt * 11.0)
		look_yaw = lerpf(look_yaw, yaw, k)
		look_pitch = lerpf(look_pitch, pitch, k)
		rig.camera.rotation_degrees = Vector3(look_pitch - 3.0, look_yaw, 0)
	var f := car.body.global_basis.inverse() * -rig.camera.global_basis.z
	car.head_yaw = rad_to_deg(atan2(f.x, -f.z))
	car.head_pitch = rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))
	var headset: bool = rig.active or args.has("simvr")
	car.look_ok = look.complete() if headset else true
	car.hands = _hands_told(dt) if headset else -1
	if not car.input.has_robot(): car.look_target = look.target(car.head_yaw, car.head_pitch)


## Nobody is marked for loose hands without being told first: "Hold the wheel" and a buzz, then HANDS_TIME to do it.
func _hands_told(dt: float) -> int:
	var n := hands_on_wheel()
	if n != 0 or state != State.DRIVE or car.speed_mph < 5.0:
		_loose = 0.0
		return -1 if n == 0 else n
	var was := _loose
	_loose += dt
	if was <= HANDS_SAY and _loose > HANDS_SAY:
		say("Hands on the wheel" if settings.rest else "Hold the wheel")
		rig.pulse_both(160.0, 0.6, 0.25)
	return 0 if _loose > HANDS_SAY + HANDS_TIME else -1


## 0 to 2, or -1 when it cannot be marked: keys, a pad or the thumbstick are driving, or no controller is seen.
func hands_on_wheel() -> int:
	if car.input.source != "vr" or rig.on_stick() or not (rig.tracked(0) or rig.tracked(1)): return -1
	return int(rig.grab.held[0]) + int(rig.grab.held[1])


func _point() -> void:
	if menu_hands: menu_hands.update(get_process_delta_time())


func _comfort(dt: float) -> void:
	_fade = move_toward(_fade, 0.0, dt / 0.25)
	var edge := 0.0
	if rig.active or args.has("simvr"):
		var push: float = clampf((absf(car.yaw_rate) - 0.12) / 0.5, 0.0, 1.0) * [0.0, 0.55, 1.0][settings.vignette]
		var now := float(veil.get_meta("edge", 0.0))
		edge = lerpf(now, push, 1.0 - exp(-dt * 4.0))
		veil.set_meta("edge", edge)
	veil.visible = _fade > 0.0 or edge > 0.01
	var m: ShaderMaterial = veil.material_override
	m.set_shader_parameter("fade", _fade)
	m.set_shader_parameter("edge", edge)


func _hide_caption() -> void:
	caption.text = ""
	caption_back.visible = false
	_cap_left = 0.0


## Short log for finding faults: user://headset-test.log, and the engine's own log.
func _note(text: String) -> void:
	print("GAME ", text)
	if _notes == null: _notes = FileAccess.open("user://test-run.log" if args.has("nosave") or args.has("simvr") else "user://headset-test.log", FileAccess.WRITE)
	if _notes:
		_notes.store_line("%8.2f  %s" % [Time.get_ticks_msec() / 1000.0, text])
		_notes.flush()


## Every few seconds in a headset: what the controllers say and how fast it runs.
func _heartbeat() -> void:
	if not rig.active: return
	var r := func(i: int) -> String: return "%s grip %.2f trigger %.2f stick %s held %s" % ["tracked" if rig.tracked(i) else "NOT TRACKED", rig.grip(i), rig.trigger(i), rig.stick(i).snapped(Vector2(0.01, 0.01)), rig.grab.held[i]]
	_note("fps %d  gpu %.1f ms  head %s  | L %s | R %s | wheel %.0f  %.0f mph" % [Engine.get_frames_per_second(), RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), rig.camera.position.snapped(Vector3.ONE * 0.01), r.call(0), r.call(1), rig.grab.angle, car.speed_mph])


## The menu names the problem when the controllers are missing, and clears it when they appear.
var _had_none := false
func _check_controllers() -> void:
	var none := rig != null and rig.no_controllers()
	if none == _had_none: return
	_had_none = none
	if state == State.MENU and panel.visible and panel.cards.size() > 0 and panel.cards[0].id == "mock":
		var at := panel.index
		_menu()
		panel.index = at
		panel._paint()


func _show_status() -> void:
	if panel: _check_controllers()
	var now := " | ".join(rig.status_lines().slice(0, 3)) if rig else ""
	if now != _last_status:
		_last_status = now
		_note(now)
	if cockpit: cockpit.set_status("\n".join(rig.status_lines()))


# --- Saving and reports -------------------------------------------------------

func _load() -> void:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://progress.json")) if FileAccess.file_exists("user://progress.json") else null
	if j is Dictionary:
		settings.merge(j.get("settings", {}), true)
		settings.vignette = int(settings.vignette)


func _save() -> void:
	if args.has("robot") or args.has("simvr") or args.has("nosave"): return
	settings.seat = [snappedf(rig.seat.x, 0.001), snappedf(rig.seat.y, 0.001), snappedf(rig.seat.z, 0.001)]
	var f := FileAccess.open("user://progress.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"settings": settings}))


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _report() -> void:
	if _frame_ms.is_empty(): return
	var a := _frame_ms.duplicate(); a.sort()
	var g := _gpu_ms.duplicate(); g.sort()
	print("FRAMES n=%d median=%.2f p95=%.2f p99=%.2f max=%.2f ms | gpu median=%.2f p95=%.2f ms | mirror redraws=%d" % [a.size(), a[a.size() / 2], a[int(a.size() * 0.95)], a[int(a.size() * 0.99)], a[-1], g[g.size() / 2], g[int(g.size() * 0.95)], mirrors.redraws])
