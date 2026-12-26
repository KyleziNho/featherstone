class_name FirstMinute
extends Node
## The controls, one thing at a time, at most six words: each hand on the wheel, D, go, brake, the stalk,
## the signal buttons, R, then a look at each mirror and over each shoulder.
## It waits for each one: no marks, no timer, no way to fail. Same interface as the other coaches.
##
## The car is held still, in P, except while going and braking. As in a real automatic, the lever
## only comes out of P with a foot on the brake: without it the lever goes back and the brake is asked for.
## So nobody drives here without a brake that works, whichever controller is off.
## Everything is judged by what the car does, not by which button did it, so a grip button that never
## arrives, a thumbstick, keys or a pad all work. Looks are judged by the game's own test (look.gd).

signal say(text: String)
signal finished(result: Dictionary)
signal noted(text: String)

enum { WHEEL_L, WHEEL_R, D, GO, BRAKE, LEFT, RIGHT, SQUARE, CROSS, R, AHEAD, REAR, MIRROR_L, MIRROR_R, OVER_L, OVER_R }
const DOT := [0, 0, 1, 2, 3, 4, 4, 4, 4, 5, 6, 6, 6, 6, 7, 7]       ## which dot on the dash
const DOTS := 8
const NAMES := ["wheel left", "wheel right", "D", "go", "brake", "stalk left", "stalk right", "left button", "right button", "R", "ahead", "middle mirror", "left mirror", "right mirror", "left shoulder", "right shoulder"]
const LOOKS := {REAR: "rear", MIRROR_L: "left", MIRROR_R: "right", OVER_L: "shoulder_l", OVER_R: "shoulder_r"}
const SEEN := "user://first-minute.done"
const HELP := 8.0                 ## seconds before it shows an arrow, or says it another way
const MORE := 16.0                ## and before it offers another way to do it
const ONE_OFF := 6.0              ## a hand whose controller is off is asked for this long, then the other will do
const TELL := 3.5                 ## seconds for "Turn your head, not just eyes"
const TOP := 12.0 / Feel.MPH      ## never faster than this in the lesson
const ROAD_END := 118.0           ## metres along the practice road where the straight stops
const FOOT := 0.1                 ## brake pedal that counts as on
const IN_VIEW := 0.6              ## radians from where the head points
const FIND_LEVER := Vector3(0.10, 0.80, -0.42)
const AMBER := Color(1.0, 0.76, 0.25)
const CYAN := Color(0.35, 0.90, 1.0, 0.75)
const GREEN := Color(0.50, 0.95, 0.65)
## What to say. "hands" are the headset controllers; the label on the glove adds LEFT or RIGHT and the button.
## A real UK stalk: down is left, up is right.
const KEYS := {
	"hands": {"go": "Push right stick forward", "stop": "Pull right stick back", "foot": "Hold right stick back", "first": "Brake: right stick back", "off": "Let the stick go", "steer": "Left hand: hold wheel", "D": "Lever back to D", "R": "Lever back to R", "past": "Lever forward to R", "left": "Stalk down for left", "right": "Stalk up for right", "not_left": "Wrong way. Push down", "not_right": "Wrong way. Push up"},
	"keys": {"go": "Hold W to go", "stop": "Hold S to stop", "foot": "Hold S to brake", "first": "Brake first: hold S", "off": "Let go of S", "steer": "A and D steer", "D": "Press R until D", "R": "Press R for reverse", "left": "Q to indicate left", "right": "E to indicate right", "not_left": "Wrong side. Press Q", "not_right": "Wrong side. Press E"},
	"pad": {"go": "Hold RT to go", "stop": "Hold LT to stop", "foot": "Hold LT to brake", "first": "Brake first: hold LT", "off": "Let go of LT", "steer": "Left stick steers", "D": "Press B until D", "R": "Press B for reverse", "left": "LB to indicate left", "right": "RB to indicate right", "not_left": "Wrong side. Press LB", "not_right": "Wrong side. Press RB"},
}
const LOOK_WORDS := {
	"hands": {REAR: "Look at middle mirror", MIRROR_L: "Look at left mirror", MIRROR_R: "Look at right mirror", OVER_L: "Look over left shoulder", OVER_R: "Look over right shoulder"},
	"keys": {REAR: "Hold 2: middle mirror", MIRROR_L: "Hold 1: left mirror", MIRROR_R: "Hold 3: right mirror", OVER_L: "Shift and 1: left shoulder", OVER_R: "Shift and 3: right shoulder"},
	"pad": {REAR: "Right stick: middle mirror", MIRROR_L: "Right stick: left mirror", MIRROR_R: "Right stick: right mirror", OVER_L: "Right stick: left shoulder", OVER_R: "Right stick: right shoulder"},
}
const HEAD := "Turn your head, not just eyes"

