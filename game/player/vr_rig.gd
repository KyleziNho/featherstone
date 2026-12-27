class_name VRRig
extends Node3D
## Headset, controllers and the grab wheel. Lives inside the cockpit, so its space is the car's.
## The game runs flat when no headset answers.
##
## PSVR2 Sense on SteamVR: neither OpenXR nor Godot 4.8 has a PSVR2 profile. SteamVR's remapping
## file for playstation_vr2_sense copies Oculus Touch (first choice) or Index (second) inputs on
## to the Sense controller, so the action map offers those two. From Touch that gives:
##   Square = X (left ax)   Triangle = Y (left by)   Cross = A (right ax)   Circle = B (right by)
##   L1/R1 = grip   L2/R2 = trigger   Options = left menu   Create = nothing (never used here)

signal action(name: String)        ## ind_left, ind_right, reverse, recentre, menu, retry, ok
signal pose_ready
signal status_changed

const EYE := Vector3(0.36, 1.20, 0.10)
const SEAT_MIN := Vector3(-0.12, -0.2, -0.3)
const SEAT_MAX := Vector3(0.12, 0.2, 0.08)      ## the headrest is 0.30 behind the eyes: any further and the head is in it

var active := false
var input: DriveInput
var car: PlayerCar
var wheel_pivot: Node3D            ## its -Z looks away from the driver, +Y is the top of the wheel
var drive := HandDrive.new()       ## wheel, thumbstick, pedals and recording: hand_drive.gd
var grab: WheelGrab:
	get: return drive.grab
	set(g):
		drive.grab = g
		if controls: controls.grab = g
var stick_only: bool:              ## no-grab option
	get: return drive.stick_only
	set(on): drive.stick_only = on
var menu_open := false
var setup_node: Node               ## game/setup/setup.gd: hands on the mirrors and the steering column
var seat := Vector3.ZERO           ## player's own seat adjustment
var low := Vector3.ZERO            ## this car's seat against the automatic's: see fit()
var _headroom := SEAT_MAX.y

var origin: XROrigin3D
var camera: Camera3D
var hands: Array[XRController3D] = []
var aims: Array[XRController3D] = []
var gloves: Array[HandModel] = []
var areas: TouchAreas              ## what can be touched, how big it is, and its glow
var presence: HandPresence         ## draws the hands, fades lost ones, says which controller to wake
var controls: HandControls         ## gear selector and indicator stalk; signals for all three items
var cockpit: Cockpit:
	set(c):
		cockpit = c
		wheel_pivot = c.pivot
		if controls: controls.cockpit = c
var hints: HandHints               ## what L1, R1, L2 and R2 do, until each has been used
var _wait_up := false              ## the pull that chose a card must not drive the car. The brake always works
var lever_wanted := false          ## mock test: choose D with the lever before the trigger drives
var stalk_touch := StalkTouch.new()    ## signalling with an open hand
var spare := SpareBrake.new()      ## which controller is off, and a brake for the right hand when it is the left
var seat_watch := SeatWatch.new()  ## when to put the eyes back in the seat by itself
var _rim_flip: Array[float] = [1.0, 1.0]

var why_flat := ""
var runtime := "none"
var headset := ""
var profile := ["none", "none"]
var focused := false
var refresh := 0.0

var _xr: OpenXRInterface
var _sim := false                  ## poses and buttons come from code (tests)
var sim_state := {}
var _menu_down := 0.0
var _menu_was := false
var _measure := 0.0
var _frames := 0


