extends "res://coach/tests/route_run.gd"
## Watch the robot learner drive in a window, at normal speed, with the examiner's marks on screen.
## godot --path game res://tests/watch.tscn -- --title="Three Tuns" --from=3700 [--driver] [--do=nolook|nosignal] [--scene=rio-10]
## --driver sits in the car, with working mirrors. The robot's quick head turns are not shown: they would make you dizzy.
var hud: Label
var marks: Label
var body: Node3D
var view: Camera3D
var dash: ArtCockpit
var _turn := 0.0
var _said := ""
var _seen_lines := 0
var _roll := 0.0


func _ready() -> void:
	await super()
	get_window().title = "Robot test: " + a.get("title", "drive")
	view = Camera3D.new()
	view.far = 1500.0
	view.near = 0.05
	if a.has("driver"):
		me.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # or the mirrors lag behind the car and show its own side
		dash = Art.cockpit()
		me.add_child(dash)
		dash.set_gear("D")
		view.fov = 68.0
		view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		me.add_child(view)
		view.transform = dash.eye()
		view.make_current()
		var glass := Mirrors.new()
		me.add_child(glass)
		glass.setup(view, dash)
	else:
		body = Art.vehicle("hatchback", Color(0.75, 0.08, 0.08))
		me.add_child(body)
		view.fov = 62.0
		add_child(view)
		view.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = _label(layer, Vector2(24, 16), Color.WHITE)
	marks = _label(layer, Vector2(24, 0), Color(1.0, 0.82, 0.3))


func _label(on: Node, at: Vector2, c: Color) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 10)
	on.add_child(l)
	return l


func _process(dt: float) -> void:
	if view == null or coach == null: return
	if dash: _drive_view(dt)
	else: _chase_view(dt)
	_words()


func _drive_view(dt: float) -> void:
	var bend := angle_difference(line.dir(s), line.dir(minf(s + 4.0, line.L))) / 4.0
	_turn = lerpf(_turn, clampf(bend * 4.5, -1.0, 1.0), 1.0 - exp(-dt * 5.0))
	dash.set_steer(_turn)
	dash.set_speed(v * 2.237)
	dash.set_indicator(me.indicator)


func _chase_view(dt: float) -> void:
	var t := me.global_transform
	var want := t.origin + t.basis.z * 8.5 + Vector3.UP * 3.6
	view.global_position = want if view.global_position.distance_to(want) > 40.0 else view.global_position.lerp(want, 1.0 - exp(-dt * 6.0))
	view.look_at(t.origin + Vector3.UP * 1.2 - t.basis.z * 5.0)
	_roll = v * dt
	body.roll(_roll, 0.0)
	body.set_brake(me.brake > 0.0)
	body.set_indicator(me.indicator)


func _words() -> void:
	if lines.size() > _seen_lines:
		_seen_lines = lines.size()
		_said = str(lines[-1]).split(" ", true, 1)[1]
	hud.text = "%s    %d mph    %d m along    crashes %d\nExaminer: %s" % [a.get("title", "Drive"), roundi(v * 2.237), int(s), stat.hits.size(), _said]
	var c: Dictionary = coach.ledger.counters()
	var out := "Driving %d/15   Serious %d   Dangerous %d" % [c.get("driving", 0), c.get("serious", 0), c.get("dangerous", 0)]
	for f in coach.ledger.faults.slice(-3): out += "\n" + str(f.get("show", f.get("kind", "")))
	marks.text = out
	marks.position.y = get_viewport().get_visible_rect().size.y - marks.size.y - 16.0