var game: Node                    ## main.gd
var car: PlayerCar
var rig: VRRig
var world: Node
var step := -1
var done := false
var words := ""                   ## what is asked for now
var labels: Array = ["", ""]      ## what each glove's label says
var meter := LookMeter.new()
var _cue_id := ""
var _cue_t := 0.0                 ## seconds on this cue
var _step_t := 0.0
var _gap := 0.0                   ## a breath between two steps
var _good := 0.0                  ## seconds the right thing has been true
var _no_foot := false             ## the lever was moved without the brake
var _flat := "keys"
var _by := ""                     ## device() a moment ago
var _spoken := {}
var _blink := 0.0
var _saw := -1.0                  ## seconds since this look registered, below 0 = not yet
var _best := Vector2.ZERO         ## the furthest the head went while it counted
var _blind := false               ## straight ahead could not be measured, so no angle is kept
var _arrow: Node3D
var _spark: MeshInstance3D        ## glows on the trigger finger
var _frame: Node3D                ## round the mirror to look at, or where the shoulder look goes
var _frame_mat: StandardMaterial3D
var _tick: Node3D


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
		{"id": "first", "title": "Show me", "sub": "Two minutes"},
		{"id": "not_now", "title": "Skip"}], 2)


# --- Start and end -----------------------------------------------------------------

func start(_level: Dictionary, p_car: PlayerCar, p_world: Node) -> void:
	car = p_car
	world = p_world
	rig = game.rig
	done = false
	words = ""
	meter = LookMeter.new()
	_blind = false
	_flat = "pad" if not Input.get_connected_joypads().is_empty() else "keys"
	if _arrow == null: _make_marks()
	if game.cockpit.screen:
		game.cockpit.screen.face = "first"
		game.cockpit.screen.strip = true
	_quiet()
	_park()
	_go_to(WHEEL_L)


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
	finished.emit({"good": good, "fix": fix, "cards": _cards()})


func _cards() -> Array:
	return [{"id": "learn", "title": "Headset check", "sub": "Next. A gentle drive"},
		{"id": "counts", "title": "What counts", "sub": "What the game sees"},
		{"id": "retry", "title": "Again"},
		{"id": "menu", "title": "Menu"}]


func _exit_tree() -> void:
	_clean()
	for n in [_arrow, _spark, _frame]: if is_instance_valid(n): n.queue_free()


## Leave nothing lit, held or labelled.
func _clean() -> void:
	_quiet()
	if is_instance_valid(rig) and rig.hints: rig.hints.only = []
	if is_instance_valid(rig) and rig.controls: rig.controls.hint_only = false
	if not is_instance_valid(game) or not is_instance_valid(game.cockpit) or game.cockpit.screen == null: return
	if game.cockpit.screen.face == "first":
		game.cockpit.screen.face = "status"
		game.cockpit.screen.strip = false
		game.cockpit.redraw()


## Nothing is asked for just now.
func _quiet() -> void:
	labels = ["", ""]
	for n in [_arrow, _spark, _frame]: if is_instance_valid(n): n.visible = false
	if not is_instance_valid(rig): return
	if rig.controls:
		rig.controls.hint = ""
		rig.hints.only = labels
	elif is_instance_valid(game.cockpit):
		for i in ["wheel", "selector", "stalk"]: game.cockpit.glow(i, false)


# --- Steps -------------------------------------------------------------------------

func _held() -> bool: return not step in [GO, BRAKE]
func _changed_mind() -> bool: return not _held() and car.gear in ["P", "R"]
func _slipped() -> bool: return _held() and car.gear != "P" and not _foot()       ## the lever was moved without the brake
func _parked_words() -> String: return "Good. Parked in P."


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
	_saw = -1.0
	meter.start()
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


func _chime() -> void:
	game.audio.play("good", 0.6)
	rig.pulse_both(180.0, 0.5, 0.06)
	if device() == "pad": game._pad_rumble(0.3, 0.08)


