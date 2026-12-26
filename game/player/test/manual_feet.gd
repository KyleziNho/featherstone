extends RefCounted
## Gear, handbrake and engine for a test driver that only knows the pedals: the level where the car works the clutch.

static func add(r: Dictionary, car: PlayerCar) -> Dictionary:
	var gb = car.gearbox
	if gb == null: return r
	var mph := absf(car.speed) * 2.237
	var up := [0.0, 11.0, 19.0, 29.0, 40.0]
	var g := 1
	for i in range(1, 5): if mph > up[i] - (4.0 if gb.gear > i else 0.0): g = i + 1
	r.gear = g
	r.clutch = 0.0
	r.handbrake = bool(gb.handbrake) and float(r.get("throttle", 0.0)) <= 0.0
	return r
