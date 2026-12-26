class_name FirstMinute
extends Node
## The first minute: hold the wheel, D, go, brake, indicate, R. One thing at a time, at most six words.
## It waits for each one: no marks, no timer, no way to fail. Same interface as the other coaches.
##
## The car is held still, in P, except while going and braking. As in a real automatic, the lever
## only comes out of P with a foot on the brake: without it the lever goes back and the brake is asked for.
## Everything is judged by what the car does, never by which button did it, so a grip button that never
## arrives, a thumbstick, keys or a pad all work.

signal say(text: String)
signal finished(result: Dictionary)
signal noted(text: String)

enum { WHEEL, D, GO, BRAKE, LEFT, RIGHT, R }
const DOT := [0, 1, 2, 3, 4, 4, 5]        ## left and right are one dot on the dash
const NAMES := ["wheel", "D", "go", "brake", "left", "right", "R"]
const SEEN := "user://first-minute.done"
const HELP := 8.0                 ## seconds before it shows the button and an arrow
const MORE := 16.0                ## and before it offers another way
const TOP := 12.0 / Feel.MPH      ## never faster than this in the lesson
const ROAD_END := 118.0           ## metres along the practice road where the straight stops
const FOOT := 0.1                 ## brake pedal that counts as on
const IN_VIEW := 0.6              ## radians from where the head points
const FIND_LEVER := Vector3(0.10, 0.80, -0.42)
const AMBER := Color(1.0, 0.76, 0.25)
## What to say. "hands" are the headset controllers. A real UK stalk: down is left, up is right.
const KEYS := {
	"hands": {"go": "Squeeze R2 to go", "stop": "Squeeze L2 to stop", "foot": "Hold L2 to brake", "first": "Brake first: hold L2", "off": "Let go of L2", "steer": "Hold the wheel", "D": "Pull lever back to D", "R": "Pull lever back to R", "past": "Push lever forward to R", "left": "Push stalk down: left", "right": "Push stalk up: right", "not_left": "Up is right. Push down", "not_right": "Down is left. Push up"},
	"keys": {"go": "Hold W to go", "stop": "Hold S to stop", "foot": "Hold S to brake", "first": "Brake first: hold S", "off": "Let go of S", "steer": "A and D steer", "D": "Press R until D", "R": "Press R for reverse", "left": "Q to indicate left", "right": "E to indicate right", "not_left": "Wrong side. Press Q", "not_right": "Wrong side. Press E"},
	"pad": {"go": "Hold RT to go", "stop": "Hold LT to stop", "foot": "Hold LT to brake", "first": "Brake first: hold LT", "off": "Let go of LT", "steer": "Left stick steers", "D": "Press B until D", "R": "Press B for reverse", "left": "LB to indicate left", "right": "RB to indicate right", "not_left": "Wrong side. Press LB", "not_right": "Wrong side. Press RB"},
}

var game: Node                    ## main.gd
var car: PlayerCar
var rig: VRRig
var world: Node
var step := -1
var done := false
var words := ""                   ## what is asked for now
var labels: Array = ["", ""]      ## button names shown by each hand
var _cue_id := ""
var _cue_t := 0.0                 ## seconds on this cue
var _step_t := 0.0
var _gap := 0.0                   ## a breath between two steps
var _good := 0.0                  ## seconds the right thing has been true
var _no_foot := false             ## the lever was moved without the brake
var _flat := "keys"
var _by := ""                   ## device() a moment ago
var _spoken := {}
var _blink := 0.0
var _arrow: Node3D
var _spark: MeshInstance3D        ## glows on the trigger finger


# --- Offered once -----------------------------------------------------------------

static func wanted(args: Dictionary) -> bool:
	if args.has("first"): return true
	for a in ["nosave", "simvr", "robot", "card", "shot"]: if args.has(a): return false
	return not FileAccess.file_exists(SEEN)


## They have answered the offer: do not ask again.
static func remember() -> void:
	var f := FileAccess.open(SEEN, FileAccess.WRITE)
	if f: f.store_string(Time.get_datetime_string_from_system())


static func offer(panel: CardPanel, headset: bool) -> void:
	panel.open("First, the controls?", "Touch a card, or point and pull R2" if headset else "Press Enter", [
		{"id": "first", "title": "Show me", "sub": "One minute"},
		{"id": "not_now", "title": "Skip"}], 2)


# --- Start and end -----------------------------------------------------------------

