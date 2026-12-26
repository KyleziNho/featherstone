class_name TestOver
extends Node
## A serious or dangerous fault, or a 16th driving fault, ends a whole mock test there and then: a full stop, one
## screen, one thing to do next time. "Carry on anyway" goes on from there to the end, as a real examiner normally does;
## the result stays a fail.
## Never from a fault marked "estimate" or not "sure" (see coach/INPUTS.md), one that came while a controller was lost, or during the gear controls check.

const GRACE := 3.0               ## seconds after a controller is back that are still not held against them

## The marking says what went wrong. For these its words are no advice, so this says what to do. Kind, or heading/kind.
const NEXT := {
	"wrong": "Learn that answer.", "vehicle_checks/control": "Eyes on the road. Find it by feel.", "stall": "Clutch down, start again, take your time.",
	"shunts": "Go slower, so you have time to steer.", "line": "Go slower and check both mirrors.", "outside": "Check both mirrors. Correct it before you stop.",
	"kerb": "Slow down, and watch the kerb in the mirror.", "mount": "Slow down, and watch the kerb in the mirror.", "far": "Finish closer to the kerb.",
	"long": "Start turning sooner.", "contact": "Go slower. Stop if you are not sure.", "none": "Look all round before you move.",
	"reverse_right_obs/conflict": "Stop and wait for them.", "reverse_park_obs/conflict": "Stop and wait for them.", "forward_park_obs/conflict": "Stop and wait for them.",
	"mirrors_signal/none": "Check your mirrors before you signal.", "mirrors_direction/none": "Check the mirror before you move across.", "mirrors_speed/none": "Check your mirror before you brake.",
	"move_off_safely/conflict": "Check the blind spot. Wait for a safe gap.", "missing": "Mirrors, then signal in good time.", "signals_correctly/wrong": "Signal the way you are going.",
	"junction_obs/conflict": "Not sure of the gap? Wait.", "cut": "Go further forward before you turn right.", "judge_overtaking/conflict": "Not sure it is clear? Stay behind.",
	"judge_meeting/conflict": "Slow early. Hold back if it is too narrow for two.", "judge_crossing/conflict": "Wait for a gap where nobody has to slow.",
	"position_lane/choice": "Read the signs early. In the wrong lane? Follow it.", "position_lane/conflict": "Mirror and blind spot before you move over.",
	"crossing": "Slow down early. Stop if someone is on it.", "waiting": "Slow down early. Be ready to stop.", "illegal": "Never stop on the zigzags.",
	"sudden": "Look further ahead and ease off sooner.", "hit": "Leave more room, and slow down.", "position_normal/kerb": "Keep a little further from the kerb.",
	"wait": "Clear? Then go.", "breach": "Read every sign before you turn.", "red": "Red means stop behind the line.", "amber": "Amber means stop, if you can stop safely.",
	"control_gears/low": "Change up a little sooner.", "rollback": "Find the bite before the handbrake comes off.", "nogear": "Clutch down, first gear, then go.",
	"eta/collision": "Slow down sooner and leave more room."}

var main: Node
var over := {}                   ## the fault that ended it. {} = still going
var _before := {}               ## the marking as it was before it was closed, to carry on with
var _off: Array = []             ## [from, to] in test seconds: a controller was gone, or the controls were being checked


func _init(game: Node) -> void: main = game


## A drive starts.
func begin() -> void:
	over = {}
	_off = []
	if main.level.get("failed", false): over = {"severity": "", "carried": true}      # stopped once, and carried on: not again


func _physics_process(_dt: float) -> void:
	if main.state != main.State.DRIVE or not over.is_empty() or not _applies(): return
	var off := false
	if main.rig.presence:
		for i in 2: off = off or (main.rig.presence.lost_for[i] > LostController.FROM and main.rig.presence.lost_for[i] < LostController.TO)
	var g: Node = main.car.gearbox
	off = off or (g != null and g.has_method("checking") and g.checking())
	if off: note_off(float(main.coach.detectors.t))


func note_off(t: float) -> void:
	if _off.is_empty() or t - _off[-1][1] > 1.0: _off.append([t - LostController.FROM, t])
	else: _off[-1][1] = t


