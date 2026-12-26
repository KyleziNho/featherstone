class_name Voice
extends Node
## Speaks lines with the computer's own voice, a British one if it has it. Captions show either way.

var on := true
var loud := 80
var _voice := ""
## What was asked for and has not been heard to the end: {text, kind, t}. The first one is being spoken.
var queue: Array = []
var talking := func() -> bool: return DisplayServer.tts_is_speaking()      ## tests put their own voice here
var start := func(text: String): DisplayServer.tts_speak(text, _voice, loud, 1.0, 1.05)
var stop: Callable = _cut
var _clock := 0.0
var _began := -1.0               ## when the first one was started, -1 = not yet
const STALE := 9.0               ## seconds: a direction that waited longer is not worth saying any more


func _ready() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH): return
	for lang in ["en_GB", "en"]:
		var v := DisplayServer.tts_get_voices_for_language(lang)
		if v.size() > 0:
			_voice = v[0]
			return


func available() -> bool:
	return _voice != ""


## direction: the examiner. It is always heard to the end: the next direction waits, a car message meanwhile is only
## shown, and after a safety message it is said again from the start. "now": safety, at once. "": the newest wins.
func speak(text: String, kind := "") -> void:
	if not on or _voice == "": return
	var directing := queue.any(func(q): return q.kind == "direction")
	if kind == "" and directing: return
	if kind != "direction":
		if _began >= 0.0: stop.call()
		_began = -1.0
		queue = queue.filter(func(q): return q.kind == "direction")
		queue.push_front({"text": text, "kind": kind, "t": _clock})
	else:
		if not directing and not queue.is_empty() and queue[0].kind != "now":
			stop.call(); queue.clear(); _began = -1.0
		queue.append({"text": text, "kind": kind, "t": _clock})
	_next()


## Stopping a line that is being spoken freezes the whole game for 0.2 s on Windows. Paused first, it takes 0.1 ms
## (test/voice_cost.gd). Never from another thread: that crashes the engine.
static func _cut() -> void:
	if not DisplayServer.tts_is_speaking(): return
	DisplayServer.tts_pause()
	DisplayServer.tts_stop()
	DisplayServer.tts_resume()


func hush() -> void:
	queue.clear()
	_began = -1.0
	if _voice != "": stop.call()


func _process(dt: float) -> void:
	_clock += dt
	if queue.is_empty(): return
	# A moment for the computer to begin, then it is finished when it is silent.
	if _began >= 0.0 and _clock - _began > 0.4 and not talking.call():
		queue.pop_front()
		_began = -1.0
	_next()


func _next() -> void:
	if _began >= 0.0: return
	while not queue.is_empty() and _clock - queue[0].t > STALE: queue.pop_front()
	if queue.is_empty(): return
	_began = _clock
	start.call(queue[0].text)
