class_name Board
extends RefCounted
## Where things stand on the pages of cards. Two shapes, and no more:
##   tabs()   the menu: every kind of practice down the left, what is in it on the right. Always the same size, so nothing jumps
##   sheet()  one thing at a time: an ending, a pause, the faults. A heading, a line or two, then what to do next
## What is on them is menus.gd's business. How a card looks is card_face.gd's.

const SIZE := Vector2(0.98, 0.68)            ## wider, and everything on it gets too small to read from some seats (test/hud.gd)
const RAIL := 0.262
const PAD := 0.022
const GAP := 0.014
const TAB := 0.079
const HEAD := 0.112              ## the heading of a tab, with its line
const BANNER := 0.104
const SMALL := 0.0275            ## no letters smaller than this, on any page
const WIDE := 0.90               ## a sheet
const LINE := 0.037


## rail: the tabs. The last one stands at the bottom, apart. tiles: cards for the page, `cols` beside each other.
## banner: {} or the one thing that goes before the rest. at: the card to begin on.
static func tabs(panel: CardPanel, rail: Array, title: String, line: String, tiles: Array, cols: int, banner := {}, at := "") -> void:
	var list := []
	for i in rail.size():
		var last: bool = i == rail.size() - 1
		var y := SIZE.y - PAD - TAB if last else PAD + 0.052 + i * (TAB + GAP * 0.6)
		list.append(rail[i].merged({"look": "tab", "quick": true, "rect": Rect2(0.008, y, RAIL - 0.016, TAB)}))
	var x := RAIL + PAD
	var w := SIZE.x - x - PAD
	var many := ceili(CardPanel.wide_of(line, SMALL) / w)
	var y := HEAD + maxi(many - 1, 0) * 0.036
	if not banner.is_empty():
		list.append(banner.merged({"look": "main", "rect": Rect2(x, y, w, BANNER)}))
		y += BANNER + GAP
	var rows := ceili(tiles.size() / float(cols))
	var one := Vector2((w - (cols - 1) * GAP) / cols, minf((SIZE.y - PAD - y - (rows - 1) * GAP) / rows, 0.30))
	for i in tiles.size(): list.append(tiles[i].merged({"look": "tile", "rect": Rect2(Vector2(x + (i % cols) * (one.x + GAP), y + (i / cols) * (one.y + GAP)), one)}))
	var start := list.find_custom(func(c): return c.id == at) if at != "" else -1
	if start < 0: start = list.find_custom(func(c): return c.look == "main" or c.get("next", false))
	if start < 0: start = mini(rail.size(), list.size() - 1)
	panel.lay(SIZE, [[Rect2(0.0, 0.0, RAIL, SIZE.y), CardPanel.RAIL, 0.035]], [
		{"text": title, "h": 0.050, "at": Vector2(x, 0.044), "bold": true, "width": w},
		{"text": line, "h": SMALL, "at": Vector2(x, 0.082 + maxi(many - 1, 0) * 0.018), "tone": CardPanel.DIM, "width": w, "wrap": many > 1},
		{"text": str(Profile.of("test_centre")), "h": SMALL, "at": Vector2(0.026, 0.042), "tone": CardPanel.DIM, "width": RAIL - 0.05}].filter(func(q): return q.text != ""), list, start)


## go: the one big button. pair: two smaller ones under it, or one, or three. more: a last thin row.
## ticks: [[name, true, false or null], ...] in one row under the words.
## rows: a list between the words and the buttons. foot: small, at the bottom.
static func sheet(panel: CardPanel, title: String, tone: Color, lines: Array, go: Dictionary, pair: Array, more: Array = [], rows: Array = [], foot := "", at := "", ticks: Array = []) -> void:
	var w := WIDE - PAD * 2.0
	var words := [{"text": title, "h": 0.066, "at": Vector2(PAD + 0.008, 0.062), "tone": tone, "bold": true, "width": w - 0.016}]
	var y := 0.112
	for s in lines:
		words.append({"text": s, "h": LINE, "at": Vector2(PAD + 0.008, y + 0.018), "width": w - 0.016})
		y += 0.052
	if not ticks.is_empty():
		var one := w / ticks.size()
		for i in ticks.size():
			var mark := Node3D.new()
			mark.add_child(CardIcon.make({true: "tick", false: "quit"}.get(ticks[i][1], "dash"), 0.028, {true: CardFace.ON, false: Menus.TONE.serious}.get(ticks[i][1], CardPanel.DIM)))
			words.append({"node": mark, "at": Vector2(PAD + 0.024 + i * one, y + 0.026)})
			words.append({"text": ticks[i][0], "h": 0.030, "at": Vector2(PAD + 0.046 + i * one, y + 0.026), "tone": CardPanel.DIM if ticks[i][1] == null else CardPanel.INK, "width": one - 0.05})
		y += 0.058
	y += 0.014
	var list := []
	for r in rows:
		list.append(r.merged({"look": "row", "rect": Rect2(PAD, y, w, 0.074)}))
		y += 0.074 + GAP * 0.7
	if not rows.is_empty(): y += 0.008
	if not go.is_empty():
		list.append(go.merged({"look": "main", "rect": Rect2(PAD, y, w, 0.122)}))
		y += 0.122 + GAP
	for row in [[pair, 0.092], [more, 0.080]]:
		if row[0].is_empty(): continue
		var one: float = (w - (row[0].size() - 1) * GAP) / row[0].size()
		for i in row[0].size(): list.append(row[0][i].merged({"look": "button", "rect": Rect2(PAD + i * (one + GAP), y, one, row[1])}))
		y += row[1] + GAP
	y += PAD - GAP
	for s in foot.split("\n", false):
		var n := ceili(CardPanel.wide_of(s, SMALL) / (w - 0.03))
		words.append({"text": s, "h": SMALL, "at": Vector2(PAD + 0.008, y + n * 0.017), "tone": CardPanel.DIM, "width": w - 0.016, "wrap": n > 1})
		y += n * 0.036 + 0.006
	if foot != "": y += 0.012
	panel.lay(Vector2(WIDE, y), [], words, list, maxi(list.find_custom(func(c): return c.id == at), 0) if at != "" else 0)
