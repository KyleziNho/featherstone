class_name Hud
extends Node3D
## The one driving display: a line of words with a picture, low in the windscreen over the bonnet, and a strip
## that shows how much of the test is done. Nothing else may put words in front of the driver. One thing at a time.
##
##   main.hud.show_cue("guide", "Mirror, then left", "mirror", 4.0)   words, picture (CardIcon) and seconds; 0 = until drop()
##   main.hud.drop("guide")                    that one is no longer needed
##   main.hud.progress = 0.4                   0 to 1; -1 = no strip. By itself it follows the test route, until `auto` is false
##   main.hud.shown.connect(func(kind, words)) it is really in view now: play its sound here
##
## Kinds, most important first: safety, serious, fault, turn (directions and lesson steps), say (car messages), guide, praise, step step (what the lesson wants now, until it is done: main.gd `step`), left (how long is left).
## Guidance off, or a mock test: no fault, guide, praise or step. rewards.gd picks the moment for praise, never near a junction or in a manoeuvre.
## About 5 words. Longer ones are shown in turns.

signal shown(kind: String, words: String)

const ORDER := ["safety", "serious", "fault", "turn", "say", "guide", "praise", "step", "left"]
const HELP_ONLY := ["fault", "guide", "praise"]
const WAITS := ["serious", "fault", "turn", "praise", "left"]     ## these keep their time while something else is in view. The rest go stale
const LOOK := {                    ## picture, its colour, plate
	"safety": ["warn", Color(1.0, 0.83, 0.0), Color(0.30, 0.03, 0.03)], "serious": ["quit", Color.WHITE, Color(0.62, 0.05, 0.04)],
	"fault": ["warn", Color(1.0, 0.76, 0.25), Color(0.13, 0.09, 0.02)],
	"turn": ["voice", Color(0.45, 0.82, 1.0), Color(0.03, 0.06, 0.10)], "say": ["wheel", Color.WHITE, Color(0.03, 0.045, 0.06)],
	"guide": ["how", Color(1.0, 0.83, 0.0), Color(0.03, 0.045, 0.06)], "praise": ["tick", Color(0.50, 0.95, 0.65), Color(0.02, 0.13, 0.07)],
	"step": ["how", Color(0.45, 0.82, 1.0), Color(0.03, 0.06, 0.10)], "left": ["flag", Color(0.45, 0.82, 1.0), Color(0.03, 0.045, 0.06)]}
const AT := -1.50                  ## where along the car: over the bonnet, 1.6 m from the eyes, behind the nose so no other car can reach it
const TEXT := 0.055                ## capitals 1.4 degrees high from there
const LEAST := 0.9                 ## a line that is a little too long gets this much smaller before it is cut in two
const HIGH := 0.060
const STRIP := 0.019
const PIN := 0.027                 ## the "you are here" marker
const DOT := 0.007                 ## the test's own parts on the strip: quiet
const DONE := Color(0.45, 0.82, 1.0)
const REST := Color(0.15, 0.18, 0.22)
const LONG := 0.5                  ## the strip, whatever the words are
const GAP := 0.005
const WIDE := 0.90                 ## the widest plate; the pillars are further out
const TALL := HIGH + GAP + STRIP
const KEEP := 1.5                  ## degrees below level that always stay free, so the road ahead is never covered
const ASIDE := 50.0                ## head turned this far from the words: not shown at all
const SIDE := 42.0                 ## degrees from where the head points
const HOLD := 10.0                 ## seconds praise waits while something else is in view, or it is dropped
## The car's own outline as the driver sees it: [z, highest point] of dash and bonnet. test/hud.gd checks it against the model.
const EDGE := {"automatic": [[-0.55, 1.036], [-1.12, 0.988], [-1.25, 0.971], [-1.35, 0.963], [-1.45, 0.952]],
	"celica": [[-1.0, 0.903], [-1.10, 0.900], [-1.25, 0.890], [-1.35, 0.883], [-1.45, 0.875]]}
