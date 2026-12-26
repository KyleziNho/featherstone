class_name Profile
extends RefCounted
## Who this game is set up for: the test centre with its routes, and the car with its gear pattern, all in one file.
## game/data/profile.json is what comes with the game. A user://profile.json with some of the same names goes before it.
## Nothing in the game asks about it yet: that is one new page one day, which writes that file.
##   Profile.of("test_centre")   routes   car   car_model (art.gd)   gears ("5r" or "6", gearbox.gd `gate`)   reverse (in words)

const FILE := "res://data/profile.json"
const OWN := "user://profile.json"
static var _all := {}


static func of(what: String) -> Variant:
	if _all.is_empty(): load_from(OWN)
	return _all.get(what)


## A damaged or strange file changes nothing: each part must be of the same kind as the one that comes with the game.
static func load_from(own: String) -> void:
	_all = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(own)) if FileAccess.file_exists(own) else null
	if not j is Dictionary: return
	for k in _all: if typeof(j.get(k)) == typeof(_all[k]) and not j[k].is_empty(): _all[k] = j[k]
	if not _all.gears in ["5r", "6"]: _all.gears = "5r"
