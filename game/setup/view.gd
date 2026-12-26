extends RefCounted
## What a driver sees in one mirror. Pure maths, all in the car's space, and the same picture rule as mirror_aim in
## game/art/cockpit.gd: a picture seen from behind the glass, a little shrunk by the curve of a door mirror.
## Places on the glass are in glass widths and heights: x -0.5 to 0.5 to the driver's right, y -0.5 to 0.5 up.
##
## "Well set" is what UK driving schools teach: the middle mirror frames the whole back window; a door mirror shows a
## thin strip of the car's own side, with the horizon about halfway up. Sources: status/setup.md.

const STRIP := 0.10                          ## share of a door mirror's width with the car's own side in it, when set for you
const STRIP_OK := Vector2(0.02, 0.24)
const LEVEL_OK := 0.16                       ## horizon at most this far from the middle, in glass heights
const WINDOW_OK := 0.80                      ## share of the back window that shows

var id := ""                                 ## left, rear, right
var size := Vector2(0.2, 0.1)
var curve := 0.0                             ## radius of the glass in metres, 0 = flat
var flank := PackedVector3Array()            ## outermost points of the right side; the left is its mirror image
var window := Rect2(-0.4, 0.98, 0.8, 0.2)    ## back window: left, bottom, width, height...
var window_z := 1.5                          ## ...and how far back
var glass := Transform3D.IDENTITY
var eye := Vector3.ZERO


func faces_you() -> bool: return (glass.affine_inverse() * eye).z > 0.05


## Where on the glass a thing in the car's space shows. INF when it is not behind the picture.
func spot(p: Vector3) -> Vector2:
	var to := glass.affine_inverse()
	var e := to * eye
	var k := 1.0 if curve <= 0.0 else 1.0 / (1.0 + 2.0 * e.z / curve)
	var v := Vector3(e.x, e.y, -e.z) * k
	var q := to * p
	if q.z <= v.z + 0.01: return Vector2.INF
	var t := -v.z / (q.z - v.z)
	return Vector2(lerpf(v.x, q.x, t) / size.x, lerpf(v.y, q.y, t) / size.y)


## Height of the horizon on the middle of the glass. 0 is halfway, above 0 means more road, below 0 more sky.
func horizon() -> float:
	var a := spot(Vector3(-0.15, 0, 1) * 1e5)
	var b := spot(Vector3(0.15, 0, 1) * 1e5)
	if a == Vector2.INF or b == Vector2.INF: return INF
	return a.y if absf(a.x - b.x) < 1e-6 else lerpf(a.y, b.y, (0.0 - a.x) / (b.x - a.x))


## Door mirrors: share of the glass, from the side nearest the car, that shows the car's own side. Below 0: none.
func strip() -> float:
	var s := 1.0 if id == "right" else -1.0
	var most := -INF
	for f in flank:
		var p := spot(Vector3(f.x * s, f.y, f.z))
		if p != Vector2.INF: most = maxf(most, p.x * s + 0.5)
	return most


## Middle mirror: where the back window shows, and how much of it.
func window_spot() -> Rect2:
	var a := spot(Vector3(window.position.x, window.position.y, window_z))
	var b := spot(Vector3(window.end.x, window.end.y, window_z))
	if a == Vector2.INF or b == Vector2.INF: return Rect2()
	return Rect2(a.min(b), (b - a).abs())


func window_share() -> float:
	var r := window_spot()
	if r.get_area() <= 0.0: return 0.0
	return r.intersection(Rect2(-0.5, -0.5, 1, 1)).get_area() / r.get_area()


## How far off, right and up on the glass. Zero is well set.
func off() -> Vector2:
	if not faces_you(): return Vector2.INF
	if id == "rear": return window_spot().get_center()
	var s := 1.0 if id == "right" else -1.0
	return Vector2((strip() - STRIP) * s, horizon())


## Set as an instructor would like it.
func good() -> bool:
	if why_bad() != "": return false
	if id == "rear": return window_share() >= WINDOW_OK
	var n := strip()
	return n >= STRIP_OK.x and n <= STRIP_OK.y and absf(horizon()) <= LEVEL_OK


## "" when it does its job. Much easier to pass than good(): only a mirror that is really no use has a reason.
func why_bad() -> String:
	if not faces_you(): return "it faces away from you"
	var s := 1.0 if id == "right" else -1.0
	# Something that has to show: a car behind, or for a door mirror one in the next lane.
	var p := spot(Vector3(0, 1.0, 20.0) if id == "rear" else Vector3(3.2 * s, 1.0, 25.0))
	if p == Vector2.INF: return "it does not look behind"
	if id != "rear" and strip() > 0.5: return "it shows mostly your own car"
	if absf(p.x) > 0.5: return "it misses the car behind" if id == "rear" else "it misses the next lane"
	var h := horizon()
	return "it shows only sky" if h < -0.42 else "it shows only road" if h > 0.42 else ""


## What to do next, for somebody turning it by hand or with the switch. "" when it is good.
func advice() -> String:
	if good(): return ""
	var o := off()
	if o == Vector2.INF: return "Turn it towards you"
	if id == "rear" and window_share() >= WINDOW_OK: return "Tip it up a bit" if horizon() > 0.0 else "Tip it down a bit"
	if id == "rear":
		var r := window_spot()
		# How much of the window is cut off on each side.
		var x := maxf(-0.5 - r.position.x, 0.0) - maxf(r.end.x - 0.5, 0.0)
		var y := maxf(-0.5 - r.position.y, 0.0) - maxf(r.end.y - 0.5, 0.0)
		if absf(x) * r.size.y > absf(y) * r.size.x: return "Turn it a bit left" if x > 0.0 else "Turn it a bit right"
		return "Tip it down a bit" if y > 0.0 else "Tip it up a bit"
	if absf(o.y) > LEVEL_OK: return "Up a bit" if o.y > 0.0 else "Down a bit"
	var in_ := "left" if id == "right" else "right"
	var out := "right" if id == "right" else "left"
	return ("A bit %s" % out) if strip() > STRIP else ("A bit %s" % in_)