func start(_level: Dictionary, p_car: PlayerCar, p_world: Node) -> void:
	car = p_car
	world = p_world
	rig = game.rig
	done = false
	words = ""
	_flat = "pad" if not Input.get_connected_joypads().is_empty() else "keys"
	if _arrow == null: _make_marks()
	if game.cockpit.screen:
		game.cockpit.screen.face = "first"
		game.cockpit.screen.strip = true
	_quiet()
	_park()
	_go_to(WHEEL)


func skip() -> void:
	if done or step < 0: return
	noted.emit("first minute: skipped at " + NAMES[step])
	_end("Skipped", "It stays in the menu.")


func repeat_last() -> void:
	if not done and words != "": say.emit(words)


## The Skip button is the right-hand end of the centre screen.
func control_used(id: String) -> void:
	if id in ["demist_front", "demist_rear", "window"]: skip()


func _end(good: String, fix: String) -> void:
	done = true
	words = ""
	_clean()
	if rig.hints: rig.hints.only = labels          # no labels back over the last words; the next level brings them back
	finished.emit({"good": good, "fix": fix, "cards": [
		{"id": "learn", "title": "Headset check", "sub": "Next. Two minutes"},
		{"id": "retry", "title": "Again"},
		{"id": "menu", "title": "Menu"}]})


func _exit_tree() -> void:
	_clean()
	for n in [_arrow, _spark]: if is_instance_valid(n): n.queue_free()


## Leave nothing lit, held or labelled.
func _clean() -> void:
	_quiet()
	if is_instance_valid(rig) and rig.hints: rig.hints.only = []
	if not is_instance_valid(game) or not is_instance_valid(game.cockpit) or game.cockpit.screen == null: return
	if game.cockpit.screen.face == "first":
		game.cockpit.screen.face = "status"
		game.cockpit.screen.strip = false
		game.cockpit.redraw()


## Nothing is asked for just now.
func _quiet() -> void:
	labels = ["", ""]
	for n in [_arrow, _spark]: if is_instance_valid(n): n.visible = false
	if not is_instance_valid(rig): return
	if rig.controls:
		rig.controls.hint = ""
		rig.hints.only = labels
	elif is_instance_valid(game.cockpit):
		for i in ["wheel", "selector", "stalk"]: game.cockpit.glow(i, false)


# --- Steps -------------------------------------------------------------------------

func _held() -> bool: return not step in [GO, BRAKE]


func _park() -> void:
	car.hold = true
	car.reverse = false           # the reverse button must give R from here


func _go_to(n: int, gap := 0.0) -> void:
	step = n
	_gap = gap
	_good = 0.0
	_step_t = 0.0
	_cue_id = ""
	_no_foot = false
	_spoken = {}
	if n >= LEFT and gap <= 0.0:
		car.input.indicator = 0
		car.indicator = 0
	if n == GO: _back_on_the_road()


## Room ahead to move off, even after a restart far along or off the road.
func _back_on_the_road() -> void:
	var at: Vector2 = world.locate(car.global_position)
	if at.x < 70.0 and absf(at.y - TestPad.LANE) < 1.5: return
	car.reset_to(world.spawn(""))
	rig.grab.reset()
	game._fade = 1.0


func _next() -> void:
	noted.emit("first minute: %s done in %.1f s" % [NAMES[step], _step_t])
	rig.pulse_both(180.0, 0.5, 0.06)
	if device() == "pad": game._pad_rumble(0.3, 0.08)
	if step == R:
		_end("You can work the car", "Now try a gentle drive.")
		return
	game.audio.play("good", 0.6)
	var parked := step == BRAKE
	if parked: _park()
	_go_to(step + 1, 1.8 if parked else 1.3 if step in [LEFT, RIGHT] else 0.7)
	words = ""
	if parked: say.emit("Good. Parked in P.")
	else: game.say_caption("Good")


func _physics_process(_dt: float) -> void:
	if car == null or done or step < 0 or _held(): return
	# Gentle, and never past the end of the straight, however long the go pedal is held.
	if car.speed > 0.0:
		var left: float = ROAD_END - world.locate(car.global_position).x
		car.speed = minf(car.speed, minf(TOP, sqrt(maxf(0.0, 2.0 * 0.9 * left))))


