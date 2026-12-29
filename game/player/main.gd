extends Node3D
## The game: puts you in the car, shows the cards, starts and restarts levels.
##
## Command line after `--`:
##   --level=<id>        learn, or a place in game/data          --robot=<file.json>  timed inputs
##   --shot=<png>        save a picture (at --shot-at=s)   --quit-after=<s>     stop
##   --flat              no headset                        --simvr              headset logic, poses from code
##   --log=<csv>         speed, steering, body motion      --view=left|right|rear   hold a look
##   --from=<s>          start this many metres along the route    --card=report        open the last result
##   --mode=first with --level=learn starts the tutorial
##   --manual            the manual car, whatever was saved. A test without it gets the automatic
##   --plain             built-in cockpit instead of the art one     --scale=<x>   load test

enum State { MENU, DRIVE, PAUSE, RESULT }
const RESUME_FILE := "user://resume.dat"
const REPORT_FILE := "user://last-report.dat"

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
var guide := Guide.new()          ## Coached drive: what to do and when, shown on the road and in the car
var ring: RingPractice            ## the Roundabouts tab: the game that is on, one of these two
var ring_drive := RingPractice.new()
var ring_early := RingEarly.new()
var manual := ManualCar.new(self)      ## the car with a gear lever: manual_car.gd
var look := Look.new()
var setup: Node                   ## mirrors, wheel and seat, set by the learner: game/setup
var panel: CardPanel
var caption := {"text": ""}        ## what was said last, in full. What is shown: hud
var panel_place := PanelPlace.new()      ## where the cards stand: ui/panel_place.gd
var hud := Hud.new()             ## the one driving display: ui/hud.gd
var veil: MeshInstance3D
var world: Node
var world_name := ""
var coach: Node
var routes: Array = []            ## [{id, title}]
var level := {}
var report := {}
var picked := {}                  ## the fault being looked at
var page := 0
var settings := {"version": 2, "guidance": true, "parking": 0, "voice": true, "traffic": "normal", "vignette": 1, "manual": true, "told": [], "seat": [0.0, 0.0, 0.0],
	"did": {}, "fixed": "", "routes": {}, "results": {}, "tab": "tests", "ring": {}, "guide": {"at": 0.0, "places": {}, "streak": 0}}      ## next_step.gd from_file() reads old ones
signal help_changed(on: bool)     ## Settings > Guidance: ask help_on()
var step := {}                    ## what the lesson wants now: {icon, main, next}. The small screen and the windscreen both show this
var menus: Menus
var test_over := TestOver.new(self)      ## a fail ends the mock test: test_over.gd
var _save_wait := 0.0
const HANDS_SAY := 0.7            ## seconds with no hand on the wheel before "Hold the wheel" is said
const HANDS_TIME := 3.0           ## and then before it can start to count
var _loose := 0.0
const COUNT := 3.0                ## seconds to take the wheel again after a pause on the move
var _count := 0.0
var _last_event := -1
var menu_hands: MenuHands
var dash_hands: DashHands
var _toast := 0.0
var look_yaw := 0.0
var look_pitch := 0.0
var clock := 0.0
var _cap_left := 0.0
var _voice_kind := ""
var _fade := 0.0
var _bar: MeshInstance3D
var _dark := false                ## the view stays black until this is false again
var _sign: Node3D                 ## what is starting, seen in the dark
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
var _notes: FileAccess
var _last_status := ""
var _beat := 0.0


func _ready() -> void:
	if get_tree().get_script(): _watch_test()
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
	rig.setup(car, args.has("simvr"), args.has("flat") or args.has("simvr"))
	cockpit = Cockpit.new()
	cockpit.name = "Cockpit"
	car.body.add_child(cockpit)
	cockpit.setup(str(Profile.of("car_model")) if settings.manual else "automatic")
	rig.cockpit = cockpit
	mirrors = Mirrors.new()
	car.body.add_child(mirrors)
	mirrors.setup(rig.camera, cockpit.art)
	mirrors.adjust(rig.eye())
	audio = CarAudio.new()
	add_child(audio)
	audio.setup(car)
	voice = Voice.new()
	voice.keep = not args.has("nosave")
	add_child(voice)
	voice.on = settings.voice and not args.has("mute")
	car.body_scale = Feel.BODY_VR if rig.active else 1.0
	_ui()
	add_child(rewards)
	rewards.setup(self)
	add_child(guide)
	guide.setup(self)
	for r in [ring_drive, ring_early]:
		add_child(r)
		r.setup(self)
	ring = ring_drive
	add_child(ControllerWatch.new(self))
	add_child(LostController.new(self))
	add_child(HeadsetOff.new(self))
	add_child(test_over)
	add_child(manual)
	manual.set_on(settings.manual)
	setup = load("res://setup/setup.gd").new()
	add_child(setup)
	setup.attach(self)
	rig.action.connect(_act)
	rig.status_changed.connect(_show_status)
	rig.pose_ready.connect(func(): _fade = 1.0; mirrors.adjust(rig.eye()); _seat_found())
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
		rig.controls.grabbed.connect(func(_item, _i): audio.play("grab"))
		rig.controls.released.connect(func(_item, _i): audio.play("drop"))
		menu_hands = MenuHands.new()
		menu_hands.setup(rig, panel, _dot, _beam)
		dash_hands = DashHands.new()
		dash_hands.rig = rig
		dash_hands.cockpit = cockpit
		dash_hands.pressed.connect(_control)
		rig.presence.fell_asleep.connect(func(words: String): if state == State.DRIVE: say(words + "."))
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
		await _load_world("learn", _start_no)
		report = _read(REPORT_FILE)
		if args.get("card") == "report" and not report.is_empty(): _report_open()
		else: _menu()
	if xr and rig.active: _note("eye picture size %s" % xr.get_recommended_target_size())
	_show_status()


