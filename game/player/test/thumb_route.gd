extends "res://player/test/manual_route.gd"
## The same careful driver with the right thumb as its only foot: every bit of go and brake goes through the made-up
## controller's right thumbstick, the rig and the thumb pedals. Triggers and grips are never touched; two hands rest on the rim.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/thumb_route.gd -- --simvr --manual --mute --nosave --from=700 --to=1900
var hardest := 0.0; var harsh := 0.0; var harsh_max := 0.0; var was := 0.0; var used := 0.0; var top := 0.0; var pushes := 0


static func stick_for(pedal: float, flat: float) -> float:
	if pedal <= 0.0: return 0.0
	var a := 0.0; var b := 1.0
	for k in 20:
		var m := (a + b) * 0.5
		if ThumbPedals.curve(m, flat) < pedal: a = m
		else: b = m
	return ThumbPedals.DEAD + (ThumbPedals.FULL - ThumbPedals.DEAD) * b


func _pedals(r: Dictionary, dt: float) -> void:
	super(r, dt)
	var rig: Node = main.rig
	var st: Dictionary = rig.sim_state
	var go: float = r.throttle; var stop: float = r.brake
	var y := -stick_for(stop, ThumbPedals.STOP_FLAT) if stop > 0.0 else stick_for(go, ThumbPedals.GO_FLAT)
	st.trigger = [0.0, 0.0]; st.grip = [0.0, 0.0]; st.tracked = [true, true]
	st.stick = [Vector2.ZERO, Vector2(0.0, y)]
	for i in 2: rig.hands[i].global_position = main.cockpit.pivot.global_transform * (Vector3(-0.16 if i == 0 else 0.16, 0.095, 0.03))
	r.throttle = car.input.vr_go
	r.brake = car.input.vr_brake
	if y != 0.0: pushes += 1
	used = maxf(used, r.throttle); top = maxf(top, r.brake)
	var a: float = (was - car.speed) / dt; was = car.speed
	hardest = maxf(hardest, a)
	harsh = harsh + dt if a > 6.0 and car.speed_mph > 5.0 else 0.0
	harsh_max = maxf(harsh_max, harsh)


func _done(how: String) -> void:
	print("THUMB ONLY ticks with the thumb down ", pushes, "  most go %.2f  most brake %.2f  hardest braking %.1f m/s2  longest harsh %.2f s  hands resting " % [used, top, hardest, harsh_max], main.rig.grab.held)
	super(how)