func _process(dt: float) -> void:
	if car == null or done or step < 0: return
	if game.state != game.State.DRIVE:
		_quiet()
		return
	if not _held() and car.gear in ["P", "R"]: _go_to(D)       # paused, or changed their mind: D again
	car.enabled = not _held()
	if _held() and car.gear != "P" and car.input.brake < FOOT:
		_park()
		_no_foot = true
		_good = 0.0
		game.audio.play("drop")
		rig.pulse_both(45.0, 1.0, 0.18)
	if car.input.brake >= FOOT: _no_foot = false
	_dash()
	if _gap > 0.0:
		_gap -= dt
		if _gap > 0.0:
			_quiet()
			return
		_go_to(step)
	_step_t += dt
	_cue_t += dt
	_good = _good + dt if _right() else 0.0
	if _good > (0.4 if step == WHEEL else 0.25): _next()
	else: _show(_cue(), dt)


## Is the thing asked for true now?
func _right() -> bool:
	var i := car.input
	match step:
		WHEEL: return (rig.controls != null and rig.controls.holding("wheel")) or absf(i.vr_stick) > 0.2 or (i.flat_steer() and absf(i.steer) > 0.08)
		D: return car.gear == "D" and i.brake >= FOOT
		GO: return car.gear == "D" and i.throttle > 0.05 and car.speed_mph > 3.0
		BRAKE: return i.brake >= FOOT and car.speed_mph < 0.3
		LEFT: return car.indicator == -1
		RIGHT: return car.indicator == 1
		R: return car.gear == "R" and i.brake >= FOOT
	return false


## hands, keys or pad: whose buttons to name.
func device() -> String:
	return "hands" if rig.controls and not rig.no_controllers() else _flat


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed: _flat = "keys"
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5): _flat = "pad"


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_TAB and game.state == game.State.DRIVE: skip()


## What to ask for now: words, glow (a control), hand (whose trigger it is, -1 for neither), labels, point.
func _cue() -> Dictionary:
	var by := device()
	if by != _by:                      # other buttons now: time to find them first
		_by = by
		_cue_t = 0.0
		_step_t = 0.0
	var k: Dictionary = KEYS[by]
	var hands := by == "hands"
	var stuck := hands and (_cue_t > HELP or _step_t > HELP * 2.5)
	var very := hands and (_cue_t > MORE or _step_t > MORE * 2.5)
	var left_side := step == LEFT
	var c := {}
	match step:
		WHEEL:
			c = {"id": "wheel", "words": k.steer, "glow": "wheel"}
			if hands and rig.stick_only: c.words = "Steer with a thumbstick"
			elif very: c.words = "Or steer with a thumbstick"
			elif stuck:
				c.words = "Hands on the wheel"
				c.labels = _grip_labels(true)
		D: c = _lever_cue("D", k, hands, stuck, very)
		R: c = _lever_cue("R", k, hands, stuck, very)
		GO:
			if car.gear == "N": c = _lever_cue("D", k, hands, stuck, very)
			elif car.input.brake >= FOOT: c = {"id": "off", "words": k.off}
			else: c = {"id": "go", "words": k.go, "hand": 1 if hands else -1, "labels": ["", "R2" if stuck else ""]}
		BRAKE: c = {"id": "brake", "words": k.stop, "hand": 0 if hands else -1, "labels": ["L2" if stuck else "", ""]}
		LEFT, RIGHT:
			var side := "left" if left_side else "right"
			c = {"id": side, "words": k[side], "glow": "stalk"}
			if car.indicator == (1 if left_side else -1): c.words = k["not_" + side]
			elif very: c.words = "Or press Square" if left_side else "Or press Cross"
			if stuck: c.point = "stalk"
			if stuck and not very: c.labels = _grip_labels(false)
	return c


## Brake first, then the lever.
func _lever_cue(to: String, k: Dictionary, hands: bool, stuck: bool, very: bool) -> Dictionary:
	if car.input.brake < FOOT and car.speed_mph < 0.5:
		return {"id": "foot", "words": k.first if _no_foot else k.foot, "hand": 0 if hands else -1, "labels": ["L2" if stuck else "", ""]}
	var c := {"id": "lever", "words": k[to], "glow": "selector"}
	if hands and to == "R" and car.gear in ["N", "D"]: c.words = k.past
	if stuck: c.point = "selector"
	if very: c.words = "Or press Circle until D" if to == "D" else "Or press Circle"
	elif stuck: c.labels = _grip_labels(false)
	return c


