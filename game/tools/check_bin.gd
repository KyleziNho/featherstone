extends SceneTree
## Proves the game unpacks a scene to exactly what the exporter packed.  GODOT --path game --headless -s tools/check_bin.gd -- rio-10
func _init() -> void:
	for n in OS.get_cmdline_user_args():
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % n))
		var b: PackedByteArray = load("res://world/world.gd").read_bin("res://data/" + n)
		var h := HashingContext.new()
		h.start(HashingContext.HASH_MD5)
		h.update(b)
		var got := h.finish().hex_encode()
		print(n, " ", b.size(), " bytes, ", "IDENTICAL" if got == d.mesh.md5 and b.size() == int(d.mesh.size) else "DIFFERENT")
	quit()
