class_name RingQuiz
extends RefCounted
## Roundabouts > Which lane?: the real roundabout from above, your road at the bottom. Which lane, then which signal.
## No driving, so it starts at once and takes about a minute. Only ways where every lane was read are asked (data/lanes.json by way
## of ui/rings/rings.json), and every lane that is painted for that exit is right.
## Yes: the next one comes by itself. No: the right lane is drawn, and it waits. What went wrong comes once more at the end.

const NAMES := {2: ["Left lane", "Right lane"], 3: ["Left lane", "Middle lane", "Right lane"], 4: ["Lane 1, left", "Lane 2", "Lane 3", "Lane 4, right"]}
const SIGNALS := [["left", "Left", "turn-left"], ["none", "No signal", "ahead"], ["right", "Right", "turn-right"]]
const ON := 1.7                  ## seconds a right answer stands
const W := 0.98
const H := 0.68
const PIC := 0.55

var main: Node
var line := []                   ## what is still to come: [place, way, id, again]
var now := []
var part := "lane"
var good := 0
var asked := 0
var _no := 0                     ## every page has a number: a wait for an older one does nothing


func _init(game: Node) -> void: main = game


## [[place, way, id], ...]: the ones that can be asked fairly
static func ways() -> Array:
	var out := []
	for place in RingPic.all():
		var w: Dictionary = RingPic.all()[place].ways
		for id in w:
			var q: Dictionary = w[id]
			if q.sure and NAMES.has(q.allow.size()) and not null in q.allow and true in q.allow and false in q.allow and RingPic.has("%s-%s" % [place, q.from]): out.append([place, q, id])
	return out


func start() -> void:
	line = ways()
	line.shuffle()
	good = 0
	asked = 0
	_next()


func _next() -> void:
	if line.is_empty(): _over(); return
	now = line.pop_front()
	part = "lane"
	_page()
	main.voice.speak(str(now[1].say))


func _buttons() -> Array:
	if part == "lane": return range(now[1].allow.size()).map(func(i): return ["rq:%d" % i, NAMES[now[1].allow.size()][i], "", now[1].allow[i], now[1].words[i]])
	return SIGNALS.map(func(s): return ["rq:" + s[0], s[1], s[2], s[0] == now[1].signalOn, ""])


## answer: the id that was pressed, "" = not yet
func _page(answer := "") -> void:
	_no += 1
	var w: Dictionary = now[1]
	var done := answer != ""
	var told := done or part == "signal"
	var pic := Node3D.new()
	pic.add_child(RingPic.make("%s-%s" % [now[0], w.from], PIC, Color.WHITE, 3))
	var o := RingPic.over(w, PIC, told)
	o.position.z = 0.001
	pic.add_child(o)
	var x := 0.022 + PIC + 0.024
	var wide := W - x - 0.022
	var yes := false
	var cards := []
	var y := 0.250
	for b in _buttons():
		var c := {"id": b[0], "title": b[1], "look": "button", "sub": b[4], "rect": Rect2(x, y, wide, 0.092), "quick": true, "off": done}
		if b[2] != "": c.icon = b[2]
		if done and b[3]: c.merge({"mark": "tick", "tone": CardFace.ON, "off": false}, true)
		elif done and b[0] == answer: c.merge({"mark": "quit", "tone": Menus.TONE.serious}, true)
		if b[0] == answer: yes = b[3]
		cards.append(c)
		y += 0.101
	var ask := "Which lane?" if part == "lane" else "Signal going in?"
	var words := [
		{"text": str(w.road), "h": 0.040, "at": Vector2(x, 0.050), "bold": true, "width": wide},
		{"text": "%s, %s exit" % [str(w.turn).capitalize(), ["", "1st", "2nd", "3rd", "4th", "5th", "6th"][int(w.exit)]], "h": 0.030, "at": Vector2(x, 0.094), "tone": CardPanel.DIM, "width": wide},
		{"text": ask if not done else "Yes" if yes else "Not this time", "h": 0.036, "at": Vector2(x, 0.158), "bold": true, "tone": CardPanel.INK if not done else CardFace.ON if yes else Menus.TONE.driving, "width": wide},
		{"text": _why() if done else "Find the words for it" if part == "lane" else "On the way in", "h": Board.SMALL, "at": Vector2(x, 0.205), "tone": CardPanel.DIM, "width": wide},
		{"node": pic, "at": Vector2(0.022 + PIC * 0.5, H * 0.5)}]
	if done and not yes: cards.append({"id": "rq-next", "title": "Next", "icon": "go", "look": "main", "rect": Rect2(x, H - 0.022 - 0.088, wide, 0.088)})
	else: cards.append({"id": "menu", "title": "Leave", "icon": "menu", "look": "button", "rect": Rect2(x, H - 0.022 - 0.070, wide, 0.070)})
	main.panel.lay(Vector2(W, H), [], words, cards, cards.size() - 1 if done and not yes else 0)
	if done: _wait(_no, yes)


func _why() -> String:
	var w: Dictionary = now[1]
	if part == "lane":
		if w.painted.is_empty(): return "Follow the arrows"
		return "C'SALL is short for Codsall" if w.painted[0] == "C'SALL" else "Look for %s" % w.painted[0]
	return "Left before your exit" if w.signalOn != "left" and w.signalOff == "left" else "Keep it on"


func _wait(no: int, yes: bool) -> void:
	if not yes: return
	await main.get_tree().create_timer(ON).timeout
	if no == _no and here(): go_on()


func here() -> bool: return main.state == main.State.MENU and not main._starting and main.panel.visible and main.panel.cards.any(func(c): return str(c.id).begins_with("rq:"))


func go_on() -> void:
	if part == "lane":
		part = "signal"
		_page()
	else: _next()


## A press on one of its cards.
func press(id: String) -> void:
	if id == "rq-next": go_on(); return
	for b in _buttons():
		if b[0] != id: continue
		var first: bool = now.size() < 4
		if first:
			asked += 1
			if b[3]: good += 1
		if not b[3] and not line.any(func(q): return q[2] == now[2]): line.append([now[0], now[1], now[2], true])
		main.audio.play("good" if b[3] else "tick")
		_page(id)


func _over() -> void:
	_no += 1
	main.menus.step.mark("rings", "lanes")
	var all := good == asked
	Board.sheet(main.panel, "%d of %d" % [good, asked], Rewards.GREEN if all else CardPanel.INK, ["You know these lanes." if all else "Read the words first, then pick your lane.", "Mirrors before every signal and every move."],
		{"id": "early", "title": Names.NEXT + Names.EARLY, "icon": "rb:" + RingRounds.ids()[0]}, [{"id": "lanes", "title": Names.AGAIN, "icon": "again"}, {"id": "menu", "title": Names.RINGS, "icon": "menu"}])
