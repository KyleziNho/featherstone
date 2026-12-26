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


## The page behind the menu's "How it works".
static func choose(panel: CardPanel, manual := false) -> void:
	var list := [
		{"id": "first", "title": "The controls", "sub": "Two minutes"},
		{"id": "more", "title": "More", "sub": "Extra practice"},
		{"id": "counts", "title": "What counts", "sub": "What the game sees"},
		{"id": "menu", "title": "Back"}]
	if manual: list.insert(1, {"id": "buttons", "title": "Buttons", "sub": "One picture"})
	panel.open("How it works", "", list, 2)


## Extra practice, never pushed on anybody, and the switch that puts the examiner's two questions into the test.
static func more(panel: CardPanel, checks: bool) -> void:
	panel.open("More", "The real examiner asks one show me and one tell me", [
		{"id": "checks", "title": "Show me, tell me", "sub": "On: asked in mock tests" if checks else "Off: not in mock tests"},
		{"id": "find", "title": "Find the controls", "sub": "Try each one, parked"},
		{"id": "tell:next", "title": "Tell me", "sub": "14 questions and answers"},
		{"id": "how", "title": "Back"}], 2)