const CLEAR := 0.014               ## metres over the bonnet

var main: Node
var progress := -1.0
var auto := true
var kind := ""                     ## what is in view
var words := ""                    ## that page of it
var icon := ""
var road_clear := false            ## hidden for a moment, a give-way line is behind it
var in_view := true                ## the whole of it can be seen from where the head points. Half a line of words is worse than none
var _slot := {}                    ## kind -> {words, pages, icon, left, page, t, wait, told}
var _plate: MeshInstance3D
var _text: Label3D
var _pic: MeshInstance3D
var _line: Node3D
var band: Array = []              ## [from, to]: the sat-nav part
var marks: Array = []             ## [[kind, 0 to 1, todo / now / done / gone]]
var _calm := 0.0
var _due := false                 ## how long is left, to be said at the next quiet moment
var _left := {}                   ## the newest progress
var _rise := 0.0                  ## metres up, over a marker on the road
var keep: Array = []              ## what the words must not cover, as lists of world points: the stop arrow, its spot (park_marks.gd)
var _seat := Vector3.INF
var _rim: Array = []              ## the top of the wheel, which may be moved
var _drawn: Array = []


func setup(game: Node) -> void:
	main = game
	name = "Hud"
	_plate = CardPanel.plate(Vector2(0.3, HIGH), Color.BLACK, 0.016, 30)
	_text = CardPanel.text("", TEXT)
	_text.render_priority = 32
	_line = Node3D.new()
	for n in [_plate, _text, _line]: add_child(n)
	_plate.position.y = (GAP + STRIP) * 0.5
	_text.position = Vector3(0, _plate.position.y, 0.003)
	_line.position.y = -(HIGH + GAP) * 0.5
	_listen.call_deferred(main.rewards)
	_redraw()
	place()


# --- For everyone ---------------------------------------------------------------------

func show_cue(p_kind: String, p_words: String, p_icon := "", secs := 3.0) -> void:
	if not LOOK.has(p_kind) or p_words == "": return
	if p_kind in HELP_ONLY and not main.help_on(): return
	var was: Dictionary = _slot.get(p_kind, {})
	var life := 1e9 if secs <= 0.0 else secs
	if not was.is_empty() and was.words == p_words and was.icon == p_icon:
		was.left = maxf(was.left, life)          # the same again: it simply stays, without a blink
		return
	var pages := split(p_words)
	if secs > 0.0: life = maxf(life, pages.size() * 1.7)
	_slot[p_kind] = {"words": p_words, "pages": pages, "icon": p_icon, "left": life, "page": 0, "t": 0.0, "wait": HOLD, "told": false}


func drop(p_kind: String) -> void: _slot.erase(p_kind)


func clear() -> void:
	_slot.clear()
	_pick()


func has(p_kind: String) -> bool: return _slot.has(p_kind)


# --- What is in view ---------------------------------------------------------------------

func _process(dt: float) -> void:
	if main == null: return
	dt = minf(dt, 0.1)               # a road that loads takes nothing off the reading time
	if main.state == main.State.MENU and not main._starting: _slot.clear()
	_dodge(dt)
	place()
	_calm = _calm + dt if not _busy() else 0.0
	if auto: progress = _route_share()
	if _due and _calm > 1.0 and _slot.keys().all(func(k): return k == "step") and main.state == main.State.DRIVE and not main._starting:
		_due = false
		show_cue("left", str(_left.words), "flag", 3.0)
	var d: Dictionary = main.step if main.state == main.State.DRIVE and (not main.is_test() or main.is_ring()) and (main.car.enabled or main.coach is FirstMinute) and main.help_on() else {}
	if d.is_empty(): drop("step")
	else: show_cue("step", d.main, d.get("icon", ""), 0.0)
	for k in _slot.keys():
		var q: Dictionary = _slot[k]
		if k in HELP_ONLY and not main.help_on(): _slot.erase(k); continue
		if k == kind and visible:
			q.t += dt
			if q.pages.size() > 1 and q.t > 1.7:
				q.t = 0.0
				q.page = (q.page + 1) % q.pages.size()
		if (road_clear or not in_view) and k == "turn": continue            # its time stands still while it cannot be read
		if k == kind and visible or not k in WAITS: q.left -= dt
		elif k in ["praise", "left"]: q.wait -= dt
		if q.left <= 0.0 or q.wait <= 0.0: _slot.erase(k)
	_pick()
	in_view = _all_seen()
	visible = not main.panel.visible and in_view
	road_clear = _line_near()
	var on := kind != "" and (not road_clear or kind in ["safety", "serious"])
	_plate.visible = on
	_text.visible = on
	if _pic: _pic.visible = on
	_strip()