func setup(p_car: PlayerCar, simulate := false, force_flat := false) -> void:
	car = p_car
	input = car.input
	_sim = simulate
	_xr = XRServer.find_interface("OpenXR") as OpenXRInterface
	if force_flat: why_flat = "Flat screen was chosen"
	elif _xr == null: why_flat = "This build has no OpenXR"
	elif not _xr.is_initialized() and not _xr.initialize(): why_flat = "No headset answered (is SteamVR on?)"
	else: active = true
	if active:
		_start_xr()
	if active: drive.recorder = DriveRecorder.new()
	if active or _sim:
		_build_xr()
	else:
		camera = Camera3D.new()
		camera.name = "FlatCamera"
		camera.fov = 66.0
		add_child(camera)
		camera.position = EYE
	camera.near = 0.05
	camera.cull_mask &= ~(1 << 17)       # arrows that only mirrors show
	camera.far = 1500.0
	camera.current = true
	input.vr_on = active or _sim
	areas = TouchAreas.new(self)
	add_child(areas)
	if controls: controls.areas = areas


func _start_xr() -> void:
	var vp := get_viewport()
	vp.use_xr = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var info := _xr.get_system_info()
	print("VR system info: ", info)
	runtime = "%s %s" % [info.get("XRRuntimeName", "OpenXR"), info.get("XRRuntimeVersion", "")]
	headset = str(info.get("OpenXRSystemName", ""))
	_xr.session_focussed.connect(func():
		focused = true
		_read_refresh()
		status_changed.emit())
	_xr.session_visible.connect(func():
		focused = false
		status_changed.emit())
	_xr.session_begun.connect(_read_refresh)
	_xr.session_stopping.connect(func(): get_tree().quit())
	_xr.pose_recentered.connect(func(): recentre())
	XRServer.tracker_added.connect(func(_n, _t): _read_profiles())
	XRServer.tracker_updated.connect(func(_n, _t): _read_profiles())


func _read_refresh() -> void:
	refresh = _xr.get_display_refresh_rate()
	if refresh >= 60.0:
		Engine.physics_ticks_per_second = clampi(roundi(refresh), 72, 120)
	print("VR refresh ", refresh, " physics ", Engine.physics_ticks_per_second)


func _build_xr() -> void:
	presence = HandPresence.new()
	add_child(presence)
	gloves = presence.models
	controls = HandControls.new(car, grab)
	controls.pulse = pulse
	hints = HandHints.new()
	add_child(hints)
	controls.grabbed.connect(func(_item, i): hints.use("hold%d" % i))
	origin = XROrigin3D.new()
	add_child(origin)
	origin.current = active
	camera = XRCamera3D.new() if active else Camera3D.new()
	origin.add_child(camera)
	if _sim:
		camera.position = Vector3(0.0, 1.2, 0.0)
		camera.fov = 80.0
	for i in 2:
		var side := "left_hand" if i == 0 else "right_hand"
		# Godot renames the action map's "grip_pose" and "aim_pose" to "grip" and "aim" on the tracker
		# (openxr_interface.cpp). Asking for the long names finds nothing: buttons work, no hands.
		for pose in ["grip", "aim"]:
			var c := XRController3D.new()
			if active:
				c.tracker = side
				c.pose = pose
			origin.add_child(c)
			if pose == "grip":
				hands.append(c)
				c.button_pressed.connect(_pressed.bind(i))
				c.profile_changed.connect(func(_r): _read_profiles())
			else:
				aims.append(c)


func _read_profiles() -> void:
	for i in 2:
		var t := XRServer.get_tracker("left_hand" if i == 0 else "right_hand") as XRPositionalTracker
		var p := t.profile if t else ""
		profile[i] = p.trim_prefix("/interaction_profiles/") if p != "" else "none"
	print("VR controllers: left ", profile[0], ", right ", profile[1])
	status_changed.emit()


## True when both controllers have been gone for a while. Short drop-outs do not count.
func no_controllers() -> bool:
	return presence != null and presence.asleep[0] and presence.asleep[1]


## The end of the first finger you see, in the world.
func fingertip(i: int) -> Vector3:
	return gloves[i].tip.global_position


