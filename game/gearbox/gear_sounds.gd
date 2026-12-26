extends Node3D
## Clunk, grind, stall cough and starter, made in code. Engine note stays in car_audio.gd.
const RATE := 22050
var _p := {}


static func _wav(secs: float, f: Callable) -> AudioStreamWAV:
	var b := PackedByteArray(); var n := int(RATE * secs); b.resize(n * 2)
	for i in n: b.encode_s16(i * 2, int(clampf(f.call(float(i) / RATE), -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.data = b
	return w


func _ready() -> void:
	_add("in", -9.0, _wav(0.09, func(t): return (sin(TAU * 140.0 * t) * 0.6 + randf_range(-0.4, 0.4)) * exp(-t * 55.0)))
	_add("out", -16.0, _wav(0.06, func(t): return (sin(TAU * 210.0 * t) * 0.5 + randf_range(-0.3, 0.3)) * exp(-t * 80.0)))
	_add("grind", -11.0, _wav(0.24, func(t): return (signf(sin(TAU * 92.0 * t)) * 0.35 + randf_range(-0.45, 0.45)) * (0.6 + 0.4 * sin(TAU * 31.0 * t)) * sin(PI * t / 0.24)))
	_add("stall", -8.0, _wav(0.55, func(t): return tanh(sin(TAU * (30.0 - 20.0 * t) * t) * 3.0) * 0.6 * exp(-t * 5.0)))
	_add("start", -11.0, _wav(0.5, func(t): return (sin(TAU * 95.0 * t) * 0.3 + randf_range(-0.2, 0.2)) * (0.55 + 0.45 * sin(TAU * 11.0 * t)) * minf(t * 20.0, 1.0)))
	_add("ratchet", -14.0, _wav(0.16, func(t): return randf_range(-0.7, 0.7) * exp(-fmod(t, 0.045) * 160.0)))


func _add(id: String, db: float, w: AudioStreamWAV) -> void:
	var a := AudioStreamPlayer.new(); a.stream = w; a.volume_db = db; add_child(a); _p[id] = a


func play(id: String) -> void:
	if _p.has(id): _p[id].play()
