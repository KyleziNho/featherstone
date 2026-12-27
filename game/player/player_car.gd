class_name PlayerCar
extends CharacterBody3D
## Automatic hatchback. Origin is the middle of the car at road level, forward is -Z.
## Not a wheel-and-spring rigid body: the path comes from the steering geometry with a
## grip limit on top, so it cannot flip or jitter and goes exactly where it is pointed.
## steer: -1 full left .. +1 full right.

signal kerb(strength: float)
signal bumped(other: Object, speed: float)
signal gear_refused
signal gear_changed(gear: String)     ## P, R, N or D, however it was chosen
signal gear_needed(gear: String)      ## go was pressed in P or N: ask for the lever
signal indicator_cancelled            ## it switched itself off after a turn

var throttle := 0.0
var brake := 0.0
var steer := 0.0
var gear := "D"             ## P, R, N or D. Change it with set_gear()
var reverse: bool:          ## the way the car will go, also while it is in Park
	get: return _way == "R"
	set(v): _set_way("R" if v else "D")
var hold: bool:             ## in Park. Go lets it out again unless lever_first is on
	get: return gearbox.parked() if gearbox else gear == "P"
	set(v):
		if gearbox:
			if v: gearbox.rest()
			return
		if v != (gear == "P"): _change("P" if v else _way)
var lever_first := false    ## hands are there to work the lever, so the trigger waits for them (a while)
var indicator := 0
var look_target := ""       ## from the head: "", left, right, rear, shoulder_l, shoulder_r
var head_yaw := 0.0         ## degrees right of straight ahead
var head_pitch := 0.0       ## degrees above straight ahead
var look_ok := false        ## true once this player's own glances are measured, or with flat look keys
var hands := -1             ## 0 to 2 hands on the wheel; -1 = thumbstick, keyboard or pad
var speed_mph: float:
	get: return absf(speed) * Feel.MPH

var speed := 0.0            ## m/s along the car, negative when reversing
var accel := 0.0
var lateral_accel := 0.0
var yaw_rate := 0.0
var enabled := true         ## false = parked (menus)
var body_scale := 1.0
var world: Node = null
var input: DriveInput
var mirrors_bad := {}       ## mirror -> why it is no use, from game/setup. {} = all fine
var adjusting := false      ## a mirror or the wheel is being set, standing still
var gearbox: Node = null    ## the manual car (manual_gearbox.gd). null = automatic

var body: Node3D            ## cockpit, camera and mirrors hang here
var _drive := 0.0
var _brk := 0.0
var _cruise := 0.0          ## speed the go pedal is asking for
var _creep := 0.0           ## 0 to 1, builds when the brake comes off
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _vy := 0.0
var _body := Vector2.ZERO   ## extra pitch, roll
var _body_v := Vector2.ZERO
var _body_old := Vector2.ZERO
var _wheel_h: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wheel_slow: Array[float] = [0.0, 0.0, 0.0, 0.0]   ## the same heights, a moment ago
var _wheel_ok := false
var _kerb_quiet := 0.0
var _wheel_tar := [false, false, false, false]    ## has been on tarmac for a moment
var _wheel_off := [0.0, 0.0, 0.0, 0.0]            ## seconds since it was on anything else
var _bump_quiet := 0.0
var _peak := 0.0            ## indicator self-cancel
var _ind_dir := 0
var _ind_from := 0.0        ## how far the wheel was already turned that way when it went on
var _ind_turned := 0.0      ## how far the car has turned that way since, radians
const CANCEL_SMALL := 30.0  ## degrees of wheel, with the car clearly turning a corner
const CANCEL_TURNED := 0.35 ## 20 degrees of road
const CANCEL_BIG := 60.0    ## degrees of wheel that are a turn whatever the car did
const CANCEL_BACK := 0.5
const CANCEL_BACK_KEYS := 0.2     ## taps on keys go up and down all through a corner
var _ray: PhysicsRayQueryParameters3D
var _way := "D"             ## R or D, kept while in P or N
var _rest := false          ## out of P with no foot on the brake: stay put until a pedal is used
var _braked := false
var _ask := 0.0             ## seconds of go while waiting for the lever
var _ease := 1.0            ## softens a pedal that was already down when the gear went in

