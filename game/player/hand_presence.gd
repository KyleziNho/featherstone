class_name HandPresence
extends Node3D
## Both hands, always in sight. A controller that is lost leaves a faded hand where it was last
## seen, and after a while a short prompt says which one to wake. Lives in the car's space.

signal fell_asleep(prompt: String)    ## once each time a controller has been gone for a while
signal woke(hand: int)

const FADE_AFTER := 0.25         ## seconds without tracking before the hand fades
const ASLEEP_AFTER := 5.0        ## before the prompt; Sense controllers often drop out for a few seconds
const NEVER_SEEN := 2.5          ## the same for one that has not been seen at all
const BACK_FOR := 0.4            ## steady tracking that counts as awake again
const DRIVE_PROMPT := 8.0        ## seconds the prompt stays while driving; in a menu it stays put
const BLEND := 0.09              ## seconds to slide on to or off a control
const REST := [Vector3(0.13, 0.86, -0.26), Vector3(0.61, 0.86, -0.26)]    ## either side of the wheel
const NAMES := ["left", "right"]

var models: Array[HandModel] = []
var ever: Array[bool] = [false, false]
var asleep: Array[bool] = [false, false]
var lost_for: Array[float] = [0.0, 0.0]       ## seconds since the last good position
var pointing: Array[bool] = [false, false]    ## near something to press: first finger out
var prompt := ""

var _gone: Array[float] = [0.0, 0.0]
var _back: Array[float] = [0.0, 0.0]
var _last: Array[Transform3D] = []
var _from: Array[Transform3D] = []
var _shown: Array[Transform3D] = []
var _on: Array[String] = ["", ""]
var _k: Array[float] = [1.0, 1.0]
var _curl: Array[float] = [0.0, 0.0]
var _sign: Node3D
var _words: Label3D
var _sign_t := 0.0
var _low := Vector3.ZERO         ## a lower seat than the automatic's


func _init() -> void:
	name = "Hands"
	for i in 2:
		var m := HandModel.new(i)
		add_child(m)
		models.append(m)
		# Resting: thumb up, fingers forward, easy to recognise.
		var t := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), REST[i])
		_last.append(t); _from.append(t); _shown.append(t)
		m.transform = t
		m.faded = true
	_sign = Node3D.new()
	_sign.position = Vector3(0.37, 0.885, -0.24)      # on the wheel's hub: never over the road or the dials
	_sign.basis = Basis.looking_at(_sign.position - VRRig.EYE, Vector3.UP)
	_sign.visible = false
	add_child(_sign)
	_sign.add_child(CardPanel.plate(Vector2(0.33, 0.044), Color(0.03, 0.045, 0.06, 0.92), 0.014, 10))
	_words = CardPanel.text("", 0.019)
	_words.position.z = 0.003
	_words.render_priority = 11
	_sign.add_child(_words)


## Resting places for a car whose seat is `low` from the automatic's.
func fit(low: Vector3) -> void:
	var d := low - _low
	_low = low
	_sign.position += d
	for i in 2:
		_last[i].origin += d; _from[i].origin += d; _shown[i].origin += d
		models[i].position += d


## Follow the controllers' tracking. `count` is false while the headset is not showing the game.
func watch(seen: Array[bool], dt: float, count: bool, in_menu: bool) -> void:
	var changed := false
	for i in 2:
		if seen[i]:
			ever[i] = true
			lost_for[i] = 0.0
			_back[i] += dt
			if _back[i] >= BACK_FOR:
				_gone[i] = 0.0
				if asleep[i]:
					asleep[i] = false
					changed = true
					woke.emit(i)
			continue
		lost_for[i] += dt
		_back[i] = 0.0
		if not count: continue
		_gone[i] += dt
		if not asleep[i] and _gone[i] > (ASLEEP_AFTER if ever[i] else NEVER_SEEN):
			asleep[i] = true
			if not in_sight(_last[i].origin - _low): _go_home(i)
			changed = true
	if changed:
		var was := prompt
		prompt = prompt_for(asleep)
		_words.text = prompt
		_sign_t = 0.0
		if prompt != "" and (was == "" or asleep[0] and asleep[1]): fell_asleep.emit(prompt)
	_sign_t = 0.0 if in_menu else _sign_t + dt
	_sign.visible = prompt != "" and _sign_t < DRIVE_PROMPT


## Near enough in front of the driver to be found.
static func in_sight(p: Vector3) -> bool:
	return p.z < -0.02 and p.y > 0.6 and p.y < 1.25 and absf(p.x - VRRig.EYE.x) < 0.5 and p.z > -0.65


## A controller left on the sofa: its hand waits by the wheel instead.
func _go_home(i: int) -> void:
	_last[i] = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), REST[i] + _low)
	_from[i] = _shown[i]
	_k[i] = 0.0


## The glove is where it belongs, not still sliding on to or off a control.
func settled(i: int) -> bool: return _k[i] >= 1.0


static func prompt_for(gone: Array[bool]) -> String:
	if gone[0] and gone[1]: return "Press PS on both controllers"
	for i in 2: if gone[i]: return "Press PS on the %s controller" % NAMES[i]
	return ""


## Put a hand where it belongs. `on` names the control it holds, or "" to follow the controller.
func place(i: int, at: Transform3D, on: String, seen: bool, squeeze: float, first: float, dt: float) -> void:
	if on == "":
		if seen: _last[i] = at.orthonormalized()
		at = _last[i]
	if on != _on[i]:
		_on[i] = on
		_from[i] = _shown[i]
		_k[i] = 0.0
	_k[i] = minf(_k[i] + dt / BLEND, 1.0)
	_shown[i] = at if _k[i] >= 1.0 else _from[i].interpolate_with(at, _k[i])
	var m := models[i]
	m.transform = _shown[i]
	m.faded = not seen and (lost_for[i] > FADE_AFTER or not ever[i])
	m.pose = HandModel.Pose.WHEEL if on == "wheel" else HandModel.Pose.LEVER if on == "selector" else HandModel.Pose.RELAXED
	var point := pointing[i] and on == ""
	if "pointing" in m: m.pointing = point
	_curl[i] = lerpf(_curl[i], 0.92 if on != "" else maxf(squeeze, 0.8 if point else 0.0), 1.0 - exp(-dt * 30.0))
	m.curl(_curl[i], first)
