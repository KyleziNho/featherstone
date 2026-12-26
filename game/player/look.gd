class_name Look
extends RefCounted
## Decides which mirror or shoulder the head is turned to. Uses the player's own angles when the
## headset check has measured them, and typical ones until then.
## Angles are degrees from straight ahead: yaw + = right, pitch + = up. Head only, not eyes.

const FILE := "user://look.json"
const TYPICAL := {
	"left": Vector2(-46, -6), "rear": Vector2(-20, 6), "right": Vector2(32, -9),
	"shoulder_l": Vector2(-88, -4), "shoulder_r": Vector2(82, -4),
}
var angles := TYPICAL.duplicate()
var measured: Array[String] = []
const PITCH_WEIGHT := 0.6
const REACH := 0.6               ## share of their own turn that counts as a look


func _init() -> void:
	if not FileAccess.file_exists(FILE): return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if j is Dictionary:
		for k in j:
			if angles.has(k): learn(k, float(j[k][0]), float(j[k][1]))


func learn(id: String, yaw: float, pitch: float) -> void:
	angles[id] = Vector2(yaw, pitch)
	if not measured.has(id): measured.append(id)


func save() -> void:
	var o := {}
	for k in measured: o[k] = [snappedf(angles[k].x, 0.1), snappedf(angles[k].y, 0.1)]
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(o))


## Every mirror and both shoulders have been measured for this player.
func complete() -> bool:
	return measured.size() >= TYPICAL.size()


static func _far(a: Vector2, b: Vector2) -> float:
	return Vector2(a.x - b.x, (a.y - b.y) * PITCH_WEIGHT).length()


## "" when looking ahead or somewhere that is no mirror.
func target(yaw: float, pitch: float) -> String:
	var here := Vector2(yaw, pitch)
	var best := ""
	var near := _far(here, Vector2.ZERO)          # straight ahead
	for k in angles:
		var d := _far(here, angles[k]) * REACH / (1.0 - REACH)
		if d < near:
			near = d
			best = k
	# Past the shoulder is still the shoulder.
	if yaw > angles.shoulder_r.x: return "shoulder_r"
	if yaw < angles.shoulder_l.x: return "shoulder_l"
	if best != "" and _far(here, angles[best]) > (30.0 if best.begins_with("shoulder") else 24.0): return ""
	return best