func _next() -> void:
	noted.emit("first minute: %s done in %.1f s" % [NAMES[step], _step_t])
	if step == OVER_R:
		_keep_looks()
		_end("You know the controls", "Now try a gentle drive.")
		return
	if not LOOKS.has(step): _chime()          # a look has had its chime, the moment it counted
	var parked := step == BRAKE or step == R
	if parked: _park()
	_go_to(step + 1, 1.8 if parked else 1.3 if step in [LEFT, RIGHT, SQUARE, CROSS] else 0.4 if LOOKS.has(step) else 0.7)
	words = ""
	if parked: say.emit(_parked_words())
	else: game.say_caption("Good")


## Steps that only make sense for some controls.
func _not_for_me() -> bool:
	match step:
		WHEEL_R: return device() != "hands" or rig.stick_only
		SQUARE, CROSS: return device() != "hands"
		AHEAD: return rig.controls == null
	return false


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
	if _changed_mind(): _go_to(D)       # paused, or changed their mind: D again
	car.enabled = not _held()
	if _slipped():
		_park()
		_no_foot = true
		_good = 0.0
		game.audio.play("drop")
		rig.pulse_both(45.0, 1.0, 0.18)
	if _foot(): _no_foot = false
	_dash()
	if _gap > 0.0:
		_gap -= dt
		if _gap > 0.0:
			_quiet()
			return
		_go_to(step)
	if _not_for_me():
		_go_to(step + 1)
		return
	_step_t += dt
	_cue_t += dt
	if step >= AHEAD:
		if _look(dt): _next()
		else: _show(_look_cue(), dt)
		return
	_good = _good + dt if _right() else 0.0
	if _good > _long_enough(): _next()
	else: _show(_cue(), dt)


## A foot on the brake: L2, the spare brake, a key or a pad. Not the game holding the car by itself.
func _foot() -> bool: return car.input.brake >= FOOT and not rig.spare.waiting


func _off(i: int) -> bool: return device() == "hands" and rig.spare.off[i]


func _long_enough() -> float:
	if step == WHEEL_L or step == WHEEL_R: return ONE_OFF if _off(step - WHEEL_L) and not _steered() else 0.4
	return 0.25


func _steered() -> bool:
	return absf(car.input.vr_stick) > 0.2 or (car.input.flat_steer() and absf(car.input.steer) > 0.08)


## Is the thing asked for true now?
func _right() -> bool:
	var i := car.input
	match step:
		WHEEL_L, WHEEL_R:
			var hand := step - WHEEL_L
			return _steered() or (rig.controls != null and (rig.grab.held[hand] or _off(hand) and rig.grab.any_held()))
		D: return car.gear == "D" and _foot()
		GO: return car.gear == "D" and i.throttle > 0.05 and car.speed_mph > 3.0
		BRAKE: return _foot() and car.speed_mph < 0.3
		LEFT, SQUARE: return car.indicator == -1
		RIGHT, CROSS: return car.indicator == 1
		R: return car.gear == "R" and _foot()
	return false


## hands, keys or pad: whose buttons to name.
func device() -> String:
	return "hands" if rig.controls and not rig.no_controllers() else _flat


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed: _flat = "keys"
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5): _flat = "pad"


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_TAB and game.state == game.State.DRIVE: skip()


# --- What to ask for ------------------------------------------------------------------

