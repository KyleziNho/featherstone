class_name WhatCounts
extends RefCounted
## One page: what the game can see and what it cannot. From "detect" and "why" in coach/marking.json.

const SEES := ["Head turns", "Signals", "Your speed", "Stops and give way", "Gaps to cars", "Traffic lights"]
const CANT := ["Eyes-only glances", "Handbrake", "Clutch and gears", "Your eyesight", "Police directing traffic"]


static func open(panel: CardPanel) -> void:
	var rows := []
	for i in SEES.size(): rows.append([SEES[i], CANT[i] if i < CANT.size() else ""])
	panel.open("What counts", "A pass here is no guarantee. Some faults are only partly checked.", [
		{"id": "learn", "title": "Headset check", "sub": "Two minutes"},
		{"id": "menu", "title": "Menu"}], 2, 0, rows, CardPanel.INK, ["Game sees", "Game can't see"])


## The page behind the menu's "How it works".
static func choose(panel: CardPanel) -> void:
	panel.open("How it works", "", [
		{"id": "first", "title": "The controls", "sub": "Two minutes"},
		{"id": "tell:both", "title": "Show me, tell me", "sub": "Find the car's controls"},
		{"id": "counts", "title": "What counts", "sub": "What the game sees"},
		{"id": "menu", "title": "Back"}], 2)
