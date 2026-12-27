class_name TestEnd
extends Logger
## A test always ends by itself. A script error in a test kills the routine that would have called quit(), and the program
## then ran for hours. main.gd puts this in when the game was started by a test script (-s): an error in the test itself
## ends it at once, and nothing runs longer than --limit=<minutes> (20).
var tree: SceneTree
var over := false


static func watch(t: SceneTree, minutes: float) -> void:
	var e := TestEnd.new()
	e.tree = t
	OS.add_logger(e)
	var timer := Timer.new()
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.wait_time = 1.0
	timer.ignore_time_scale = true
	timer.autostart = true
	var t0 := Time.get_ticks_msec()
	timer.timeout.connect(func():
		if e.over: e._stop("a script error in the test")
		elif Time.get_ticks_msec() - t0 > minutes * 60000.0: e._stop("longer than %d minutes" % minutes))
	t.root.add_child.call_deferred(timer)


func _stop(why: String) -> void:
	print("FAIL the test did not end by itself: ", why)
	print("BAD 1")
	tree.quit(98)


func _log_error(_function: String, file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, traces: Array[ScriptBacktrace]) -> void:
	if type != ERROR_TYPE_SCRIPT: return
	if "/test" in file or traces.any(func(b): return b.get_frame_count() > 0 and "/test" in b.get_frame_file(b.get_frame_count() - 1)): over = true
