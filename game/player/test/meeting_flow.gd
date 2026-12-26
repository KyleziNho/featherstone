extends SceneTree
## "Parked cars" through the real game: menu, guided pass, card, replay, next, pause, no-help mode, back to a parking lesson.
## Headless by default. --pics=<folder> takes driver's-eye and from-above pictures (needs a window).
const Learner := preload("res://player/test/meeting_learner.gd")
const Feet := preload("res://player/test/manual_feet.gd")
var main
var pics := ""
var bad := 0
var said: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--pics="): pics = a.trim_prefix("--pics=")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	go()


func ok(what: String, c: bool, x = "") -> void:
	if not c: bad += 1
	print(("ok   " if c else "FAIL "), what, "  ", x)


func snap(n: String) -> void:
	if pics == "": return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(pics + "/" + n + ".png")


func wait(s: float) -> void: await create_timer(s).timeout


func begin() -> void:
	var n := 0
	while (main._starting or main.state != 1 or main.coach.phase != "drive") and n < 3000:
		n += 1
		await process_frame


## Drives one go to its card, with pictures on the way.
func one(who: String, tag: String) -> Dictionary:
	var L := Learner.new()
	L.car = main.car
	L.coach = main.coach
	L.d = Learner.person(who, 3)
	var c = main.coach
	var shots := {}
	said.clear()
	while c.phase == "drive" and c.t < 100.0:
		main.car.set_robot(Feet.add(L.drive(), main.car))
		await physics_frame
		if c.me.is_empty(): continue
		var left: float = c.plan.blocks[0].x - c.me.nose
		if left < 27.0 and c.t > 1.0 and not shots.has("a"): shots.a = 1; await snap(tag + "-1-decide")
		if not shots.has("b") and c.rules.moment > 0.0 and c.t > c.rules.moment + 0.9: shots.b = 1; await snap(tag + "-2-moment")
		if not shots.has("c") and c.kind == "turn" and c.me.nose > MeetingRoad.TURN - 9.0: shots.c = 1; await snap(tag + "-3-turn")
	ok("the dash names the gear in the manual, and nothing about it in the automatic", str(main.cockpit.screen.lesson.get("note", "")) == ("Gear %s" % main.car.gearbox.gear_text() if main.car.gearbox else ""), main.cockpit.screen.lesson)
	main.car.set_robot({"brake": 1.0})
	await wait(1.1)
	return c.result


func go() -> void:
	await wait(0.6)
	var ids: Array = main.panel.cards.map(func(c): return c.id)
	main._chosen("practise"); ids = main.panel.cards.map(func(c): return c.id)
	ok("menu card is there", "cars" in ids, ids)
	await snap("menu")
	main._chosen("cars")
	ok("starts at once, with help", not main.panel.visible)
	await begin()
	ok("the road is up", main.world is MeetingRoad and main.coach is MeetingCoach)
	ok("not a mock test", not main.is_test() and not main.is_lesson())
	var hear := func(w): said.append(w)
	main.coach.say.connect(hear); main.coach.tell.connect(hear)
	for i in MeetingRoad.KINDS.size():
		var kind: String = main.coach.kind
		said.clear()
		if i == 1:                          # Guidance switched, on the way
			main.set_guidance(false); await physics_frame; await physics_frame; ok("Guidance off: no band", main.coach._band == null or not main.coach._band.visible)
			main.set_guidance(true); await physics_frame; await physics_frame; ok("Guidance on: band", main.coach._band == null or main.coach._band.visible)
		ok("situation %d: the next one not done yet" % (i + 1), kind == MeetingRoad.KINDS[i], kind)
		var r: Dictionary = await one("good", "%d-%s" % [i + 1, kind])
		ok("good driver", r.verdict != "error", "%s | %s" % [r.good, r.fix])
		ok("asked one short question", MeetingCoach.ASK[kind][0] in said or MeetingCoach.CHANGED.has(kind) and MeetingCoach.CHANGED[kind][0] in said, said)
		ok("card is up", main.state == 3 and main.panel.visible and main.panel.cards.slice(1).map(func(c): return c.id) == ["retry", "menu"], main.panel.cards.map(func(c): return c.id))
		await snap("%d-%s-4-card" % [i + 1, kind])
		ok("replay runs by itself, beside the page", main.coach.replay.visible and main.coach.frames.size() > 100)
		main.coach.replay.at = main.coach.rules.moment if main.coach.rules.moment > 0.0 else main.coach.replay.at
		await wait(1.0)
		await snap("%d-%s-5-above" % [i + 1, kind])
		if i < MeetingRoad.KINDS.size() - 1:
			main._chosen("cars")
			ok("the next one, on the same road", main._starting and main.world is MeetingRoad)
			while main._starting: await process_frame
			await begin()
	main.set_guidance(false)
	main._chosen("retry")
	while main._starting: await process_frame
	await begin()
	main.coach.force = {"kind": "starts", "seed": 5}
	main.retry()
	await begin()
	ok("no band without help", main.coach._band == null or not main.coach._band.visible)
	var r: Dictionary = await one("racer", "solo-racer")
	ok("a racer is told", r.verdict == "error", r.fix)
	ok("no prompts without help", said.is_empty(), said)
	await snap("solo-racer-4-card")
	main.coach.replay.at = main.coach.rules.moment + 0.4
	await wait(0.6)
	await snap("solo-racer-5-above")
	main.coach.force = {}
	var before: Vector2 = main.coach.plan.blocks[0]
	main._chosen("retry")
	while main._starting: await process_frame
	await begin()
	ok("again is new", main.coach.plan.blocks[0] != before)
	ok("replay is gone", not main.coach.replay.visible)
	main.set_guidance(true)
	main._act("menu")
	var t0: float = main.coach.t
	await wait(0.5)
	ok("pause stops everyone", main.state == 2 and is_equal_approx(main.coach.t, t0), main.panel.cards.map(func(c): return c.id))
	main._chosen("resume")
	await wait(0.3)
	ok("and carries on", main.coach.t > t0)
	main._chosen("menu")
	main.start_level("park-parallel", {})
	await wait(1.0)
	while main._starting: await process_frame
	ok("parking lesson still works", main.coach is ParkingCoach and main.is_lesson())
	print("BAD ", bad)
	quit(1 if bad else 0)
