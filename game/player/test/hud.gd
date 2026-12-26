extends SceneTree
## The driving display and every other card and label: none cuts into the car, the hands or another card, in both
## cars, with the seat all the way each way and the longest words. And what the display shows when.
##   -s res://player/test/hud.gd -- --simvr --mute --nosave [--only=shows|automatic|celica|steps|route] [--pics=<folder>]
var main
var hud: Hud
var bad := 0
var pics := ""
var only := ""
var tris := PackedVector3Array()
var inside: AABB
const SEATS := {"usual": Vector3.ZERO, "nearest": Vector3(0, 0, -0.3), "furthest": Vector3(0, 0, 0.08), "lowest": Vector3(0, -0.2, 0), "highest": Vector3(0, 0.2, 0), "8 cm low": Vector3(0, -0.08, 0), "low and near": Vector3(0, -0.2, -0.3), "high and near": Vector3(0, 0.2, -0.3), "left": Vector3(-0.12, 0, 0), "right": Vector3(0.12, 0, 0)}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): pics = a.trim_prefix("--pics=")
	for a in OS.get_cmdline_user_args(): if a.begins_with("--only="): only = a.trim_prefix("--only=")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	go()


func ok(what: String, good: bool, more: Variant = "") -> void:
	if not good: bad += 1
	print("ok   " if good else "FAIL ", what, "" if good else "   " + str(more))


func wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()


func snap(n: String) -> void:
	if pics == "": return
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [pics, n])


## Every triangle of the car near the driver, in the car's own space. Glass counts for touching, not for seeing through.
func gather(glass := true) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inv: Transform3D = main.car.body.global_transform.affine_inverse()
	for m in main.cockpit.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree() or m.mesh == null or m.name == "CabinShadow" or m.layers == CardPanel.LAYER or (m.name == "Glass" and not glass): continue
		var t: Transform3D = inv * m.global_transform
		if not (t * m.get_aabb()).intersects(AABB(Vector3(-0.75, 0.55, -2.1), Vector3(1.8, 1.0, 2.3))): continue
		for s in m.mesh.get_surface_count():
			var a: Array = m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ix: Variant = a[Mesh.ARRAY_INDEX]
			if ix: for i in ix: out.append(t * v[i])
			else: for p in v: out.append(t * p)
	return out


## Does a flat box (transform, half sizes) touch any triangle? Clips each one to the box.
func hits(box: Transform3D, half: Vector3) -> Variant:
	var inv := box.affine_inverse()
	var round := AABB(box.origin, Vector3.ZERO)
	for x in [-1, 1]: for y in [-1, 1]: for z in [-1, 1]: round = round.expand(box * (half * Vector3(x, y, z)))
	var lo := round.position
	var hi := round.end
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		if maxf(a.x, maxf(b.x, c.x)) < lo.x or minf(a.x, minf(b.x, c.x)) > hi.x or maxf(a.y, maxf(b.y, c.y)) < lo.y or minf(a.y, minf(b.y, c.y)) > hi.y or maxf(a.z, maxf(b.z, c.z)) < lo.z or minf(a.z, minf(b.z, c.z)) > hi.z: continue
		var poly := [inv * a, inv * b, inv * c]
		for k in 3: for s in [-1.0, 1.0]:
			var next := []
			for j in poly.size():
				var p: Vector3 = poly[j]
				var q: Vector3 = poly[(j + 1) % poly.size()]
				var dp: float = half[k] - s * p[k]
				var dq: float = half[k] - s * q[k]
				if dp >= 0.0: next.append(p)
				if (dp >= 0.0) != (dq >= 0.0): next.append(p.lerp(q, dp / (dp - dq)))
			poly = next
		if not poly.is_empty(): return (a + b + c) / 3.0
	return null


## Is it hidden by the car from the driver's eyes?
func hidden(eye: Vector3, at: Vector3, seen: PackedVector3Array) -> bool:
	for i in range(0, seen.size(), 3):
		if Geometry3D.segment_intersects_triangle(eye, at, seen[i], seen[i + 1], seen[i + 2]) != null: return true
	return false


