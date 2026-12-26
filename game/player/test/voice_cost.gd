extends SceneTree
## Cutting off a spoken line must not freeze the game, and the next line must still be heard to its end. Silent. Needs a window.
##   godot --xr-mode off --resolution 640x360 -s res://player/test/voice_cost.gd
var log := []
var bad := 0


func _initialize() -> void: _go()


func _check(ok: bool, what: String, more := "") -> void:
	if not ok: bad += 1
	print("ok   " if ok else "FAIL ", what, "  ", more)


func _cut(voice: Voice, text: String) -> float:
	var t := Time.get_ticks_usec()
	voice.speak(text)
	return (Time.get_ticks_usec() - t) / 1000.0


func _go() -> void:
	var voice := Voice.new()
	root.add_child(voice)
	voice.loud = 0
	for e in [[DisplayServer.TTS_UTTERANCE_STARTED, "started"], [DisplayServer.TTS_UTTERANCE_ENDED, "ended"], [DisplayServer.TTS_UTTERANCE_CANCELED, "cut off"]]:
		DisplayServer.tts_set_utterance_callback(e[0], func(_id): log.append(e[1]))
	await create_timer(1.0).timeout
	if not voice.available(): print("no voice on this computer: nothing tested"); quit(1); return
	_cut(voice, "At the roundabout, turn right, third exit. Check your mirrors, then signal.")
	await create_timer(1.5).timeout
	_check(DisplayServer.tts_is_speaking(), "a line is being spoken")
	var took := _cut(voice, "Turn left at the end of the road.")
	_check(took < 3.0, "cutting it off for the next line", "%.2f ms" % took)
	await create_timer(5.0).timeout
	_check(log == ["started", "cut off", "started", "ended"], "the old line went, the new one was heard to its end", str(log))
	voice.speak("At the roundabout, turn right, third exit. Check your mirrors, then signal.")
	await create_timer(1.0).timeout
	voice.hush()
	await create_timer(0.3).timeout
	_check(not DisplayServer.tts_is_speaking(), "hush makes it quiet")
	var worst := 0.0
	for i in 120:
		worst = maxf(worst, _cut(voice, "At the roundabout, turn right, third exit. Check your mirrors."))
		for k in 1 + randi() % 20: await process_frame
	_check(worst < 3.0, "120 more", "longest %.2f ms" % worst)
	log.clear()
	voice.speak("Pull up on the left.")
	await create_timer(4.0).timeout
	_check(log.slice(-2) == ["started", "ended"], "and it still speaks", str(log))
	print("BAD ", bad)
	quit(bad)