## All four corners inside the picture, or in a headset well inside what the eyes can see without turning.
func _all_seen() -> bool:
	var cam: Camera3D = main.rig.camera
	var half := Vector2((_plate.mesh as QuadMesh).size.x if kind != "" else LONG, TALL) * 0.5
	var size := get_viewport().get_visible_rect().size
	# Over a shoulder the seats are in between: the voice says it, and the words are back when they look ahead.
	var gaze := -cam.global_basis.z
	var to := global_position - cam.global_position
	if absf(Vector2(gaze.x, gaze.z).angle_to(Vector2(to.x, to.z))) > deg_to_rad(ASIDE): return false
	for x in [-1.0, 1.0]: for y in [-1.0, 1.0]:
		var p := global_transform * Vector3(half.x * x, half.y * y, 0)
		if main.rig.active:
			var q := cam.global_transform.affine_inverse() * p
			if q.z >= 0.0 or absf(rad_to_deg(atan2(q.x, -q.z))) > SIDE or absf(rad_to_deg(atan2(q.y, -q.z))) > SIDE: return false
		elif cam.is_position_behind(p) or not Rect2(Vector2.ZERO, size).has_point(cam.unproject_position(p)): return false
	return true


func _pick() -> void:
	var best := ""
	for k in ORDER:
		if not _slot.has(k) or k == "left" and _calm < 1.0: continue
		best = k
		break
	var q: Dictionary = _slot.get(best, {})
	var w: String = q.pages[q.page] if not q.is_empty() else ""
	if best == kind and w == words and q.get("icon", "") == icon: return
	kind = best
	words = w
	icon = q.get("icon", "")
	_redraw()
	if best != "" and not q.told:
		q.told = true
		shown.emit(kind, q.words)


func _redraw() -> void:
	if _pic: _pic.queue_free(); remove_child(_pic); _pic = null
	_text.text = words
	if kind == "": return
	var look: Array = LOOK[kind]
	var id: String = icon if icon != "" and CardIcon.has(icon) else look[0]
	var k := clampf((WIDE - HIGH - 0.050) / maxf(width(words), 0.01), LEAST, 1.0)
	_text.pixel_size = TEXT * k / 72.0
	var size := Vector2(minf(width(words) * k + HIGH + 0.050, WIDE), HIGH)
	(_plate.mesh as QuadMesh).size = size
	var m: ShaderMaterial = _plate.material_override
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("col", Color(look[2], 0.94))
	_pic = CardIcon.make(id, HIGH * 0.74, look[1], 32)
	add_child(_pic)
	_pic.position = Vector3(-size.x * 0.5 + HIGH * 0.5 + 0.006, _plate.position.y, 0.003)
	_text.position.x = (HIGH + 0.004) * 0.5


static func width(s: String) -> float:
	return ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x * TEXT / 72.0