## Up to four short lines for the dash screen.
func status_lines() -> PackedStringArray:
	if not active:
		return ["VR: OFF", why_flat, "Playing on the flat screen"]
	var l: PackedStringArray = ["VR: ON" if focused else "VR: ON, waiting for headset", "Runtime: " + runtime]
	if profile[0] == "none" and profile[1] == "none":
		l.append("Controllers: none found. Press PS on both")
	elif profile[0] == profile[1]:
		l.append("Controllers: " + profile[0])
	else:
		l.append("Left: %s  Right: %s" % profile)
	l.append("Go %.2f  Brake %.2f  Grip %.1f / %.1f" % [trigger(1), trigger(0), grip(0), grip(1)])
	l.append("%s  %d fps" % [headset, Engine.get_frames_per_second()])
	return l


## Put the eyes at the driver's eye point, facing straight ahead, whatever the head is doing now.
func recentre() -> void:
	if origin == null: return
	origin.transform = recentre_transform(camera.transform, eye())
	seat_watch.done()


static func recentre_transform(head: Transform3D, eye: Vector3) -> Transform3D:
	var f := -head.basis.z
	if Vector2(f.x, f.z).length() < 0.2:      # looking at the floor or the roof
		f = head.basis.y * (1.0 if f.y < 0.0 else -1.0)
	var yaw := atan2(-f.x, -f.z)
	return Transform3D(Basis.IDENTITY, eye) * Transform3D(Basis(Vector3.UP, yaw), head.origin).affine_inverse()


## Where the eyes belong. The flat screen has no seat to move.
func eye() -> Vector3: return EYE + low + (seat.min(_seat_max()) if origin else Vector3.ZERO)


func _seat_max() -> Vector3: return Vector3(SEAT_MAX.x, _headroom, SEAT_MAX.z)


## After a change of car: the head, the resting hands and the seat's limits move to its driver's seat.
func fit() -> void:
	var before := eye()
	low = cockpit.low()
	_headroom = cockpit.headroom()
	if origin: origin.position += eye() - before
	else: camera.position = eye()
	if presence: presence.fit(low)


func move_seat(d: Vector3) -> void:
	var before := eye()
	seat = (seat + d).clamp(SEAT_MIN, _seat_max())
	if origin: origin.position += eye() - before


func _pressed(button: String, hand: int) -> void:
	spare.touched(hand)
	match button:
		"ax_button": action.emit("ok" if menu_open else ("ind_left" if hand == 0 else "ind_right"))
		"by_button":
			if hand == 0:
				recentre()
				action.emit("recentre")
			else: action.emit("back" if menu_open else "reverse")
		"primary_click":
			action.emit("menu" if hand == 0 else "repeat")    # left: spare way in if Options is not passed on


## Is the headset on a head in the seat? {} when there is no headset to ask about.
func head_now() -> Dictionary:
	var far := (origin.transform * camera.position).distance_to(eye())
	if _sim: return {"on": sim_state.worn, "seen": sim_state.get("head", true), "far": far} if sim_state.has("worn") else {}
	if not active or not seat_watch.centred: return {}
	var head := XRServer.get_tracker("head") as XRPositionalTracker
	var pose := head.get_pose("default") if head else null
	return {"on": _xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED, "seen": pose != null and pose.has_tracking_data, "far": far}


func on_stick() -> bool: return stick_only or drive.on_stick
func grip(i: int) -> float: return sim_state.get("grip", [0.0, 0.0])[i] if _sim else hands[i].get_float("grip")
func trigger(i: int) -> float: return sim_state.get("trigger", [0.0, 0.0])[i] if _sim else hands[i].get_float("trigger")
func stick(i: int) -> Vector2: return sim_state.get("stick", [Vector2.ZERO, Vector2.ZERO])[i] if _sim else hands[i].get_vector2("primary")
func tracked(i: int) -> bool: return sim_state.get("tracked", [true, true])[i] if _sim else hands[i].get_has_tracking_data()