## Cards sit in front of this car's driver.
func _place_ui() -> void:
	panel_place.place()


func _ui() -> void:
	panel = CardPanel.new()
	car.body.add_child(panel)
	panel.chosen.connect(_chosen)
	panel.picked.connect(func(_id): audio.play("pick"))
	menus = Menus.new(self, panel)
	panel_place.setup(self, panel)
	add_child(panel_place)
	_place_ui()
	car.body.add_child(hud)
	hud.setup(self)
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

## The test centre's routes that have a road built: [{id, title}], in the profile's order.
func _find_routes() -> Array:
	var out := []
	for id in Profile.of("routes"):
		if not FileAccess.file_exists("res://data/%s.json" % id): continue
		var top := FileAccess.open("res://data/%s.json" % id, FileAccess.READ).get_buffer(600).get_string_from_ascii()
		var m := RegEx.create_from_string("\"title\":\\s*\"([^\"]*)\"").search(top)
		out.append({"id": id, "title": m.get_string(1) if m else id})
	return out


func _title(id: String) -> String:
	for r in routes: if r.id == id: return r.title
	return id


## extra: {} for a new test, {resume, pose} to carry on, {from_s} to try one bit again.
func start_level(id: String, extra := {}) -> void:
	if _starting: return
	if rig.active and (not _seated or rig.seat_watch.away): _sit_quietly()
	var no := _new_start()
	if not await _go_dark(no): return
	_sign_up(menus.starting(id, extra))          # only in the dark, when the page is long gone
	_note("level %s %s" % [id, extra.keys()])
	level = {"id": id, "seed": Time.get_ticks_usec() % 100000, "controls": []}      # no controls: the examiner asks for none on the way
	level.merge(extra, true)
	if id.begins_with("gears-"): manual.set_on(true)
	for r in [ring_drive, ring_early]: r.forget()
	ring = ring_early if extra.get("game") == "early" else ring_drive
	var began := clock
	if not await _load_world(id, no): return
	_hide_caption()
	_make_coach()
	mirrors.dip(is_lesson())
	if is_mock() and not _testing():
		settings.routes[id] = Time.get_unix_time_from_system()
		_save()
	while clock - began < READ:       # long enough to read what is starting
		await get_tree().process_frame
		if no != _start_no: return
	_starting = false
	_sign_down()
	retry()


const READ := 0.5
const BAR := 0.40
const FADE := 0.22                ## seconds to black, and back


## Every start has a number. Menu can call one off at any moment: then the number is no longer its own, and it stops by itself.
var _start_no := 0
var _half := {}                  ## a town that was still being built when it was called off: {id, town, work}


func _new_start() -> int:
	_starting = true
	_start_no += 1
	panel.clear()
	return _start_no


## Menu while something is starting: the menu, at once. Whatever was being made is no longer waited for.
func _call_off() -> void:
	_note("start called off")
	_start_no += 1
	_starting = false
	_sign_down()
	if world == null or not world.is_inside_tree():
		world = TestPad.new()
		world_name = "learn"
		add_child(world)
		car.world = world
		world.load_scene("learn")
		car.reset_to(world.spawn(""))
	if state == State.DRIVE: state = State.MENU
	_menu()


## Black first, then the place changes, so nothing is ever seen to jump, appear or stand empty. False: called off.
func _go_dark(no: int) -> bool:
	_dark = true
	while _fade < 1.0 and no == _start_no: await get_tree().process_frame
	return no == _start_no


## The same place once more, or the next situation on it.
func go_again(what := retry) -> void:
	if _starting: return
	if not await _go_dark(_new_start()): return
	_starting = false
	what.call()


## [name, picture, line under it], standing where the driving display is.
func _sign_up(words: Array) -> void:
	_sign_down()
	_sign = Node3D.new()
	var t := CardPanel.text(words[0], 0.055)
	var photo: bool = str(words[1]).begins_with("rb:") and RingPic.has(words[1].trim_prefix("rb:"))
	var pic := RingPic.make(words[1].trim_prefix("rb:"), 0.34, Color.WHITE, 121, true) if photo else CardIcon.make(words[1], 0.09, Color.WHITE, 121)
	pic.position.y = 0.225 if photo else 0.10
	_sign.add_child(t)
	_sign.add_child(pic)
	if words[2] != "":
		var l := CardPanel.text(words[2], 0.028, CardPanel.DIM)
		l.position.y = -0.065
		_sign.add_child(l)
	for l in _sign.get_children():
		if l is Label3D:
			l.no_depth_test = true
			l.render_priority = 121
		elif not photo: l.material_override.no_depth_test = true
	car.body.add_child(_sign)
	var eye: Vector3 = rig.eye()
	_sign.position = eye + Vector3(0, -0.10, -1.2)
	# A town takes a while: a thin bar under its name shows that it is coming.
	_bar = MeshInstance3D.new()
	_bar.mesh = QuadMesh.new()
	_bar.mesh.size = Vector2(BAR, 0.006)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA        # drawn after the black, as the words are
	m.albedo_color = Color(0.35, 0.70, 1.0)
	m.no_depth_test = true
	m.disable_fog = true
	m.render_priority = 121
	_bar.material_override = m
	_bar.position = Vector3(0, -0.11, 0)
	_bar.visible = false
	_sign.add_child(_bar)