## Lines that fit, broken at full stops and commas first.
static func split(s: String) -> PackedStringArray:
	var room := (WIDE - HIGH - 0.050) / LEAST
	var out := PackedStringArray()
	if width(s) <= room: return [s]
	for part in s.replace(": ", ". ").split(". ", false):
		var now := ""
		if width(part.strip_edges()) <= room:
			out.append(part.strip_edges())
			continue
		for w in part.strip_edges().split(" ", false):
			if now != "" and (width(now + " " + w) > room or now.ends_with(",")):
				out.append(now.trim_suffix(","))
				now = w
			else: now = w if now == "" else now + " " + w
		if now != "": out.append(now)
	return out


# --- Where it is ---------------------------------------------------------------------------

## Fixed to the car. It only moves when the seat is moved or the car is changed.
func place() -> void:
	var eye: Vector3 = main.rig.eye()
	var rim := PanelPlace.wheel(main.cockpit)
	if eye == _seat and rim == _rim: return
	_seat = eye
	_rim = rim
	position = spot(eye, main.cockpit.kind, rim) + Vector3(0, _rise, 0)
	basis = Basis.looking_at(position - eye, Vector3.UP)


## Above a marker on the road, never over it and never off to the side: the eyes stay ahead. It goes back when the marker has gone.
func _dodge(dt: float) -> void:
	var want := 0.0
	if not keep.is_empty() and kind != "":
		var eye: Vector3 = main.rig.eye()
		var inv: Transform3D = main.car.body.global_transform.affine_inverse()
		var home := spot(eye, main.cockpit.kind, PanelPlace.wheel(main.cockpit))
		var half := (_plate.mesh as QuadMesh).size.x * 0.5
		var need := -1e9
		var here := false
		for thing in keep:
			var box := Rect2()
			var some := false
			for w in thing:
				var p: Vector3 = inv * w
				if p.z > AT - 0.1: continue
				var q := eye + (p - eye) * (eye.z - AT) / (eye.z - p.z)
				box = box.expand(Vector2(q.x, q.y)) if some else Rect2(q.x, q.y, 0, 0)
				some = true
			if some: here = true
			if some and box.grow(0.03).intersects(Rect2(home.x - half, home.y - TALL * 0.5, half * 2.0, TALL + _rise)): need = maxf(need, box.end.y)
		if need > -1e8:                  # over all of it, the arrow too
			for thing in keep: for w in thing:
				var p: Vector3 = inv * w
				if p.z < AT - 0.1: need = maxf(need, (eye + (p - eye) * (eye.z - AT) / (eye.z - p.z)).y)
			want = maxf(need + 0.03, eye.y + 0.015) + TALL * 0.5 - home.y
		if here: want = maxf(want, _rise)          # until the marker has gone: no jumping about
	var was := _rise
	_rise = move_toward(_rise, want, dt * 1.2) if visible else want
	if _rise != was: _seat = Vector3.INF


## As low as the dash and the bonnet let it be seen, never touching them, and never up on the road ahead.
static func spot(eye: Vector3, car: String, rim: Array = []) -> Vector3:
	var deep := eye.z - AT
	var y := -9.0
	var skin := 0.0
	for p in EDGE.get(car, EDGE.automatic):
		skin = p[1]
		if p[0] > AT: y = maxf(y, eye.y + (p[1] + 0.008 - eye.y) * deep / (eye.z - p[0]))
	if not rim.is_empty(): y = maxf(y, eye.y + (float(rim[0]) + 0.004 - eye.y) * deep / maxf(eye.z - float(rim[1]), 0.1))
	y = minf(y, eye.y - deep * tan(deg_to_rad(KEEP)) - TALL)
	return Vector3(clampf(eye.x, 0.30, 0.40), maxf(y, skin + CLEAR) + TALL * 0.5, AT)


# --- When it is ----------------------------------------------------------------------------

func _track() -> Object:
	return main.world.get("track") if main.is_test() and main.world and "track" in main.world else null


func _route_share() -> float:
	var t := _track()
	if t == null or t.line == null or t.line.L <= 0.0 or main.level.has("from_s"): return -1.0
	return clampf(maxf(t.s, t.last_s) / t.line.L, 0.0, 1.0)