## words, glow (a control), hand (whose trigger it is), left / right (the button on that glove's label), point.
func _cue() -> Dictionary:
	var by := device()
	var k: Dictionary = KEYS[by]
	var hands := by == "hands"
	if by != _by:                      # other buttons now: time to find them first
		_by = by
		_cue_t = 0.0
		_step_t = 0.0
	var stuck := hands and (_cue_t > HELP or _step_t > HELP * 2.5)
	var very := hands and (_cue_t > MORE or _step_t > MORE * 2.5)
	var left_side := step == LEFT or step == SQUARE
	var wrong: bool = car.indicator == (1 if left_side else -1)
	match step:
		WHEEL_L, WHEEL_R:
			var i := step - WHEEL_L
			if _off(i): return _missing(i)
			var c := {"id": "wheel", "words": k.steer if i == 0 else "Right hand: hold wheel", "glow": "wheel", "side": i, "button": _grip(i, false)}
			if hands and rig.controls.rest: c.words = ["Left", "Right"][i] + " hand on the wheel"
			if hands and rig.stick_only: return {"id": "wheel", "words": "Steer with left stick", "glow": "wheel"}
			if very: return {"id": "wheel", "words": "Or steer with left stick", "glow": "wheel"}
			return c
		D: return _lever_cue("D", k, hands, stuck, very)
		R: return _lever_cue("R", k, hands, stuck, very)
		GO:
			if car.gear == "N": return _lever_cue("D", k, hands, stuck, very)
			if _foot(): return {"id": "off", "words": "Let go of L2" if hands and _l2() else k.off, "side": 0 if _l2() else 1, "button": "L2" if _l2() else "Stick"}
			if _off(1): return _missing(1)
			return {"id": "go", "words": k.go, "side": 1, "button": "Stick"}
		BRAKE:
			if hands and _off(0): return {"id": "spare", "words": k.stop, "side": 1, "button": "Stick"}
			return _brake(k.stop, "Squeeze L2 to stop")
		LEFT, RIGHT:
			var side := "left" if left_side else "right"
			var c := {"id": side, "words": k["not_" + side] if wrong else k[side], "glow": "stalk"}
			var i := 1 if _off(0) else 0
			c.side = i
			c.button = _grip(i) if i == 1 or stuck else ""         # an open left hand will do
			if stuck: c.point = "stalk"
			if very and not wrong and not _off(step - LEFT):
				c.words = "Or press Square" if left_side else "Or press Cross"
				c.side = step - LEFT
				c.button = ""
			return c
		SQUARE, CROSS:
			var i := step - SQUARE
			if _off(i) and not very: return _missing(i)
			if _off(i): return {"id": "other", "words": KEYS.hands["left" if i == 0 else "right"], "glow": "stalk"}
			return {"id": "button", "words": "Square button: left" if i == 0 else "Cross button: right", "side": i, "button": "Square" if i == 0 else "Cross"}
	return {}


func _missing(i: int) -> Dictionary: return {"id": "asleep", "words": ControllerWatch.OFF[i]}


## Right stick back, or L2 when the right controller is off.
func _brake(words_: String, l2: String) -> Dictionary:
	if _off(1): return {"id": "brake", "words": l2, "hand": 0, "side": 0, "button": "L2"}
	return {"id": "brake", "words": words_, "side": 1, "button": "Stick"}


func _l2() -> bool: return rig.controls != null and rig.trigger(0) > 0.1


## L1 or R1, but not when they do not work, or on the wheel and gear stick with hands that rest: being there is enough.
func _grip(i: int, needed := true) -> String: return "" if rig.controls and (rig.controls.auto or rig.controls.rest and not needed) else ["L1", "R1"][i]


## Brake first, then the lever: the right thumb stays back while the left hand takes it.
func _lever_cue(to: String, k: Dictionary, hands: bool, stuck: bool, very: bool) -> Dictionary:
	if not _foot() and car.speed_mph < 0.5:
		var b := _brake(k.first if _no_foot else k.foot, "Brake first: hold L2" if _no_foot else "Hold L2 to brake")
		b.id = "foot"
		return b
	var c := {"id": "lever", "words": k[to], "glow": "selector"}
	if hands and to == "R" and car.gear in ["N", "D"]: c.words = k.past
	if hands:
		c.side = 1 if _off(0) else 0
		c.button = _grip(c.side)
	if stuck: c.point = "selector"
	if very and not _off(1):
		c.words = "Or press Circle until D" if to == "D" else "Or press Circle"
		c.side = 1
		c.button = ""
	return c


# --- Looking -----------------------------------------------------------------------------

func _head() -> Vector2: return Vector2(car.head_yaw, car.head_pitch)


## True when this look is finished. The chime comes the moment the game's own test says it counts;
## after that there is a moment to hold still, so the angle is measured for the marking as well.
func _look(dt: float) -> bool:
	var headset := rig.controls != null
	if step == AHEAD:
		if _step_t < TELL: return false
		if meter.update("", _head(), dt):
			noted.emit("look ahead yaw %.1f pitch %.1f" % [_head().x, _head().y])
			return true
		_blind = _step_t > TELL + HELP * 2.5
		return _blind
	var id: String = LOOKS[step]
	var there: bool = game.look.target(car.head_yaw, car.head_pitch) == id
	var measured := headset and not meter.found.has(id) and meter.update(id, _head(), dt)
	_good = _good + dt if there else 0.0
	if _saw < 0.0:
		if _good < Glance.LONG and not measured: return false
		_saw = 0.0
		_best = _head()
		_chime()
		noted.emit("first minute: look %s counted at yaw %.1f pitch %.1f" % [id, _head().x, _head().y])
	_saw += dt
	if there and absf(car.head_yaw) > absf(_best.x): _best = _head()
	if not meter.found.has(id) and _saw < 1.2: return false
	if _saw < 0.5: return false              # time to see the tick
	if not meter.found.has(id): meter.found[id] = _best
	return true


