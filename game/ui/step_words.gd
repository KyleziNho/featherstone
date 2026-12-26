class_name StepWords
extends RefCounted
## What the lesson wants right now, in a few words for the driving display. It stays until that step is done.
## hud.gd asks every frame: [words, picture], or [] for nothing. The full sentences are still spoken.
## Never shorter than what it teaches: two parts are shown in turns.

static func now(game: Node) -> Array:
	var c: Node = game.coach
	if not is_instance_valid(c) or game.is_test() or not game.car.enabled: return []
	if c is MeetingCoach: return _meeting(c, game.help_on())
	if not game.help_on(): return []
	if c is ParkingCoach: return _parking(c)
	if game.is_gears(): return _gears(game.cockpit.screen.lesson if game.cockpit.screen else {})
	return []


## Parking: the coach's one cue, at most four words.
static func _parking(c: ParkingCoach) -> Array: return [c.cue.main, c.cue.icon] if c.cue.has("main") else []


## The dash says the same: what to do, and the one tip that goes with it.
static func _gears(d: Dictionary) -> Array:
	var w := str(d.get("do", "")).trim_suffix(".")
	if w == "": return []
	var tip := str(d.get("look", ""))
	if tip != "" and not (" right of " in tip): w += ". " + tip
	return [w, "gear"]


## Only what is still true: a car that has gone by, or a road that is no longer clear, takes the words away.
static func _meeting(c: MeetingCoach, help: bool) -> Array:
	if c.phase != "drive" or c.me.is_empty(): return []
	if c._directed: return ["Next right, please", "turn-right"]
	if not c.guided or not help or c.rules.entered.is_empty(): return []
	var inside: bool = c.rules.entered[0]
	var other: Variant = c.cars[0] if not c.cars.is_empty() else null
	if c._told and other and other.mode == "go" and other.v > 0.4 and other.s > c.me.nose:
		var words: String = MeetingCoach.CHANGED.get(c.kind, "")
		if c.kind == "committed": words = MeetingCoach.CHANGED["gap" if c.plan.block < c.plan.blocks.size() - 1 else "stop"]
		if words != "" and (not inside or c.kind == "committed"): return [words, "warn"]
	if inside: return []
	if c._nudged and c.rules.idle > 0.5: return ["Clear now. Off you go", "ahead"]
	if c._asked and not c._told: return [MeetingCoach.ASK[c.kind], "look"]
	if not c._asked: return ["Drive on. Pass the parked cars" if c.n == 0 else "Go or wait?", "ahead" if c.n == 0 else "look"]
	return []