## The size in the car of a card: the first plate in it, or the label's own box.
func box_of(n: VisualInstance3D) -> Array:
	var t: Transform3D = main.car.body.global_transform.affine_inverse() * n.global_transform
	var b := n.get_aabb()
	var s := t.basis.get_scale()
	return [Transform3D(t.basis.orthonormalized(), t * b.get_center()), b.size * s * 0.5 + Vector3(0, 0, 0.003)]


func go() -> void:
	await wait(1.2)
	hud = main.hud
	if only in ["", "shows"]: await what_it_shows()
	for car in ["automatic", "celica"]: if only in ["", car]: await where_it_is(car)
	if only in ["", "steps"]: for car in ["automatic", "celica"]: await the_steps(car)
	if only in ["", "route"]: await in_a_test()
	print("BAD ", bad)
	quit(1 if bad else 0)


## The same signals as rewards.gd and its progress send.
class Fake extends Node:
	signal praised(words: String, icon: String, kind: String)
	signal praise_over
	signal faulted(words: String, severity: String, sure: bool)
	var progress := FakeProgress.new()
class FakeProgress extends Node:
	signal changed(d: Dictionary)
	var d := {}
	func data() -> Dictionary: return d


func fed() -> void:
	hud.clear()
	var r := Fake.new()
	hud._listen(r)
	r.praised.emit("Nice bend", "bend", "corner"); await wait(0.1)
	ok("fed: praise with its picture", hud.kind == "praise" and hud.words == "Nice bend" and hud.icon == "bend", [hud.kind, hud.words])
	r.praise_over.emit(); await wait(0.1); ok("fed: and it goes when told", hud.kind == "")
	r.faulted.emit("Went through a red light", "serious", true); await wait(0.1); ok("fed: a fault", hud.kind == "serious", hud.kind)
	hud.clear(); r.faulted.emit("Someone had to avoid you", "serious", false); await wait(0.1); ok("fed: not sure is never shown as serious", hud.kind == "fault" and hud.words.begins_with("Not sure"), hud.words)
	hud.clear(); await wait(1.2)
	r.progress.changed.emit({"at": 0.48, "words": "About 14 min left", "band": [0.4, 0.8], "marks": [["show", 0.2, "done"], ["manoeuvre", 0.6, "todo"], ["normal_stop", 0.3, "gone"]]}); await wait(0.1)
	# dim, sat-nav part, one part to come, done, and two for the marker
	ok("fed: the strip, bright to where they are, one part still to come", hud._line.visible and hud._line.get_child_count() == 6, hud._line.get_child_count())
	ok("  the marker is where they are", absf(hud._line.get_child(5).position.x - (0.48 - 0.5) * Hud.LONG) < 0.002)
	r.progress.changed.emit({"at": 0.51, "minutes": 13.0, "words": "About 13 min left", "band": [0.4, 0.8], "marks": []}); await wait(0.2)
	ok("fed: half way says how long is left", hud.words == "About 13 min left", hud.words)
	hud.clear(); r.progress.changed.emit({"at": 0.70, "minutes": 6.0, "words": "About 6 min left"}); await wait(1.3); ok("fed: not in between", hud.kind == "", hud.words)
	main.say("Turn left, please.", "turn")
	r.progress.changed.emit({"at": 0.76, "minutes": 5.0, "words": "About 5 min left"}); await wait(0.2); ok("fed: five minutes to go waits for the direction", hud.kind == "turn", hud.words)
	r.progress.changed.emit({"at": 0.78, "minutes": 4.0, "words": "About 4 min left"}); hud.drop("turn"); await wait(0.2); ok("  and then says what is true by then", hud.words == "About 4 min left", hud.words)
	hud.clear(); r.progress.changed.emit({}); await wait(0.1)
	r.progress.changed.emit({"at": 0.0, "minutes": 26.0, "words": "About 26 min left"}); await wait(0.2); ok("fed: and at the start", hud.words == "About 26 min left", hud.words)
	r.progress.changed.emit({}); await wait(0.1); ok("fed: nothing known, no strip", not hud._line.visible)
	for i in ["mirror", "eye", "bend", "slow", "ring", "meet", "rider", "hill", "gear", "star"]: if not CardIcon.has(i): ok("picture " + i, false)
	r.progress.free(); r.free(); hud.clear(); hud.auto = true


