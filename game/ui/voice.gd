class_name Voice
extends Node
## Speaks lines with the computer's own voice, a British one if it has it. Captions show either way.

var on := true
var _voice := ""


func _ready() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH): return
	for lang in ["en_GB", "en"]:
		var v := DisplayServer.tts_get_voices_for_language(lang)
		if v.size() > 0:
			_voice = v[0]
			return


func available() -> bool:
	return _voice != ""


func speak(text: String) -> void:
	if on and _voice != "":
		DisplayServer.tts_stop()
		DisplayServer.tts_speak(text, _voice, 80, 1.0, 1.05)


func hush() -> void:
	if _voice != "": DisplayServer.tts_stop()
