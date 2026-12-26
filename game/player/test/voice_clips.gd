extends SceneTree
## Spoken lines from sound files: do they start without stopping the game, and is each one heard to its end? Silent. Needs a window,
## and the files: run ui/voice_lines.gd and ui/make-voice.ps1 first.
##   godot --xr-mode off --resolution 640x360 -s res://player/test/voice_clips.gd
var A := ""                       ## two directions from today's list, so that new words do not break this
var B := ""
var bad := 0


func _initialize() -> void: _go()


func _check(ok: bool, what: String, more := "") -> void:
	if not ok: bad += 1
	print("ok   " if ok else "FAIL ", what, "  ", more)


func _worst(n: int) -> float:
	var worst := 0
	var l := Time.get_ticks_usec()
	for i in n:
		await process_frame
		var q := Time.get_ticks_usec()
		worst = maxi(worst, q - l)
		l = q
	return worst / 1000.0


## The longest frame around the start of a line: the call itself and the second after it. Middle of five.
func _start_cost(f: Callable) -> float:
	var all := []
	for i in 5:
		DisplayServer.tts_pause(); DisplayServer.tts_stop(); DisplayServer.tts_resume()
		await _worst(40)
		var t := Time.get_ticks_usec()
		f.call()
		var call_ms := (Time.get_ticks_usec() - t) / 1000.0
		all.append(maxf(call_ms, await _worst(60)))
	all.sort()
	return all[2]


func _go() -> void:
	await process_frame
	for q in FileAccess.get_file_as_string("user://voice/lines.txt").split("\n", false):
		if q.length() < 25 or q.length() > 60: continue
		if A == "": A = q
		elif B == "": B = q
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	var voice := Voice.new()
	voice.loud = 0
	var t0 := Time.get_ticks_usec()
	await _worst(60)
	t0 = Time.get_ticks_usec()
	root.add_child(voice)
	print("start of Voice: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	if not voice.available(): print("no voice on this computer: nothing tested"); quit(1); return
	var loading := await _worst(5)
	while voice._thread.is_alive(): loading = maxf(loading, await _worst(5))
	var bytes := 0
	for k in voice.clips: bytes += voice.clips[k].data.size()
	print("voice ", voice._voice.get_file(), "  sound files ", voice.clips.size(), "  %.0f MB  longest frame while loading %.1f ms  output: %s" % [bytes / 1e6, loading, AudioServer.output_device])
	_check(voice.clips.has(Voice.clip_name(voice._voice, A)) and voice.clips.has(Voice.clip_name(voice._voice, B)), "the examiner's lines have files")
	if bad: voice.free(); quit(1); return
	await _worst(60)
	var none := await _start_cost(func(): pass)
	var before := await _start_cost(func(): DisplayServer.tts_speak(A, voice._voice, 0, 1.0, Voice.RATE))
	DisplayServer.tts_pause(); DisplayServer.tts_stop(); DisplayServer.tts_resume()
	var after := await _start_cost(func(): voice.speak(A))
	print("longest frame: saying nothing %.1f ms, Windows' voice %.1f ms, sound file %.1f ms" % [none, before, after])
	_check(after < none + 5.0, "starting a line does not stop the game")
	# Heard to the end, in full.
	voice._player.finished.connect(func(): set_meta("end", Time.get_ticks_msec()))
	for text in [A, B]:
		set_meta("end", 0)
		var t := Time.get_ticks_msec()
		voice.speak(text)
		var long: float = voice._player.stream.get_length()
		await create_timer(long + 0.6).timeout
		var took: float = (int(get_meta("end")) - t) / 1000.0
		_check(int(get_meta("end")) > 0 and absf(took - long) < 0.25, "heard to its end: " + text, "%.2f s of %.2f s" % [took, long])
	voice.speak(A)
	await create_timer(0.7).timeout
	voice.speak(B)
	set_meta("end", 0)
	_check(voice._player.stream == voice.clips[Voice.clip_name(voice._voice, B)] and voice._player.playing, "the newest line wins")
	await create_timer(voice._player.stream.get_length() + 0.6).timeout
	_check(int(get_meta("end")) > 0, "and is heard to its end")
	# Two directions close together, and a word from the car between them: both directions whole, one after the other.
	# Timed by what is playing each frame: a line that starts at once after another gets no "finished" signal.
	var played := {}
	var order := []
	voice.speak(A, "direction")
	var from := Time.get_ticks_msec()
	var was := from
	var said := false
	var clip_a: AudioStreamWAV = voice.clips[Voice.clip_name(voice._voice, A)]
	var clip_b: AudioStreamWAV = voice.clips[Voice.clip_name(voice._voice, B)]
	while Time.get_ticks_msec() - from < (clip_a.get_length() + clip_b.get_length() + 1.5) * 1000.0:
		await process_frame
		var now := Time.get_ticks_msec()
		if voice._player.playing:
			var c := voice._player.stream
			if order.is_empty() or order[-1] != c: order.append(c)
			played[c] = played.get(c, 0.0) + (now - was) / 1000.0
		was = now
		if not said and now - from > 500:
			said = true
			voice.speak(B, "direction")
			voice.speak("Turn left.")
	_check(order == [clip_a, clip_b] and absf(played[clip_a] - clip_a.get_length()) < 0.15 and absf(played[clip_b] - clip_b.get_length()) < 0.15 and voice.queue.is_empty(),
		"two directions close together: both heard whole, in order", "%.2f of %.2f s, %.2f of %.2f s" % [played.get(clip_a, 0.0), clip_a.get_length(), played.get(clip_b, 0.0), clip_b.get_length()])
	voice.speak(A)
	paused = true
	await create_timer(0.3).timeout
	_check(voice._player.playing, "it goes on when the game is paused, as Windows' voice does")
	paused = false
	voice.hush()
	_check(not voice._player.playing, "hush makes it quiet")
	voice.on = false
	voice.speak(A)
	_check(not voice._player.playing and not DisplayServer.tts_is_speaking(), "voice off: nothing is said")
	voice.on = true
	var odd := "Turn left, but in other words %d." % randi()
	voice.speak(odd)
	await create_timer(0.5).timeout
	_check(DisplayServer.tts_is_speaking() and not voice._player.playing, "a line without a file is still spoken")
	_check(FileAccess.get_file_as_string("user://voice/heard.txt").contains(odd), "and noted for the next time")
	voice.speak(A)
	await create_timer(0.2).timeout
	_check(not DisplayServer.tts_is_speaking() and voice._player.playing, "a file cuts off Windows' voice too")
	voice.hush()
	print("BAD ", bad)
	voice.free()
	quit(bad)