## A junction, roundabout, manoeuvre or hard braking: no time to say how long is left.
func _busy() -> bool:
	var car: Node = main.car
	if car.indicator != 0 or absf(car.steer) > 0.12 or car.speed_mph < -0.5 or car.brake > 0.3 and car.speed_mph > 2.0: return true
	var t := _track()
	if t == null or t.s < 0.0: return false
	if t.off_route: return true
	for g in t.line.gives + t.line.stops: if g.s - t.s < 55.0 and g.s - t.s > -30.0: return true
	return false


## The give-way or stop line of the next junction would be behind the words.
func _line_near() -> bool:
	var t := _track()
	if t == null or t.s < 0.0: return false
	for g in t.line.gives + t.line.stops: if g.s - t.s < 14.5 and g.s - t.s > 6.0: return true
	return false


# --- Fed by rewards.gd: praise, faults, how much of the test is left ------------------------

## Whatever this version of rewards.gd has is used.
func _listen(r: Node) -> void:
	if r.has_signal("praised"):
		r.connect("praised", func(w: String, i: String, _k: String): show_cue("praise", w, i, 2.6))
		r.connect("praise_over", func(): drop("praise"))
	if r.has_signal("faulted"): r.connect("faulted", fault)
	var p: Variant = r.get("progress")
	if p is Node and p.has_signal("changed"):
		auto = false
		p.connect("changed", told)
		told(p.data())


## A fault. sure = false: it may not have been the learner. The full text is in the report.
func fault(p_words: String, severity: String, sure: bool) -> void:
	var w := brief_fault(p_words)
	if not sure: show_cue("fault", "Not sure: " + w.to_lower(), "how", 3.0)
	elif severity == "driving": show_cue("fault", w, "", 3.0)
	else: show_cue("serious", "%s: %s" % [severity.capitalize(), w.to_lower()], "", 4.0)


## At most five words and one line: whole words, never cut in the middle of one.
static func brief_fault(s: String) -> String:
	s = s.split(". ")[0].split(" (")[0].trim_suffix(".")
	var list := s.split(" ", false)
	if list.size() <= 5: return s
	for cut in [": ", ", "]: if cut in s and s.split(cut)[0].split(" ").size() in [2, 3, 4, 5]: return s.split(cut)[0]
	return s


## {at, words, band, marks}. {} = nothing to show.
func told(d: Dictionary) -> void:
	if main.is_ring(): d = {}      # 40 seconds need no bar
	var was := progress
	progress = float(d.get("at", -1.0)) if not d.is_empty() else -1.0
	band = d.get("band", [])
	marks = d.get("marks", [])
	# At the start, half way and with five minutes to go. It waits for a quiet moment and then says what is true by then.
	var last := float(_left.get("minutes", -1.0))
	_left = d
	if progress < 0.0 or str(d.get("words", "")) == "": _due = false; drop("left"); return
	var mins := float(d.get("minutes", -1.0))
	if (was < 0.0 or was > progress + 0.05) and progress < 0.1 or was >= 0.0 and was < 0.5 and progress >= 0.5 or last > 5.0 and mins >= 0.0 and mins <= 5.0: _due = true


func _strip() -> void:
	var on: bool = progress >= 0.0 and main.state == main.State.DRIVE
	_line.visible = on
	var now := [snappedf(progress, 0.004), band, marks]
	if not on or now == _drawn: return
	_drawn = now.duplicate(true)
	for q in _line.get_children(): q.queue_free(); _line.remove_child(q)
	# Bright = done, dim = still to come, a white marker where they are. The sat-nav part and the test's parts are quiet.
	_piece(0.0, 1.0, STRIP, REST, 30)
	if band.size() == 2: _piece(maxf(band[0], progress), maxf(band[1], progress), STRIP * 0.24, Color(0.42, 0.40, 0.62), 31, -STRIP * 0.26)
	for m in marks:
		if m.size() < 3 or m[2] == "gone" or float(m[1]) <= progress: continue
		var at := clampf(float(m[1]), DOT / LONG, 1.0 - DOT / LONG)
		_piece(at - DOT * 0.5 / LONG, at + DOT * 0.5 / LONG, DOT, Color(0.50, 0.56, 0.62), 32, STRIP * 0.12)
	_piece(0.0, maxf(progress, STRIP / LONG), STRIP, DONE, 33)
	var here := clampf(progress, STRIP * 0.5 / LONG, 1.0 - STRIP * 0.5 / LONG)
	_piece(here - PIN * 0.5 / LONG, here + PIN * 0.5 / LONG, PIN, Color(0.03, 0.04, 0.06), 34)
	_piece(here - PIN * 0.36 / LONG, here + PIN * 0.36 / LONG, PIN * 0.72, Color.WHITE, 35)


