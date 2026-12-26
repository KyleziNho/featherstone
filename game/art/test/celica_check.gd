extends SceneTree
## Checks the manual coupe's cockpit: --headless -s res://art/test/celica_check.gd
var bad := 0
func ok(b: bool, t: String) -> void:
	if not b: bad += 1; print("FAIL ", t)
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var c := Art.cockpit("celica") as ArtCockpit; root.add_child(c); await process_frame; var m := c.model
	for n in ["SteeringWheel", "SpeedNeedle", "RevNeedle", "Screen", "IndicatorStalk", "WiperStalk", "MirrorCentre", "MirrorLeft", "MirrorRight", "GearLever", "GearLever/GearKnob", "Gaiter", "Handbrake", "Handbrake/GripHandbrake", "PedalClutch", "PedalBrake", "PedalAccelerator", "Eye"]: ok(m.has_node(n), "node " + n)
	var lever: Node3D = m.get_node("GearLever"); var knob: Node3D = m.get_node("GearLever/GearKnob"); ok(lever.position.is_equal_approx(Vector3(0, .40, -.20)), "lever pivot %s" % lever.position)
	ok(ArtCockpit.GATE["R"] == Vector2(.042, .050), "five gears by default"); ok(m.has_node("Hood") and not m.has_node("ShellOwn"), "real bonnet"); var car := Art.vehicle("celica") as ArtVehicle; ok(car.length == 4.42 and ArtVehicle.mesh("celica", 0) != ArtVehicle.mesh("saloon", 0), "outside car"); car.free()
	for gate in ["6", "5r"]:
		c.set_gate(gate)
		for g: String in ArtCockpit.GATE: c.set_lever(ArtCockpit.GATE[g].x, ArtCockpit.GATE[g].y); var d := knob.global_position - lever.global_position; ok(absf(d.x - ArtCockpit.GATE[g].x) < .001 and absf(d.z - ArtCockpit.GATE[g].y) < .001 and absf(d.length() - .24) < .001, "gear %s knob at %s" % [g, d])
	lever.basis = Basis(Vector3.RIGHT, .2); await process_frame; await process_frame; ok(m.get_node("Gaiter").basis.y.z > .2, "gaiter follows a lever turned from outside")
	for p in ["PedalClutch", "PedalBrake", "PedalAccelerator"]: c.set_pedals(1, 1, 1); ok((m.get_node(p) as Node3D).rotation.x > .2, p + " moves")
	c.set_handbrake(1.0); ok((m.get_node("Handbrake/GripHandbrake") as Node3D).global_position.y > (m.get_node("Handbrake") as Node3D).global_position.y + .1, "handbrake lifts")
	c.set_revs(0); var a: Vector3 = m.get_node("RevNeedle").basis.y; c.set_revs(4000); ok(a.angle_to(m.get_node("RevNeedle").basis.y) > 1.5, "revs move"); c.set_gear("R"); c.set_speed(30); c.set_steer(.5); c.set_indicator(-1)
	var cam := Camera3D.new(); root.add_child(cam)
	for n in ArtCockpit.MIRROR: c.mirror_aim(n, cam, c.eye().origin); var f := -cam.global_basis.z; ok(f.z > .8, "mirror %s looks back %s" % [n, f])
	for n in ["MirrorSwitch/TouchLeft", "MirrorSwitch/TouchOff", "MirrorSwitch/TouchRight", "MirrorPad/TouchUp", "MirrorPad/TouchDown", "MirrorPad/TouchLeft", "MirrorPad/TouchRight", "TiltLever/Grip", "MirrorLampLeft", "MirrorLampRight", "MirrorSwitchKnob", "MirrorPadKey", "MirrorCentre/MirrorCentreHousing", "MirrorCabin", "Flank", "Column"]: ok(m.has_node(n), "node " + n)
	for n in ["MirrorSwitch/TouchOff", "MirrorPad/TouchUp"]: ok(((m.get_node(n) as Node3D).global_basis.z).dot((c.eye().origin - (m.get_node(n) as Node3D).global_position).normalized()) > .7, n + " faces the driver")
	for n: String in ArtCockpit.MIRROR:
		var g := c.mirror_glass(n); var was := g.transform; c.set_mirror(n, 8, 6); var f := g.basis.z; ok(f.x > was.basis.z.x + .08 and f.y > was.basis.z.y + .06, n + " turns right and up"); ok(c.get_mirror(n) == Vector2(8, 6), n + " remembers"); c.set_mirror(n, 99, -99); ok(c.get_mirror(n) == ArtCockpit.MIRROR_RANGE[n] * Vector2(1, -1), n + " stops at its end"); c.set_mirror(n, 0, 0); ok(g.transform.is_equal_approx(was), n + " returns")
	var wheel := m.get_node("SteeringWheel") as Node3D; var w0 := wheel.transform; c.set_steer(0); w0 = wheel.transform; c.set_column(.02, .03, 0); ok(wheel.position.y > w0.origin.y + .02 and wheel.position.z > w0.origin.z + .02, "column moves"); c.set_column(0, 0, 4); ok(wheel.basis.z.y > w0.basis.z.y + .05, "column tilts"); c.set_column(0, 0, 0); ok(wheel.transform.is_equal_approx(w0), "column returns")
	ok(c._mats.has("paint_side") and c._mats["paint_side"].albedo_color == c._mats["paint"].albedo_color, "car side has the car's colour")
	c.set_mirror_switch(1); c.set_mirror_pad(Vector2(0, 1)); c.set_tilt_lever(1); ok(c.mirror_view().window.has_area(), "window size")
	var o := Art.cockpit() as ArtCockpit; o.set_mirror("Left", 5, 5); o.set_column(.03, 0, 0); o.set_mirror_switch(1); root.add_child(o); ok(o.model.has_node("Selector") and not o.manual and is_equal_approx(o.eye().origin.y, 1.2), "automatic untouched"); o.set_gear("D")
	print("celica check: ", "all good" if bad == 0 else "%d failed" % bad); quit(bad)
