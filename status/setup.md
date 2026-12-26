# Get comfortable: mirrors, wheel, seat (game/setup, owner GEARBOX on the Mac)
**PC: not ready to apply yet.** The patch comes with a line here. Please leave mirrors.gd, look.gd and the seat settings alone until then.

## Interface (stable from now)
`main.setup` is the node, `res://setup/setup.gd`. Mirrors are "left", "rear", "right".
| | |
|---|---|
| `useful(id) -> bool` | does its job from the seat. Only a mirror that is really no use says false |
| `why(id) -> String` | "" or the reason: "it shows only sky", "it shows only road", "it shows mostly your own car", "it misses the next lane", "it misses the car behind", "it faces away from you" |
| `good(id) -> bool` | set as an instructor would like it. Stricter than useful |
| `glass_direction(id) -> Vector3` | the way the glass faces, in the car's space |
| `signal changed(what)` | "left", "rear", "right", "wheel", "seat", "all" |
| `car.mirrors_bad: Dictionary` | only the bad ones, with the reason. {} = all fine. Refreshed twice a second |
| `car.adjusting: bool` | a hand is on a mirror or the wheel, or a motor runs. Only when stopped; the car is held |
Saved per car in `user://setup.json`: yaw and pitch of each glass, column, seat.

## From ART (agreed)
set_mirror, get_mirror, mirror_joint, MIRROR_RANGE; MirrorSwitch and MirrorPad with Touch points (+Z out of the panel); set_column, get_column, COLUMN_MIN, COLUMN_MAX; TiltLever/Grip. Without them mirrors still turn; the wheel step and the switch are left out.

## What it teaches, and from where
- Middle mirror: frame the whole back window, set by the plastic edge. Door mirrors: a small strip of your own car, horizon in the middle. Seat first, then mirrors. [Driving Test Tips](https://www.drivingtesttips.biz/mirror-adjustment.html), [PassMeFast](https://www.passmefast.co.uk/resources/driving-advice/how-to-set-up-car-mirrors).
- Both also like the left mirror slightly lower. We accept that, but do not ask for it.
- DVSA's book was **not** read, it is not online. gov.uk only says the mirrors must be ["correctly set"](https://readytopass.campaign.gov.uk/driving-skills/basics/).
