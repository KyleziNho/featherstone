extends Node
## The examiner. Runs one mock test: asks, listens, marks. Practice marking, not an official result.

signal say(text: String)
signal finished(result: Dictionary)
signal ask(card: Dictionary)
signal fault(f: Dictionary)
signal counters(c: Dictionary)
signal mode(m: String)
## Practice only. Something needed was done well: see INPUTS.md. Never sent in exam conditions.
signal good(kind: String, id: String)

const Ledger := preload("res://coach/ledger.gd")
const Detectors := preload("res://coach/detectors.gd")
const Script_ := preload("res://coach/script.gd")
const Hotspots := preload("res://coach/hotspots.gd")
const Adapter := preload("res://coach/adapter.gd")

var ledger: RefCounted
var detectors: RefCounted
var examiner: RefCounted
var adapter: RefCounted
var car: Node3D
var running := false
var last_frame := {}
var _end := -1.0
var _alone := -99.0              ## until then nobody is driving
var _was_alone := false
var hotspots: RefCounted
var exam := false                ## exam conditions: no tips and no praise until the report
var goods := {}                  ## kind -> how many, for the report
var _t0 := 0.0
const ALONE_BEFORE := 1.5        ## player/headset_off.gd notices after 1 s


## level: {seed, emergency, controls:[...], from_s, resume}
func start(level: Dictionary, p_car: Node3D, world: Node) -> void:
	car = p_car
	ledger = Ledger.new()
	detectors = Detectors.new()
	examiner = Script_.new()
	adapter = Adapter.new()
	var route: Dictionary = world.data.get("route", {}) if world and "data" in world else {}
	var from := float(level.get("from_s", 0.0))
	route = route.duplicate()
	route.events = with_lights(route)
	detectors.setup(ledger, route.events, from)
	examiner.setup(detectors, route, level)
	var track: Object = world.get("track") if world else null
	if track and track.has_signal("direction") and not track.is_connected("direction", _guide):
		track.connect("direction", _guide)
		track.connect("left_route", _wrong_turn)
	examiner.say = func(x: String): say.emit(x)
	examiner.ask = func(c: Dictionary): ask.emit(c)
	examiner.mode_changed = func(m: String): mode.emit(m)
	adapter.setup(car, world)
	exam = bool(level.get("exam", _exam_setting()))
	goods = {}
	hotspots = Hotspots.new()
	hotspots.setup(world, route)
	detectors.good.connect(_good)
	ledger.marked.connect(_marked)
	_end = -1.0
	running = true
	if from <= 0.0: detectors.set_parked("left")      # a retry starts in the lane, not at the kerb
	if level.get("resume") is Dictionary and not level.resume.is_empty(): load_state(level.resume)
	elif from > 0.0: examiner.begin_from(from)
	else: examiner.begin(ask.get_connections().size() > 0)
	counters.emit(ledger.counters())


## Lights on the route that have no event of their own still need marking.
static func with_lights(route: Dictionary) -> Array:
	var ev: Array = route.get("events", []).duplicate()
	for q in route.get("stops", []):
		if ev.any(func(e): return e.has("sLine") and str(e.get("stop_id", "")) == str(q.id) and absf(float(e.sLine) - float(q.s)) < 15.0): continue
		ev.append({"id": "light@%d" % int(q.s), "kind": "crossing", "type": "signal", "s": q.s, "sLine": q.s, "stop_id": q.id})
	for i in ev.size():
		var a := _arrows(ev[i])
		if not a.is_empty():
			ev[i] = ev[i].duplicate()
			ev[i].arrows = a
	ev.sort_custom(func(a, b): return float(a.s) < float(b.s))
	return ev


## The lane arrows that were really read on the way in, left to right. null = cannot be read. [] = none known.
static func _arrows(e: Dictionary) -> Array:
	if e.get("kind", "") != "roundabout": return []
	if e.get("approach", {}).has("arrows"): return e.approach.arrows
	var ex: Array = e.get("exits", [])
	if ex.is_empty(): return []
	for q in JSON.parse_string(FileAccess.get_file_as_string("res://coach/arrows.json")).ways_in:
		if q.rb == e.get("rb", "") and q.first_exit == ex[0].id: return q.lanes
	return []


## A wrong turn is not a fault.
func _wrong_turn() -> void:
	if running: examiner.line("That's fine. I will guide you back.")

func _guide(text: String) -> void:
	if running: examiner.line(text)


func _exam_setting() -> bool:
	var q: Variant = get_parent().get("settings") if get_parent() else null
	return q is Dictionary and q.get("exam", false)


func _good(kind: String, id: String) -> void:
	goods[kind] = int(goods.get(kind, 0)) + 1
	if not exam: good.emit(kind, id)


func _marked(f: Dictionary) -> void:
	var h: Dictionary = hotspots.fix(f)
	if not h.is_empty():
		f.fix = h.do
		f.spot = h.name
	f.retry_s = detectors.safe_start(float(f.get("retry_s", 0.0)))
	fault.emit(f)
	counters.emit(ledger.counters())


func _physics_process(dt: float) -> void:
	if not running or car == null: return
	if "enabled" in car and not car.enabled: return        # paused
	last_frame = adapter.frame(dt)
	if _t0 < _alone:
		_t0 += dt
		return
	if _was_alone:
		_was_alone = false
		detectors.catch_up(last_frame)
	_t0 += dt
	step(last_frame)


## Nobody is driving: the headset is off, or both controllers are out of sight. Call it for as long as that lasts.
## Nothing is judged until it stops, nor what began in the second or so before anyone could know.
func nobody() -> void:
	if not running: return
	if not _was_alone: ledger.forget(detectors.t - ALONE_BEFORE)
	_was_alone = true
	_alone = _t0 + 0.1


func step(f: Dictionary) -> void:
	if examiner.phase == "drive": detectors.step(f)
	if not exam and examiner.phase == "drive" and f.has("s"):
		var tip: String = hotspots.tip(f.s)
		if tip != "": examiner.line(tip)
	examiner.tick(f)
	if examiner.phase == "done":
		if _end < 0.0: _end = f.t
		if f.t - _end > 3.0:
			running = false
			ledger.finish()
			finished.emit(result())


func result() -> Dictionary:
	var r: Dictionary = ledger.result()
	r.seconds = detectors.t
	r.goods = goods.duplicate()
	r.exam = exam
	return r


func finish_now() -> void:
	examiner.end()

## The learner ends the test from the pause page: the result, at once.
func end_now() -> Dictionary:
	examiner.end()
	running = false
	ledger.finish()
	return result()

func answer(i: int) -> void: examiner.answer(i)
func control_used(name: String) -> void: examiner.control_used(name)
func repeat_last() -> void: examiner.repeat_last()
func manoeuvre_done() -> void: examiner.manoeuvre_done()


func save_state() -> Dictionary:
	return {"ledger": ledger.save_state(), "detectors": detectors.save_state(), "examiner": examiner.save_state(), "s": last_frame.get("s", 0.0), "t": detectors.t, "goods": goods, "tips": hotspots._said}

func load_state(d: Dictionary) -> void:
	ledger.load_state(d.ledger)
	detectors.load_state(d.detectors)
	examiner.load_state(d.examiner)
	goods = d.get("goods", {}).duplicate()
	hotspots._said = d.get("tips", {}).duplicate()
	adapter._t = float(d.t) + 10.0
	examiner.line("Welcome back. Drive on when you are ready.")
	counters.emit(ledger.counters())