## What is spoken, with a make-believe voice that needs 0.07 s a letter.
func heard() -> void:
	var v := Voice.new()
	root.add_child(v)
	v._voice = "test"
	var log := []                # [text, heard to the end]
	var at := {"end": -1.0, "t": 0.0}
	v.talking = func() -> bool: return Time.get_ticks_msec() * 0.001 < at.end
	v.start = func(t: String):
		at.end = Time.get_ticks_msec() * 0.001 + 0.5 + t.length() * 0.01
		log.append([t, at.end])
	v.stop = func(): if Time.get_ticks_msec() * 0.001 < at.end: log[-1][1] = -1.0; at.end = -1.0
	var whole := func(t: String) -> bool: return log.any(func(q): return q[0] == t and q[1] > 0.0)
	v.speak("At the roundabout, turn right, please.", "direction"); await wait(0.2)
	v.speak("Stop first, then change gear."); await wait(1.0)
	ok("voice: a car message never cuts into a direction", whole.call("At the roundabout, turn right, please.") and log.size() == 1, log)
	log.clear()
	v.speak("Turn left, please.", "direction"); await wait(0.2)
	v.speak("Hold the wheel", "now"); await wait(2.4)
	ok("voice: safety at once, then the direction again in full", log.size() == 3 and log[1][0] == "Hold the wheel" and log[2][0] == "Turn left, please." and log[2][1] > 0.0, log)
	log.clear()
	v.speak("One, please.", "direction"); v.speak("Two, please.", "direction"); await wait(2.0)
	ok("voice: two directions, one after the other", log.size() == 2 and whole.call("One, please.") and whole.call("Two, please."), log)
	log.clear()
	v.speak("Step one"); await wait(0.1); v.speak("Step two"); await wait(0.9)
	ok("voice: in a lesson the newest step wins", whole.call("Step two") and not whole.call("Step one"), log)
	v.queue_free()


func calm_drive() -> void:
	main.panel.clear()
	main.rig.menu_open = false
	main.state = main.State.DRIVE
	hud.clear()