## The same angles the headset check would measure, so it need not ask again.
func _keep_looks() -> void:
	if rig.controls == null or _blind: return
	var bad := Look.odd(meter.found)
	if not bad.is_empty(): noted.emit("looks not kept: " + ", ".join(bad))
	game.look.learn_all(meter.found)
	game.look.save()


func _look_cue() -> Dictionary:
	if step == AHEAD:
		if _step_t < TELL: return {"id": "head", "words": HEAD}
		if _step_t > TELL + HELP and not _off(0): return {"id": "face", "words": "Look ahead, press Triangle", "side": 0, "button": "Triangle"}
		return {"id": "ahead", "words": "Look straight ahead"}
	var who: String = "hands" if rig.controls else _flat
	var c := {"id": "look", "words": LOOK_WORDS[who][step], "look": LOOKS[step]}
	if _saw >= 0.0: c.words = "Good"
	elif who == "hands" and fmod(_step_t, HELP * 1.5) > HELP: c.words = HEAD       # now and then, for as long as it takes
	return c


## Where to look, in the car's space, and how big the thing is there.
func _look_at(id: String) -> Array:
	var eye := _eye()
	var glass: Node3D = game.mirrors.glass.get(id)
	if glass == null:
		var a: Vector2 = Look.TYPICAL[id]
		return [eye + _way(a.x, a.y) * 0.75, Vector2(0.24, 0.24)]
	var box := glass.global_transform * (glass as VisualInstance3D).get_aabb() if glass is VisualInstance3D else AABB(glass.global_position, Vector3.ONE * 0.1)
	var at := car.body.global_transform.affine_inverse() * box.get_center()
	return [at, Vector2(maxf(Vector2(box.size.x, box.size.z).length(), 0.1) + 0.03, box.size.y + 0.03)]


static func _way(yaw: float, pitch: float) -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(pitch), -deg_to_rad(yaw), 0.0)) * Vector3.FORWARD


func _eye() -> Vector3: return car.body.global_transform.affine_inverse() * rig.camera.global_position


# --- Showing it ----------------------------------------------------------------------------

func _show(c: Dictionary, dt: float) -> void:
	if c.id != _cue_id:
		_cue_id = c.id
		_cue_t = 0.0
	if c.words != words:
		words = c.words
		if _spoken.has(words) or words == "Good": game.say_caption(words)
		else: say.emit(words)
		_spoken[words] = true
	elif game.caption.text == "": game.say_caption(words)       # it stays until it is done
	var was := labels
	var glow: String = c.get("glow", "")
	var hands_on := rig.controls != null and not rig.no_controllers()
	labels = ["", ""]
	if hands_on and c.has("side"): labels[c.side] = ("LEFT" if c.side == 0 else "RIGHT") + ("\n" + c.button if c.button != "" else "")
	_blink = fmod(_blink + dt, 0.9)
	var on := _blink < 0.55
	if rig.controls:
		rig.controls.hint = glow
		rig.controls.hint_only = true
		rig.hints.only = labels
		if labels != was: rig.hints.update(rig, false)          # words and labels change together
		rig.presence._sign_t = HandPresence.DRIVE_PROMPT       # the caption says it; not twice
	else:
		for i in ["wheel", "selector", "stalk"]: game.cockpit.glow(i, on and glow == i)
	var hand: int = c.get("hand", -1) if hands_on else -1
	_spark.visible = hand >= 0 and rig.tracked(hand) and rig.trigger(hand) < 0.3 and on
	if _spark.visible: _spark.global_position = rig.fingertip(hand)
	_point(c.get("point", ""), hands_on and glow == "selector")
	_show_look(c.get("look", ""), on)