func _piece(a: float, b: float, high: float, c: Color, order: int, up := 0.0) -> void:
	if b - a < 0.001: return
	var p := CardPanel.plate(Vector2((b - a) * LONG, high), c, high * 0.5, order)
	p.position = Vector3(((a + b) * 0.5 - 0.5) * LONG, up, (order - 30) * 0.001)
	_line.add_child(p)

# --- Captions ------------------------------------------------------------------------------

const SAFETY := ["Stop!", "Hold the wheel", "Hands on the wheel", "Stalled", "Left controller off", "Right controller off", "Left controller back", "Pull right stick", "Press PS"]
## Car messages the driver has to act on: these stay with Guidance off. The others (Handbrake off, Good, Change up) are help.
const ACT := ["Stop first", "Clutch down first", "Lift your hand", "Slide the lever", "Click the right stick", "Handbrake is on", "Handbrake off: press", "Pick a gear first", "Lever to 1st", "Too fast for", "Loading the road"]
const SHORT := {                   ## what is said in full is shown in a few words
	"Drive on when you are ready, please.": ["Drive on when ready", "ahead"], "Move off when you are ready, please.": ["Move off when ready", "ahead"], "Drive on when you are ready.": ["Drive on when ready", "ahead"],
	"Thank you. Drive on when you are ready.": ["Drive on when ready", "ahead"],
	"Follow the road ahead unless signs say otherwise.": ["Follow the road ahead", "ahead"], "I will tell you about turns in plenty of time.": ["I will tell you the turns", "voice"],
	"Pull up on the left at a safe place, please.": ["Safe place: pull up left", "pull-left"], "Pull up anywhere here, please.": ["Pull up here, safely", "pull-left"],
	"That is the end of the test. Thank you.": ["End of the test", "flag"], "Now drive independently. Follow the sat-nav until I say.": ["Follow the sat-nav", "road"],
	"Don't rely on the speeds it shows.": ["Sat-nav speeds can be wrong", "warn"], "Thank you. That's the end of the independent driving.": ["Independent driving done", "tick"],
	"I will direct you from now on.": ["Listen for my directions", "voice"], "Soon I will ask for an emergency stop.": ["Emergency stop soon", "warn"],
	"When I say 'Stop', stop quickly and safely.": ["At 'Stop': stop quickly", "warn"], "I will check it is safe first.": ["I check it is safe first", "look"],
	"Thank you. I will not ask for that again.": ["Emergency stop done", "tick"], "Stop!": ["STOP!", "stop"],
	"Pull up on the right when it is safe, please.": ["When safe: pull up right", "pull-right"], "Pull up on the left, well before the next parked car.": ["Pull up before parked car", "pull-left"],
	"Turn into the car park, then reverse into a bay.": ["Car park: reverse into bay", "reverse-bay"], "Drive forward into any bay. Finish inside the lines.": ["Drive forward into a bay", "forward-bay"],
	"Now reverse about two car lengths.": ["Reverse 2 car lengths", "back"], "Keep reasonably close to the kerb.": ["Stay close to the kerb", "road"],
	"Drive alongside the car ahead, then reverse in.": ["Reverse in behind that car", "parallel"], "Finish within two car lengths, close to the kerb.": ["Within 2 car lengths", "parallel"],
	"That's far enough. Stop there, please.": ["Far enough. Stop there", "stop"], "Now reverse out, to the left or right.": ["Reverse out, left or right", "back"],
	"I have lined you up for the next part.": ["Ready for the next part", "tick"], "Look all round before you reverse.": ["Look all round first", "look"],
	"Hold the wheel with L1 and R1. Pull R2 to go.": ["Hold L1 + R1. R2 to go", "hand"], "Pull the right trigger gently. Get to 15.": ["Right trigger: get to 15", "ahead"],
	"Good. Stay in the left lane round the bend.": ["Stay in the left lane", "bend"], "Slow a little before the left bend.": ["Slow before the bend", "slow"],
	"Now press Circle for reverse. Creep back.": ["Circle, then creep back", "back"], "It rolls by itself. Squeeze more to speed up.": ["Squeeze more to speed up", "ahead"],
	"Look ahead, then press Triangle.": ["Look ahead. Triangle", "look"], "Stalled. Handbrake, clutch down, start": ["Stalled: clutch down, start", "warn"], "Good. Handbrake is on, lever in neutral": ["Handbrake on, in neutral", "tick"],
	"Never mind. Carry on along the road.": ["Carry on along the road", "ahead"], "Don't worry. Carry on.": ["Carry on", "ahead"], "First, a safety question.": ["A safety question", "how"]}