func what_it_shows() -> void:
	calm_drive()
	hud.show_cue("guide", "Mirror, then left", "mirror", 9.0)
	await wait(0.1); ok("a cue is shown", hud.kind == "guide" and hud.words == "Mirror, then left" and hud._plate.visible, [hud.kind, hud.words])
	hud.show_cue("praise", "Good mirror check", "mirror", 2.0)
	await wait(0.1); ok("praise waits for it", hud.kind == "guide")
	main.say("At the roundabout, turn right, please. It's the 3rd exit.", "turn")
	await wait(0.1); ok("a direction comes first, in a few words", hud.words == "Roundabout: 3rd exit" and hud.icon == "ring-right", [hud.words, hud.icon])
	ok("  and is spoken and kept in full", main.caption.text.begins_with("At the roundabout"))
	hud.fault("Signalled too late", "driving", true)
	await wait(0.1); ok("a fault before that", hud.kind == "fault" and hud.words == "Signalled too late", hud.words)
	main.say("Hold the wheel")
	await wait(0.1); ok("safety before everything", hud.kind == "safety" and hud.words == "Hold the wheel", hud.words)
	hud.drop("safety"); hud.drop("fault"); hud.drop("turn"); hud.drop("guide")
	await wait(0.1); ok("then the praise, if it is still fresh", hud.kind == "praise", hud.kind)
	await wait(2.4); ok("for about two seconds", hud.kind == "", hud.kind)
	main.settings.help = false
	hud.show_cue("guide", "x", "", 3.0); hud.show_cue("praise", "x", "", 3.0); hud.fault("Too close", "driving", true)
	await wait(0.1); ok("Help off: no guide, praise or driving fault", hud.kind == "", hud.kind)
	main.level = {"id": "rio-10"}
	main.say("Handbrake off"); await wait(0.1); ok("  no car message that is only help", hud.kind == "", hud.words)
	main.say("Stop first, then change gear."); await wait(0.1); ok("  but one to act on", hud.kind == "say", hud.kind)
	main.level = {}
	hud.fault("Went through on red", "serious", true)
	await wait(0.1); ok("  a serious fault still shows, and so do directions", hud.kind == "serious", hud.kind)
	hud.clear(); main.say("Turn left.", "turn")
	await wait(0.1); ok("  turn left", hud.words == "Turn left" and hud.icon == "turn-left", hud.words)
	main.settings.help = true
	hud.clear()
	hud.show_cue("guide", "x", "", 0.0); await wait(0.1); main.settings.help = false; await wait(0.1)
	ok("Help pressed off: the cue goes at once", hud.kind == ""); main.settings.help = true
	main._menu(); await wait(0.1); ok("nothing behind a menu", not hud.visible)
	calm_drive()
	await fed()
	await heard()
	# Everything that can be said is one short line or a few, never wider than the plate.
	var said := words_said()
	var wide := []
	var long := []
	for s in said:
		var b := Hud.brief(s)
		if b[1] != "" and not CardIcon.has(b[1]): wide.append("no picture " + b[1])
		for p in Hud.split(b[0]): if Hud.width(p) * Hud.LEAST > Hud.WIDE - Hud.HIGH - 0.049: wide.append(p)
		if Hud.split(b[0]).size() > 1: long.append(s)
	ok("%d sentences fit" % said.size(), wide.is_empty(), wide)
	print("     shown in turns: ", long.size(), " ", long.slice(0, 40))
	var faults := []
	var f := JSON.stringify(JSON.parse_string(FileAccess.get_file_as_string("res://coach/marking.json")))
	for m in RegEx.create_from_string("\"show\":\"([^\"]+)\"").search_all(f): faults.append(m.get_string(1))
	var two := []
	for s in faults: if Hud.split(Hud.brief_fault(s)).size() > 1: two.append(Hud.brief_fault(s))
	print("     faults ", faults.size(), " in turns ", two)


## Every sentence in the examiner's script and the lessons.
func words_said() -> Array:
	var out := ["At the roundabout, take the third exit, signed Wolverhampton and the city centre.", "At the roundabout, follow the road ahead. It's the 2nd exit.", "In 200 yards, turn left.", "At the end of the road, turn right, please.", "At the traffic lights, turn left, please.", "Take the next road on the right, please.", "Turn left onto Cat and Kittens Lane."]
	for path in ["res://coach/script.gd", "res://player/meeting_coach.gd", "res://player/parking_coach.gd", "res://player/learn_coach.gd", "res://player/controller_watch.gd", "res://gearbox/gear_lessons.gd", "res://gearbox/gearbox.gd", "res://player/manual_gearbox.gd"]:
		if not FileAccess.file_exists(path): continue
		for m in RegEx.create_from_string("(?:line|say|emit|speak)\\(\"([A-Z][^\"%]{3,})\"").search_all(FileAccess.get_file_as_string(path)): out.append(m.get_string(1))
	return out


const LONG_WORDS := ["Well-timed blind spot check", "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW", "Roundabout: 3rd exit"]


