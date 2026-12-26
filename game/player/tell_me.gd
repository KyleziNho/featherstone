class_name TellMe
extends RefCounted
## The 14 "tell me" questions as cards, three at a time: the question, think, then the official answer with a
## drawing. Questions and answers are word for word from gov.uk, "Car 'show me, tell me' vehicle safety
## questions" (published 4 December 2017, still current when read on 26 December 2026).
## https://www.gov.uk/government/publications/car-show-me-tell-me-vehicle-safety-questions/car-show-me-tell-me-vehicle-safety-questions

const SET := 3
const CARDS := [
	["brakes", "Tell me how you'd check that the brakes are working before starting a journey.", "Brakes should not feel spongy or slack. Brakes should be tested as you set off. Vehicle should not pull to one side."],
	["pressure", "Tell me where you'd find the information for the recommended tyre pressures for this car and how tyre pressures should be checked.", "Manufacturer's guide, use a reliable pressure gauge, check and adjust pressures when tyres are cold, don't forget spare tyre, remember to refit valve caps."],
	["head", "Tell me how you make sure your head restraint is correctly adjusted so it provides the best protection in the event of a crash.", "The head restraint should be adjusted so the rigid part of the head restraint is at least as high as the eye or top of the ears, and as close to the back of the head as is comfortable. Note: Some restraints might not be adjustable."],
	["tread", "Tell me how you'd check the tyres to ensure that they have sufficient tread depth and that their general condition is safe to use on the road.", "No cuts and bulges, 1.6mm of tread depth across the central three-quarters of the breadth of the tyre, and around the entire outer circumference of the tyre."],
	["lamps", "Tell me how you'd check that the headlights and tail lights are working. You don't need to exit the vehicle.", "Explain you'd operate the switch (turn on ignition if necessary), then walk round vehicle (as this is a 'tell me' question, you don't need to physically check the lights)."],
	["abs", "Tell me how you'd know if there was a problem with your anti-lock braking system.", "Warning light should illuminate if there is a fault with the anti-lock braking system."],
	["indicators", "Tell me how you'd check the direction indicators are working. You don't need to exit the vehicle.", "Explain you'd operate the switch (turn on ignition if necessary), and then walk round vehicle (as this is a 'tell me' question, you don't need to physically check the lights)."],
	["brakelights", "Tell me how you'd check the brake lights are working on this car.", "Explain you'd operate the brake pedal, make use of reflections in windows or doors, or ask someone to help."],
	["steering", "Tell me how you'd check the power-assisted steering is working before starting a journey.", "If the steering becomes heavy, the system may not be working properly. Before starting a journey, 2 simple checks can be made.\nGentle pressure on the steering wheel, maintained while the engine is started, should result in a slight but noticeable movement as the system begins to operate. Alternatively turning the steering wheel just after moving off will give an immediate indication that the power assistance is functioning."],
	["fog", "Tell me how you'd switch on the rear fog light(s) and explain when you'd use it/them. You don't need to exit the vehicle.", "Operate switch (turn on dipped headlights and ignition if necessary). Check warning light is on. Explain use."],
	["beam", "Tell me how you switch your headlight from dipped to main beam and explain how you'd know the main beam is on.", "Operate switch (with ignition or engine on if necessary), check with main beam warning light."],
	["oil", "Open the bonnet and tell me how you'd check that the engine has sufficient oil.", "Identify dipstick/oil level indicator, describe check of oil level against the minimum and maximum markers."],
	["coolant", "Open the bonnet and tell me how you'd check that the engine has sufficient engine coolant.", "Identify high and low level markings on header tank where fitted or radiator filler cap, and describe how to top up to correct level."],
	["fluid", "Open the bonnet and tell me how you'd check that you have a safe level of hydraulic brake fluid.", "Identify reservoir, check level against high and low markings."]]
## Our own few words, where the official answer leaves the rest to you. Fog: Highway Code rule 226.
const EXTRA := {"fog": "Only when you can't see 100 metres"}

const INK := Color(0.92, 0.96, 1.0)
const DIM := Color(0.50, 0.58, 0.66)
const RED := Color(1.0, 0.30, 0.25)
const AMBER := Color(1.0, 0.72, 0.15)
const GREEN := Color(0.40, 0.92, 0.55)
const BLUE := Color(0.25, 0.50, 1.0)
const WATER := Color(0.95, 0.45, 0.65)

static var at := 0               ## carries on where it was, for as long as the game runs


