extends RefCounted
## Engine, clutch and gears. Pure numbers, no scene. Works out the car's speed along the road.
## Friction parts (clutch, brakes, dead engine) are solved together in small fixed-size steps,
## so 30, 72 and 90 fps give the same drive.

signal stalled
signal restarted

const S := preload("res://gearbox/spec.gd")
const STEP := 1.0 / 360.0
enum Help { GEARS, HELPED, REAL }

var help := Help.GEARS
var gear := 0
var running := true
var clutch := 0.0          ## pedal, 1 = down. In GEARS help it is worked for you
var handbrake := false
var hill_help := true      ## GEARS help only: holds the car on a hill until it pulls
var rpm: float:
	get: return _we * 60.0 / TAU
var load := 0.0            ## 0..1 how hard the engine works (sound)
var slip := 0.0            ## 0..1 clutch slipping (bite buzz)
var force := 0.0           ## N at the road from the engine, + = forwards
var grip := 0.0            ## 0..1 how much the clutch is holding
var lugging := false

var _we := S.IDLE * TAU / 60.0
var _go := 0.0
var _since := 9.0          ## s since a gear went in
var _crank := 0.0


func reset() -> void:
	gear = 0; running = true; clutch = 0.0; _we = S.IDLE * TAU / 60.0; _go = 0.0; _since = 9.0; _crank = 0.0; force = 0.0


func set_gear(g: int) -> void:
	if g != gear and g != 0: _since = 0.0
	gear = g


func start() -> void:
	if not running and _crank <= 0.0: _crank = 0.5


## How much the clutch holds at this pedal position. bite() is where it first takes the car.
func hold_at(pedal: float) -> float:
	var top := 0.88 if help == Help.HELPED else 0.66
	var low := 0.08 if help == Help.HELPED else 0.34
	var x := clampf((top - pedal) / (top - low), 0.0, 1.0)
	return x * x * (1.6 - 0.6 * x) if pedal > low else 1.0


func bite() -> float:
	return 0.66 if help == Help.HELPED else 0.58


func _auto(v: float, brake: float, h: float) -> float:
	_since += h
	if gear == 0 or not running: return 0.0
	var road: float = S.rpm_at(gear, v)
	var moving := v * signf(S.RATIO[gear]) > 0.0
	var c := 0.0
	if moving and road > 1150.0: c = 1.0
	else: c = pow(clampf((rpm - 850.0) / 1500.0, 0.0, 1.0), 1.5)
	# Rolling slowly with no pedals: walk along at idle, like a real car with the clutch up.
	if moving and absf(v) > 0.6 and brake < 0.05: c = maxf(c, 0.12)
	return c * smoothstep(0.0, 0.35, _since)


## v: m/s along the car (+ forwards). brake: m/s2 the foot brake can give. slope: m/s2 along the car
## from the hill, negative when facing up. Returns the new v.
func step(dt: float, v: float, throttle: float, brake: float, slope: float) -> float:
	var n := maxi(1, roundi(dt / STEP))
	var h := dt / n
	var k: float = S.RATIO[gear] * S.FINAL / S.WHEEL_R     # engine rad/s for each m/s
	var m: float = S.MASS + S.SPIN_MASS
	var pull := 0.0
	var worst := 0.0
	for i in n:
		_go = lerpf(_go, throttle, 1.0 - exp(-h / 0.06))
		if _crank > 0.0:
			_crank -= h
			if _crank <= 0.0:
				running = true
				_we = S.IDLE * 1.3 * TAU / 60.0
				restarted.emit()
		var r := rpm
		grip = _auto(v, brake, h) if help == Help.GEARS else hold_at(clutch) if gear != 0 else 0.0
		if help == Help.HELPED and clutch > 0.02: grip *= clampf((r - 480.0) / 250.0, 0.05, 1.0)
		var drag: float = S.drag(r)
		var te := 0.0
		load = 0.0
		if running:
			var a := pow(_go, 1.9)
			load = clampf((1.0 - exp(-3.2 * a / (r / 6400.0 + 0.08))) * 1.06, 0.0, 1.0)
			if help == Help.GEARS and (gear == 0 or _since < 0.25) and absf(v) > 1.5: load = minf(load, 0.12)
			load *= clampf((S.REDLINE + 60.0 - r) / 120.0, 0.0, 1.0)
			te = load * (S.torque(r) + drag) - drag
			var idle := clampf((S.IDLE - r) * 0.35, -drag, 85.0 if help == Help.HELPED else 48.0)
			te = maxf(te, idle)
			load = maxf(load, clampf(idle / 80.0, 0.0, 1.0))
			_we += (te * S.EFF if te > 0.0 else te) * h / S.ENGINE_I
		# Hill help only holds against the hill, and lets go as soon as the engine can pull.
		var stop := brake + (S.HANDBRAKE if handbrake else 0.0) + S.ROLL + S.AIR * v * v
		if help == Help.GEARS and hill_help and gear != 0 and v * signf(k) <= 0.02 and grip * S.CLUTCH_NM * absf(k) / m < absf(slope): stop += 4.0
		v += slope * h
		var cap := minf(grip * S.CLUTCH_NM, S.TRACTION * m / maxf(absf(k), 0.01)) * h if gear != 0 else 0.0
		var c_sum := 0.0; var b_sum := 0.0; var e_sum := 0.0
		var b_cap := stop * m * h
		var e_cap := (30.0 + drag) * h
		for j in 6:
			if cap > 0.0:
				var was := c_sum
				c_sum = clampf(c_sum + (_we - k * v) / (1.0 / S.ENGINE_I + k * k / m), -cap, cap)
				_we -= (c_sum - was) / S.ENGINE_I
				v += (c_sum - was) * k / m
			if not running:
				var was2 := e_sum
				e_sum = clampf(e_sum - _we * S.ENGINE_I, -e_cap, e_cap)
				_we += (e_sum - was2) / S.ENGINE_I
			var was3 := b_sum
			b_sum = clampf(b_sum - v * m, -b_cap, b_cap)
			v += (b_sum - was3) / m
		if absf(v) < 0.004 and absf(b_sum) < b_cap * 0.98: v = 0.0
		pull += c_sum * k / h / n
		worst = maxf(worst, absf(_we - k * v) * grip if gear != 0 else 0.0)
		if running and rpm < S.STALL and help != Help.GEARS:
			running = false
			stalled.emit()
		if not running and _we < 0.0 and gear == 0: _we = 0.0
		if running: _we = maxf(_we, 300.0 * TAU / 60.0 if help == Help.GEARS else 0.0)
	force = pull
	slip = clampf(worst / 60.0, 0.0, 1.0)
	lugging = running and gear != 0 and grip > 0.5 and rpm < 1100.0 and _go > 0.35
	return v


## Would this gear spin the engine past the red line?
func too_fast_for(g: int, v: float) -> bool:
	return g != 0 and S.rpm_at(g, v) > S.REDLINE + 300.0


## Lowest and highest gear that suit this speed: about 1300 to 4000 rpm. Advice only, E.
static func sensible(v: float) -> Vector2i:
	var lo := 1
	var hi := 1
	for g in range(1, S.TOP_GEAR + 1):
		if S.rpm_at(g, v) > 4000.0 and g < S.TOP_GEAR: lo = g + 1
		if S.rpm_at(g, v) > 1300.0: hi = g
	return Vector2i(lo, maxi(lo, hi))
