extends "res://player/test/manual_route.gd"
## The first whole mock test in the manual car: from the menu, through the whole of rio-10, to the result page.
## Everything the driver does is written down 10 times a second, so each fault can be looked at afterwards.
##   godot --headless --xr-mode off --fixed-fps 90 --path game -s res://player/test/first_mock.gd -- --manual --mute --flat --out=<folder> [--help_level=gears|helped|real]
##   --pause_at=<s>   save there, go to the menu, carry on      --go_on   a fail does not end the test
##   --doubt=<s>      a serious fault that may not be theirs is written down there      --stop_at=<s>   Escape, then End the test
## Set APPDATA to an empty folder first: this writes real save files. Files in <folder>: progress.txt, drive.csv, faults.txt, result.txt, pages.txt
const HEAD := "t,s,mph,gear,rpm,clutch,gas,brake,steer,ind,look,lat,limit,hand,step,want_gear,accel,blocked"
var files := {}
var rows: Array = []
var row_t := 0.0
var said_t := -99.0
var t_real := 0
var ended := false


func file(n: String) -> FileAccess:
	if not files.has(n): files[n] = FileAccess.open(str(a.get("out", "user://")).path_join(n), FileAccess.WRITE)
	return files[n]


func note(n: String, text: String) -> void:
	file(n).store_line(text)
	file(n).flush()


## Straight to the Mock test card, then a real Enter.
func press(k: Key) -> void:
	if main.state == 0 and not main._starting and k in [KEY_DOWN, KEY_ENTER]:
		var at: int = main.panel.cards.find_custom(func(c): return c.id == "mock")
		if at >= 0: main.panel.index = at
		if k == KEY_DOWN: return
	for d in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k; e.pressed = d
		root.push_input(e)
	await process_frame


func _hook() -> void:
	super()
	t_real = Time.get_ticks_msec()
	if a.has("go_on"): main.settings.stop_at_fail = false
	if not coach.fault.is_connected(_seen): coach.fault.connect(_seen)
	var b = car.gearbox
	if not b.stalled.is_connected(_stall): b.stalled.connect(_stall)
	note("progress.txt", "started: gearbox help %s, exam %s, stop at a fail %s, traffic %s, others break rules %s" % [a.get("help_level", "gears"), main.settings.exam, main.settings.stop_at_fail, w.traffic.density, w.traffic.rule_breakers])


func _stall(i: Dictionary) -> void: note("progress.txt", "STALL t=%.1f s=%.0f %s step %s" % [t, s, i, step])


func _seen(f: Dictionary) -> void:
	note("faults.txt", "\n#### %s  %s/%s  t=%.1f s=%.0f  %s  why: %s  sure %s estimate %s doubt: %s\nshow: %s | say: %s | event %s root %s" % [f.severity.to_upper(), f.heading, f.kind, f.t, f.s, f.get("spot", f.place), f.why, f.get("sure", true), f.estimate, f.get("doubt", ""), f.show, f.say, f.event, f.root])
	note("faults.txt", HEAD)
	var skew: float = coach.detectors.t - t
	for i in rows.size():
		if rows[i][0] > f.t - skew - 9.0 and rows[i][0] < f.t - skew + 3.0 and i % 3 == 0: note("faults.txt", ",".join(rows[i].map(str)))
	note("faults.txt", "around: " + " || ".join(box.slice(-3)))
	note("progress.txt", "FAULT %s %s/%s t=%.0f s=%.0f %s" % [f.severity, f.heading, f.kind, f.t, f.s, f.why])
	if not main.test_over.over.is_empty(): car.set_robot(null)      # so the report is saved, as for a person