func _sign_down() -> void:
	if _sign:
		_sign.hide()
		_sign.queue_free()
	_sign = null


func is_test() -> bool:
	return str(level.get("id")) != "learn" and not is_lesson() and not is_gears() and not is_meeting()


## A marked test: a whole one, not a bit of it tried again and not the guided drive. Nobody helps here.
func is_mock() -> bool: return not level.is_empty() and is_test() and not is_ring() and not level.has("from_s") and not Guide.is_guide(level)


## One roundabout, one way after another: ring_practice.gd
func is_ring() -> bool: return str(level.get("id")).begins_with("ring-")


func is_gears() -> bool:
	return str(level.get("id")).begins_with("gears-")


## Parked cars: go or wait?
func is_meeting() -> bool:
	return str(level.get("id")).begins_with("meet-")


## Set before the drive starts, never on the move. A guided drive is quiet. Other drivers only break rules in a
## whole mock test: never in a lesson, a guided drive or a bit tried again.
func _set_traffic() -> void:
	if world == null or not "traffic" in world or world.traffic == null: return
	var guided: bool = str(level.get("mode", "")) != ""
	world.traffic.rule_breakers = is_mock()
	var to: String = "light" if guided and settings.traffic == "normal" else settings.traffic      # Settings > Traffic: what they chose goes before what we suggest
	if world.traffic.density != to: world.traffic.set_density(to)


func is_lesson() -> bool:
	return str(level.get("id")).begins_with("park-")


## Moves the car back and starts again. The road stays loaded, so this is instant.
func retry() -> void:
	if level.is_empty() or world == null: return
	state = State.DRIVE
	_freeze(false)
	panel.clear()
	rig.menu_open = false
	_dark = false
	_fade = 1.0
	voice.hush()
	_last_event = -1
	for k in ["safety", "turn", "say", "serious", "fault", "guide", "praise"]: hud.drop(k)
	test_over.begin()
	if is_ring(): ring.place()
	car.reset_to(_start_pose())
	if world.has_method("car_moved"):      # tells the route tracker where the car went
		var at := float(level.get("from_s", 0.0))
		if level.has("resume"): at = float(level.resume.get("s", -1.0))
		world.car_moved(at)
	manual.begin()
	_set_traffic()
	car.hold = is_test()
	rig.lever_wanted = is_test()
	rig.grab.reset()
	car.enabled = true
	_script_t = 0.0
	_save_wait = 0.0
	if cockpit.screen:
		cockpit.screen.strip = false
		cockpit.screen.share = -1.0
		cockpit.screen.lit = {}
		cockpit.redraw()
	_step({})
	if coach: coach.start(level, car, world)
	if is_test() and "examiner" in coach:       # a test saved by an older version may still have a question waiting
		coach.examiner._show_state = "skip"
		coach.examiner._wrong = 0
	if coach and "hotspots" in coach and not help_on():       # the examiner's tips are guidance too
		for h in coach.hotspots.spots: coach.hotspots._said[h.id] = true
	rewards.begin(coach, level.get("resume", {}).get("rewards", {}))
	guide.begin(coach)
	if is_ring(): ring.go()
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


## False: it was called off meanwhile.
func _load_world(want: String, no: int) -> bool:
	if world and world_name == want: return true
	if coach:                      # it must not run on without its road
		remove_child(coach)
		coach.queue_free()
		coach = null
	if world:
		remove_child(world)
		world.queue_free()
		world = null
	world_name = ""
	var place: Node = null
	if want.begins_with("park-"): place = ParkingLot.new()
	elif want.begins_with("gears-"): place = load("res://gearbox/gear_road.gd").new()
	elif want.begins_with("meet-"): place = MeetingRoad.new()
	elif _half.get("id", "") == want: place = _half.town
	elif want != "learn":
		for path in ["res://world/world.tscn", "res://world/world.gd"]:
			if place == null and ResourceLoader.exists(path):
				var r: Resource = load(path)
				place = r.instantiate() if r is PackedScene else r.new()
	if place == null:
		if want != "learn": push_warning("No world for '%s', using the practice road" % want)
		place = TestPad.new()
	if place is DriveWorld:            # a whole town: built beside the game, so that the headset keeps its pictures meanwhile
		var work: Thread
		if _half.get("id", "") == want: work = _half.work
		else:
			_let_go(_half)
			work = Thread.new()
			work.start(place.load_scene.bind(want))
		_half = {"id": want, "town": place, "work": work}
		while work.is_alive():
			_show_bar(place)
			await get_tree().process_frame
			if no != _start_no: return false      # it is built all the same: starting it again goes on from there
		_half = {}
		work.wait_to_finish()
		if not await _add_slowly(place, no): return false
		world = place
		world_name = want
		car.world = world
		return await _world_in(no)
	world = place
	add_child(world)
	car.world = world
	var ready_now := [false]
	if world.has_signal("ready_to_drive"): world.connect("ready_to_drive", func(): ready_now[0] = true, CONNECT_ONE_SHOT)
	else: ready_now[0] = true
	world.load_scene(want)
	var waited := 0.0
	while not ready_now[0] and waited < 30.0:
		await get_tree().process_frame
		if no != _start_no: return false
		waited += get_process_delta_time()
	world_name = want
	return await _world_in(no)