## The words and the picture for something that is spoken: [words, picture]. Unknown words stay as they are.
static func brief(s: String) -> Array:
	if SHORT.has(s): return SHORT[s]
	var low := s.to_lower()
	var way := "left" if " left" in low else "right" if " right" in low else "ahead"
	var nth := RegEx.create_from_string("(1st|2nd|3rd|4th|5th|6th|first|second|third|fourth|fifth|sixth) exit").search(low)
	if "roundabout" in low and nth:
		var n: String = {"first": "1st", "second": "2nd", "third": "3rd", "fourth": "4th", "fifth": "5th", "sixth": "6th"}.get(nth.get_string(1), nth.get_string(1))
		return ["Roundabout: %s exit" % n, "ring-" + way if way != "ahead" or "ahead" in low else "ring"]
	var plain := RegEx.create_from_string("^(in 200 yards, |at the traffic lights, |at the end of the road, )?(turn|take the next road on the) (left|right)(, please)?\\.?$").search(low)
	if plain:
		var where: String = {"in 200 yards, ": "200 yards: turn ", "at the traffic lights, ": "At the lights: turn ", "at the end of the road, ": "End of road: turn "}.get(plain.get_string(1), "Next road on the " if "next road" in low else "Turn ")
		return [where + plain.get_string(3), "turn-" + plain.get_string(3)]
	if low.begins_with("when it's safe, show me how you'd "): return ["Show me: " + s.substr(34).trim_suffix("."), "wheel"]
	if low.begins_with("once more, please. show me how you'd "): return ["Show me: " + s.substr(37).trim_suffix("."), "wheel"]
	if low.begins_with("turn "): return [s.trim_suffix("."), "turn-" + way if way != "ahead" else ""]
	return [s.trim_suffix(".") if s.count(".") == 1 else s, ""]


static func urgent(s: String) -> bool: return SAFETY.any(func(q): return s.begins_with(q))


## Everything that is said comes through here. `line` = "turn" for the examiner and the lessons, "say" for the car.
func caption(s: String, line: String, secs: float) -> void:
	var safe := urgent(s)
	if line == "say" and not safe and not main.help_on() and not ACT.any(func(q): return s.begins_with(q)): return
	var b := brief(s)
	if safe or s == "Loading the road...":
		show_cue("safety" if safe else "say", b[0], b[1] if b[1] != "" else "hand" if "wheel" in s else "warn" if safe else "road", secs)
	else: show_cue(line, b[0], b[1], secs)