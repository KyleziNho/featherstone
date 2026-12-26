extends SceneTree
## Which manual-car wiring does this copy have? Says what to run next. Changes nothing.
## godot --headless --path game -s res://gearbox/test/which.gd
func _initialize() -> void:
	var text := {}
	for dir in ["res://player", "res://ui"]:
		for f in DirAccess.get_files_at(dir): if f.ends_with(".gd"): text[dir.path_join(f)] = FileAccess.get_file_as_string(dir.path_join(f))
	var m: String = text["res://player/main.gd"]; var c: String = text["res://player/player_car.gd"]; var r: String = text["res://player/vr_rig.gd"]
	var wired := c.contains("gearbox.step(") and c.contains("gearbox.before(") and m.contains("gearbox/gearbox.gd")
	var ours: bool = wired and r.contains("gearbox.vr_hands(") and r.contains("gearbox.vr_pedals(")
	var other: Array = []
	for f in text:
		for w in ["clutch", "shifter", "gear_stick", "gear_lever", "stick_shift", "gearstick"]:
			if text[f].to_lower().contains(w) and not (ours and f in ["res://player/main.gd", "res://player/player_car.gd"]): other.append("%s (%s)" % [f.trim_prefix("res://"), w]); break
	var a := "game/gearbox/"
	if ours and m.contains("_lever_options"): print("WIRING: newest. Nothing to apply")
	elif ours and m.contains("is_gears"): print("WIRING: 60c2f68. Run: git apply %sconnect-from-60c2f68.patch" % a)
	elif ours: print("WIRING: first version, d659ef7. Run: git apply %sconnect-2.patch   then: git apply %sconnect-from-60c2f68.patch" % [a, a])
	elif not other.is_empty() or wired or c.contains("gearbox"): print("WIRING: home-made or half done. See CONNECT.md, 'Replace a home-made one'")
	else: print("WIRING: none. Run: git apply --3way %sconnect.patch" % a)
	if not other.is_empty(): print("Other gear code found in: ", ", ".join(other))
	print("Lever: ", "five gears, reverse right and back" if FileAccess.get_file_as_string("res://gearbox/gear_lever.gd").contains("may_reverse") else "OLD, git pull first")
	quit()