## A town that nobody wants any more, once it is finished.
func _let_go(half: Dictionary) -> void:
	if half.is_empty(): return
	while half.work.is_alive(): await get_tree().process_frame
	half.work.wait_to_finish()
	half.town.queue_free()


func _exit_tree() -> void:
	if _half.is_empty(): return
	_half.work.wait_to_finish()
	_half.town.free()


func _show_bar(town: DriveWorld) -> void:
	if _sign == null: return
	var k: float = maxf(town.built, 0.01)
	_bar.visible = true
	_bar.scale.x = k
	_bar.position.x = BAR * (k - 1.0) * 0.5


## The finished town goes into the scene a few pieces at a time, never more than a moment in one picture. It stands still until all is there.
func _add_slowly(town: DriveWorld, no: int) -> bool:
	var parts := []
	for part in town.get_children():
		var inner: Array[Node] = []
		if part.get_child_count() > 30 and not part is CollisionObject3D: inner = part.get_children()
		for q in inner: part.remove_child(q)
		town.remove_child(part)
		parts.append([town, part])
		for q in inner: parts.append([part, q])
	town.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(town)
	var t0 := Time.get_ticks_usec()
	for i in parts.size():
		var p: Array = parts[i]
		town.built = 0.85 + 0.15 * i / parts.size()
		if p[1] is CollisionObject3D: p[1].disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE      # into the physics now, not all of them at the end
		p[0].add_child(p[1])
		if Time.get_ticks_usec() - t0 > 9000:
			_show_bar(town)
			await get_tree().process_frame
			if no != _start_no:
				_take_apart(town, parts)
				return false
			t0 = Time.get_ticks_usec()
	town.process_mode = Node.PROCESS_MODE_INHERIT
	return true


## Out again the way it came in, a little in each picture.
func _take_apart(town: Node, parts: Array) -> void:
	remove_child(town)
	var t0 := Time.get_ticks_usec()
	for i in range(parts.size() - 1, -1, -1):
		parts[i][1].free()
		if Time.get_ticks_usec() - t0 > 3000:
			await get_tree().process_frame
			t0 = Time.get_ticks_usec()
	town.free()


func _world_in(no: int) -> bool:
	_light_shadows()
	await get_tree().physics_frame
	await get_tree().physics_frame
	if no != _start_no: return false
	car.reset_to(world.spawn(""))
	return true


## Four layers of sun shadow took a quarter of the drawing time on the processor (test/draw_cost.gd): the road is gone
## through once more for each. Two do, the near one reaching as far as the car in front.
func _light_shadows() -> void:
	for n in world.find_children("*", "DirectionalLight3D", true, false):
		if n.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS: continue
		n.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		n.directional_shadow_split_1 = 0.14


func _make_coach() -> void:
	if coach:
		remove_child(coach)
		coach.queue_free()
		coach = null
	if world is MeetingRoad:
		coach = MeetingCoach.new()
		coach.help = help_on
		coach.pick = func(but: String) -> String: return menus.step.lesson("cars", but)
		coach.restart.connect(retry)
	elif world is ParkingLot:
		coach = ParkingCoach.new()
		coach.in_vr = rig.active or args.has("simvr")
		coach.mirrors = mirrors
		coach.hud = hud
		coach.help = func() -> float: return 1.0 if help_on() and not panel.visible else 0.0
		coach.more = func() -> int: return settings.parking
		coach.step_in_thread = not args.has("onethread")
	elif is_gears():
		coach = load("res://gearbox/gear_lessons.gd").new()
		coach.in_vr = rig.active or args.has("simvr")
		coach.moved.connect(func(): _fade = 1.0; rig.grab.reset())
	elif world is TestPad:            # the tutorial, or with mode "comfort" only its first part. No mode: an empty pad, for tests
		if str(level.get("mode", "")) != "":
			coach = FirstMinute.new()
			coach.game = self
			coach.noted.connect(_note)
	else:
		for path in ["res://coach/coach.tscn", "res://coach/coach.gd"]:
			if coach == null and ResourceLoader.exists(path):
				var r: Resource = load(path)
				coach = r.instantiate() if r is PackedScene else r.new()
				if coach and is_test() and not is_ring(): coach.add_child(StopMarks.new(self))
	if coach == null: return
	coach.name = "Coach"
	add_child(coach)
	coach.connect("say", func(t: String): say(t, "turn"))
	coach.connect("finished", _finished)
	if coach.has_signal("lesson"): coach.connect("lesson", _step)
	if coach.has_signal("tell"): coach.connect("tell", func(t: String): voice.speak(manual.words(t)))
	if coach.has_signal("fault"): coach.connect("fault", _fault)


func say_caption(text: String, line := "") -> void:
	var was := voice.on
	voice.on = false
	say(text, line)
	voice.on = was


## line: "turn" for the examiner and the lessons, "say" for the car. In a lesson the car is part of the lesson.
func say(text: String, line := "") -> void:
	text = manual.words(text)
	caption.text = text
	_cap_left = maxf(3.5, 1.6 + text.length() * 0.075)
	if line == "": line = "say" if is_test() else "turn"
	hud.caption(text, line, _cap_left)
	_voice_kind = "now" if text == "Stop!" or Hud.urgent(text) else "direction" if line == "turn" and is_test() else ""
	voice.speak(text, _voice_kind)