func _tick() -> void:
	if going and not over and main.state == 3 and not ended:
		ended = true
		going = false
		_ended_early()
		return
	var out_was := out_to
	super()
	if going and main.state == 1 and coach != null: _stay_behind(out_was)
	if not going or main.state != 1 or coach == null: return
	if car.input._robot != null and main.card_open.is_empty(): _spoil(car.input._robot)
	if a.has("doubt") and s > float(a.doubt):
		a.erase("doubt")
		var det = coach.detectors
		coach.ledger.report("judge_meeting", "conflict", "serious", "test:doubt", "with:meeting", det._at(), "They had to wait for you.", "You had waited, so it is not clear who should have gone.")
	if a.has("stop_at") and s > float(a.stop_at):
		a.erase("stop_at")
		_stop_early()
		return
	row_t -= 1.0 / 90.0
	if row_t <= 0.0:
		row_t = 0.1
		if car.input._robot == null: return
		var f: Dictionary = coach.last_frame
		var b = car.gearbox
		var row := [snappedf(t, 0.1), snappedf(s, 0.1), snappedf(car.speed_mph, 0.1), b.gear, int(b.rpm), snappedf(b.clutch, 0.01), snappedf(car.throttle, 0.01), snappedf(car.brake, 0.01), snappedf(car.steer, 0.01), car.indicator, car.look_target, snappedf(float(f.get("lat", 0.0)), 0.01), f.get("limit", 0), int(b.handbrake), step, want_gear, snappedf(car.accel, 0.1), f.get("blocked", "?")]
		if rows.is_empty(): note("drive.csv", HEAD)
		rows.append(row)
		file("drive.csv").store_line(",".join(row.map(str)))
	if t - said_t >= 30.0:
		said_t = t
		file("drive.csv").flush()
		note("progress.txt", "t=%d s=%d of %d  %d mph gear %d %s | faults %s | said %s min left, bar %.2f | real %d s" % [t, s, line.L, car.speed_mph, car.gearbox.gear, step, coach.ledger.counters(), main.rewards.progress.minutes, main.rewards.progress.fraction, (Time.get_ticks_msec() - t_real) / 1000])


## Never passes a cyclist: it waits behind. (full_mock.gd forgets that it has moved out when it asks who will be in its way,
## so it would sit beside them at their speed, on the wrong side of the road.)
func _stay_behind(was: float) -> void:
	if was > 0.0 or out_to <= 0.0 or line == null: return
	out_to = 0.0
	out = 0.0
	var r = car.input._robot
	if r == null or int(r.get("indicator", 0)) != 1: return
	for e in coach.detectors.events:
		if e.kind in ["turn", "roundabout"] and nose > float(e.sLine) - 65.0 and nose < float(e.sExit): return
	r.indicator = 0
	car.set_robot(r)


## For the careless driver, first_mock_careless.gd: changes what the pedals, lever and head do.
func _spoil(_r: Dictionary) -> void: pass


## Everything written on the card that is open.
func page(n: String) -> void:
	var words := []
	for q in main.panel.find_children("*", "Label3D", true, false): if q.is_visible_in_tree() and q.text != "": words.append(q.text.replace("\n", " / "))
	note("pages.txt", "== %s\ncards %s\n%s" % [n, main.panel.cards.map(func(c): return c.id), "\n".join(words)])


func _stop_early() -> void:
	going = false
	car.set_robot(null)
	await press(KEY_ESCAPE)
	await wait(0.5)
	page("pause")
	main._chosen("finish")
	car.hold = true


func _ended_early() -> void:
	await wait(1.0)
	note("progress.txt", "TEST OVER s=%d t=%d by %s/%s" % [s, t, main.test_over.over.get("heading"), main.test_over.over.get("kind")])
	page("test over")
	ok("test over: car still", car.speed_mph < 0.1)
	ok("test over: report kept on disk", FileAccess.file_exists("user://last-report.dat"))
	ok("test over: nothing to carry on", not FileAccess.file_exists("user://resume.dat"))
	res = main.report
	_result()
	_done("test over")


func _result() -> void:
	var r: Dictionary = res.duplicate(true)
	for k in ["faults", "headings", "not_tested", "couldnt_tell"]: r.erase(k)
	note("result.txt", JSON.stringify(r, "  "))
	note("result.txt", "HEADINGS\n" + "\n".join(res.headings.map(func(h): return "%s chances %d missed %d unsure %d" % [h.id, h.chances, h.missed, h.unsure])))
	note("result.txt", "COULDNT TELL\n" + "\n".join(res.couldnt_tell.map(func(h): return "%s: %s" % [h.name, h.why])))
	note("result.txt", "NOT TESTED\n" + "\n".join(res.not_tested.map(func(h): return "%s: %s" % [h.name, h.why])))


func _done(how: String) -> void:
	note("progress.txt", "DONE %s s=%d t=%d real %d s, %s, reached end %s" % [how, s, t, (Time.get_ticks_msec() - t_real) / 1000, coach.ledger.counters(), main.report.get("reached_end", "-")])
	if over:
		_result()
		page("report")
		for id in ["page:0", "headings:0", "headings:1", "well", "untested"]:
			main._chosen(id)
			await wait(0.3)
			page(id)
	super(how if main.report.get("reached_end", false) or how != "finished" else "ended by hand")      # full_mock.gd counts quarters of a whole route
