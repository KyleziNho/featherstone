class_name MeetingCoach
extends Node
## Parked cars: go or wait? Nine short situations, the one done least comes next. With Guidance on: a band on the
## road and a short question at the point where you decide. Off: the same road without them.
## MeetingRoad.plan_for() makes each go different, MeetingDriver drives the others, MeetingRules judges.

signal say(text: String)
signal tell(text: String)              ## for the voice alone: the words are on show already (signal lesson)
signal finished(result: Dictionary)
signal lesson(d: Dictionary)           ## {icon, main, next} for the small screen and the windscreen
signal restart                         ## main puts the car back and calls start() again

## What the windscreen and the small screen show: [main, next, why]. The voice says the main words, then why.
## Asked at the decision band.
const ASK := {
	"clear": ["Clear to the end?", "", ""], "close": ["Is it moving?", "room to finish?", "Is there room to finish?"], "waits": ["Is it stopped?", "room to finish?", "Is there room to finish?"],
	"starts": ["Is it stopped?", "room to finish?", "Is there room to finish?"], "committed": ["Is it stopped?", "room to finish?", "Is there room to finish?"], "flash": ["Flash: not a promise", "", ""],
	"theirs": ["Ready to stop?", "", "It is your priority, but be ready."], "hidden": ["Anything behind it?", "", ""], "turn": ["Clear to the end?", "", ""]}
## And when something changes.
const CHANGED := {"starts": ["Let it come", "", "It's moving."], "flash": ["Let it come", "", "It's moving."], "theirs": ["Slow down", "", "It's coming."], "gap": ["Use the gap", "", "It's moving. Slow."], "stop": ["Slow and stop", "", "It's moving."]}
const START := ["Drive on", "parked cars", "Pass the parked cars."]
const CLEAR_NOW := ["Clear? Then go", "", "Mirrors first."]
const LIMIT := 95.0                    ## seconds, whatever happens
const ENOUGH := 20.0                   ## seconds stood still with a clear road: no need to sit there any longer
const DIRECTION := "Next right, please."

var car: PlayerCar
var road: MeetingRoad
var panel: CardPanel
var help := func() -> bool: return true    ## Guidance: hints, arrow and band
var pick := func(_not: String) -> String: return MeetingRoad.KINDS[0]      ## the situation to do next: next_step.gd
var kind := ""
var plan := {}
var rules: MeetingRules
var cars: Array = []
var me := {}
var phase := "idle"                    ## drive, done, idle
var t := 0.0
var frames: Array = []
var result := {}
var force := {}                        ## tests: {kind, seed}
var replay: MeetingReplay
var _next := false
var _asked := false
var _told := false
var _nudged := false
var _begun := false
var _stood := 0.0
var _moved := false
var _tick := 0
var _limit_said := false
var _directed := false
var _first := true
var _band: MeshInstance3D
var _label: Label3D
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func start(level: Dictionary, p_car: PlayerCar, world: Node) -> void:
	car = p_car
	road = world
	if kind == "" or _next: kind = pick.call(kind)
	_next = false
	if force.has("kind"): kind = force.kind
	plan = MeetingRoad.plan_for(kind, force.get("seed", _rng.randi() % 1000000))
	road.lay(plan)
	for c in cars: c.body.queue_free()
	cars.clear()
	for d in plan.drivers:
		var c := MeetingDriver.new().setup(d, cars.size() + 1)
		road.add_child(c.body)
		c.put(true)
		cars.append(c)
	rules = MeetingRules.new()
	rules.setup(plan)
	if not car.bumped.is_connected(_bumped): car.bumped.connect(_bumped)
	car.reset_to(MeetingRoad.place(MeetingRoad.LEARNER_X, plan.spawn))
	t = 0.0; frames = []; result = {}; _asked = false; _told = false; _nudged = false; _begun = false; _stood = 0.0; _moved = false; _tick = 0; _limit_said = false; _directed = false
	if replay: replay.stop()
	_mark_road()
	phase = "drive"
	_show(["Go or wait?", "", ""], "meet", false)


## The words on show, and the voice with them: main, next, why.
func _show(w: Array, icon: String, aloud := true) -> void:
	lesson.emit({"icon": icon, "main": w[0], "next": w[1]})
	if aloud: tell.emit(w[0] + (" " if w[0].ends_with("?") else ". ") + w[2] if w[2] != "" else w[0])


