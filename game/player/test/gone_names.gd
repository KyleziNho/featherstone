extends SceneTree
## No script uses something that main.gd no longer has: every main.x, game.x and _main.x outside main.gd must exist there.
## godot --headless --xr-mode off --path game -s res://player/test/gone_names.gd
var n := 0
var bad := 0


func _initialize() -> void:
	var node: Node = load("res://player/main.gd").new()
	var has := {}
	for l in [node.get_property_list(), node.get_method_list(), node.get_signal_list()]: for x in l: has[str(x.name)] = true
	for k in node.get_script().get_script_constant_map(): has[str(k)] = true
	node.free()
	var used := RegEx.create_from_string("(?<![\\w.\\\"])_?(?:main|game)\\.([A-Za-z_]\\w*)")
	for folder in ["player", "player/test", "ui", "setup", "gearbox", "gearbox/test", "coach", "world"]:
		for f in DirAccess.get_files_at("res://" + folder):
			if not f.ends_with(".gd") or f == "main.gd": continue
			var text := FileAccess.get_file_as_string("res://%s/%s" % [folder, f])
			if not "main.tscn" in text and "/test" in folder: continue      # a make-believe game of its own
			var at := 0
			for line in text.split("\n"):
				at += 1
				if line.strip_edges().begins_with("#"): continue
				for m in used.search_all(line):
					var w := m.get_string(1)
					if w in ["gd", "tscn"]: continue
					n += 1
					if has.has(w) or '"%s" in ' % w in line: continue
					bad += 1
					print("FAIL %s/%s:%d uses main.%s, which is gone" % [folder, f, at, w])
	print("%s   %d uses read" % ["ok" if bad == 0 and n > 300 else "FAIL", n])
	print("BAD ", bad)
	quit(1 if bad or n <= 300 else 0)
