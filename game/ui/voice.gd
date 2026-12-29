class_name Voice
extends Node
## Speaks lines with the computer's own voice, a British one if it has it. Captions show either way.
## Starting a line with Windows' voice stops the game for 50 to 90 ms. So Play.bat makes a sound file of each line beforehand,
## with that same voice, on this computer only (voice_lines.gd lists them, make-voice.ps1 makes them). A line without a file
## is spoken as before, and noted for the next time.

const DIR := "user://voice"
const RATE := 1.05
const VOLUME := 80

var on := true
var keep := true                  ## note lines that have no file yet
var loud := VOLUME
var clips := {}                   ## name -> AudioStreamWAV, filled by _load while the game starts
var _voice := ""
var _player: AudioStreamPlayer
var _thread: Thread
var _lock := Mutex.new()
var _pen := Mutex.new()          ## for the file, so that speaking never waits for the disk
var _stop := false
var _heard := {}
## What was asked for and has not been heard to the end: {text, kind, t}. The first one is being spoken.
var queue: Array = []
var talking := func() -> bool: return _player != null and _player.playing or not _rest.is_empty() or DisplayServer.tts_is_speaking()      ## tests put their own voice here
var start: Callable = _say
var stop: Callable = _cut
var _rest: Array = []            ## the sentences of this line still to play, when it is put together from several files
var _clock := 0.0
var _began := -1.0               ## when the first one was started, -1 = not yet
const STALE := 9.0               ## seconds: a direction that waited longer is not worth saying any more


func _ready() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH): return
	for lang in ["en_GB", "en"]:
		var v := DisplayServer.tts_get_voices_for_language(lang)
		if v.size() > 0:
			_voice = v[0]
			break
	if _voice == "": return
	_player = AudioStreamPlayer.new()
	_player.process_mode = Node.PROCESS_MODE_ALWAYS       # Windows' voice does not stop for a pause either
	_player.finished.connect(_sentence)
	add_child(_player)
	_thread = Thread.new()
	_thread.start(_load, Thread.PRIORITY_LOW)


func _exit_tree() -> void:
	_stop = true
	if _thread and _thread.is_started(): _thread.wait_to_finish()


## The file name holds the voice and the words: other words, or another voice, is another file. Same rule in make-voice.ps1.
static func clip_name(voice: String, text: String) -> String: return ("%s|%.2f|%d|%s" % [voice, RATE, VOLUME, text]).md5_text()


## On its own thread, so that no frame waits for the disk.
func _load() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	if FileAccess.get_file_as_string(DIR + "/voice.txt") != _voice:
		var f := FileAccess.open(DIR + "/voice.txt", FileAccess.WRITE)
		if f: f.store_string(_voice)
	for q in FileAccess.get_file_as_string(DIR + "/heard.txt").split("\n", false):
		_lock.lock(); _heard[q] = true; _lock.unlock()
	for q in DirAccess.get_files_at(DIR):
		if _stop: return
		if q.get_extension() != "wav": continue
		var s := AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(DIR + "/" + q))
		if s == null or s.get_length() < 0.1: continue
		_lock.lock(); clips[q.get_basename()] = s; _lock.unlock()
		OS.delay_msec(2)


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
func _cut() -> void:
	_rest.clear()
	_player.stop()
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


## The file made beforehand, or Windows' voice when there is none.
func _say(text: String) -> void:
	_rest = _files(text)
	if not _rest.is_empty():
		_sentence()
		return
	DisplayServer.tts_speak(text, _voice, loud, 1.0, RATE)
	_note(text)


## The whole line, else each of its sentences, else nothing. "Look behind. Mostly through the back window." needs no file of its own.
func _files(text: String) -> Array:
	var out := []
	_lock.lock()
	var whole: AudioStreamWAV = clips.get(clip_name(_voice, text))
	if whole: out = [whole]
	else:
		for q in sentences(text):
			var one: AudioStreamWAV = clips.get(clip_name(_voice, q), clips.get(clip_name(_voice, q.trim_suffix("."))))
			if one == null: out = []; break
			out.append(one)
	_lock.unlock()
	return out


static func sentences(text: String) -> Array:
	var cut := RegEx.create_from_string("(?<=[.?!]) +(?=[A-Z0-9])").sub(text, "\n", true)
	return Array(cut.split("\n", false))


func _sentence() -> void:
	if _rest.is_empty(): return
	_player.stream = _rest.pop_front()
	_player.volume_db = linear_to_db(maxf(loud, 0.001) / VOLUME)
	_player.play()


func _note(text: String) -> void:
	_lock.lock()
	var new := keep and not _heard.has(text) and _heard.size() < 300 and not text.contains("\n")
	if new: _heard[text] = true
	_lock.unlock()
	if new: WorkerThreadPool.add_task(_write.bind(text))


func _write(text: String) -> void:
	_pen.lock()
	var path := DIR + "/heard.txt"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(text)
		f.close()
	_pen.unlock()
