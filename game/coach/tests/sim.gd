extends RefCounted
## A made-up drive for testing the marking. Speeds in mph, distances in metres.
const Ledger := preload("res://coach/ledger.gd")
const Detectors := preload("res://coach/detectors.gd")
const DT := 1.0 / 30.0
var led = Ledger.new()
var det = Detectors.new()
var t := 10.0
var s := 0.0
var v := 0.0            ## m/s, signed
var x := {}             ## extra frame keys that stay until changed
var brake := 2.0
var goods: Array = []
var pull := 1.8

func _init(events := [], start := 0.0, mph := 0.0) -> void:
	det.setup(led, events)
	det.good.connect(func(k, id): goods.append([k, id]))
	s = start
	v = mph * 0.44704
	x = {"look_ok": true, "look": "", "yaw": 0.0, "ind": 0, "limit": 30, "sensible": 28.0, "lat": 0.0, "blocked": false, "gap": {"clear": true}, "wrong_side": 0.0, "kerb_gap": 0.9, "near": 0, "lanes": 1}

func one(target := -999.0, more := {}) -> void:
	var goal := (v / 0.44704 if target == -999.0 else target) * 0.44704
	var old := v
	v = move_toward(v, goal, (brake if absf(goal) < absf(v) else pull) * DT)
	t += DT
	s += v * DT
	var f := x.duplicate()
	f.merge({"t": t, "dt": DT, "s": s, "v": v, "accel": (absf(v) - absf(old)) / DT, "brake": 0.4 if absf(v) < absf(old) - 0.001 else 0.0, "place": "Test Road"})
	f.merge(more, true)
	det.step(f)

## Hold a target speed for some seconds, with extra frame keys.
func go(secs: float, target := -999.0, more := {}) -> void:
	for i in int(secs / DT): one(target, more)

func to(at: float, target: float, more := {}) -> void:
	var n := 0
	while s < at and n < 9000:
		one(target, more)
		n += 1

func done() -> Array:
	go(8.0, v / 0.44704)
	led.finish()
	var o := []
	for f in led.faults: if not f.estimate: o.append("%s/%s/%s" % [f.heading, f.kind, f.severity])
	# Whatever happens, nothing may be praised and then marked as missed.
	var clash := {"mirror": ["none"], "junction": ["nolook"], "blind_spot": ["none", "late", "blind"], "look_round": ["none", "late"]}
	for g in goods:
		for q in led.faults:
			if q.event != g[1]: continue
			if g[0].begins_with("clean_") or g[0] == "gave_way" or (q.kind in clash.get(g[0], []) and (g[0] != "mirror" or q.heading.begins_with("mirrors"))): o.append("CONTRADICTION %s then %s/%s" % [g, q.heading, q.kind])
	o.sort()
	return o

## Drive one junction properly, with chosen mistakes in m.
func junction(e: Dictionary, m := {}) -> void:
	var line := float(e.sLine)
	var out := float(e.sExit)
	var round: bool = e.kind == "roundabout"
	var turn := str(e.get("turn", "ahead"))
	var sig := str(e.get("signalOn", "none")) if round else turn
	sig = m.get("signal", sig)
	var on := {"left": -1, "right": 1}.get(sig, 0) as int
	var fast: float = m.get("mph", 28.0)
	var roll: float = m.get("roll", 11.0)
	var from: float = m.get("signal_at", 60.0)
	var slow: float = m.get("slow_at", (fast * fast - roll * roll) * 0.2 / (2.0 * 1.9) + 9.0)
	v = fast * 0.44704
	s = line - 170.0
	var guard := 0
	var stopped := false
	while s < out + 25.0 and guard < 6000:
		guard += 1
		var d := line - s
		var k: Dictionary = {"look": "", "yaw": 0.0}
		if not m.get("no_mirror", false) and ((d < 75.0 and d > 62.0) or (d < slow + 14.0 and d > slow + 4.0)): k.look = "rear"
		if not m.get("no_look", false):
			if d < 22.0 and d > 14.0: k.look = "right"; k.yaw = 45.0
			if d < 14.0 and d > 9.0 and not m.get("only_right", false): k.look = "left"; k.yaw = -45.0
			if d < 6.0 and d > 0.0: k.look = "right"; k.yaw = 45.0
		var i := on if d < from and s < out - 1.0 else 0
		if round and sig != "left" and s > float(e.sPrev) + m.get("exit_signal_at", 2.0) and s < out + 3.0 and not m.get("no_exit_signal", false): i = -1
		if round and s > float(e.sPrev) - 12.0 and s < out - 6.0 and not m.get("no_mirror", false) and not m.get("no_exit_mirror", false): k.look = "left"
		if m.has("drop_at") and d < m.drop_at: i = 0
		x.ind = i
		var goal: float = roll if d < slow else fast
		if s > out: goal = m.get("after", 25.0)
		if m.has("stop") and not stopped and d < 14.0:
			goal = 6.0 if d > 1.8 else 0.0
			if v < 0.05:
				go(m.stop, 0.0, m.get("stop_with", {}))
				stopped = true
		if m.has("each"): m.each.call(self, d, k)
		one(goal, k)
