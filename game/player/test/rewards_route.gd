extends "res://coach/tests/route_run.gd"
## The careful stand-in on the real route with real traffic, with the rewards listening.
## godot --headless --xr-mode off --fixed-fps 90 --path game res://player/test/rewards_route.tscn -- --scene=rio-10 --from=1300 --to=2100
var rules: RewardRules
var got: Array = []
var good: Array = []


func _physics_process(dt: float) -> void:
	super(dt)
	if coach and rules == null:
		rules = RewardRules.new()
		rules.setup(coach.detectors)
		coach.fault.connect(rules.on_fault)
		rules.look_good.connect(func(side, claims):
			for c in claims: got.append(c)
			good.append("%d look %s %s" % [s, side, claims.map(func(c): return c.heading)]))
		rules.praise.connect(func(x, _w): good.append("%d PRAISE %s" % [s, x]))
	if rules and coach.examiner.phase == "drive": rules.tick(coach.last_frame)
	if n == 0 and rules:
		var broken := []
		for c in got: for q in coach.ledger.faults + coach.ledger._wait:
			if q.heading == c.heading and q.event == c.event and q.kind in ["none", "nolook", "blind", "late"] and (c.at < 0.0 or absf(q.t - c.at) < 1.5): broken.append([c, q.kind])
		for x in good: print("  GOOD ", x)
		print("%s rewards agree with the marks. %s broken %s" % ["ok  " if broken.is_empty() else "FAIL", rules.summary(), broken])
		rules = null
		set_physics_process(false)