const WHEELS := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]


func _init() -> void:
	name = "PlayerCar"
	add_to_group("player_car")
	collision_layer = 2
	collision_mask = 1 | 4
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Feel.HALF_WIDTH * 2.0, 0.95, Feel.HALF_LENGTH * 2.0)
	cs.shape = box
	cs.position.y = 0.88       # floor of the box clears kerbs and speed humps
	add_child(cs)
	process_priority = -10
	body = Node3D.new()
	body.name = "Body"
	body.top_level = true
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(body)
	input = DriveInput.new()
	input.car = self
	add_child(input)
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = 1


func reset_to(t: Transform3D) -> void:
	var f := -t.basis.z
	_yaw = atan2(-f.x, -f.z)
	speed = 0.0; accel = 0.0; yaw_rate = 0.0; lateral_accel = 0.0
	velocity = Vector3.ZERO
	_drive = 0.0; _brk = 0.0; _cruise = 0.0; _creep = 0.0; _vy = 0.0
	throttle = 0.0; brake = 0.0; steer = 0.0
	_body = Vector2.ZERO; _body_v = Vector2.ZERO
	_way = "D"; _rest = false; _ask = 0.0; _ease = 1.0; _change("D")
	indicator = 0; _ind_dir = 0; _peak = 0.0
	input.reset()
	if gearbox: gearbox.reset()
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), t.origin)
	_wheel_ok = false
	if is_inside_tree():
		_settle()
	_body_old = Vector2.ZERO
	reset_physics_interpolation()
	if is_inside_tree(): body.global_transform = global_transform


func _settle() -> void:
	var g := _ground(0.0, true)
	global_position.y = g.x
	_pitch = g.y
	_roll = g.z
	_vy = 0.0
	_apply_basis()


func _apply_basis() -> void:
	global_basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)


func forward() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw))


func toggle_reverse() -> void:
	if gearbox:                      # same button, other job
		gearbox.toggle_handbrake()
		return
	if speed_mph > Feel.GEAR_CHANGE_MPH:
		gear_refused.emit()
		return
	_shift("D" if reverse else "R")


## True when the car is rolling too fast for this gear.
func refuses(g: String) -> bool:
	var v := speed * Feel.MPH
	match g:
		"P": return absf(v) > Feel.GEAR_CHANGE_MPH
		"R": return v > Feel.GEAR_CHANGE_MPH
		"D": return v < -Feel.GEAR_CHANGE_MPH
	return false


## The gear selector. False, with gear_refused, when the car is rolling too fast for it.
func set_gear(g: String) -> bool:
	if g == gear: return true
	if refuses(g):
		gear_refused.emit()
		return false
	_shift(g)
	return true


func _shift(g: String) -> void:
	if gear == "P":
		_rest = input.brake < 0.1
		_braked = false
		if input.throttle > 0.05: _ease = 0.0
	if g in ["R", "D"]: _way = g
	elif absf(speed) < 0.3: _way = "D"
	_change(g)


func _set_way(w: String) -> void:
	_way = w
	if gear in ["R", "D"]: _change(w)


func _change(g: String) -> void:
	if g == gear: return
	gear = g
	_ask = 0.0
	if g == "P": _rest = false
	gear_changed.emit(g)


## Go in P or N. Keys, a pad and the test robot just drive off. With hands in a headset the lever
## is asked for first, and slides over by itself if go is held, so nobody is ever stuck.
func _leave_rest(dt: float) -> void:
	var go := throttle > 0.05 and brake < 0.1
	if gear in ["P", "N"]:
		if not go:
			_ask = 0.0
			return
		var to := _way if gear == "P" or refuses("D") else "D"
		if lever_first and input.go_by_hand:
			if _ask == 0.0: gear_needed.emit(to)
			_ask += dt
			throttle = 0.0
			if _ask < Feel.LEVER_WAIT: return
			_ease = 0.0
		_way = to
		_change(to)
	elif _rest:
		if brake > 0.2: _braked = true
		if go or (_braked and brake < 0.1): _rest = false


func set_robot(d: Variant) -> void:
	input.set_robot(d)