func read_car() -> Dictionary:
	var p := ParkingGeo.pose_of(car.global_transform)
	var box := ParkingGeo.corners(p)
	var m := {"x": car.global_position.x, "s": -car.global_position.z, "h": PI * 0.5 - p.z, "v": maxf(car.speed, 0.0), "box": box, "nose": -1e9, "tail": 1e9, "xmin": 1e9, "xmax": -1e9, "look": car.look_target, "look_ok": car.look_ok, "ind": car.indicator}
	for q in box:
		m.nose = maxf(m.nose, q.y); m.tail = minf(m.tail, q.y)
		m.xmin = minf(m.xmin, q.x); m.xmax = maxf(m.xmax, q.x)
	return m


func _bumped(who: Object, _v: float) -> void:
	if phase != "drive": return
	rules.touched(cars.any(func(c): return c.body == who), read_car())


func _physics_process(dt: float) -> void:
	if phase != "drive" or car == null or not car.enabled: return
	t += dt
	me = read_car()
	_stood = _stood + dt if me.v < 0.4 else 0.0
	if me.v > 1.5: _moved = true
	_cue()
	for c in cars: c.tick(dt, t, me, cars, plan)
	var had: int = rules.errors.size()
	rules.tick(dt, t, me, cars)
	for c in cars: if ParkingGeo.gap(me.box, c.corners()) < 0.02: rules.touched(true, me)
	if rules.errors.size() > had and rules.errors.has("touch"): rules.mark("Contact")
	if _tick % 3 == 0:
		frames.append([t, me.x, me.s, me.h, cars.map(func(c): return [c.x, c.s, c.turn, c.v, c.hl, c.hw, c._lit])])
	_tick += 1
	_help()
	if kind == "turn" and not _directed and me.nose > plan.blocks[0].x + 6.0 and rules.block(me) >= plan.blocks.size() - 1:
		_directed = true
		_show(["Next right", "", ""], "turn-right", false)
		say.emit(DIRECTION)
	_ending()


# --- What sets the others off --------------------------------------------------

func _cue() -> void:
	if cars.is_empty(): return
	var c: MeetingDriver = cars[0]
	var line: float = plan.blocks[0].x - MeetingRules.ENTRY
	var left: float = line - me.nose
	# Far enough back for the learner to see it, think, and stop gently.
	var fair: float = me.v * 2.3 + me.v * me.v / 6.0 + plan.spare
	var here: bool = _moved and (left <= fair or (_stood > plan.beat and left < 45.0)) and not rules.entered[0]
	match kind:
		"clear": if t > 0.5: c.go(t)
		"close", "hidden": if left < 62.0: for q in cars: q.go(t)
		"starts": if here: c.go(t)
		"committed":
			var b: Vector2 = plan.blocks[plan.block]
			if me.nose > b.x + (b.y - b.x) * plan.part and rules.entered[plan.block]: c.go(t)
		"flash":
			if left < 58.0 and not c.has_meta("flashed"):
				c.set_meta("flashed", t)
				c.flash = 1.4
			if plan.moves and here and t - float(c.get_meta("flashed", t)) > 1.6: c.go(t)
		"theirs": if plan.moves and _moved and not rules.entered[0] and (left - 8.0 <= fair or (_stood > plan.beat and left < 45.0)): c.go(t)
		"turn": if plan.moves and me.nose > plan.blocks[-1].y - 12.0: c.go(t)
	# Nobody waits for ever for someone who does not come.
	if c.mode == "wait" and _moved and _stood > c.patience and me.s < c.s - 6.0 and left < 70.0: c.go(t)


# --- Guidance ------------------------------------------------------