## L1 and R1, but not when they do not work: then being there is enough.
func _grip_labels(both: bool) -> Array:
	if rig.controls.auto: return ["", ""]
	if both: return ["L1", "R1"]
	return ["L1", ""] if rig.tracked(0) else ["", "R1"]


func _show(c: Dictionary, dt: float) -> void:
	var hand: int = c.get("hand", -1)
	if hand >= 0 and rig.presence.asleep[hand]:        # the one controller this needs is missing
		c = {"id": "asleep", "words": HandPresence.prompt_for(rig.presence.asleep)}
		hand = -1
	if c.id != _cue_id:
		_cue_id = c.id
		_cue_t = 0.0
	if c.words != words:
		words = c.words
		if _spoken.has(words): game.say_caption(words)
		else: say.emit(words)
		_spoken[words] = true
	elif game.caption.text == "": game.say_caption(words)       # it stays until it is done
	var was := labels
	labels = c.get("labels", ["", ""])
	if c.has("glow") and rig.controls and rig.controls.holding(c.glow): labels = ["", ""]      # it has been taken
	_blink = fmod(_blink + dt, 0.9)
	var on := _blink < 0.55
	var hands_on := _by == "hands"
	if rig.controls:
		rig.controls.hint = c.get("glow", "")
		rig.hints.only = labels
		if labels != was: rig.hints.update(rig, false)          # words and labels change together
		rig.presence._sign_t = HandPresence.DRIVE_PROMPT       # the caption says it; not twice
	else:
		for i in ["wheel", "selector", "stalk"]: game.cockpit.glow(i, on and c.get("glow", "") == i)
	_spark.visible = hand >= 0 and rig.tracked(hand) and rig.trigger(hand) < 0.3 and on
	if _spark.visible: _spark.global_position = rig.fingertip(hand)
	_point(c.get("point", ""), hands_on and c.get("glow", "") == "selector")


## An arrow at the lever, or by the end of the stalk pointing the way to push it. The lever is low down, out
## of sight when you look ahead, so until you look at it an arrow under the screen shows where it is.
func _point(item: String, find_lever: bool) -> void:
	_arrow.visible = false
	var knob: Vector3 = game.cockpit.knob()
	var eye: Vector3 = car.body.global_transform.affine_inverse() * rig.camera.global_position
	var ahead: Vector3 = car.body.global_basis.inverse() * -rig.camera.global_basis.z
	var at := Vector3.ZERO
	var way := Vector3.DOWN
	if find_lever and not rig.controls.holding("selector") and ahead.angle_to(knob - eye) > IN_VIEW:
		at = FIND_LEVER
		way = knob - at
	elif item != "" and not rig.controls.holding(item):
		at = knob + Vector3(0, 0.075, 0) if item == "selector" else game.cockpit.stalk_point(1.25)
		if item == "stalk" and step == RIGHT: way = Vector3.UP
	else: return
	_arrow.visible = true
	# Flat to the eye, its tip towards `way`.
	var z := (eye - at).normalized()
	var y := (way - z * way.dot(z)).normalized()
	_arrow.position = at + y * 0.008 * sin(Time.get_ticks_msec() * 0.006)
	_arrow.basis = Basis(y.cross(z), y, z)

func _dash() -> void:
	game._lesson({"done": DOT[step], "of": 6, "gear": car.gear, "skip": {"hands": "Skip", "keys": "Skip: Tab", "pad": "Skip: Menu"}[device()]})


func _make_marks() -> void:
	_arrow = Node3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = AMBER
	m.no_depth_test = true
	m.render_priority = 14
	var head := PrismMesh.new()
	head.size = Vector3(0.040, 0.026, 0.004)
	var stem := BoxMesh.new()
	stem.size = Vector3(0.014, 0.028, 0.004)
	for p in [[head, 0.013], [stem, -0.014]]:
		var i := MeshInstance3D.new()
		i.mesh = p[0]
		i.position.y = p[1]
		_mark(i, m, _arrow)
	_arrow.visible = false
	car.body.add_child(_arrow)
	_spark = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.013
	s.height = 0.026
	_spark.mesh = s
	var g := StandardMaterial3D.new()
	g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.albedo_color = Color(0.35, 0.90, 1.0, 0.75)
	_mark(_spark, g, car.body)
	_spark.visible = false


func _mark(i: MeshInstance3D, m: Material, parent: Node) -> void:
	i.material_override = m
	i.layers = game.LAYER_UI
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