func where_it_is(car: String) -> void:
	main.manual.set_on(car == "celica")
	await wait(0.3)
	calm_drive()
	tris = gather()
	var seen := gather(false)
	hud.auto = false
	hud.told({"at": 0.4, "band": [0.3, 0.7], "marks": [["show", 0.0, "done"], ["end", 1.0, "todo"]], "words": ""})
	for s in SEATS:
		main.rig.seat = Vector3.ZERO
		main.rig.move_seat(SEATS[s])
		var eye: Vector3 = main.rig.eye()
		var low := 99.0
		var high := -99.0
		for w in LONG_WORDS:
			hud.clear(); hud.show_cue("turn", w, "ring-right", 9.0)
			for i in 3: await process_frame
			for n in [hud._plate, hud._text, hud._pic] + hud._line.get_children():
				var b := box_of(n)
				var h: Variant = hits(b[0], b[1])
				ok("%s, seat %s: %s clear of the car" % [car, s, n.name], h == null, [w, h, b]) if h != null else null
				for x in [-1, 1]: for y in [-1, 1]:
					var p: Vector3 = b[0] * (b[1] * Vector3(x, y, 0))
					var down := rad_to_deg(atan2(eye.y - p.y, Vector2(p.x - eye.x, p.z - eye.z).length()))
					low = minf(low, down); high = maxf(high, down)
		# The words against the hands and the wheel: they are 0.9 m behind it, so only being hidden can go wrong.
		var lost := 0
		var b := box_of(hud._plate)
		var bl := box_of(hud._line.get_child(0))
		for x in [-0.95, -0.5, 0.0, 0.5, 0.95]:
			for y in [-0.9, 0.9]: lost += int(hidden(eye, b[0] * (b[1] * Vector3(x, y, 0)), seen))
			lost += int(hidden(eye, bl[0] * (bl[1] * Vector3(x, 0.9, 0)), seen))
		var cap := rad_to_deg(Hud.TEXT * 0.714 / eye.distance_to(hud.position))
		# From where the car itself hides the road 20 m ahead nothing can be read over it either.
		var usual := not hidden(eye, eye + Vector3(0, -tan(deg_to_rad(3.4)) * 3.0, -3.0), seen)
		ok("%s, seat %s: %.1f to %.1f degrees down, letters %.2f, %.2f m away, hidden %d of 15" % [car, s, low, high, cap, eye.distance_to(hud.position), lost],
			cap >= 1.2 and (low >= (Hud.KEEP - 0.05 if SEATS[s].y >= 0.0 else 0.8) and lost <= (0 if SEATS[s].y >= 0.0 else 3) or not usual), [low, lost])
		if not usual: print("     (the road itself is hidden from there)")
		if s in ["usual", "nearest", "furthest", "lowest", "highest"]:
			hud.clear(); hud.show_cue("turn", "Roundabout: 3rd exit", "ring-right", 9.0)
			await wait(0.1); await snap("seat-%s-%s" % [car, s])
	main.rig.seat = Vector3.ZERO
	main.rig.move_seat(Vector3.ZERO)
	await other_cards(car)
	await hand_labels(car)


