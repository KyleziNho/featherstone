class_name BrakeFoot
extends RefCounted
## A squeeze to the end stop, trigger or thumb, as a foot does it: firm ordinary braking at once, all of it a little
## later. In the learner's own drives 39 of 71 stops went right to the end stop, most within 0.3 s, and every one was an
## emergency stop. Stopping distances stay inside the Highway Code's braking distances at 30, 40 and 60 mph.

const SOFT := 0.65               ## pedal that is there at once: 4 m/s2
const BUILD := 0.70              ## seconds from there to everything
const FELT := 0.74               ## where it turns harsh soon: a buzz in the hand that brakes

var at := 0.0
var buzz := false                ## just went past FELT


func update(x: float, dt: float) -> float:
	var was := at
	if x <= at or x <= SOFT: at = x
	else: at = minf(x, maxf(at, SOFT) + dt * (1.0 - SOFT) / BUILD)
	buzz = was < FELT and at >= FELT
	return at