func pulse(i: int, freq: float, amp: float, secs: float) -> void:
	if active: hands[i].trigger_haptic_pulse("haptic", freq, amp, secs, 0.0)


func pulse_both(freq: float, amp: float, secs: float) -> void:
	pulse(0, freq, amp, secs)
	pulse(1, freq, amp, secs)


func _process(dt: float) -> void:
	if origin == null: return
	if active:
		# Tell the compositor where the car is this very frame, not last physics step.
		XRServer.world_origin = origin.global_transform
		if refresh <= 0.0 and focused: _measure_rate(dt)
		if not focused and _xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED:
			focused = true          # the signal came before we were listening
			_read_refresh()
			status_changed.emit()
		# The head can start at exactly zero in seated space, so ask for tracking, not position.
		var head := XRServer.get_tracker("head") as XRPositionalTracker
		var pose := head.get_pose("default") if head else null
		var here := _xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED
		if seat_watch.update(camera.transform, pose != null and pose.has_tracking_data, here, menu_open, (origin.transform * camera.position).distance_to(eye()), dt):
			recentre()
			print("VR recentred by itself, head at ", camera.position.snapped(Vector3.ONE * 0.01))
			pose_ready.emit()
		_menu_hold(dt)
	_hands(dt)


## SteamVR may not tell us the refresh rate, so time the first seconds and pick 90 or 120.
func _measure_rate(dt: float) -> void:
	_measure += dt
	_frames += 1
	if _measure > 4.0:
		var fps := _frames / _measure
		refresh = 120.0 if fps > 105.0 else 90.0
		Engine.physics_ticks_per_second = int(refresh)
		print("VR measured ", snappedf(fps, 0.1), " fps, physics ", refresh)
		status_changed.emit()


func _menu_hold(dt: float) -> void:
	var down := hands[0].is_button_pressed("menu_button") or hands[1].is_button_pressed("menu_button")
	if down:
		_menu_down += dt
		if _menu_down > 0.7 and _menu_down - dt <= 0.7: action.emit("retry")
	elif _menu_was and _menu_down <= 0.7:
		action.emit("menu")
	if not down: _menu_down = 0.0
	_menu_was = down


var _glitch: Array[HandGlitch] = [HandGlitch.new(), HandGlitch.new()]
func _hands(dt: float) -> void:
	var pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]     # in the wheel's space
	var at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # in the car's space
	var grips: Array[float] = [0.0, 0.0]
	var sticks: Array[Vector2] = [stick(0), stick(1)]
	var seen: Array[bool] = [false, false]
	var to_car := global_transform.affine_inverse()
	var wheel := to_car * wheel_pivot.global_transform if wheel_pivot else Transform3D.IDENTITY
	var to_wheel := wheel.affine_inverse()
	for i in 2:
		seen[i] = tracked(i)
		at[i] = _glitch[i].update(to_car * hands[i].global_position, seen[i], dt)
		pos[i] = to_wheel * at[i]
		grips[i] = 0.0 if menu_open else grip(i)
	presence.watch(seen, dt, focused or _sim, menu_open)
	if menu_open: _wait_up = true
	elif trigger(1) < 0.1 and sticks[1].y < 0.2: _wait_up = false
	if menu_open: controls.let_go()
	else:
		controls.resting.stalk_gap = StalkTouch.gap_of(self)
		controls.aim_at(to_wheel)
		controls.fallback(at, pos, grips, seen, dt, not stick_only and not drive.thumb_busy(sticks))
		if setup_node: setup_node.hands(at, grips, seen, dt)
		if car.gearbox: car.gearbox.vr_hands(self, grips, dt)        # left hand on the gear lever or the handbrake
		controls.update(at, pos, grips, seen, dt, not stick_only)
	# Steering, pedals, the feel in the hands and the 10 Hz recording: all in hand_drive.gd.
	drive.update(pos, grips, [grip(0), grip(1)], [trigger(0), trigger(1)], sticks, seen, dt, car, menu_open, pulse, input.flat_steer(), controls.auto or controls.rest)
	if _wait_up: input.vr_go = 0.0
	if car.gearbox: car.gearbox.vr_pedals(self)
	stalk_touch.update(self, 1.0 if controls.resting.on[0] else grip(0), dt)
	spare.update(self, dt)
	input.vr_brake = drive.foot.update(input.vr_brake, dt)
	if drive.foot.buzz and car.speed_mph > 5.0: pulse(1 if drive.thumb.brake > 0.5 else 0, 70.0, 0.35, 0.08)
	input.vr_go = ThumbPedals.one_foot(input.vr_go, input.vr_brake)
	_nobody(seen, dt)
	controls.finish()
	# A hand on the lever decides; otherwise only a mock test asks for it, and only if a hand can reach it.
	car.lever_first = controls.holding("selector") or (lever_wanted and not stick_only and cockpit != null and cockpit.selector != null and (seen[0] or seen[1]))
	for i in 2:
		if menu_open: presence.pointing[i] = grip(i) < 0.5
		_place_hand(i, to_car * hands[i].global_transform, wheel, seen[i], dt)
	hints.update(self, menu_open)


