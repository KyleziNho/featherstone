extends SceneTree
## The real gearbox (game/gearbox) through the real adapter and marking, on a straight road with a chosen slope.
## godot --headless --path game -s res://coach/tests/gear_run.gd -- [--trace]
const Adapter := preload("res://coach/adapter.gd")
const Ledger := preload("res://coach/ledger.gd")
const Detectors := preload("res://coach/detectors.gd")
const DT := 1.0 / 90.0

class Pedals:
	extends Node
	var _robot := {"clutch": 0.0, "gear": 0, "handbrake": true}
	var vr_on := false
	func has_robot() -> bool: return true

class Car:
	extends Node3D
	var gearbox: Object
	var input := Pedals.new()
	var enabled := true
	var speed := 0.0
	var speed_mph: float:
		get: return absf(speed) * 2.23694
	var accel := 0.0
	var lateral_accel := 0.0
	var steer := 0.0
	var brake := 0.0
	var throttle := 0.0
	var reverse := false
	var indicator := 0
	var look_target := "rear"
	var look_ok := true

var car: Car
var gb: Node
var ad: RefCounted
var led: RefCounted
var det: RefCounted
var goods: Array = []
var slope := 0.0
var s := 0.0
var bad := 0
var trace := false
var notes: Array = []

func begin(help: String, hill := 0.0) -> void:
	car = Car.new()
	root.add_child(car)
	car.add_child(car.input)
	gb = load("res://gearbox/gearbox.gd").new()
	gb.attach(car, null, null, false)
	gb.settings.help = help
	gb.apply()
	ad = Adapter.new()
	ad.setup(car, null)
	led = Ledger.new()
	det = Detectors.new()
	det.setup(led, [])
	goods = []
	det.good.connect(func(k, _id): goods.append(k))
	slope = hill
	s = 0.0
	notes = []
	hold(1.5)

## One physics tick, in the order the car does it.
func tick(more := {}) -> void:
	gb.before(DT)
	var old := car.speed
	car.speed = gb.step(DT, car.speed, car.brake * 7.0, atan(slope))
	car.accel = lerpf(car.accel, (car.speed - old) / DT, 1.0 - exp(-DT / 0.04))
	car.position.z -= car.speed * DT
	s += car.speed * DT
	var f: Dictionary = ad.frame(DT)
	f.merge({"s": s, "limit": 60, "sensible": 0.0, "lat": 0.0, "blocked": true, "gap": {"clear": true}, "wrong_side": 0.0, "kerb_gap": 0.9, "near": 0, "lanes": 1, "slope": slope, "place": "Test Road"}, true)
	f.merge(more, true)
	det.step(f)

func hold(secs: float, more := {}) -> void:
	for i in int(secs / DT): tick(more)
	if trace: print("      %5.1f mph  gear %d  %4.0f rpm  clutch %.2f  s %.2f  %s" % [car.speed * 2.23694, gb.gear, gb.rpm, gb.clutch, s, "" if gb.running else "STALLED"])

func set_(d: Dictionary) -> void:
	for k in ["throttle", "brake"]: if d.has(k): car.set(k, float(d[k]))
	car.input._robot.merge(d, true)

func clutch(to: float, secs: float, more := {}) -> void:
	var from: float = car.input._robot.clutch
	for i in int(secs / DT):
		car.input._robot.clutch = lerpf(from, to, (i + 1.0) / int(secs / DT))
		tick(more)

func gear(g: int, up := 0.5, more := {}) -> void:
	var gas := car.throttle
	set_({"throttle": 0.0})
	clutch(1.0, 0.15)
	set_({"gear": g})
	hold(0.5)
	clutch(0.0, up, more)
	set_({"throttle": gas})

## Find the bite with the handbrake on, let it off, bring the clutch up.
func pull_away(gas := 0.35, more := {}) -> void:
	set_({"brake": 0.0, "handbrake": true})
	clutch(1.0, 0.2)
	set_({"gear": 1})
	hold(0.6)
	set_({"throttle": gas})
	hold(0.3)
	clutch(0.5, 0.8)
	set_({"handbrake": false})
	hold(0.4, more)
	clutch(0.0, 1.2, more)
	hold(1.0)

func drive_to(g: int) -> void:
	pull_away()
	for k in range(2, g + 1):
		gear(k)
		hold(2.0)

func stop_well() -> void:
	set_({"throttle": 0.0, "brake": 0.35})
	while car.speed > 3.5: tick()
	clutch(1.0, 0.2)
	while car.speed > 0.02: tick()
	set_({"handbrake": true, "gear": 0})
	hold(0.8)
	clutch(0.0, 0.3)
	set_({"brake": 0.0})
	hold(1.0)

func done(name: String, want: Array, praise := []) -> void:
	hold(1.0)
	led.finish()
	var got: Array = []
	for f in led.faults: if not f.estimate: got.append("%s/%s/%s" % [f.heading, f.kind, f.severity])
	got.sort()
	want.sort()
	var ok: bool = got == want and praise.all(func(p): return p in goods)
	if not ok: bad += 1
	print("%s %s  %s%s" % ["ok  " if ok else "FAIL", name, got, "" if ok else "  wanted %s, praise %s of %s" % [want, praise, goods]])
	car.free()

func _initialize() -> void: run()