## The menu pages and the labels at the hands.
func other_cards(car: String) -> void:
	var pages := {"home": func(): main._menu(), "practise": func(): main._chosen("practise"), "mock": func(): main._chosen("mock"), "more": func(): main._chosen("more"), "settings": func(): main._chosen("options"), "seat": func(): main._seat(), "pause": func(): main.menus.pause(true), "parking": func(): main.menus.lessons(), "counts": func(): main._chosen("counts"), "from above": func(): replay_page()}
	var home: Vector3 = main.cockpit.pivot.position
	var rim: Node3D = main.cockpit.art.model.get_node("SteeringWheel")
	var rim_home := rim.position
	var wheel_seats := SEATS.duplicate()
	wheel_seats["usual, wheel 3 cm up"] = Vector3.ZERO            # "Get comfortable" may move it
	wheel_seats["usual, wheel 5 cm nearer, 3 down"] = Vector3.ZERO
	for s in wheel_seats:
		var off: Vector3 = Vector3(0, 0.03, 0) if s.ends_with("up") else Vector3(0, -0.03, 0.05) if s.ends_with("down") else Vector3.ZERO
		main.cockpit.pivot.position = home + off
		rim.position = rim_home + off
		main.rig.seat = Vector3.ZERO
		main.rig.move_seat(wheel_seats[s])
		var eye: Vector3 = main.rig.eye()
		main._menu()
		await process_frame
		tris = gather()                       # the glass is gone while a menu is open
		var usual := not hidden(eye, eye + Vector3(0, -tan(deg_to_rad(3.4)) * 3.0, -3.0), tris)
		if "wheel" in s:
			main.panel.clear(); hud.show_cue("turn", LONG_WORDS[0], "ring-right", 9.0); hud.visible = true; hud.place()
			var d := box_of(hud._plate)
			ok("%s, seat %s: the driving display is over the wheel" % [car, s], [-0.9, 0.0, 0.9].all(func(x): return not hidden(eye, d[0] * (d[1] * Vector3(x, -0.9, 0)), tris)))
		for p in pages:
			pages[p].call()
			await process_frame
			if not main.panel.visible: continue
			var touch := []
			for n in main.panel.find_children("*", "MeshInstance3D", true, false):
				var b := box_of(n)
				var h: Variant = hits(b[0], b[1])
				if h != null: touch.append([n.name, h]); break
			ok("%s, seat %s, page %s clear of the car" % [car, s, p], touch.is_empty(), touch)
			# Far enough for the eyes, nothing in front of it, and big enough to read.
			var b := box_of(main.panel.get_child(0))
			if main.panel.extra > 0.0:
				var kk: float = main.panel.global_basis.x.length()
				b[1].y += main.panel.extra * 0.5 * kk; b[0].origin += b[0].basis.y * main.panel.extra * 0.5 * kk
			var near := 9.0
			var far := 0.0
			var lost := []
			for x in [-0.97, -0.5, 0.0, 0.5, 0.97]: for y in [-0.97, -0.5, 0.0, 0.5, 0.97]:
				var q: Vector3 = b[0] * (b[1] * Vector3(x, y, 0))
				near = minf(near, eye.distance_to(q)); far = maxf(far, eye.distance_to(q))
				if hidden(eye, q, tris): lost.append([x, y])
			var small := 9.0
			for l in main.panel.find_children("*", "Label3D", true, false): small = minf(small, rad_to_deg(l.pixel_size * 72.0 * 0.714 * main.panel.global_basis.x.length() / 0.6))
			ok("     %.2f to %.2f m, letters from %.2f degrees, all of it seen" % [near, far, small], near >= 0.55 and far <= 0.70 and small >= (0.6 if s in ["usual", "nearest", "left", "right"] else 0.45) and lost.is_empty() or not usual, lost)
	main.rig.seat = Vector3.ZERO
	main.rig.move_seat(Vector3.ZERO)
	main.cockpit.pivot.position = home
	rim.position = rim_home
	calm_drive()


## The picture of a Parked cars go, over its two cards.
func replay_page() -> void:
	main.panel.open("From above", "", [{"id": "a", "title": "Next"}, {"id": "b", "title": "Back"}], 2)
	main.panel.extra = 0.04 + MeetingReplay.WIDE * MeetingReplay.SIZE.y / MeetingReplay.SIZE.x
	main.panel.wide = maxf(main.panel.wide, MeetingReplay.WIDE)
	main.panel.fit.call()