static func open(panel: CardPanel, what: String) -> void:
	match what:
		"both":
			panel.open("The examiner asks one of each", "", [
				{"id": "tell:next", "title": "Tell me", "sub": "Asked before you start"},
				{"id": "find", "title": "Show me", "sub": "Asked while you drive"},
				{"id": "menu", "title": "Back"}], 2, 1)
		"next":
			at = at % CARDS.size()
			_board(panel, "%d of %d" % [at + 1, CARDS.size()], CARDS[at][1], [
				{"id": "tell:answer", "title": "Show the answer"}, {"id": "menu", "title": "Menu"}], [], 0.0, "")
		"answer":
			var c: Array = CARDS[at]
			at += 1
			var rest: bool = at % SET == 0 or at == CARDS.size()
			_board(panel, EXTRA.get(c[0], ""), c[2], [{"id": "tell:done" if rest else "tell:next", "title": "Next"}, {"id": "menu", "title": "Menu"}], drawing(c[0]), 0.21, c[0])
		"done":
			panel.open("Good. %d of %d done" % [at, CARDS.size()], "", [
				{"id": "tell:next", "title": "More" if at < CARDS.size() else "Start again"},
				{"id": "find", "title": "Show me", "sub": "Find the controls"},
				{"id": "menu", "title": "Menu"}], 3)


## A page with room for a drawing between the words and the cards.
static func _board(panel: CardPanel, title: String, text: String, cards: Array, art: Array, high: float, _id: String) -> void:
	var rows := []
	for i in ceili(high / 0.040): rows.append(["", ""])
	panel.open(title, text, cards, 2, 0, rows)
	if art.is_empty(): return
	var p := Symbols.picture(art, high * 0.94, INK)
	p.name = "Drawing"
	p.position = Vector3(0, panel.cards[0].rect.end.y + 0.012 + high * 0.5, 0.005)
	panel.add_child(p)


## Side by side: each drawing in its own square, `step` apart.
static func _row(list: Array, step := 2.3) -> Array:
	var out := []
	for n in list.size():
		for s in list[n]:
			var c: Array = s.duplicate()
			var move := Vector2((n - (list.size() - 1) * 0.5) * step, 0)
			if c[1] is Array: c[1] = c[1].map(func(p): return p + move)
			else: c[1] += move
			out.append(c)
	return out


static func _p(a: Array) -> Array: return Symbols.pts(a)


## A car from the front or the back.
static func _car(lamp: Color, top: Color, middle := false) -> Array:
	var out := [["l", _p([-0.62, 0.15, -0.42, 0.66, 0.42, 0.66, 0.62, 0.15]), 0.08], ["l", _p([-0.86, -0.50, -0.86, 0.06, -0.62, 0.15, 0.62, 0.15, 0.86, 0.06, 0.86, -0.50, -0.86, -0.50]), 0.08],
		["f", _p([-0.74, -0.52, -0.46, -0.52, -0.46, -0.76, -0.74, -0.76]), DIM], ["f", _p([0.46, -0.52, 0.74, -0.52, 0.74, -0.76, 0.46, -0.76]), DIM]]
	for s in [-1.0, 1.0]:
		out.append(["d", Vector2(0.58 * s, -0.12), 0.17, lamp])
		if top != lamp: out.append(["d", Vector2(0.80 * s, 0.0), 0.10, top])
	if middle: out.append(["f", _p([-0.22, 0.50, 0.22, 0.50, 0.22, 0.40, -0.22, 0.40]), lamp])
	return out


static func _tank(fill: Color, cap: Color) -> Array:
	return [["f", _p([-0.62, -0.72, 0.62, -0.72, 0.62, 0.08, -0.62, 0.08]), fill], ["l", _p([-0.66, 0.50, -0.66, -0.76, 0.66, -0.76, 0.66, 0.50, -0.66, 0.50]), 0.09],
		["f", _p([-0.30, 0.56, 0.30, 0.56, 0.30, 0.84, -0.30, 0.84]), cap], ["l", _p([0.40, 0.30, 0.98, 0.30]), 0.08, GREEN], ["l", _p([0.40, -0.45, 0.98, -0.45]), 0.08, GREEN],
		["f", _p([1.22, 0.30, 1.04, 0.58, 1.40, 0.58]), GREEN], ["f", _p([1.22, -0.45, 1.04, -0.73, 1.40, -0.73]), GREEN]]