var stopping := 0.0               ## both controllers are lost: headset_off.gd brings the car to a stand with this much brake
var _wheel_was := 0.0
func _nobody(seen: Array[bool], dt: float) -> void:
	if seen[0] or seen[1]: _wheel_was = grab.angle
	if stopping <= 0.0 or menu_open: return
	input.vr_go = 0.0                 # a trigger that nobody can see stays where it was: 33 mph into a wall on 27 December
	input.vr_brake = stopping
	# In a corner the steering stays as they had it. On a straight a few degrees would lead off the road.
	var to := _wheel_was * smoothstep(10.0, 30.0, absf(_wheel_was))
	grab.follow(move_toward(grab.angle, to, 200.0 * dt))
	input.vr_wheel = Feel.wheel_to_steer(grab.angle, absf(car.speed))
	input.vr_wheel_live = true


## On the controller, or snapped on to whatever the hand is holding.
func _place_hand(i: int, free: Transform3D, wheel: Transform3D, seen: bool, dt: float) -> void:
	var on := "wheel" if grab.held[i] else controls.held[i]
	var side := -1.0 if i == 0 else 1.0           # where the back of the hand is
	var t := free
	if setup_node and setup_node.holds(i):
		on = "selector"
		t = global_transform.affine_inverse() * setup_node.glove(i)
	elif car.gearbox and car.gearbox.holds(i):
		on = "selector"
		t = global_transform.affine_inverse() * car.gearbox.glove_transform()
	else: match on:
		"wheel":
			# On the bit of rim it took, turning with the wheel, wherever the real hand has drifted to.
			var out := grab.rim_point(i).normalized()
			var along := out.cross(Vector3.BACK)
			# Thumb the way the real one points; chosen once, so the hand never flips over.
			if grab.just_grabbed[i]: _rim_flip[i] = 1.0 if (wheel.basis.inverse() * free.basis.z).dot(along) >= 0.0 else -1.0
			var z := along * _rim_flip[i]
			t = wheel * Transform3D(Basis(Vector3.BACK.cross(z), Vector3.BACK, z), out * grab.radius + Vector3(0, 0, 0.004))
		"selector":      # palm down over the top
			t = Transform3D(Basis(Vector3.UP * side, Vector3.BACK, Vector3(side, 0, 0)), cockpit.knob() + Vector3(0, 0.012, 0.012))
		"stalk":
			t = Transform3D(free.basis.orthonormalized(), cockpit.stalk_point(0.85))
	presence.place(i, t, on, seen, grip(i), trigger(i) * 0.6, dt)

## Pointer for menus: [origin, direction] in world space.
func pointer(i: int) -> Array:
	var a := aims[i]
	return [a.global_position, -a.global_basis.z]