## What the lesson wants now. The same words go to the small screen and the windscreen (ui/hud.gd reads `step`).
func _step(d: Dictionary) -> void:
	if state != State.DRIVE: d = {}      # a lesson that has ended, or stands still behind a page, has no step: the clock
	if not help_on() and d.has("next"): d = d.merged({"next": ""}, true)
	if step.hash() == d.hash(): return
	step = d
	var bad := DashScreen.wrong(d)
	if bad != "": _note("SMALL SCREEN " + bad)
	if cockpit.screen and cockpit.screen.put(d): cockpit.redraw()


## One soft sound, the words in the windscreen and on the dash.
func _fault(f: Dictionary) -> void:
	_note("FAULT %s %s: %s" % [f.get("severity"), f.get("heading"), f.get("show")])
	test_over.saw(f)
	if not help_on(): return            # as in the real thing: nobody says a word until the end
	audio.play("mark")
	if not rewards.has_signal("faulted"): hud.fault(str(f.get("show", f.get("name", ""))), str(f.get("severity", "")), f.get("sure", true) and not f.get("estimate", false))


func _finished(r: Dictionary, at_once := false) -> void:
	if state == State.RESULT: return
	state = State.RESULT
	car.enabled = false
	panel.clear()
	_step({})
	audio.play("good")
	if guide.finish(): return
	if is_ring():
		_note("RESULT " + JSON.stringify(r.get("faults", []).map(func(f): return "%s/%s %s" % [f.heading, f.kind, f.severity])))
		_hide_caption()
		rig.menu_open = true
		ring.ended(r)
		return
	menus.step.finished(r)
	_note("RESULT " + JSON.stringify(r.duplicate()).left(1500))
	if not is_test():
		await get_tree().create_timer(0.7).timeout
		if state != State.RESULT or panel.visible: return
		_hide_caption()
		rig.menu_open = true
		if is_gears(): manual.lesson_done(r)
		else: menus.end(str(r.get("good", "Done")), str(r.get("fix", "")), {}, [], CardPanel.INK, "", not r.get("ok", true) or r.get("verdict") == "error")
		if is_meeting(): coach.above(panel)
		return
	var whole := not level.has("from_s")
	r = r.duplicate(true)
	r.route = level.id
	r.whole = whole
	r.with_help = rewards.helped
	if whole:
		rewards.progress.look()
		r.reached_end = rewards.progress.whole()
		if not r.reached_end and test_over.over.is_empty(): _not_finished(r)
		if not _testing():
			r.last = WentWell.keep(r, _read(REPORT_FILE))
		report = r
		if not _testing():
			_write(REPORT_FILE, r)
			DirAccess.remove_absolute(RESUME_FILE)
		menus.step.drove(r)
	if not at_once: await get_tree().create_timer(2.5).timeout
	if state != State.RESULT or panel.visible: return      # Menu brought it up sooner
	_hide_caption()
	rig.menu_open = true
	if whole: _report_open()
	else: _bit_done(r)


## Ended before the yard: no pass and no fail, only what was seen so far.
func _not_finished(r: Dictionary) -> void:
	var length: float = coach.examiner.length
	var s: float = rewards.progress.fraction * length
	r.passed = false
	r.verdict = "unfinished"
	r.km = [s / 1000.0, length / 1000.0]
	r.why = "Ended early."


## Started by a test script (-s). Loaded only then: test/ does not go with the game.
func _watch_test() -> void:
	var minutes := 20.0
	for a in OS.get_cmdline_user_args(): if a.begins_with("--limit="): minutes = float(a.trim_prefix("--limit="))
	load("res://player/test/test_end.gd").watch(get_tree(), minutes)


func _testing() -> bool:
	return args.has("robot") or args.has("nosave") or args.has("simvr") or car.input.has_robot()


# --- Report -----------------------------------------------------------------

func _ranked() -> Array:
	var by := {}
	for f in report.get("faults", []): by[f.id] = f
	return report.get("worst_first", by.keys()).filter(func(i): return by.has(i)).map(func(i): return by[i])


static func _when(f: Dictionary) -> String:
	var t := int(f.get("t", 0.0))
	return "%d:%02d" % [t / 60, t % 60]


func _report_open() -> void:
	state = State.RESULT
	rig.menu_open = true
	car.enabled = false
	menus.report()


func _fault_card(id: String) -> void:
	for f in report.faults: if str(f.id) == id: picked = f
	menus.fault(picked)


## The end of a bit tried again: what was marked in it, and all the faults of the test it came from.
func _bit_done(r: Dictionary) -> void:
	rig.menu_open = true
	var n := int(r.get("driving", 0)) + int(r.get("serious", 0)) + int(r.get("dangerous", 0))
	menus.end("No faults this time" if n == 0 else "1 fault" if n == 1 else "%d faults" % n, [], {}, [Menus.faults_button()], CardPanel.INK, "", n > 0)


# --- Cards ----------------------------------------------------------------

func _menu() -> void:
	if _starting: return              # a page never opens over something that is starting
	_stop_waiting()
	_autosave()
	if state != State.MENU: menus.open_tab(menus.tab_of_drive())      # back where they started from
	if coach is MeetingCoach and coach.replay: coach.replay.stop()      # its film belongs to the page that is left
	state = State.MENU
	car.enabled = false
	_dark = false
	_freeze(true)
	rig.menu_open = true
	voice.hush()
	_hide_caption()
	hud.clear()
	_step({})
	var headset: bool = rig.active or args.has("simvr")
	menus.home(("No controllers: press PS on both, or use the keys" if rig.no_controllers() else _how("Touch a card, or point and pull")) if headset else _how("Arrows and Enter, or the mouse"))


