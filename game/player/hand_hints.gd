class_name HandHints
extends Node3D
## Small labels by each hand saying what its buttons do. Each goes for good once it has been used.

const WORDS := {"hold0": "L1  Hold", "hold1": "R1  Hold", "thumb": "Stick up  Go\nStick back  Brake", "lever": "L1  Gear stick", "handbrake": "Circle  Handbrake", "pick0": "L2  Choose", "pick1": "R2  Choose"}


## What each hand is told. With hands that rest there is nothing to say about the wheel.
static func wanted(rest: bool, manual: bool) -> Array:
	var left: Array = [] if rest else ["lever"] if manual else ["hold0"]
	return [left, ([] if rest else ["hold1"]) + ["thumb"] + (["handbrake"] if manual else [])]


const DOOR := 0.655              ## the driver's door trim, nearest point, in either car

var used := {}
var drive: Array = wanted(true, false)        ## which of them, for the left and right hand
var always: Array = ["", ""]    ## shown instead of them until it is cleared
var only: Array = []            ## a lesson's own words for the left and right hand; [] = the usual ones
var now := false                 ## the button has to be pressed now: amber
var _far: Array[bool] = [false, false]
var _arrows: Array[MeshInstance3D] = []
var _tags: Array[Node3D] = []
var _words: Array[Label3D] = []


func _init() -> void:
	name = "HandHints"
	for i in 2:
		var tag := Node3D.new()
		tag.visible = false
		add_child(tag)
		tag.add_child(CardPanel.plate(Vector2(0.092, 0.046), Color(0.03, 0.045, 0.06, 0.92), 0.010, 12))
		var l := CardPanel.text("", 0.0155)
		l.position.z = 0.002
		l.render_priority = 13
		tag.add_child(l)
		var a := MeshInstance3D.new()
		var m := PrismMesh.new(); m.size = Vector3(0.026, 0.018, 0.002)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.no_depth_test = true; mat.render_priority = 13
		a.mesh = m; a.material_override = mat; a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tag.add_child(a)
		_arrows.append(a)
		_tags.append(tag)
		_words.append(l)


func use(what: String) -> void: used[what] = true


## A bigger plate for more words than the usual two short lines.
func _fit(i: int, s: String) -> void:
	var lines := s.split("\n")
	var long := 0
	for l in lines: long = maxi(long, l.length())
	var size := Vector2(maxf(0.092, long * 0.0082 + 0.012), maxf(0.046, lines.size() * 0.0195 + 0.007))
	var plate: MeshInstance3D = _tags[i].get_child(0)
	(plate.mesh as QuadMesh).size = size
	(plate.material_override as ShaderMaterial).set_shader_parameter("size", size)


func text(i: int) -> String: return _words[i].text if _tags[i].visible else ""


func update(rig: VRRig, in_menu: bool) -> void:
	if not in_menu:
		if rig.input.vr_brake > 0.2: use("braked")
		if rig.input.vr_go > 0.2: use("went")
		if used.has("braked") and used.has("went"): use("thumb")
	for i in 2:
		var s := ""
		for id in ([("pick%d" % i)] if in_menu else drive[i]):
			if not used.has(id): s += ("\n" if s != "" else "") + WORDS[id]
		if not in_menu and always[i] != "": s = always[i]
		if not in_menu and only.size() == 2: s = only[i]
		var on := s != "" and rig.tracked(i)
		_tags[i].visible = on
		if not on: continue
		if _words[i].text != s:
			_words[i].text = s
			_fit(i, s)
		var lesson := not in_menu and only.size() == 2
		_arrows[i].visible = lesson
		if lesson: _by_eye(rig, i); continue
		var wide: float = ((_tags[i].get_child(0) as MeshInstance3D).mesh as QuadMesh).size.x - 0.092
		var p := rig.gloves[i].position + Vector3((0.085 + 0.5 * wide) * (-1.0 if i == 0 else 1.0), 0.045 - (0.05 if wide > 0.02 else 0.0), 0.02)     # outside the hand, off the road
		# Never into the door: closer in, under the hand and on this side of the wheel.
		var most := DOOR - (0.092 + wide) * 0.5
		if p.x > most: p = Vector3(most, minf(p.y, rig.gloves[i].position.y - 0.085), p.z + 0.095)
		_tags[i].transform = Transform3D(Basis.looking_at(p - VRRig.EYE - rig.low, Vector3.UP), p)


const BESIDE: Array[Vector3] = [Vector3(0.155, 0.985, -0.42), Vector3(0.60, 0.965, -0.42)]      ## each side of the wheel, on the dash

## A lesson's label has to be seen: over the hand, or beside the wheel while the hand is out of view. The arrow points at the hand.
func _by_eye(rig: VRRig, i: int) -> void:
	var tag := _tags[i]
	var glove: Vector3 = rig.gloves[i].position
	var eye: Vector3 = rig.camera.transform.origin if rig.camera else VRRig.EYE + rig.low
	var ahead: Vector3 = -rig.camera.transform.basis.z if rig.camera else Vector3.FORWARD
	_far[i] = ahead.angle_to(glove - eye) > deg_to_rad(33.0 if _far[i] else 38.0)
	var size: Vector2 = ((tag.get_child(0) as MeshInstance3D).mesh as QuadMesh).size * 1.3
	var p: Vector3 = BESIDE[i] if _far[i] else glove + Vector3(0.0, 0.080 + size.y * 0.5, 0.0)
	p.x = minf(p.x, DOOR - size.x * 0.5)
	# Looking behind, the dash is out of view as well: low in front of the eyes, wherever they look.
	var behind := _far[i] and absf(rad_to_deg(Vector2(ahead.x, ahead.z).angle_to(Vector2(0, -1)))) > 60.0
	if behind: p = eye + Vector3(ahead.x, 0, ahead.z).normalized() * 0.50 + Vector3(0, -0.13, 0)
	_arrows[i].visible = not behind
	tag.transform = Transform3D(Basis.looking_at(p - eye, Vector3.UP).scaled_local(Vector3.ONE * 1.3), p)
	var to: Vector3 = tag.transform.affine_inverse() * glove
	var way := Vector2(to.x, to.y).normalized()
	var edge := 1.0 / maxf(absf(way.x) / (size.x / 2.6), absf(way.y) / (size.y / 2.6))
	_arrows[i].transform = Transform3D(Basis(Vector3.BACK, way.angle() - PI / 2), Vector3(way.x, way.y, 0) * (edge + 0.012) + Vector3(0, 0, 0.002))
	(_arrows[i].material_override as StandardMaterial3D).albedo_color = TouchAreas.NOW if now else TouchAreas.HOLD
	_words[i].modulate = TouchAreas.NOW if now else CardPanel.INK
