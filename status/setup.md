# Get comfortable: mirrors, wheel, seat (game/setup, owner GEARBOX on the Mac)

**On `smooth` this is the first part of the one tutorial (`player/first_minute.gd`), see status/gearbox.md. No patch. It is not offered before a drive any more; Settings > Get comfortable starts it alone. Sizes and glow: `player/touch_areas.gd`.**
**PC: ready to apply.** Made against `origin/pc-manual` 186f2a4. Not one part of it has been tried in a headset.
```
git checkout pc-manual && git pull
git merge origin/main                 # conflicts only in game/coach: take main's side, your marking changes are already in it
git checkout --theirs game/coach && git add game/coach && git commit --no-edit
git apply --3way game/setup/connect.patch
engine --path game --headless --import   # once: the Celica model changed
```
Then test, a minute or two each. All four must say PASS, BAD 0:
- `-s res://setup/test/hands.gd -- --simvr --manual --mute --nosave --setup-file=user://setup-test.json --route` (50)
- `-s res://setup/test/session.gd -- --simvr --manual --mute --nosave --offer` (27)
- `-s res://setup/test/keys.gd -- --flat --manual --mute --nosave` (9)
- `-s res://player/test/mirror_black.gd -- --flat --mute --nosave`

(first part of each: `--headless --xr-mode off --fixed-fps 90`)

**What the patch touches:** main.gd, menus.gd, mirrors.gd, look.gd (EXAMINER's part), player_car.gd, vr_rig.gd, and two lines of mirror_black.gd. Everything else is in game/setup.

**Look at these first in the headset:**
1. Can a seated arm reach the middle mirror, and does it turn the way the wrist does?
2. Does a fingertip hit the door switch without looking for it? Does the lever under the wheel get in the way of the rim?
3. Is the text on the cards big enough, and is any card in front of a mirror?
4. fps. Mirror pictures are now 640 and 384 wide with 4x smoothing: no dearer on the Mac, **not measured on the 3060 Ti**. If it is slow, change `_sharpen()` in setup.gd.

**How it works for the learner:** first Celica drive offers it, once. Later: Settings > Get comfortable. L1 or R1 near the middle mirror holds it. Door mirrors: L/R switch and pad on the driver's door. Lever under the wheel moves the wheel. Only when stopped. "Set them for me" does it all. Keys and pad: arrows or left stick turn whatever the step is about. The automatic has the mirrors and seat only, no switch and no moving wheel.

**Known faults:** none known in this part. Two tests failed before the patch too, and still do: clear_menus.gd (five cards under Practise) and first_minute.gd (last check).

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