func _on_tarmac(hit: Dictionary) -> bool:
	if hit.is_empty() or not hit.collider is CollisionObject3D or hit.shape < 0: return false
	var c: CollisionObject3D = hit.collider
	return str(c.shape_owner_get_owner(c.shape_find_owner(hit.shape)).name).begins_with("c_road")


## Returns height, pitch, roll of the road under the four wheels.
func _ground(dt: float, snap := false) -> Vector3:
	var space := get_world_3d().direct_space_state
	var b := Basis(Vector3.UP, _yaw)
	var base := global_position
	var jump := 0.0
	_ray.exclude = [get_rid()]
	for i in 4:
		var w: Vector2 = WHEELS[i]
		var p := base + b * Vector3(w.x * Feel.TRACK * 0.5, 0.0, w.y * Feel.WHEELBASE * 0.5)
		_ray.from = p + Vector3.UP * (3.0 if snap else 0.7)
		_ray.to = p + Vector3.DOWN * (12.0 if snap else 2.0)
		var hit := space.intersect_ray(_ray)
		var h := _wheel_h[i] if _wheel_ok else base.y
		if not hit.is_empty():
			h = hit.position.y
		elif world and world.has_method("height_at"):
			h = world.height_at(p)
		if _wheel_ok and dt > 0.0:
			_wheel_slow[i] = lerpf(_wheel_slow[i] + speed * dt * sin(_pitch), h, 1.0 - exp(-dt / Feel.KERB_MEMORY))
			# A hill or a dip in the tarmac is no kerb: this wheel must be on something else, or just have left it.
			var tar := _on_tarmac(hit)
			if not tar or not _wheel_tar[i]: jump = maxf(jump, absf(h - _wheel_slow[i]))
			if tar: _wheel_off[i] += dt
			else: _wheel_off[i] = 0.0
			_wheel_tar[i] = _wheel_off[i] > Feel.KERB_MEMORY
		else:
			_wheel_slow[i] = h
		_wheel_h[i] = h
	_wheel_ok = true
	if jump > Feel.KERB_STEP * 0.5 and _kerb_quiet > 0.0: _kerb_quiet = maxf(_kerb_quiet, 0.1)   # still the same bump
	if jump > Feel.KERB_STEP and absf(speed) > 0.3 and _kerb_quiet <= 0.0:
		_kerb_quiet = 0.2
		kerb.emit(clampf(jump / 0.12, 0.25, 1.0) * clampf(absf(speed) / 5.0, 0.35, 1.0))
	var mean := (_wheel_h[0] + _wheel_h[1] + _wheel_h[2] + _wheel_h[3]) * 0.25
	var pitch := atan2((_wheel_h[0] + _wheel_h[1] - _wheel_h[2] - _wheel_h[3]) * 0.5, Feel.WHEELBASE)
	var roll := atan2((_wheel_h[1] + _wheel_h[3] - _wheel_h[0] - _wheel_h[2]) * 0.5, Feel.TRACK)
	return Vector3(mean, clampf(pitch, -0.35, 0.35), clampf(roll, -0.25, 0.25))