static func _lamp(c: Color, slant: float, wave := false) -> Array:
	var body := _p([0.02, 0.62])
	for i in 13: body.append(Vector2(0.12, 0) + Vector2(0.80 * sin(i / 12.0 * PI), 0.62 * cos(i / 12.0 * PI)))
	body.append_array(_p([0.02, -0.62, 0.02, 0.62]))
	var out := [["l", body, 0.13, c]]
	for k in 4 if not wave else 3: out.append(["l", _p([-0.16, 0.45 - k * (0.30 if not wave else 0.42), -0.92, 0.45 - slant - k * (0.30 if not wave else 0.42)]), 0.11, c])
	return out


static func drawing(id: String) -> Array:
	match id:
		"brakes":      # a foot pedal, pushed; and a car going straight
			return _row([[["l", _p([-0.5, 0.95, -0.2, 0.2, 0.15, -0.30]), 0.14, DIM], ["f", _p([-0.22, -0.18, 0.52, -0.46, 0.62, -0.22, -0.12, 0.06])], ["l", _p([0.86, 0.72, 0.52, 0.18]), 0.13, AMBER], ["f", _p([0.66, 0.06, 0.32, 0.26, 0.34, -0.12]), AMBER]],
				[["l", _p([-0.62, -0.9, -0.62, 0.9]), 0.06, DIM], ["l", _p([0.62, -0.9, 0.62, 0.9]), 0.06, DIM], ["f", _p([-0.26, -0.80, 0.26, -0.80, 0.26, 0.10, -0.26, 0.10])], ["l", _p([0, 0.20, 0, 0.62]), 0.11, GREEN], ["f", _p([-0.22, 0.56, 0.22, 0.56, 0, 0.92]), GREEN]]])
		"pressure":    # the book, the gauge, the tyre and its cap
			return _row([[["l", _p([0, -0.62, -0.86, -0.50, -0.86, 0.62, 0, 0.50, 0.86, 0.62, 0.86, -0.50, 0, -0.62, 0, 0.50]), 0.09], ["c", Vector2(-0.44, 0.06), 0.22, 0.08, AMBER], ["l", _p([0.22, 0.26, 0.64, 0.32]), 0.07, DIM], ["l", _p([0.22, 0.0, 0.64, 0.06]), 0.07, DIM]],
				[["c", Vector2(0, 0.16), 0.66, 0.10], ["l", _p([0, 0.16, 0.34, 0.50]), 0.09, RED], ["l", _p([0, -0.50, 0, -0.95]), 0.16], ["d", Vector2(0, 0.16), 0.09, RED]],
				[["c", Vector2.ZERO, 0.72, 0.36, DIM], ["c", Vector2.ZERO, 0.42, 0.08], ["l", _p([0.20, -0.20, 0.32, -0.32]), 0.10, GREEN], ["d", Vector2(0.34, -0.34), 0.10, GREEN]]])
		"head":        # rigid part level with the eyes, close behind
			return [["c", Vector2(-0.25, 0.22), 0.42, 0.09], ["d", Vector2(-0.48, 0.28), 0.06], ["l", _p([-0.16, 0.30, -0.12, 0.16]), 0.08], ["l", _p([-0.25, -0.24, -0.30, -0.95]), 0.30, DIM],
				["f", _p([0.28, -0.08, 0.52, -0.08, 0.60, 0.62, 0.36, 0.62]), GREEN], ["l", _p([0.44, -0.08, 0.40, -0.40]), 0.06, DIM], ["f", _p([0.16, -0.40, 0.62, -0.40, 0.72, -0.98, 0.22, -0.98]), DIM], ["l", _p([-0.95, 0.30, -0.80, 0.30]), 0.05, AMBER], ["l", _p([-0.70, 0.30, -0.55, 0.30]), 0.05, AMBER], ["l", _p([0.05, 0.30, 0.95, 0.30]), 0.05, AMBER]]
		"tread":       # the tyre from the front: the middle three quarters
			var out := [["f", _p([-1.2, -0.85, 1.2, -0.85, 1.2, 0.40, -1.2, 0.40]), Color(0.20, 0.23, 0.26)]]
			for x in [-0.72, -0.24, 0.24, 0.72]: out.append(["f", _p([x - 0.07, -0.85, x + 0.07, -0.85, x + 0.07, 0.40, x - 0.07, 0.40]), Color(0.02, 0.025, 0.03)])
			return out + [["l", _p([-0.90, 0.72, 0.90, 0.72]), 0.09, GREEN], ["l", _p([-0.90, 0.54, -0.90, 0.90]), 0.09, GREEN], ["l", _p([0.90, 0.54, 0.90, 0.90]), 0.09, GREEN]]
		"lamps": return _row([_car(Color(1.0, 0.97, 0.80), Color(1.0, 0.97, 0.80)), _car(RED, RED)])
		"indicators": return _row([_car(DIM, AMBER), _car(DIM, AMBER)])
		"brakelights": return _row([_car(RED, RED, true), [["l", _p([-0.85, -0.80, -0.85, 0.80, 0.85, 0.80, 0.85, -0.80, -0.85, -0.80]), 0.08, DIM], ["d", Vector2(-0.36, -0.10), 0.18, RED], ["d", Vector2(0.36, -0.10), 0.18, RED], ["l", _p([-0.62, 0.30, -0.24, 0.62]), 0.05, DIM], ["l", _p([-0.44, 0.28, -0.12, 0.56]), 0.05, DIM]]])
		"abs":
			var a := AMBER
			return [["c", Vector2.ZERO, 0.62, 0.10, a], ["l", Symbols.bow(Vector2(-0.62, -0.72), Vector2(-0.62, 0.72), 0.0).map(func(p): return p + Vector2(-0.32 * (1.0 - p.y * p.y / 0.52), 0)), 0.10, a], ["l", Symbols.bow(Vector2(0.62, -0.72), Vector2(0.62, 0.72), 0.0).map(func(p): return p + Vector2(0.32 * (1.0 - p.y * p.y / 0.52), 0)), 0.10, a],
				["l", _p([-0.46, -0.20, -0.32, 0.20, -0.18, -0.20]), 0.08, a], ["l", _p([-0.40, -0.07, -0.24, -0.07]), 0.07, a],
				["l", _p([-0.08, -0.20, -0.08, 0.20, 0.08, 0.20, 0.10, 0.04, -0.08, 0.02, 0.10, 0.0, 0.10, -0.20, -0.08, -0.20]), 0.08, a],
				["l", _p([0.42, 0.18, 0.24, 0.20, 0.22, 0.04, 0.42, -0.04, 0.40, -0.20, 0.22, -0.18]), 0.08, a]]
		"steering":
			return [["c", Vector2.ZERO, 0.62, 0.13], ["d", Vector2.ZERO, 0.16], ["l", _p([-0.58, 0, 0.58, 0]), 0.10], ["l", _p([0, 0, 0, -0.58]), 0.10],
				["l", Symbols.bow(Vector2(-0.30, 0.86), Vector2(0.42, 0.80), 0.07), 0.09, GREEN], ["f", _p([0.36, 0.98, 0.42, 0.62, 0.72, 0.68]), GREEN]]
		"fog":         # rear fog: lamp facing the other way, level beams with a wave through them
			var out := []
			for s in _lamp(AMBER, 0.0, true):
				var c: Array = s.duplicate()
				c[1] = c[1].map(func(p): return Vector2(-p.x, p.y))
				out.append(c)
			var wave := []
			for i in 13: wave.append(Vector2(0.55 + 0.09 * sin(i / 12.0 * TAU * 1.5), 0.72 - i * 0.12))
			return out + [["l", wave, 0.10, AMBER]]
		"beam": return _row([_lamp(GREEN, 0.24), [["l", _p([-0.6, 0, 0.3, 0]), 0.13], ["f", _p([0.2, 0.30, 0.2, -0.30, 0.7, 0])]], _lamp(BLUE, 0.0)], 2.1)
		"oil":         # dipstick: between the two marks
			return [["c", Vector2(-1.45, 0), 0.24, 0.10, AMBER], ["l", _p([-1.2, 0, 1.55, 0]), 0.12], ["f", _p([0.78, 0.13, 1.55, 0.13, 1.55, -0.13, 0.78, -0.13]), Color(0.72, 0.45, 0.10)], ["l", _p([0.45, 0.34, 0.45, -0.34]), 0.09, GREEN], ["l", _p([1.20, 0.34, 1.20, -0.34]), 0.09, GREEN],
				["f", _p([0.45, 0.42, 0.29, 0.70, 0.61, 0.70]), GREEN], ["f", _p([1.20, -0.42, 1.04, -0.70, 1.36, -0.70]), GREEN]]
		"coolant": return _tank(WATER, INK)
		"fluid": return _tank(Color(0.85, 0.65, 0.20), AMBER)
	return []