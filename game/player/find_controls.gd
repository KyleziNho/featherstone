class_name FindControls
extends Node
## "Show me" practice, parked: one control at a time in the examiner's own words. First round: after a few
## seconds the right one glows. Then a quick round in any order with no glow, unless you are really stuck.
## No marks and no way to fail. Same interface as the other coaches.

signal say(text: String)
signal finished(result: Dictionary)

## Word for word from gov.uk, "Car 'show me, tell me' vehicle safety questions", read 26 December 2026.
const ASK := {
	"horn": "When it's safe to do so, can you show me how you'd operate the horn?",
	"wash_front": "When it's safe to do so, can you show me how you wash and clean the front windscreen?",
	"wash_rear": "When it's safe to do so, can you show me how you wash and clean the rear windscreen?",
	"lights": "When it's safe to do so, can you show me how you'd switch on your dipped headlights?",
	"demist_front": "When it's safe to do so, can you show me how you'd demist the front windscreen?",
	"demist_rear": "When it's safe to do so, can you show me how you'd set the rear demister?",
	"window": "When it's safe to do so, can you show me how you'd open and close the side window?"}
const HOW := {"horn": "Push the middle of the wheel", "wash_front": "Right stalk: pull towards you", "wash_rear": "Right stalk: push it away", "lights": "Touch the dial by the door",
	"demist_front": "Button under the heater dials", "demist_rear": "Button under the heater dials", "window": "Press the switch on your door"}
const HELP := 4.0                 ## seconds before it glows in the first round
const STUCK := 14.0               ## and in the quick round
const QUICK := 4                  ## how many in the quick round
const GAP := 1.3
const AT := Vector3(0.36, 1.075, -0.95)
const GREEN := Color(0.50, 0.95, 0.65)
const AMBER := Color(1.0, 0.76, 0.25)

var game: Node                    ## main.gd
var car: PlayerCar
var list: Array = []
var at := -1
var quick := false
var done := false
var opened := false               ## the window is half way: open, not closed yet
var t := 0.0
var _gap := 0.0
var _wrong := 0.0
var _by := "keys"
var _board: Node3D
var _back: MeshInstance3D
var _ask: Label3D
var _how: Label3D
var _count: Label3D
var _pictures := {}
var _rng := RandomNumberGenerator.new()


func start(_level: Dictionary, p_car: PlayerCar, _world: Node) -> void:
	car = p_car
	done = false
	quick = false
	_rng.randomize()
	_by = "pad" if not Input.get_connected_joypads().is_empty() else "keys"
	if _board == null: _build()
	list = CarControls.SHOW.duplicate()
	at = -1
	_gap = 0.4
	_words("", "")
	if game.rig.controls: game.rig.controls.hint_only = true


func now() -> String: return list[at] if at >= 0 and at < list.size() and _gap <= 0.0 else ""


## Is it being shown where the control is?
func helping() -> bool: return now() != "" and (opened or t > (STUCK if quick else HELP))


func repeat_last() -> void: if now() != "": game.voice.speak(ASK[now()])


func _exit_tree() -> void:
	_hint("")
	if is_instance_valid(game) and is_instance_valid(game.rig) and game.rig.controls: game.rig.controls.hint_only = false
	if is_instance_valid(_board): _board.queue_free()


func _hint(id: String) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.cockpit): return
	game.cockpit.controls.hint = id
	if game.rig.controls: game.rig.controls.hint = "wiper" if id.begins_with("wash") else ""


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed: _by = "keys"
	elif e is InputEventJoypadButton: _by = "pad"


func _process(dt: float) -> void:
	if car == null or done: return
	var going: bool = game.state == game.State.DRIVE
	_board.visible = going
	if not going:
		_hint("")
		return
	car.enabled = false            # brake on, in any gear
	if _gap > 0.0:
		_gap -= dt
		if _gap <= 0.0: _next()
		return
	t += dt
	_wrong -= dt
	if helping():
		_hint(now())
		if _wrong <= 0.0: _words(ASK[now()], _how_words(), now())
	else:
		_hint("")
		if _wrong <= 0.0: _words(ASK[now()], "")