func _physics_process(dt: float) -> void:
	input.sample(dt)
	if gearbox: gearbox.before(dt)
	throttle = input.throttle if enabled else 0.0
	brake = input.brake if enabled else 1.0
	if gear == "P" or gear == "N" or _rest: _leave_rest(dt)
	if gear == "P" or _rest: brake = maxf(brake, 0.6)
	_ease = minf(_ease + dt / 1.5, 1.0) if throttle > 0.05 else 1.0
	throttle *= _ease
	steer = move_toward(steer, clampf(input.steer, -1.0, 1.0), (Feel.STEER_RATE_WHEEL if input.source == "vr" and input.vr_wheel_live else Feel.STEER_RATE) * dt)
	_self_cancel(dt)
	_kerb_quiet -= dt
	_bump_quiet -= dt

	# Pedals have a little weight behind them.
	_drive = lerpf(_drive, pow(throttle, Feel.GO_CURVE), 1.0 - exp(-dt / Feel.GO_LAG))
	_cruise = lerpf(_cruise, Feel.cruise(throttle) if throttle > 0.0 else 0.0, 1.0 - exp(-dt / Feel.GO_LAG))
	_brk = lerpf(_brk, Feel.brake_bite(brake), 1.0 - exp(-dt / Feel.BRAKE_LAG))
	var dir := -1.0 if reverse else 1.0
	var v := speed * dir            # speed in the chosen direction, never below zero
	var old := v
	var top := (Feel.REVERSE_MAX_MPH if reverse else Feel.TOP_MPH) / Feel.MPH
	var pull := minf(Feel.DRIVE_ACCEL, Feel.POWER_PER_KG / maxf(v, 1.0)) * _drive
	pull *= clampf((_cruise - v) / Feel.CRUISE_EASE, 0.0, 1.0)
	if reverse: pull *= Feel.REVERSE_SCALE
	pull *= clampf((top - v) * 1.5, 0.0, 1.0)
	if gear == "N": pull = 0.0
	var braking := brake > Feel.BRAKE_HOLD
	# A light foot on the brake makes it creep slower, as in a real automatic: that is how it is parked.
	var creep_v := Feel.CREEP_MPH / Feel.MPH * clampf(1.0 - brake / Feel.CREEP_BRAKE, 0.0, 1.0)
	if braking:
		pull *= 0.15                # a foot on the brake wins
	_creep = move_toward(_creep, clampf(1.0 - brake / Feel.CREEP_BRAKE, 0.0, 1.0), dt / Feel.CREEP_RISE)
	if gear == "N": _creep = 0.0
	if v < creep_v:
		pull = maxf(pull, Feel.CREEP_ACCEL * _creep * clampf((creep_v - v) * 1.4, 0.0, 1.0))
	var stop := Feel.BRAKE_MAX * _brk
	# The last moment of a gentle stop eases off, as a good driver does. A hard stop does not.
	if v < Feel.BRAKE_SETTLE_MS and brake < 0.75:
		stop *= lerpf(1.0, Feel.BRAKE_SETTLE, (1.0 - v / Feel.BRAKE_SETTLE_MS) * clampf((0.75 - brake) / 0.2, 0.0, 1.0))
	if brake < Feel.CREEP_BRAKE and gear != "N": stop *= clampf((v - creep_v) / 0.25, 0.0, 1.0)
	stop += Feel.AIR * v * v
	if v > creep_v:
		stop += (Feel.COAST + Feel.COAST_PER_MS * v) * clampf((v - _cruise) / 1.5, 0.0, 1.0)     # engine drag, once the pedal asks for less than this
	elif gear == "N": stop += Feel.COAST
	v += (pull - 9.81 * sin(_pitch) * dir) * dt
	v = move_toward(v, 0.0, stop * dt)
	# Hill hold: the car never rolls against the gear it is in.
	if v < 0.0 or ((braking and creep_v <= 0.0 or not enabled) and v < 0.015): v = 0.0
	if gearbox: v = gearbox.step(dt, speed, Feel.BRAKE_MAX * _brk, _pitch) * dir     # engine, clutch, hills and stopping all come from there
	accel = lerpf(accel, (v - old) / dt * dir, 1.0 - exp(-dt / 0.04))
	speed = v * dir

	# Steering geometry, softened by speed and by the grip left over from braking.
	var vv := speed * speed
	var curve := tan(steer * Feel.MAX_ROAD_WHEEL) / Feel.WHEELBASE / (1.0 + Feel.UNDERSTEER * vv)
	var grip := Feel.LATERAL_GRIP * sqrt(maxf(0.15, 1.0 - pow(accel / 9.5, 2.0)))
	var want := vv * curve
	if absf(want) > grip * 0.75:       # washes wide smoothly, no snap
		var over := absf(want) / grip - 0.75
		curve = signf(want) * grip * (0.75 + 0.25 * tanh(over / 0.25)) / vv
	yaw_rate = lerpf(yaw_rate, -speed * curve, 1.0 - exp(-dt / Feel.YAW_LAG))
	if absf(speed) < 0.02: yaw_rate = 0.0
	lateral_accel = -yaw_rate * speed   # + = turning right

	_move(dt)

	var g := _ground(dt)
	var k := Feel.HEAVE_FREQ
	var climb := speed * sin(_pitch)
	var y := global_position.y
	_vy += (k * k * (g.x - y) - 2.0 * Feel.HEAVE_DAMP * k * (_vy - climb)) * dt
	global_position.y = clampf(y + _vy * dt, g.x - 0.10, g.x + 0.12)
	var tl := 1.0 - exp(-dt / Feel.TILT_LAG)
	_pitch = lerpf(_pitch, g.y, tl)
	_roll = lerpf(_roll, g.z, tl)
	_apply_basis()
	velocity = forward() * speed + Vector3.UP * climb

	# Body lean, for weight. Nose dips under braking; leans out of a bend.
	var goal := Vector2(accel * Feel.BODY_PITCH, lateral_accel * Feel.BODY_ROLL) * body_scale
	var bf := Feel.BODY_FREQ
	_body_old = _body
	_body_v += ((goal - _body) * bf * bf - _body_v * 2.0 * Feel.BODY_DAMP * bf) * dt
	_body += _body_v * dt


