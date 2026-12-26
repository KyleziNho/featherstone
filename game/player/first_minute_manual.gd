class_name FirstMinuteManual
extends FirstMinute
## The controls lesson in the manual car: the same steps, but D is the stick into 1st, go starts with the handbrake,
## stop ends with it, and R is the stick into reverse. Only what the hands do: the clutch has its own lessons, so with
## the clutch on L2 the driving steps are left out here.

const STICK := {
	"hands": {"take": "Hold the gear stick", "D": "Push left, then forward", "off": "Press Circle: handbrake off", "on": "Press Circle: handbrake on"},
	"keys": {"D": "Press full stop: 1st gear", "R": "Press B for reverse", "off": "Press J: handbrake off", "on": "Press J: handbrake on"},
	"pad": {"D": "Right stick up-left: 1st", "R": "D-pad down for reverse", "off": "Press B: handbrake off", "on": "Press B: handbrake on"},
}

var gb: Node:
	get: return car.gearbox


func _held() -> bool: return not step in [D, GO, BRAKE, R]
func _changed_mind() -> bool: return false
func _slipped() -> bool: return false
func _parked_words() -> String: return "Good. Handbrake is on."


func _park() -> void:
	car.hold = true
	if car.speed_mph < 1.0: gb.handbrake = true


func _not_for_me() -> bool:
	return super() or (step in [D, GO, BRAKE, R] and gb.settings.help != "gears")


func _right() -> bool:
	match step:
		D: return gb.gear == 1
		GO: return gb.gear > 0 and not gb.handbrake and car.input.throttle > 0.05 and car.speed_mph > 3.0
		BRAKE: return gb.handbrake and car.speed_mph < 0.3
		R: return gb.gear == -1
	return super()


func _cue() -> Dictionary:
	var c := super()              # also notices a change from hands to keys or pad
	var by := device()
	var k: Dictionary = STICK[by]
	match step:
		D: return _stick("D", k, by)
		R:
			if car.speed_mph > 0.3: return {"id": "brake", "words": KEYS[by].stop}
			return _stick("R", k, by)
		GO:
			if gb.gear == 0: return _stick("D", k, by)
			if gb.handbrake: return _button(k.off, "off")
			if _off(1): return _missing(1)
			return {"id": "go", "words": KEYS[by].go, "side": 1, "button": "Stick"}
		BRAKE:
			if car.speed_mph < 0.3: return _button(k.on, "on")
	return c


func _button(say_: String, id: String) -> Dictionary: return {"id": id, "words": say_, "side": 1, "button": ""}


func _stick(to: String, k: Dictionary, by: String) -> Dictionary:
	if by != "hands": return {"id": "stick", "words": k[to]}
	if _off(0): return {"id": "spare", "words": "Press Cross: 1st gear" if to == "D" else "Click right stick until R", "side": 1, "button": ""}
	if gb.holds(0): return {"id": "push", "words": k[to] if to == "D" else gb.reverse_words()}
	return {"id": "take", "words": "Left hand on gear stick" if rig.controls.rest else k.take, "glow": "lever", "side": 0, "button": _grip(0, false), "point": "lever" if _cue_t > HELP else ""}


## Where the knob is, in the car's space.
func _knob() -> Vector3:
	return car.body.global_transform.affine_inverse() * (gb._stick.global_transform * Vector3(0, gb.Model.LEN, 0))


func _point(item: String, find_lever: bool) -> void:
	super("" if item == "lever" else item, find_lever)
	if rig.controls == null or rig.controls.hint != "lever": return
	var knob := _knob()
	var ahead: Vector3 = car.body.global_basis.inverse() * -rig.camera.global_basis.z
	if ahead.angle_to(knob - _eye()) > IN_VIEW: _put_arrow(FIND_LEVER + rig.low, knob - FIND_LEVER - rig.low)
	elif item == "lever": _put_arrow(knob + Vector3(0, 0.075, 0), Vector3.DOWN)


## The dash shows the gate instead of P R N D.
func _dash() -> void:
	game._lesson({"done": DOT[step], "of": DOTS, "gate": gb.gear, "slots": _slots(), "want": 1 if step in [D, GO] else -1 if step == R else 0,
		"skip": {"hands": "Skip", "keys": "Skip: Tab", "pad": "Skip: Menu"}[device()]})


func _slots() -> Dictionary:
	var d := {}
	for g in range(-1, gb.lever.top_gear + 1): if g != 0: d[g] = gb.lever.slot(g)
	return d


func _end(good: String, fix: String) -> void:
	super(good, ManualCar.HONEST.reverse if good.begins_with("You know") else fix)


func _cards() -> Array:
	return [{"id": "go:gears-move", "title": "Moving off", "sub": "Next. First lesson"},
		{"id": "counts", "title": "What counts", "sub": "What the game sees"},
		{"id": "retry", "title": "Again"},
		{"id": "menu", "title": "Menu"}]