## Only a whole mock test, or one carried on from where it was left. Not a bit tried again, a lesson or the first minute.
func _applies() -> bool:
	return main.is_mock() and main.coach != null and "ledger" in main.coach and main.coach.ledger != null


## A fault has just been written down.
func saw(f: Dictionary) -> void:
	if not over.is_empty() or main.state != main.State.DRIVE or not _applies(): return
	var c: Node = main.coach
	if not c.running or c.examiner.phase == "done" or f.get("estimate", false) or not f.get("sure", true): return
	if f.severity == "driving" and c.ledger.count("driving") <= int(c.ledger.th.pass_max): return
	var from := float(f.get("t", 0.0))
	var to := maxf(from, float(f.get("last", from)))
	if _off.any(func(q): return to >= q[0] and from <= q[1] + GRACE):
		main._note("not the end of the test, a controller was off: %s" % f.get("heading"))
		return
	over = f
	c.running = false                    # nothing after this counts
	_end.call_deferred()                 # the examiner is still in the middle of writing


## Everything stops at once, the other traffic too, so nothing can hit them. The view goes dark for a moment
## over the stop itself, which is what would feel bad in a headset.
func _end() -> void:
	var c: Node = main.coach
	if over.is_empty() or main.state != main.State.DRIVE: return
	main.state = main.State.RESULT
	main._fade = 1.0
	main.card_open = {}
	main.car.enabled = false
	main._freeze(true)
	main.car.speed = 0.0
	main.rig.pulse_both(120.0, 0.5, 0.12)
	main.voice.hush()
	main._hide_caption()
	main.hud.clear()
	_before = c.ledger.save_state()
	c.ledger.finish()                    # what was seen but not yet written
	var r: Dictionary = c.result().duplicate(true)
	r.merge({"route": main.level.id, "whole": true, "stopped_at": over.id}, true)
	main.report = r
	if not main._testing():
		main._write(main.REPORT_FILE, r)
		DirAccess.remove_absolute(main.RESUME_FILE)
	main._note("TEST OVER " + JSON.stringify(over).left(600))
	main.rig.menu_open = true
	show_page()


## The one thing to do next time: what is known about this place, else what goes with this kind of fault.
static func advice(f: Dictionary) -> String:
	if f.get("fix") is Array and not f.fix.is_empty(): return str(f.fix[0])
	var k := str(f.get("kind", ""))
	return str(NEXT.get("%s/%s" % [f.get("heading", ""), k], NEXT.get(k, f.get("say", ""))))


## What to show, and which bit to try again: the fault itself, or after too many small ones the kind there was most of.
func worst() -> Dictionary:
	if over.severity != "driving": return over
	var n := {}
	for f in main.report.faults: if not f.get("estimate", false): n[f.heading] = int(n.get(f.heading, 0)) + 1
	var best: Dictionary = over
	for f in main.report.faults: if not f.get("estimate", false) and n[f.heading] >= n.get(best.heading, 0): best = f
	return best


func show_page() -> void:
	var f := worst()
	main.picked = f
	var many: bool = over.severity == "driving"
	var what := "%d driving faults. 15 is the most you can have." % int(main.report.driving) if many else str(f.get("show", f.get("name", "")))
	var rows := []
	if many: rows.append(["Most often: " + str(f.get("show", f.get("name", ""))), ""])
	var where := str(f.get("spot", f.get("place", "")))
	if where != "": rows.append([where, ""])
	var next: String = advice(f)
	if next != "": rows.append(["Next time: " + next, "", Rewards.GREEN])
	main.menus.end("Test over", what, {"id": "bit", "title": Names.TRY_BIT, "sub": "", "icon": "again"},
		[{"id": "anyway", "title": "Carry on anyway", "sub": "As in a real test", "icon": "go"}], rows, main.menus.TONE.driving if many else main.menus.TONE.serious)


## From the very spot, standing still. What was marked stays marked.
func carry_on() -> void:
	if over.is_empty() or _before.is_empty(): return
	var c: Node = main.coach
	c.ledger.load_state(_before)
	_before = {}
	c.running = true
	main._resume()
	main.car.enabled = true
	main.car.hold = true
	main._save_wait = 99.0          # saved at once, so that it can also be finished another day