## The little labels at the hands: on the wheel, the lever and the stalk.
func hand_labels(car: String) -> void:
	var rig: VRRig = main.rig
	var fist := Basis(Vector3.UP, 0.0)
	var piv: Transform3D = main.cockpit.pivot.transform
	var on := func(deg: float) -> Vector3: return piv * Vector3(sin(deg_to_rad(deg)) * 0.185, cos(deg_to_rad(deg)) * 0.185, 0.0)
	var lever: Vector3 = main.cockpit.SELECTOR_AT + Vector3(0, main.cockpit.KNOB + 0.02, 0)
	if car == "celica":
		var knob: Node3D = main.cockpit.art.model.get_node("GearLever")
		lever = main.car.body.global_transform.affine_inverse() * (knob.global_transform * (knob as VisualInstance3D).get_aabb().get_center()) + Vector3(0, 0.12, 0)
	for q in [["wheel at 10 to 2", on.call(-60.0), on.call(60.0)], ["wheel at quarter to 3", on.call(-90.0), on.call(90.0)], ["lever", lever, on.call(75.0)], ["stalk", main.cockpit.stalk_point(0.9), on.call(40.0)], ["resting", Vector3(0.2, 0.72, -0.1), Vector3(0.52, 0.72, -0.1)]]:
		rig.sim_state = {"grip": [0.0, 0.0], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
		rig.hints.used = {}
		for i in 2: rig.hands[i].global_transform = main.car.body.global_transform * Transform3D(fist, q[1 + i])
		for k in 60: await process_frame
		var touch := []
		for i in 2:
			if not rig.hints._tags[i].visible: continue
			for n in [rig.hints._tags[i].get_child(0), rig.hints._tags[i].get_child(1)]:
				var b := box_of(n)
				var h: Variant = hits(b[0], b[1])
				if h != null: touch.append([i, rig.hints.text(i), b[0].origin, h]); break
			for j in 2:
				var b := box_of(rig.hints._tags[i].get_child(0))
				var near: Vector3 = b[0].affine_inverse() * rig.gloves[j].position
				if (near.abs() - b[1]).max(Vector3.ZERO).length() < 0.03: touch.append(["hand", j, b[0].origin])
		ok("%s, hand labels, %s: clear" % [car, q[0]], touch.is_empty() , touch)


## On a real route: the strip follows it, and the words get out of the way of a give-way line.
func in_a_test() -> void:
	hud.auto = true
	main.start_level("rio-10", {})
	while main._starting: await process_frame
	await wait(2.2)
	if not main.card_open.is_empty(): main._answer(0)
	await wait(0.5)
	var t: Object = main.world.track
	ok("a test: the strip shows how far", hud._line.visible and hud.progress >= 0.0 and hud.progress < 0.05, hud.progress)
	var g: Dictionary = t.line.gives[0]
	main.car.hold = true
	for q in [[g.s - 40.0, false], [g.s - 10.0, true], [g.s - 3.0, false]]:
		t.s = q[0]
		if q[1]:
			main.say("Turn left, please.", "turn")
			var left: float = hud._slot.turn.left
			await process_frame; t.s = q[0]; await process_frame; t.s = q[0]; await process_frame
			ok("  words hidden there keep their time, and were spoken as a direction", hud._slot.turn.left >= left - 0.05 and main._voice_kind == "direction", [hud._slot.turn.left, left])
			t.s = q[0]
		ok("  a give-way line %d m ahead: %s" % [roundi(g.s - q[0]), "out of the way" if q[1] else "shown"], hud._line_near() == q[1])


# --- Lessons: the step stays up until it is done, and never covers the stop arrow or its spot ---------

func the_steps(car: String) -> void:
	main.manual.set_on(car == "celica")
	await wait(0.2)
	for id in ParkingCoach.STEPS:
		main.start_level("park-" + id, {"mode": "show"})
		while main._starting: await process_frame
		await wait(1.8)
		var c: ParkingCoach = main.coach
		tris = gather()
		for n in c.steps.size():
			var seg: Vector2 = c.geo.segs[n]
			c._begin(n)
			if main.car.gearbox:
				c._out.clear(); hud.clear()
				await wait(0.1)
				if main.car.gearbox.missing(c._back()) != "": ok("%s %s %d: the gear comes first" % [car, id, n + 1], hud.words == Hud.split(c._gear_words(c._back()))[0] and hud.icon == "gear", hud.words)
			var row: Array = StepWords.PARK.get(c.steps[n].do, [])
			ok("%s %s %d: in the list" % [car, id, n + 1], row.size() == 2, c.steps[n].do)
			for part in [0, 1]:
				for a in ([0.0, 0.25] if part == 0 else [0.7, 0.92]):
					main.car.reset_to(ParkingGeo.car_at(ParkingGeo.step(c._from, c._len * a * signf(seg.x), seg.y)))
					main.car.hold = true
					if main.car.gearbox: main.car.gearbox.put_back(-1 if c._back() else 1, false, c._back())
					else: main.car.reverse = c._back()
					main.car.steer = clampf(-seg.y * ParkingGeo.radius(), -1.0, 1.0)
					c._out.clear(); c._told_look = true; c._still = 0.0
					for k in ["shoulder_l", "shoulder_r"]: c.looked[k] = true
					hud.drop("turn"); hud.drop("say"); hud.drop("guide")
					var words := {}
					var over := 0
					for f in 125:
						c._still = 0.0; c._told_stop = false
						hud.drop("turn"); hud.drop("say")
						await process_frame
						if f < 45: continue              # the car has just been put somewhere else
						words[hud.words] = true
						if c.marks.stop.visible and hud._plate.visible: over += int(covers(c))
					var want := Hud.split(row[part])
					if hud.kind == "step": ok("%s %s %d at %d%%: stays up, all of it" % [car, id, n + 1, roundi(a * 100)], Array(want).all(func(w): return words.has(w)) or want.size() > 1 and words.size() > 0, [words.keys(), want])
					elif hud.kind != "guide": ok("%s %s %d at %d%%: something is shown" % [car, id, n + 1, roundi(a * 100)], false, hud.kind)
					ok("%s %s %d at %d%%: the stop arrow and its spot are free (words %.2f m up)" % [car, id, n + 1, roundi(a * 100), hud._rise], over == 0, over)
					if true:
						var b := box_of(hud._plate)
						var eye: Vector3 = main.rig.eye()
						var side := 0.0
						for x in [-1, 1]:
							var q: Vector3 = b[0] * (b[1] * Vector3(x, 0, 0)) - eye
							side = maxf(side, absf(rad_to_deg(atan2(q.x, -q.z))))
						var up := rad_to_deg(atan2(b[0].origin.y - eye.y, eye.z - b[0].origin.z))
						ok("   the middle is straight ahead, the ends %.0f degrees out, %.1f up" % [side, up], absf(b[0].origin.x - eye.x) < 0.03 and side <= 16.0 and up < 9.0, [side, up])
						var h: Variant = hits(b[0], b[1])
						ok("   and clear of the car", h == null, h)
						ok("   and not behind it", not hidden(main.rig.eye(), b[0].origin, gather(false)))
					if n == 0 and a == 0.25: await snap("step-%s-%s" % [car, id])
	# Parked cars: the question stays until the gap, the news only while it is true, the direction until the turn.
	main.start_level("meet-guide", {})
	while main._starting: await process_frame
	await wait(0.5)
	var m: MeetingCoach = main.coach
	var step := func() -> String:
		for k in ["turn", "say", "pick"]: hud.drop(k)
		return str(hud._slot.get("step", {}).get("words", ""))
	main.car.hold = true
	await wait(0.2)
	ok(car + " parked cars: what to do", step.call() == "Drive on. Pass the parked cars", step.call())
	m._asked = true; await wait(0.2); ok("  the question stays", step.call() == MeetingCoach.ASK[m.kind], step.call())
	main.settings.help = false; await wait(0.2); ok("  not with Help off", step.call() == "", step.call())
	m._directed = true; await wait(0.2); ok("  but the direction does", step.call() == "Next right, please", step.call())
	main.settings.help = true; m._directed = false
	m.rules.entered[0] = true; await wait(0.2); ok("  gone once they are in the gap", step.call() == "", step.call())
	if car == "celica":
		main.start_level("gears-move", {})
		while main._starting: await process_frame
		await wait(1.0)
		var d: Dictionary = main.cockpit.screen.lesson
		ok("gear lesson: the same step as the dash, and its tip", str(d.get("do", "")) != "" and step.call().begins_with(d.do) and step.call().contains(d.look), [step.call(), d])
	main._menu()
	calm_drive()


## Do the words stand in front of the foot of the stop arrow, or of the line it stands on?
func covers(c: ParkingCoach) -> bool:
	var b := box_of(hud._plate)
	var inv: Transform3D = b[0].affine_inverse()
	var to_car: Transform3D = main.car.body.global_transform.affine_inverse()
	var eye: Vector3 = inv * main.rig.eye()
	for f in 13:
		var w: Vector3 = c.marks.stop.at
		if not hud.keep.is_empty(): w = (hud.keep[0][0] as Vector3).lerp(hud.keep[0][1], f / 8.0) if f < 9 else hud.keep[1][f - 9]
		var p: Vector3 = inv * (to_car * w)
		if p.z > 0.0: continue
		var q := eye + (p - eye) * (eye.z / (eye.z - p.z))
		if absf(q.x) < b[1].x and absf(q.y) < b[1].y: return true
	return false