## A frame round the mirror, or where the shoulder look goes. Green with a tick when it counted.
func _show_look(id: String, on: bool) -> void:
	_frame.visible = id != "" and (on or _saw >= 0.0)
	if id == "": return
	var spot := _look_at(id)
	var eye := _eye()
	var at: Vector3 = spot[0]
	var size: Vector2 = spot[1]
	at += (eye - at).normalized() * 0.04
	_frame.position = at
	_frame.basis = Basis.looking_at(at - eye, Vector3.UP)
	_frame_mat.albedo_color = GREEN if _saw >= 0.0 else CYAN
	_tick.visible = _saw >= 0.0
	for i in 4:
		var bar: Node3D = _frame.get_child(i)
		var tall := i < 2
		bar.position = Vector3((size.x if i == 0 else -size.x) * 0.5, 0, 0) if tall else Vector3(0, (size.y if i == 2 else -size.y) * 0.5, 0)
		bar.scale = Vector3(1, size.y + 0.012, 1) if tall else Vector3(size.x + 0.012, 1, 1)
	# Out of sight: an arrow, not far from straight ahead, points the way to turn.
	var ahead: Vector3 = car.body.global_basis.inverse() * -rig.camera.global_basis.z
	if rig.controls == null or _saw >= 0.0 or ahead.angle_to(at - eye) < IN_VIEW: return
	var side := signf(at.x - eye.x)
	_put_arrow(eye + _way(24.0 * side, -8.0) * 0.75, Vector3(side, 0, 0))


## An arrow at the lever, or by the end of the stalk pointing the way to push it. The lever is low down, out
## of sight when you look ahead, so until you look at it an arrow under the screen shows where it is.
func _point(item: String, find_lever: bool) -> void:
	_arrow.visible = false
	var knob: Vector3 = game.cockpit.knob()
	var ahead: Vector3 = car.body.global_basis.inverse() * -rig.camera.global_basis.z
	if find_lever and not rig.controls.holding("selector") and ahead.angle_to(knob - _eye()) > IN_VIEW:
		_put_arrow(FIND_LEVER + rig.low, knob - FIND_LEVER - rig.low)
	elif item == "selector" and not rig.controls.holding(item): _put_arrow(knob + Vector3(0, 0.075, 0), Vector3.DOWN)
	elif item == "stalk" and not rig.controls.holding(item): _put_arrow(game.cockpit.stalk_point(1.25), Vector3.UP if step == RIGHT else Vector3.DOWN)


## Flat to the eye, its tip towards `way`.
func _put_arrow(at: Vector3, way: Vector3) -> void:
	_arrow.visible = true
	var z := (_eye() - at).normalized()
	var y := (way - z * way.dot(z)).normalized()
	_arrow.position = at + y * 0.008 * sin(Time.get_ticks_msec() * 0.006)
	_arrow.basis = Basis(y.cross(z), y, z)


func _dash() -> void:
	game._lesson({"done": DOT[step], "of": DOTS, "gear": car.gear, "skip": {"hands": "Skip", "keys": "Skip: Tab", "pad": "Skip: Menu"}[device()]})


func _paint(c: Color, order: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.no_depth_test = true
	m.render_priority = order
	return m


func _make_marks() -> void:
	_arrow = Node3D.new()
	var m := _paint(AMBER, 14)
	var head := PrismMesh.new()
	head.size = Vector3(0.040, 0.026, 0.004)
	var stem := BoxMesh.new()
	stem.size = Vector3(0.014, 0.028, 0.004)
	_mark(head, m, _arrow).position.y = 0.013
	_mark(stem, m, _arrow).position.y = -0.014
	var s := SphereMesh.new()
	s.radius = 0.013
	s.height = 0.026
	var g := _paint(CYAN, 0)
	g.no_depth_test = false
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark = _mark(s, g, car.body)
	_frame = Node3D.new()
	_frame_mat = _paint(CYAN, 13)
	for i in 4:
		var bar := BoxMesh.new()
		bar.size = Vector3(0.010, 1.0, 0.002) if i < 2 else Vector3(1.0, 0.010, 0.002)
		_mark(bar, _frame_mat, _frame)
	_tick = Node3D.new()
	var ok := _paint(GREEN, 15)
	for b in [[0.030, Vector3(-0.016, -0.008, 0), 45.0], [0.062, Vector3(0.015, 0.003, 0), -45.0]]:
		var q := BoxMesh.new()
		q.size = Vector3(0.012, b[0], 0.002)
		var i := _mark(q, ok, _tick)
		i.position = b[1]
		i.rotation_degrees.z = b[2]
	_frame.add_child(_tick)
	for n in [_arrow, _frame]: car.body.add_child(n)
	for n in [_arrow, _spark, _frame]: n.visible = false


func _mark(mesh: Mesh, m: Material, parent: Node) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.layers = game.LAYER_UI
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
	return i
