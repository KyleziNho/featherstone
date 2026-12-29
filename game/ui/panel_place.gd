class_name PanelPlace
extends Node
## Where the menu cards stand: 58 cm from the eyes, inside the opening of the windscreen, for any seat and any page.
## Closer is hard on the eyes in a headset. The glass itself is hidden while a menu is open, because at that distance
## the card stands where the glass is. test/hud.gd checks every page: distance, nothing cut, nothing in front of it.

const FAR := 0.58
const MOST := 0.47                ## as big as a page gets: small pages do not grow over the whole windscreen
## [height, along the car] in the car's space. top = the edge of the roof over the glass. low = the dash in front of
## the card. The top of the wheel is read from the car, so it may be moved. mirror = the right edge of the middle mirror: [across, along].
const FRAME := {"automatic": {"top": [1.391, -0.33], "low": [[1.040, -0.55]], "mirror": [0.145, -0.46]},
	"celica": {"top": [1.189, -0.30], "low": [], "mirror": [0.15, -0.40]}}
const RIM := 0.215               ## metres from the middle of the wheel to the outside of its rim
const PILLAR := [0.585, -0.68]    ## the right one: [across, along]

var main: Node
var panel: CardPanel
var _was: Array = []
var mine := true                 ## false while Get comfortable stands the card beside what it is about


func setup(game: Node, p_panel: CardPanel) -> void:
	main = game
	panel = p_panel
	panel.fit = place
	panel.visibility_changed.connect(func(): _glass(not panel.visible))


func _process(_dt: float) -> void:
	if mine and panel.visible and [main.rig.eye(), main.cockpit.kind, wheel(main.cockpit)] != _was: place()


func _glass(on: bool) -> void:
	var g: Node3D = main.cockpit.art.model.get_node_or_null("Glass") if main.cockpit.art and main.cockpit.art.model else null
	if g: g.visible = on


func place() -> void:
	_was = [main.rig.eye(), main.cockpit.kind, wheel(main.cockpit)]
	_glass(not panel.visible)
	if panel.wide <= 0.0 or not mine: return
	panel.transform = at(_was[0], _was[1], _was[2], panel.wide, panel.top + CardPanel.BOTTOM + panel.extra)


## The top of the wheel: [height, along the car].
static func wheel(cockpit: Node3D) -> Array:
	var p: Vector3 = cockpit.transform * cockpit.pivot.transform * Vector3(0, RIM, 0)
	return [p.y, p.z]


static func _up(p: Array, eye: Vector3) -> float: return atan2(float(p[0]) - eye.y, eye.z - float(p[1]))


static func at(eye: Vector3, car: String, rim: Array, wide: float, tall: float) -> Transform3D:
	var f: Dictionary = FRAME.get(car, FRAME.automatic)
	var low := deg_to_rad(-15.0)
	for p in f.low: low = maxf(low, _up(p, eye) + deg_to_rad(0.8))
	low = maxf(low, _up(rim, eye) + deg_to_rad(1.5))
	var high := _up(f.top, eye) - deg_to_rad(1.2)
	if high < deg_to_rad(4.0): high -= deg_to_rad(3.0)                # from high up the front lip of the roof hides more
	if eye.z - float(f.top[1]) < 0.03: high = deg_to_rad(16.0)        # sitting right under it
	if high < low + deg_to_rad(20.0): low = maxf(high - deg_to_rad(20.0), minf(low, _up(rim, eye) + deg_to_rad(0.8)))      # looking down from high up
	high = clampf(high, low + deg_to_rad(18.0), low + deg_to_rad(31.0))
	var left := maxf(atan2(f.mirror[0] - eye.x, maxf(eye.z - f.mirror[1], 0.1)) + deg_to_rad(0.6), deg_to_rad(-25.0))
	if _up(f.top, eye) < deg_to_rad(5.2): left += deg_to_rad(3.0)      # from high up the roof and the mirror close the top left corner
	var right := minf(atan2(PILLAR[0] - eye.x, maxf(eye.z - PILLAR[1], 0.1)), deg_to_rad(24.0))
	var k := minf(MOST, minf(2.0 * FAR * tan((high - low) * 0.5) / tall, 2.0 * FAR * tan((right - left) * 0.5) / wide))
	var up := low + atan(tall * k * 0.5 / FAR)
	var side := clampf(0.0, left + atan(wide * k * 0.5 / FAR), right - atan(wide * k * 0.5 / FAR))
	var away := Vector3(sin(side) * cos(up), sin(up), -cos(side) * cos(up)) * FAR
	var b := Basis.looking_at(away, Vector3.UP).scaled(Vector3.ONE * k)
	return Transform3D(b, eye + away - b * Vector3(0, tall * 0.5 - CardPanel.BOTTOM, 0))
