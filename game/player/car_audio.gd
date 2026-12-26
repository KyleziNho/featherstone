class_name CarAudio
extends Node3D
## Engine, tyre noise, indicator clicks and bumps, all made in code (no files needed).

const RATE := 22050
var car: PlayerCar
var _engine: AudioStreamPlayer
var _road: AudioStreamPlayer
var _strain: AudioStreamPlayer
var _one := {}
var _rpm := 850.0


static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(samples.size() * 2)
	for i in samples.size():
		b.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w


func _player(w: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = db
	add_child(p)
	return p


func setup(p_car: PlayerCar) -> void:
	car = p_car
	seed(7)
	var s := PackedFloat32Array()
	s.resize(RATE)
	# Whole numbers of cycles in one second, so the loop has no click.
	for i in RATE:
		var t := float(i) / RATE
		var x := 0.0
		for h in [[28, 0.5], [56, 0.8], [84, 0.25], [112, 0.35], [168, 0.14], [224, 0.08]]:
			x += sin(TAU * h[0] * t + h[0] * 0.7) * h[1]
		s[i] = tanh(x * 0.7) * 0.6 * (0.93 + 0.07 * sin(TAU * 14.0 * t))
	_engine = _player(_wav(s, true), -20.0)
	var n := PackedFloat32Array()
	n.resize(RATE * 2)
	var a := 0.0
	for i in n.size():
		a = lerpf(a, randf_range(-1, 1), 0.07)
		n[i] = a * 1.6
	for i in 2000:       # blend the ends
		n[n.size() - 2000 + i] = lerpf(n[n.size() - 2000 + i], n[i], i / 2000.0)
	_road = _player(_wav(n, true), -60.0)
	_one.tick = _player(_burst(0.012, 2100.0, 0.5), -14.0)
	_one.tock = _player(_burst(0.014, 1500.0, 0.5), -15.0)
	_one.kerb = _player(_burst(0.13, 62.0, 0.9), -5.0)
	_one.bump = _player(_burst(0.30, 48.0, 1.0), -2.0)
	_one.good = _player(_chime([660.0, 880.0, 1320.0]), -14.0)
	_one.pick = _player(_burst(0.03, 900.0, 0.4), -18.0)
	_one.grab = _player(_burst(0.06, 330.0, 1.0), -7.0)      # a hand takes the wheel, lever or stalk
	_one.drop = _player(_burst(0.03, 210.0, 0.6), -15.0)
	_one.mark = _player(_chime([520.0, 390.0]), -20.0)
	_one.horn = _player(_tone([415.0, 523.0], 0.45), -9.0)
	_one.wash = _player(_noise(0.8, 0.25), -20.0)
	_one.window = _player(_noise(0.9, 0.05), -10.0)
	# An engine that labours: a slow, heavy judder.
	var j := PackedFloat32Array()
	j.resize(RATE)
	for i in RATE:
		var t := float(i) / RATE
		j[i] = tanh((sin(TAU * 38.0 * t) + 0.6 * sin(TAU * 76.0 * t + 0.4)) * 1.6) * 0.6 * pow(0.5 + 0.5 * sin(TAU * 9.0 * t), 1.5)
	_strain = _player(_wav(j, true), -80.0)
	_strain.play()
	_engine.play()
	_road.play()


static func _burst(secs: float, freq: float, amp: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * secs) + 200)
	for i in s.size():
		var t := float(i) / RATE
		var env := minf(t / 0.001, 1.0) * exp(-t / (secs * 0.35))
		s[i] = (sin(TAU * freq * t) * 0.7 + randf_range(-1, 1) * 0.3) * env * amp
	return _wav(s, false)


static func _tone(notes: Array, secs: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * secs))
	for i in s.size():
		var t := float(i) / RATE
		var x := 0.0
		for n in notes: x += tanh(sin(TAU * n * t) * 2.5)
		s[i] = x * 0.4 * minf(minf(t, secs - t) / 0.02, 1.0)
	return _wav(s, false)


static func _noise(secs: float, bright: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * secs))
	var a := 0.0
	for i in s.size():
		var t := float(i) / s.size()
		a = lerpf(a, randf_range(-1, 1), bright)
		s[i] = a * sin(PI * t)
	return _wav(s, false)


static func _chime(notes: Array) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(RATE * 0.9))
	for i in s.size():
		var t := float(i) / RATE
		for k in notes.size():
			var u := t - k * 0.11
			if u > 0.0: s[i] += sin(TAU * notes[k] * u) * exp(-u * 6.0) * 0.3
	return _wav(s, false)


func play(id: String, strength := 1.0) -> void:
	if not _one.has(id): return
	var p: AudioStreamPlayer = _one[id]
	if not p.has_meta("db"): p.set_meta("db", p.volume_db)
	p.volume_db = float(p.get_meta("db")) + linear_to_db(clampf(strength, 0.05, 1.0))
	p.play()


func _process(dt: float) -> void:
	if car == null: return
	var v := absf(car.speed)
	# A pretend gearbox, for the sound only.
	var goal := 850.0
	var low := 0.0
	for hi in [5.5, 10.0, 15.5, 22.0, 40.0]:
		if v < hi:
			goal = lerpf(950.0 if low == 0.0 else 1450.0, 2500.0, (v - low) / (hi - low))
			break
		low = hi
	goal = maxf(850.0, goal) + car.throttle * 700.0
	_rpm = lerpf(_rpm, goal, 1.0 - exp(-dt * 5.0))
	_engine.pitch_scale = clampf(_rpm / 1000.0, 0.5, 4.0)
	_engine.volume_db = lerpf(-23.0, -13.0, clampf(car.throttle * 0.7 + v / 60.0, 0.0, 1.0))
	if car.gearbox:
		_rpm = car.gearbox.rpm
		_engine.pitch_scale = clampf(_rpm / 1000.0, 0.1, 7.0)
		_engine.volume_db = lerpf(-23.0, -13.0, clampf(car.gearbox.load * 0.7 + _rpm / 14000.0, 0.0, 1.0)) if _rpm > 150.0 else -80.0
	var hard: float = car.gearbox.labour if car.gearbox else 0.0
	_strain.volume_db = lerpf(-34.0, -11.0, hard) if hard > 0.01 else -80.0
	_strain.pitch_scale = clampf(_rpm / 1800.0, 0.6, 1.6)
	_road.volume_db = linear_to_db(clampf(v / 30.0, 0.0001, 1.0)) - 14.0
	_road.pitch_scale = clampf(0.6 + v / 25.0, 0.6, 2.0)