## Everything you sit in is placed once per drawn frame, between physics steps. The cockpit and
## the headset hang from the same node, so they can never shake against each other.
func _process(_dt: float) -> void:
	var lean := _body_old.lerp(_body, Engine.get_physics_interpolation_fraction())
	var t := get_global_transform_interpolated()
	body.global_transform = Transform3D(t.basis.orthonormalized() * Basis.from_euler(Vector3(lean.x, 0.0, lean.y)), t.origin)


func _move(dt: float) -> void:
	# Turn about the rear axle: rotate, then move the centre along the arc.
	var half := Feel.WHEELBASE * 0.5
	var rear := global_position - forward() * half
	var mid := _yaw + yaw_rate * dt * 0.5
	var step := Vector3(-sin(mid), 0.0, -cos(mid)) * speed * dt
	var new_yaw := _yaw + yaw_rate * dt
	var motion := rear + step + Vector3(-sin(new_yaw), 0.0, -cos(new_yaw)) * half - global_position
	motion.y = 0.0
	if motion.length_squared() < 1e-12:
		return
	_yaw = new_yaw
	_apply_basis()
	var hit := move_and_collide(motion, false, 0.02)
	if not hit:
		return
	var o: Object = hit.get_collider_shape()
	if o is Node and str(o.name).begins_with("c_road"):      # a step where two pieces of road meet is no crash
		global_position += hit.get_remainder()
		return
	var n := hit.get_normal()
	n.y = 0.0
	if n.length() < 0.3:
		return
	n = n.normalized()
	var facing := forward().dot(n)
	var into := -facing * speed
	if into > 0.0:
		if _bump_quiet <= 0.0:
			_bump_quiet = 0.5
			bumped.emit(hit.get_collider(), into)
		speed *= clampf(1.0 - absf(facing) * 1.05, 0.0, 1.0)
	var rest := hit.get_remainder().slide(n)
	rest.y = 0.0
	move_and_collide(rest * 0.8, false, 0.02)


## Like the cam behind a real wheel: after a clear turn towards the signal, it clicks off as the wheel comes back,
## at half of the furthest it was turned. Measured on the wheel, not on what the road wheels make of it at speed:
## that waited until it was nearly straight. A small turn (lane change, gentle bend) is not enough, as in many
## real cars: then the driver cancels it.
func _self_cancel(dt: float) -> void:
	var wheel := Feel.steer_to_wheel(steer, absf(speed))
	if indicator != input.indicator:
		indicator = input.indicator
		_ind_dir = indicator
		_ind_from = maxf(wheel * _ind_dir, 0.0)
		_peak = _ind_from
		_ind_turned = 0.0
	if indicator == 0 or input.robot_owns_indicator():
		return
	var s := wheel * _ind_dir
	_peak = maxf(_peak, s)
	_ind_turned = maxf(_ind_turned - yaw_rate * _ind_dir * dt, 0.0)
	var clear := (_peak > CANCEL_SMALL and _ind_turned > CANCEL_TURNED) or (_peak > CANCEL_BIG and _peak - _ind_from > CANCEL_SMALL)
	if clear and s < _peak * (CANCEL_BACK if input.source == "vr" else CANCEL_BACK_KEYS):
		input.indicator = 0
		indicator = 0
		indicator_cancelled.emit()