func run() -> void:
	await process_frame
	trace = "--trace" in OS.get_cmdline_user_args()
	for h in ["real", "helped", "gears"]:
		begin(h)
		drive_to(4)
		stop_well()
		drive_to(3)
		stop_well()
		done(h + ": good drive, two stops", [], ["gear_change"] if h != "gears" else [])
		begin(h, 0.08)
		pull_away(0.5)
		done(h + ": good hill start, 8%", [], ["hill_start"] if h != "gears" else [])
		begin(h, 0.08)
		set_({"clutch": 1.0, "gear": 1, "brake": 1.0, "handbrake": false})
		hold(1.0)
		set_({"brake": 0.0})
		hold(1.2)
		pull_away(0.5)
		done(h + ": hill, lets go of the brake first", ["move_off_control/rollback/driving"] if h != "gears" else [])
		begin(h)
		set_({"clutch": 1.0, "gear": 1})
		hold(0.6)
		set_({"handbrake": false})
		clutch(0.0, 0.08)
		hold(1.5)
		var stalled: bool = not gb.running
		clutch(1.0, 0.2)
		hold(1.0)
		if not gb.running: gb.start()
		hold(1.0)
		pull_away()
		done("%s: clutch dropped with no gas (stalled: %s)" % [h, stalled], ["move_off_control/stall/driving"] if stalled else [])
		begin(h)
		drive_to(3)
		set_({"throttle": 0.0, "brake": 0.4})
		while car.speed > 0.02: tick()
		hold(1.0)
		stalled = not gb.running
		done("%s: stops in 3rd, clutch never down (stalled: %s)" % [h, stalled], ["control_clutch/stop/driving"] if stalled else [])
		begin(h)
		drive_to(4)
		clutch(1.0, 0.2)
		hold(6.0)
		clutch(0.0, 0.4)
		done(h + ": coasts 6 s, clutch down", ["control_gears/coast/driving"] if h != "gears" else [])
		begin(h)
		drive_to(4)
		while car.speed_mph < 29.0 and s < 600.0: tick()
		gear(gb.lever.top_gear)
		hold(4.0)
		done("%s: top gear at %.0f mph, engine still happy" % [h, car.speed_mph], [])
		begin(h)
		drive_to(2)
		gear(gb.lever.top_gear)
		hold(4.0)
		done(h + ": 2nd to top gear at 17 mph, engine struggles", ["control_gears/high/driving"] if h != "gears" else [])
		begin(h)
		pull_away(0.6)
		hold(2.0)
		while car.speed_mph < 26.0: tick()
		for i in 720:
			car.throttle = 0.35 if car.speed_mph < 26.0 else 0.1
			tick()
		done(h + ": stays in 1st at 26 mph", ["control_gears/stayed/driving"])
		begin(h)
		drive_to(4)
		while car.speed_mph < 29.0 and s < 600.0: tick()
		slope = 0.12
		set_({"throttle": 1.0})
		hold(5.0)
		done("%s: 4th up a 12%% hill, full gas, down to %.0f mph" % [h, car.speed_mph], ["control_gears/high/driving"])
		begin(h, 0.05)
		pull_away(0.3)
		set_({"throttle": 0.4})
		gear(gb.lever.top_gear)
		hold(5.0)
		done(h + ": 1st to top gear up a slope, engine struggles", ["control_gears/high/driving"])
		begin(h)
		drive_to(4)
		hold(4.0)
		gear(2, 0.15)
		hold(1.5)
		print("     (4th to 2nd: hardest slowing %.1f)" % car.accel)
		done(h + ": 4th to 2nd, clutch up quickly", ["control_gears/low/driving"] if h != "gears" else [])
		begin(h)
		drive_to(4)
		hold(1.0)
		set_({"throttle": 0.0, "brake": 0.3})
		while car.speed_mph > 14.0: tick()
		set_({"brake": 0.0})
		gear(2, 0.7)
		done(h + ": slows, then 4th to 2nd gently (skips one)", [])
		begin(h)
		set_({"clutch": 1.0, "gear": 1})
		hold(0.6)
		set_({"throttle": 0.8})
		clutch(0.0, 1.2)
		hold(2.0)
		# It crept against the handbrake, then stalled or drove on. Either way that is one mistake.
		done("%s: drives off with the handbrake on (moved %.1f m, stalled: %s)" % [h, s, not gb.running], ["move_off_control/handbrake/driving"])
		begin(h)
		set_({"clutch": 1.0, "gear": 1})
		hold(0.6)
		set_({"throttle": 1.0})
		clutch(0.0, 2.0)
		hold(3.0)
		done("%s: full gas against the handbrake (moved %.1f m, stalled: %s)" % [h, s, not gb.running], ["move_off_control/handbrake/driving"])
		for q in [[5, 16.0, "high"], [4, 16.0, "high" if h != "gears" else ""], [1, 16.0, "stayed"], [1, 9.0, ""], [2, 16.0, ""]]:
			begin(h)
			pull_away()
			for k in range(2, q[0] + 1): gear(k)
			while car.speed_mph < q[1] and s < 400.0: tick()
			for i in int(11.0 / DT):
				car.throttle = 0.25 if car.speed_mph < q[1] else 0.05
				tick()
			done("%s: 11 s in gear %d at %.0f mph" % [h, q[0], car.speed_mph], ["control_gears/%s/driving" % q[2]] if q[2] != "" else [])
	for wrong in [true, false]:
		begin("real")
		set_({"clutch": 1.0, "gear": 1})
		hold(0.6)
		set_({"handbrake": false})
		clutch(0.0, 0.08)
		hold(1.5)
		if not wrong: clutch(1.0, 0.2)
		gb.start()
		hold(2.0)
		if wrong:
			clutch(1.0, 0.2)
			gb.start()
			hold(1.5)
		pull_away()
		done("real: stalls, then starts in gear with the clutch " + ("up" if wrong else "down"), ["move_off_control/stall/driving"] + (["precautions/ingear/driving"] if wrong else []))
	print("GEAR RUN failed %d" % bad)
	quit(bad)
