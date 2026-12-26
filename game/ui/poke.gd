class_name Poke
extends RefCounted
## One fingertip on flat buttons. It must come from the front, push through, and come back out
## before it can press again, so a button never fires twice and never fires from the side.

const NEAR := 0.07               ## metres in front where the button lights up
const ARM := 0.012               ## in front of this the finger is ready to press
const FIRE := -0.003             ## pushed this far in, it presses
const DEEP := -0.12              ## further in than this is a hand passing through

var over := ""                   ## button under the finger, "" for none
var depth := 0.0                 ## metres pushed in
var _ready := false


## id: the button in line with the fingertip. z: metres in front of its face. Returns the id pressed.
func update(id: String, z: float) -> String:
	depth = 0.0
	if id == "" or z > NEAR or z < DEEP:
		over = ""
		_ready = false
		return ""
	over = id
	depth = maxf(ARM * 0.5 - z, 0.0)
	if z > ARM: _ready = true
	elif z < FIRE and _ready:
		_ready = false
		return id
	return ""
