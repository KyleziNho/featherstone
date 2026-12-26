extends "res://player/test/manual_route.gd"
## Which lines said out loud on a mock test have no sound file? Drives as manual_route.gd does, with the same options.
## Make the list first: ui/voice_lines.gd. Without --from it starts at the very beginning, with the safety question.
##   godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/voice_coverage.gd -- --manual --mute --nosave --flat --from=60 --to=2500
class Ear extends Voice:
	var all := []
	func _ready() -> void: pass
	func hush() -> void: pass
	func speak(text: String, _kind := "") -> void: if on: all.append(text)

var ear: Ear


func _tick() -> void:
	if ear == null and main != null and main.voice != null:
		ear = Ear.new()
		main.add_child(ear)
		main.voice = ear
	super()


func _done(how: String) -> void:
	var have := {}
	for q in FileAccess.get_file_as_string("user://voice/lines.txt").split("\n", false): have[q] = true
	var none := ear.all.filter(func(q): return not have.has(q))
	print("SPOKEN ", ear.all.size(), "  without a sound file ", none.size(), "  (list has ", have.size(), ")")
	for q in none: print("NO FILE ", q)
	for q in ear.all: print("HEARD ", q)
	super(how)
