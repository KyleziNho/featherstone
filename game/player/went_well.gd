class_name WentWell
extends RefCounted
## What went well, by kind, beside the last time this route was driven to the end. Never says "worse".

const LINES := [["gave_way", "Gave way or waited well"], ["hazard", "Hazards spotted in time"], ["rider", "Gave riders room"], ["clean_roundabout", "Clean roundabouts"], ["lane", "Right lane at a roundabout"],
	["clean_junction", "Clean junctions"], ["slowed", "Slowed in good time"], ["corner", "Bends at a good speed"], ["hill_start", "Good hill starts"], ["gear_change", "Smooth gear changes"],
	["blind_spot", "Blind spot checks"], ["junction", "Looked properly at junctions"], ["mirror", "Mirror checks in time"], ["look_round", "Looked round, then reversed"]]


## What to keep of the report before this one. Empty unless both drives did the same whole route.
static func keep(r: Dictionary, before: Dictionary) -> Dictionary:
	if not r.get("reached_end", false) or not before.get("reached_end", false) or before.get("route", "") != r.get("route", ""): return {}
	return before.get("goods", {}).duplicate()


static func then(r: Dictionary, kind: String) -> String:
	var last: Dictionary = r.get("last", {})
	if last.is_empty(): return ""
	var n := int(r.get("goods", {}).get(kind, 0))
	var was := int(last.get(kind, 0))
	return "up from %d" % was if n > was else "same as last time" if n == was else "last time %d" % was


static func rows(r: Dictionary) -> Array:
	var out := []
	for q in LINES:
		var n := int(r.get("goods", {}).get(q[0], 0))
		if n > 0: out.append(["%d   %s" % [n, q[1]], then(r, q[0])])
	return out


static func open(panel: CardPanel, r: Dictionary) -> void:
	var list := rows(r)
	if list.is_empty(): list = [["You got some practice in", ""]]
	panel.open("What went well", "" if not r.get("last", {}).is_empty() else "Drive this route to the end again to compare.", [{"id": "report", "title": "Back"}], 1, 0, list, Rewards.GREEN)