## How to choose, until the first choice has been made.
func _how(words: String) -> String: return "" if "menu" in settings.told else words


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
	var kept := is_mock() and FileAccess.file_exists(RESUME_FILE)
	hud.clear()
	menus.pause(kept, why)



## A drive that begins on the move: time to take the wheel first.
func count_in() -> void:
	car.enabled = false
	_freeze(true)
	_count = COUNT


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
	if state != State.DRIVE or coach == null or not is_mock(): return
	if not coach.has_method("save_state") or _testing(): return
	if "examiner" in coach and coach.examiner and coach.examiner.phase != "drive": return
	if not test_over.over.is_empty():         # already failed, and carried on: nothing to come back to
		DirAccess.remove_absolute(RESUME_FILE)
		return
	var d: Dictionary = coach.save_state()
	d.rewards = rewards.state()
	_write(RESUME_FILE, {"route": level.id, "seed": level.seed, "pose": Transform3D(Basis(Vector3.UP, car._yaw), car.global_position), "minutes": float(d.get("t", 0.0)) / 60.0, "manual": manual.on(), "coach": d})


## The test that was left, if it can still be passed. One that had already failed is thrown away: a new one is better.
func saved_test() -> Dictionary:
	var d := _read(RESUME_FILE)
	if d.is_empty() or not d.get("coach") is Dictionary: return {}
	var bad := bool(d.coach.get("failed", false))
	var n := 0
	for f in d.coach.get("ledger", {}).get("faults", []) + d.coach.get("ledger", {}).get("wait", []):
		if f.get("estimate", false) or not f.get("sure", true): continue
		if f.severity == "driving": n += 1
		else: bad = true
	if not bad and n <= 15: return d
	if not _testing(): DirAccess.remove_absolute(RESUME_FILE)
	return {}


func _resume_test() -> void:
	var d := saved_test()
	if d.is_empty():
		_menu()
		return
	manual.set_on(d.get("manual", manual.on()))        # in the car it was started in
	start_level(d.route, {"resume": d.coach, "pose": d.pose, "seed": d.seed})


