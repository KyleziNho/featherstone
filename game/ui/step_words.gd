class_name StepWords
extends RefCounted
## What the lesson wants right now, in a few words for the driving display. It stays until that step is done.
## hud.gd asks every frame: [words, picture], or [] for nothing. The full sentences are still spoken.
## Never shorter than what it teaches: two parts are shown in turns.

## Parking: the step itself, then what to watch or where to stop. By the coach's own sentence.
const PARK := {
	"Drive past your bay, a metre from the lines.": ["Drive past your bay. A metre from the lines", "Stop: bay just behind shoulder"],
	"Full lock right. Creep forward to 45 degrees.": ["Full lock right. Creep to 45 degrees", "Near corner in left mirror. Then a bit more, to 45"],
	"Wheels straight. Look all round, then reverse.": ["Wheels straight. Look all round, reverse", "Aim the car at the bay. Keep looking all round"],
	"Full lock left. Reverse slowly.": ["Full lock left. Reverse slowly", "Stop when parallel with the lines. Keep looking all round"],
	"Wheels straight. Reverse in.": ["Wheels straight. Reverse in", "Same gap in both mirrors. Keep looking all round"],
	"Pull up level with the parked car, a metre away.": ["Level with the parked car. A metre away", "Stop: cars side by side"],
	"Look all round. Full lock left, reverse to 45 degrees.": ["Look all round. Full lock left. Reverse to 45 degrees", "Front swings out. Check for traffic. Keep looking all round"],
	"Wheels straight. Reverse a little.": ["Wheels straight. Reverse a little", "Stop: front past parked car"],
	"Full lock right. Reverse until parallel.": ["Full lock right. Reverse until parallel", "Front swings in. Watch parked car's back corner. Keep looking all round"],
	"Stay wide and drive towards the bay.": ["Stay wide. Drive to the bay", "Bay with space either side"],
	"Full lock left. Creep round.": ["Full lock left. Creep round", "Watch the near corner"],
	"Wheels straight. Roll in.": ["Wheels straight. Roll in", "Even gaps in both mirrors. Stop inside the lines"],
	"Mirrors, signal, then your right blind spot.": ["Mirrors, signal. Right blind spot", "Cross only if nobody must slow down"],
	"Steer gently right.": ["Steer gently right", "Look for oncoming cars"],
	"Straight across.": ["Straight across", "Aim far ahead, along the kerb"],
	"Gently left to straighten up.": ["Gently left to straighten", "Close to the kerb. Not touching it"],
	"Roll forward and stop.": ["Roll forward and stop", "Stop straight, close to the kerb"],
	"Look all round. Reverse two car lengths.": ["Look all round. Reverse 2 car lengths", "Mostly the back window. Keep glancing round"]}


static func now(game: Node) -> Array:
	var c: Node = game.coach
	if not is_instance_valid(c) or game.is_test() or not game.car.enabled: return []
	if c is MeetingCoach: return _meeting(c, game.help_on())
	if not game.help_on(): return []
	if c is ParkingCoach: return _parking(c)
	if game.is_gears(): return _gears(game.cockpit.screen.lesson if game.cockpit.screen else {})
	return []


static func _parking(c: ParkingCoach) -> Array:
	if c.phase == "free": return ["Parked? Pause. Choose 'I have parked'", "how"] if c._still > 4.0 and c._reversed > 1.0 else []
	if c.phase == "leave":
		var first := c._gear_words(false)
		if first != "": return [first, "gear"]
		return ["Look all round. Signal if needed. Move off", "look"] if c.left_m() < 1.5 else ["Back to the left when clear", "ahead"]
	if c.phase != "move": return []
	if c._told_stop: return ["Stop", "stop"]
	# Nothing moves without the gear, so that comes first.
	var gear := c._gear_words(c._back())
	if gear != "": return [gear, "gear"]
	var w: Array = PARK.get(c.steps[c.k].do, [c.steps[c.k].do, c.steps[c.k].look])
	var left: float = c.measure()[0]
	if c.mode != "show" or left > maxf(c._len * 0.5, minf(1.5, c._len * 0.6)): return [w[0], "back" if c._back() else "ahead"]
	return [w[1], "stop" if w[1].begins_with("Stop") else "look"]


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
	if c._nudged and c.rules.idle > 0.5: return ["Clear? Mirrors, then go", "look"]
	if c._asked and not c._told: return [MeetingCoach.ASK[c.kind], "look"]
	if not c._asked: return ["Drive on. Pass the parked cars" if c.n == 0 else "Go or wait?", "ahead" if c.n == 0 else "look"]
	return []
