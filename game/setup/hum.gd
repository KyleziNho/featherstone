extends RefCounted
## The quiet whirr of a mirror motor, made here so there is no file to load.
static func wave() -> AudioStreamWAV:
	var n := 11025
	var d := PackedByteArray(); d.resize(n * 2)
	var r := RandomNumberGenerator.new(); r.seed = 4
	var soft := 0.0
	for i in n:
		var t := i / 22050.0
		soft = lerpf(soft, r.randf_range(-1, 1), 0.2)
		var fade := minf(1.0, minf(i, n - i) / 400.0)        # the noise only: the tones fit the loop exactly
		var v := 0.32 * sin(TAU * 118.0 * t) + 0.20 * sin(TAU * 236.0 * t) + 0.10 * sin(TAU * 710.0 * t) * (0.7 + 0.3 * sin(TAU * 24.0 * t)) + soft * 0.12 * fade
		d.encode_s16(i * 2, int(clampf(v, -1, 1) * 20000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = 22050; w.data = d
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = n
	return w