static func _write(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_var(d)


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var v: Variant = FileAccess.open(path, FileAccess.READ).get_var()
	return v if v is Dictionary else {}


# --- Seat ---------------------------------------------------------------------

var _seated := false             ## has been centred at the wheel since the game started
var _sitting := false            ## waiting for a still head, to do that


## The first drive after the headset went on: where it was then is no guide to the seat. No card and no question:
## the first time the head is still while the car stands, the view is centred. Driving off ends the wait.
func _sit_quietly() -> void:
	_sitting = true
	rig.seat_watch.ask()


func _seat_found() -> void:
	if not _sitting: return
	_sitting = false
	rig.seat_watch.asked = false
	rig.seat_watch.away = false
	_seated = true


func _stop_waiting() -> void:
	_sitting = false
	rig.seat_watch.asked = false


func _saved_seat() -> Vector3:
	var a: Variant = settings.get("seat")
	if not (a is Array and a.size() == 3 and a.all(func(x): return x is float or x is int)): return Vector3.ZERO
	return Vector3(a[0], a[1], a[2]).clamp(VRRig.SEAT_MIN, VRRig.SEAT_MAX)


func _chosen(id: String) -> void:
	if _starting: return
	if not "menu" in settings.told:
		settings.told.append("menu")
		_save()
	if rig.hints and menu_hands.used: rig.hints.use("pick0"); rig.hints.use("pick1")
	if setup.chosen(id): return
	var bits := id.split(":", true, 1)
	match bits[0]:
		"go": start_level(bits[1])
		"page": menus.faults(int(bits[1]))
		"fault": _fault_card(bits[1])
	if menus.chosen(id) or guide.chosen(id): return
	match id:
		"first": start_level("learn", {"mode": "first"})
		"resume_test": _resume_test()
		"report": _report_open()
		"anyway": test_over.carry_on()
		"finish":
			state = State.DRIVE            # it stands still from here on, and the result comes at once
			_finished(coach.end_now(), true)
		"retry": go_again()
		"menu": _menu()
		"resume": _resume()
		"back": _back()


## count: always count them in, standing still too.
func _resume(count := false) -> void:
	state = State.DRIVE
	_freeze(false)
	panel.clear()
	rig.menu_open = false
	car.hold = car.hold or car.speed_mph < 0.5
	if car.speed_mph < 0.5 and not count: car.enabled = true
	else:                          # on the move: time to take the wheel again before anything moves
		_count = COUNT
		_freeze(true)


## One button starts a lesson again. In a test it only opens the pause page, where Start again is.
func _ask_restart() -> void:
	if _starting or state != State.DRIVE and not panel.visible:       # Menu held a little too long is still Menu
		_press_menu()
		return
	if state == State.MENU: return
	if is_mock() and state == State.DRIVE: _pause()
	elif not is_mock(): go_again()


func _back() -> void:
	if state == State.PAUSE: _pause()
	elif state == State.RESULT and not report.is_empty() and is_mock(): _report_open()
	elif state == State.MENU and menus.is_home():      # nothing is behind the menu but its first tab
		menus.open_tab("tests")
		_menu()
	else: _menu()


func _act(what: String) -> void:
	_note("button " + what)
	match what:
		"ind_left": if state == State.DRIVE: car.input.signal_toggle(-1)
		"ind_right": if state == State.DRIVE: car.input.signal_toggle(1)
		"reverse": if state == State.DRIVE: car.toggle_reverse(); audio.play("pick")
		"recentre", "recentre_now":
			if what == "recentre_now": rig.recentre()
			mirrors.adjust(rig.eye())
			_seat_found()
		"menu": _press_menu()
		"retry": _ask_restart()
		"repeat" when manual.clicked(): pass
		"repeat": if state == State.DRIVE and coach and coach.has_method("repeat_last"): coach.repeat_last()
		"ok": if panel.visible: panel.press()
		"back": if panel.visible: _back()


## Menu always does something, whatever is going on: it stops a start or a drive, brings up a page that is missing, goes
## back a page, or carries on from a pause. Nobody can be locked in. test/always_menu.gd presses it everywhere.
func _press_menu() -> void:
	if _starting: _call_off()
	elif state == State.DRIVE: _pause()
	elif not panel.visible: _back()
	elif state == State.PAUSE: _resume(); return
	elif state == State.RESULT and not panel.cards.any(func(c): return c.id == "retry"): _back()
	else: _menu()
	_page_or_menu()


func _page_or_menu() -> void:
	if panel.visible: return
	_note("PAGE MISSING in state %d" % state)
	_menu()
	if panel.visible: return
	panel.open(Names.PAUSED, "", [{"id": "menu", "title": Names.MENU, "icon": "menu", "hero": true}], 1)


## The same by itself: a page that should be there and is not, or a start that died half way.
func _never_locked_in(dt: float) -> void:
	_lost = _lost + dt if state != State.DRIVE and not panel.visible and not _starting else 0.0
	_black = _black + dt if _dark and not _starting else 0.0
	if _black > 1.0: _dark = false
	if _lost > 4.0:
		_lost = 0.0
		_back()
		_page_or_menu()


var _lost := 0.0
var _black := 0.0


## THE place to ask whether to help on the way: route, arrows, tips, praise. One switch, Settings > Guidance. Never in a mock test.
func help_on() -> bool: return settings.guidance and not is_mock()


## At once, and kept for next time.
func set_guidance(on: bool) -> void:
	if settings.guidance == on: return
	settings.guidance = on
	_save()
	help_changed.emit(help_on())


## Car controls: touched on the centre screen, or keys 4 to 9 and H.
func _control(id: String) -> void:
	if id == "menu":              # a tap on the screen itself: in every state
		audio.play("pick")
		_act("menu")
		return
	if id == "" or state != State.DRIVE: return
	_note("control " + id)
	audio.play({"horn": "horn", "wash_front": "wash", "wash_rear": "wash", "window": "window"}.get(id, "pick"))
	if cockpit.screen:
		var lit: Dictionary = cockpit.screen.lit
		if id in ["lights", "demist_front", "demist_rear"]: lit[id] = not lit.get(id, false)
		else:
			lit[id] = true
			_toast = 0.6
		cockpit.redraw()
	if coach and coach.has_method("control_used"): coach.control_used(id)


## A fingertip on the screen, or a palm on the middle of the wheel for the horn.
func _touch(dt: float) -> void:
	if _sitting and car.speed_mph > 0.5: _stop_waiting()
	if dash_hands: dash_hands.update(not panel.visible and not _starting, dt)


## The next turn on the small screen: in the sat-nav part of a test, and all the way in the guided drive.
func _navigate() -> void:
	if cockpit.screen == null: return
	if cockpit.screen.tick(): cockpit.redraw()
	var share := float(coach.share) if is_instance_valid(coach) and "share" in coach and state == State.DRIVE else -1.0
	if absf(share - cockpit.screen.share) > 0.005:
		cockpit.screen.share = share
		cockpit.redraw()
	if not is_test() or is_ring() or state != State.DRIVE: return
	var ex: Object = coach.examiner if is_instance_valid(coach) and "examiner" in coach else null
	var asked: bool = ex != null and ex._show_state == "asked" and ex.phase == "drive"
	if cockpit.screen.strip != asked:
		cockpit.screen.strip = asked
		cockpit.redraw()
	var now := {}
	if ex and (ex.mode == "satnav" or guide.guided and help_on()) and coach.last_frame.has("s"):
		var s: float = coach.last_frame.s
		for e in world.data.route.events:
			if not e.get("kind") in ["turn", "roundabout", "ahead", "loop"] or (e.get("turn") == null and e.get("exitNo") == null): continue
			var m := float(e.sLine) - s
			if m < -4.0: continue
			var shown := roundf(m / 10.0) * 10.0 if m < 180.0 else roundf(m / 45.0) * 45.0
			now = _sat_nav(str(e.turn) if e.get("turn") != null else "ahead", int(e.exitNo) if e.get("exitNo") != null else 0, maxf(shown, 0.0) * 1.0936)
			break
	_step(now)


## As any sat-nav shows it: which way, and how far.
static func _sat_nav(turn: String, exit: int, yards: float) -> Dictionary:
	var far := "now" if yards < 20.0 else "%d yards" % (roundi(yards / 10.0) * 10 if yards < 200.0 else roundi(yards / 50.0) * 50) if yards < 880.0 else "%.1f miles" % (yards / 1760.0)
	if exit > 0: return {"icon": "ring-" + turn, "main": "%s exit, %s" % [["1st", "2nd", "3rd", "4th", "5th", "6th"][clampi(exit, 1, 6) - 1], far], "next": ""}
	return {"icon": "ahead" if turn == "ahead" else "turn-" + turn, "main": "%s, %s" % [turn.capitalize(), far], "next": ""}


func _unhandled_input(e: InputEvent) -> void:
	if setup and setup.key(e): return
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
			KEY_ESCAPE: _act("back" if panel.visible and state in [State.RESULT, State.MENU] else "menu")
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
	elif not panel.visible and not _starting and not rig.active and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var spot := cockpit.screen_ray(rig.camera.project_ray_origin(e.position), rig.camera.project_ray_normal(e.position))
		var id: String = cockpit.screen.at(spot.x, spot.y) if cockpit.screen and spot.z > 0.0 else ""
		if id != "": _control(id)
		elif spot.z > 0.0 and ScreenTap.over(spot, cockpit.screen.tap_end() if cockpit.screen else 1.0): _control("menu")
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
	_never_locked_in(dt)
	cockpit.update(car, rig.grab.angle if rig.origin else Feel.steer_to_wheel(car.steer, car.speed), dt)
	if _cap_left > 0.0:
		_cap_left -= dt
		if _cap_left <= 0.0: caption.text = ""
	_touch(dt)
	if _toast > 0.0:
		_toast -= dt
		if _toast <= 0.0 and cockpit.screen:
			for k in ["horn", "wash_front", "wash_rear", "window"]: cockpit.screen.lit.erase(k)
			cockpit.redraw()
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
	if dt > 1.4 / Engine.physics_ticks_per_second: _late += 1
	_worst = maxf(_worst, dt)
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
		var to: Array = setup.looking()
		if not to.is_empty(): yaw = to[0]; pitch = to[1]
		var k := 1.0 - exp(-dt * 11.0)
		look_yaw = lerpf(look_yaw, yaw, k)
		look_pitch = lerpf(look_pitch, pitch, k)
		rig.camera.rotation_degrees = Vector3(look_pitch - 3.0, look_yaw, 0)
	var f := car.body.global_basis.inverse() * -rig.camera.global_basis.z
	car.head_yaw = rad_to_deg(atan2(f.x, -f.z))
	car.head_pitch = rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))
	var headset: bool = rig.active or args.has("simvr")
	car.look_ok = look.complete() if headset else true
	if headset: look.place(mirrors.where(rig.eye()))      # keys always look the same way, so they need no moving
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
		say("Hold the wheel")
		rig.pulse_both(160.0, 0.6, 0.25)
	return 0 if _loose > HANDS_SAY + HANDS_TIME else -1


