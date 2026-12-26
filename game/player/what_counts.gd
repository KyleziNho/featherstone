class_name WhatCounts
extends RefCounted
## One page: what the game can see and what it cannot. From "detect" and "why" in coach/marking.json.

const SEES := ["Head turns", "Signals", "Your speed", "Stops and give way", "Gaps to cars", "Traffic lights"]
const CANT := ["Eyes-only glances", "Handbrake", "Clutch and gears", "Your eyesight", "Police directing traffic"]


## The manual car can be judged on more, but only on what the learner does there.
const SEES_MANUAL := ["Head turns", "Signals, speed", "Stops and give way", "Gaps, traffic lights", "Gears, handbrake"]


static func open(panel: CardPanel, help := "") -> void:
	var rows := []
	var sees: Array = SEES if help == "" else SEES_MANUAL + (["Clutch and stalling"] if help != "gears" else [])
	var cant: Array = CANT if help == "" else ["Eyes-only glances"] + (["Clutch and stalling"] if help == "gears" else []) + CANT.slice(3)
	for i in sees.size(): rows.append([sees[i], cant[i] if i < cant.size() else ""])
	panel.open("What counts", "A pass here is no guarantee. Some faults are only partly checked.", [
		{"id": "learn", "title": "Headset check", "sub": "Two minutes"},
		{"id": "menu", "title": "Menu"}], 2, 0, rows, CardPanel.INK, ["Game sees", "Game can't see"])


