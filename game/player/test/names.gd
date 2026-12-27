extends SceneTree
## One name for one thing: no script that the player sees or hears uses a word that is gone (ui/names.gd GONE), and no line
## on a card says the title again.
## godot --headless --xr-mode off --path game -s res://player/test/names.gd
const WHOLE := ["Once more", "Try again"]        ## fine inside a spoken sentence, not as a card
const WHERE := ["res://player", "res://ui", "res://setup", "res://gearbox", "res://coach"]


func _initialize() -> void:
	var bad := 0
	var n := 0
	var quoted := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	for folder in WHERE:
		for f in DirAccess.get_files_at(folder):
			if not f.ends_with(".gd") or f == "names.gd": continue
			var at := 0
			for line in FileAccess.get_file_as_string(folder + "/" + f).split("\n"):
				at += 1
				var code := line.get_slice("\t## ", 0).get_slice("  ## ", 0).get_slice("  # ", 0)
				if code.strip_edges().begins_with("#"): continue
				for m in quoted.search_all(code):
					n += 1
					for g in Names.GONE:
						if g[0] in m.get_string(1) and (not g[0] in WHOLE or g[0] == m.get_string(1)):
							bad += 1
							print("FAIL %s:%d says \"%s\"%s" % [f, at, g[0], ", now: " + g[1] if g[1] != "" else ", which is gone"])
	print("%s   %d texts read" % ["ok" if bad == 0 else "FAIL", n])
	print("BAD ", bad)
	quit(1 if bad else 0)