## 0 to 2, or -1 when it cannot be marked: keys, a pad or the thumbstick are driving, or no controller is seen.
func hands_on_wheel() -> int:
	if car.input.source != "vr" or rig.on_stick() or not (rig.tracked(0) or rig.tracked(1)): return -1
	return int(rig.grab.held[0]) + int(rig.grab.held[1])


func _point() -> void:
	if menu_hands: menu_hands.update(get_process_delta_time())


func _comfort(dt: float) -> void:
	_fade = move_toward(_fade, 1.0 if _dark else 0.0, minf(dt, 0.05) / FADE)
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
	_cap_left = 0.0
	for k in ["safety", "turn", "say"]: hud.drop(k)


## Short log for finding faults: user://headset-test.log, and the engine's own log.
func _note(text: String, quiet := false) -> void:
	if not quiet: print("GAME ", text)         # printing takes a millisecond: not for things that happen all the time
	if _notes == null: _notes = FileAccess.open("user://test-run.log" if args.has("nosave") or args.has("simvr") else "user://headset-test.log", FileAccess.WRITE)
	if _notes:
		_notes.store_line("%8.2f  %s" % [Time.get_ticks_msec() / 1000.0, text])
		_notes.flush()


## Every few seconds in a headset: what the controllers say and how fast it runs.
## At the end of the line: frames that came late, the longest one, and what the processor spends on drawing the last one.
var _late := 0
var _worst := 0.0
func _heartbeat() -> void:
	var late := "late %d  longest %.0f ms  draw %.1f ms" % [_late, _worst * 1000.0, RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()]
	_late = 0
	_worst = 0.0
	if not rig.active: return
	var r := func(i: int) -> String: return "%s grip %.2f trigger %.2f stick %s held %s" % ["tracked" if rig.tracked(i) else "NOT TRACKED", rig.grip(i), rig.trigger(i), rig.stick(i).snapped(Vector2(0.01, 0.01)), rig.grab.held[i]]
	_note("fps %d  gpu %.1f ms  head %s  | L %s | R %s | wheel %.0f  %.0f mph  | %s" % [Engine.get_frames_per_second(), RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), rig.camera.position.snapped(Vector3.ONE * 0.01), r.call(0), r.call(1), rig.grab.angle, car.speed_mph, late])


## The menu names the problem when the controllers are missing, and clears it when they appear.
var _had_none := false
func _check_controllers() -> void:
	var none := rig != null and rig.no_controllers()
	if none == _had_none: return
	_had_none = none
	if state == State.MENU and menus.is_home():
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


# --- Saving and reports -------------------------------------------------------

func _load() -> void:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://progress.json")) if FileAccess.file_exists("user://progress.json") else null
	if j is Dictionary and j.get("settings") is Dictionary: settings = NextStep.from_file(settings, j.settings, ManualGearbox.saved())
	if args.has("manual"): settings.manual = true
	elif args.has("nosave") or args.has("simvr") or args.has("robot"): settings.manual = false      # a test says which car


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