func _help() -> void:
	var left: float = plan.blocks[0].x - MeetingRoad.HOLD - me.nose
	var on: bool = help.call()
	if _band: _band.visible = on and left > -4.0      # gone once passed, so it is not in the mirrors
	if _label: _label.visible = _band.visible
	if not on: return
	if not _asked and left < 9.0 + me.v * 1.6:
		_asked = true
		_show(ASK[kind], "look")
	if not _told and not cars.is_empty() and kind in ["starts", "flash", "theirs", "committed"] and cars[0].mode == "go" and cars[0].v > 0.4 and cars[0].s > me.s:
		_told = true
		_asked = true                      # too late to ask
		var words: Array = CHANGED.get(kind, [])
		if kind == "committed": words = CHANGED["gap" if plan.block < plan.blocks.size() - 1 else "stop"]
		if not rules.entered[0] or kind == "committed": _show(words, "warn")
	if not _nudged and rules.idle > 3.5:
		_nudged = true
		_show(CLEAR_NOW, "ahead")
	if _first and t > 0.8 and not _begun:
		_begun = true
		_first = false
		_show(START, "ahead")
	# A car that has gone by takes its words away.
	if _told and not _directed and (cars.is_empty() or cars[0].s < me.tail): _show(["Go or wait?", "", ""], "meet", false)


func _mark_road() -> void:
	if _band == null and not MeetingRoad.bare:
		_band = MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.7, 0.012, 1.4)
		_band.mesh = b
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.83, 0.0)
		_band.material_override = m
		_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_band)
		# One arrow, by the kerb. On the right it would hide a car far down the road.
		var a := MeshInstance3D.new()
		var p := PrismMesh.new()
		p.size = Vector3(1.0, 1.1, 0.06)
		a.mesh = p
		a.material_override = m
		a.rotation.z = PI
		a.position = Vector3(-1.5, 0.95, 0)
		a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_band.add_child(a)
		_label = CardPanel.text("Decide", 0.9, Color(1.0, 0.86, 0.1))
		_label.outline_size = 16
		_label.outline_modulate = Color(0.05, 0.05, 0.05)
		_label.no_depth_test = false
		add_child(_label)
	if _band == null: return
	_band.visible = help.call()
	_label.visible = _band.visible
	var s: float = plan.blocks[0].x - MeetingRoad.HOLD
	_band.position = Vector3(MeetingRoad.LEARNER_X, 0.012, -s)
	_label.position = Vector3(-MeetingRoad.HALF_W - 1.6, 2.15, -s)


# --- The end of a go --------------------------------------------------------------

func _ending() -> void:
	var end: float = plan.blocks[-1].y
	var done := false
	var missed := ""
	if kind == "turn":
		done = me.x > 9.0
		if me.nose > MeetingRoad.TURN + 14.0: done = true; missed = "Turn right next time."
	else: done = me.tail > end + 4.0 and (me.xmax < 0.1 or me.s > end + 22.0) or me.x > 9.0
	if me.xmin < -MeetingRoad.HALF_W - 2.0 or me.s < plan.spawn - 25.0: done = true; missed = "Stay on the road."
	if t > LIMIT or rules.longest > ENOUGH: done = true; missed = "Go when it is clear."
	if not _moved and t > 12.0 and not _limit_said:
		_limit_said = true
		say.emit("Drive on when ready.")
	if rules.errors.has("touch"): done = t > float(rules.errors.touch) + 1.2
	# A contact, or nose to nose for a good while: enough seen.
	if done: _finish(missed)


func _finish(missed := "") -> void:
	phase = "done"
	result = rules.verdict(missed)
	result.merge({"kind": kind, "seed": plan.seed, "seconds": snappedf(t, 0.1)})
	finished.emit(result)


## What happened, seen from above: it stands on top of the page afterwards by itself.
func above(p_panel: CardPanel) -> void:
	panel = p_panel
	if _band:                          # nothing painted on the road shows through the page
		_band.hide()
		_label.hide()
	if replay == null:
		replay = MeetingReplay.new()
		panel.get_parent().add_child(replay)
	var high := MeetingReplay.WIDE * MeetingReplay.SIZE.y / MeetingReplay.SIZE.x
	panel.extra = 0.04 + high
	panel.wide = maxf(panel.wide, MeetingReplay.WIDE)
	if panel.fit.is_valid(): panel.fit.call()
	replay.transform = panel.transform * Transform3D(Basis.IDENTITY, Vector3(0, panel.top + 0.02 + high * 0.5, 0.0))
	replay.play(plan, frames, rules.marks, rules.moment)


## Another situation.
func another() -> void:
	_next = true
	restart.emit()


func repeat_last() -> void:
	if phase == "drive" and help.call(): _show(ASK[kind], "look")


func _exit_tree() -> void:
	if is_instance_valid(replay): replay.queue_free()