func _how_words() -> String:
	if game.rig.controls and not game.rig.no_controllers():
		return "Press again. In real cars, lift" if opened else game.cockpit.controls.place.get("how", {}).get(now(), HOW[now()])
	if _by == "pad": return "Now close it" if opened else ControlKeys.PAD_WORDS[now()]
	return "Now close it" if opened else "Press " + ControlKeys.KEYS[now()]


func _next() -> void:
	at += 1
	t = 0.0
	opened = false
	if at >= list.size():
		if quick:
			_end()
			return
		quick = true
		_shuffle()
		at = -1
		_gap = 2.2
		_words("", "Quick round. No glow", "", AMBER)
		return
	var id: String = list[at]
	if game.cockpit.controls.is_on(id): game.cockpit.controls.on[id] = false        # off, so it can be switched on
	if id.begins_with("demist"): game.cockpit.controls.glass.fog(0 if id == "demist_front" else 1, 0.7)
	_words(ASK[id], "")
	game.voice.speak(ASK[id])


func _shuffle() -> void:
	var was: String = list[-1]
	var all := CarControls.SHOW.duplicate()
	list = []
	while list.size() < QUICK:
		var id: String = all[_rng.randi_range(0, all.size() - 1)]
		if list.is_empty() and id == was: continue
		all.erase(id)
		list.append(id)


func control_used(id: String) -> void:
	if done or now() == "" or id == "skip": return
	if id != now():
		_not_that()
		return
	game.audio.play("good", 0.6)
	game.rig.pulse_both(180.0, 0.5, 0.06)
	_hint("")
	_gap = GAP
	_words("", "Good", id, GREEN)


## It worked, but the question is not answered yet: the window is open, or something was switched off.
func half_done(id: String) -> void:
	if done or now() == "": return
	if id != now(): _not_that()
	elif id == "window":
		opened = game.cockpit.controls._opened
		t = 0.0


func _not_that() -> void:
	game.audio.play("drop")
	_wrong = 1.3
	_words(ASK[now()], "Not that one", "", AMBER)


func _end() -> void:
	done = true
	_hint("")
	_board.visible = false
	finished.emit({"good": "You found them all", "fix": "Your car may differ. Check with your instructor.", "cards": [
		{"id": "tell:next", "title": "Tell me", "sub": "Questions before you start"},
		{"id": "retry", "title": "Again"},
		{"id": "menu", "title": "Menu"}]})


# --- The board over the bonnet --------------------------------------------------------

func _build() -> void:
	_board = Node3D.new()
	car.body.add_child(_board)
	_board.position = AT
	_board.basis = Basis.looking_at(AT - VRRig.EYE, Vector3.UP)
	_back = CardPanel.plate(Vector2(0.80, 0.19), Color(0.03, 0.045, 0.06, 0.90), 0.022, 2)
	_board.add_child(_back)
	_ask = CardPanel.text("", 0.030, CardPanel.INK, 0.72)
	_ask.position = Vector3(0, 0.040, 0.003)
	_how = CardPanel.text("", 0.034, GREEN)
	_how.position = Vector3(0.03, -0.052, 0.003)
	_count = CardPanel.text("", 0.026, CardPanel.DIM)
	_count.position = Vector3(0.345, -0.066, 0.003)
	for l in [_ask, _how, _count]: _board.add_child(l)


func _words(ask: String, how: String, picture := "", c := CardPanel.INK) -> void:
	_back.visible = ask != "" or how != ""
	if _ask.text != ask: _ask.text = ask
	if _how.text != how: _how.text = how
	_how.modulate = c
	_how.position.y = -0.052 if ask != "" else 0.0
	var n := "%d / %d" % [at + 1, list.size()] if ask != "" else ""
	if _count.text != n: _count.text = n
	for id in _pictures: _pictures[id].visible = id == picture
	if picture == "": return
	if not _pictures.has(picture):
		_pictures[picture] = Symbols.picture(Symbols.shapes(picture), 0.060)
		_board.add_child(_pictures[picture])
	_pictures[picture].position = Vector3(-0.29, _how.position.y, 0.004)