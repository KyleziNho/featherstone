class_name StartBanner
extends Node3D
## "This is what you picked": a tick and the name of what is starting, for a moment, where the cards were.

const SECS := 1.7
var words := ""
var left := 0.0
var board: CardPanel              ## a page that opens meanwhile keeps its place: the banner goes above it
var moving := func() -> bool: return false      ## it goes at once when the car moves
const HIGH := 0.36                ## with no page: up in the sky, so the road and the signs beside it stay in sight


func say(title: String, icon := "") -> void:
	hush()
	words = title
	var w := maxf(0.34 + title.length() * 0.027, 0.60)
	add_child(CardPanel.plate(Vector2(w, 0.15), CardFace.CHOSEN, 0.04, 20))
	var has_pic := icon != "" and CardIcon.has(icon)
	var tick := CardIcon.make("tick", 0.085, Color.WHITE, 21)
	tick.position = Vector3(-w * 0.5 + 0.075, 0, 0.004)
	add_child(tick)
	var l := CardPanel.text(title, minf(0.052, (w - 0.32) / maxf(title.length() * 0.50, 1.0)))
	l.render_priority = 21
	l.position = Vector3(0, 0, 0.004)
	add_child(l)
	if has_pic:
		var p := CardIcon.make(icon, 0.105, Color.WHITE, 21)
		p.position = Vector3(w * 0.5 - 0.08, 0, 0.004)
		add_child(p)
	left = SECS
	visible = true


func hush() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	words = ""
	left = 0.0
	visible = false


func _process(dt: float) -> void:
	if left <= 0.0: return
	if board: position = board.position + board.basis.y * (board.top + 0.10 if board.visible else HIGH)
	if left < SECS - 0.3 and moving.call(): left = 0.0
	left -= dt
	if left <= 0.0: hush()
