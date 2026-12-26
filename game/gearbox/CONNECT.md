# Plug in the manual car (PC, about 5 minutes)
Nothing here changes the automatic: `car.gearbox` is null there, and every added line starts with `if car.gearbox`.

**1. From the repo folder**, whichever fits:
- Nothing applied yet: `git apply game/gearbox/connect.patch`
- First version (d659ef7) already applied: `git apply game/gearbox/connect-2.patch`

Then `engine\...godot --headless --path game --import`. If a patch does not apply, add the lines by hand:
| File | What |
|---|---|
| player_car.gd | `var gearbox: Node = null`; after `input.sample(dt)`: `gearbox.before(dt)`; after `v` is worked out: `v = gearbox.step(dt, speed, Feel.BRAKE_MAX * _brk, _pitch) * dir` (this also drops the hill hold); `gearbox.reset()` in reset_to; Circle = handbrake |
| vr_rig.gd `_hands` | `car.gearbox.vr_hands(self, grips, dt)` just before `grab.update`, `car.gearbox.vr_pedals(self)` after the pedals |
| vr_rig.gd `_place_glove` | if `car.gearbox.holds(i)`: draw the glove at `car.gearbox.glove_transform()` |
| car_audio.gd | pitch from `gearbox.rpm`, loudness from `gearbox.load`, silent when stalled |
| cockpit.gd | letter = `gearbox.gear_text()`; `kind` "automatic" or "celica" |
| main.gd | `_set_manual(on)`, `_cabin(kind)` swaps cockpit, mirrors, eye height and menu place; "Manual gears" menu; Options rows; right stick click starts a stalled engine; `gearbox.hint` as captions |
| vr_rig.gd | `eye` instead of `EYE` (Celica 1.085 m, automatic 1.20 m), `set_eye()` |

**2. Check:** `godot --headless --path game --fixed-fps 90 -s res://gearbox/test/drive.gd` ends with `DRIVE PASS`, `gearbox/test/swap.gd -- --flat --mute --nosave` with `SWAP PASS`. Then `Play.bat --manual`, or Options > Car.

## Controls
| | VR | Keys | Pad |
|---|---|---|---|
| Gear lever | left hand, L1 near the knob, move it | `,` `.` down/up, N, B reverse, numpad 1-6 | right stick is the gate, d-pad down reverse |
| Go | R2 | W | RT |
| Clutch (only "easy" and "real") | L2 | Shift | X |
| Brake | L2 with "clutch works itself"; **right thumbstick pulled back** with the other two | S | LT |
| Handbrake | Circle, or L1 on it and lift or lower | J | B |
| Start after a stall | right stick click | G | right stick click |

**Why L2 is the clutch:** left hand = left foot, right hand = right foot. The bite needs the finest control, and a trigger is finer than a thumbstick. The hand on the lever can still press it. The right thumb brakes, so go and brake are never both pressed, as with one foot.
**When L2 changes job** (any change of clutch help, also inside a lesson, also the first drive of a session): the game brakes the car to a stop by itself, only then swaps the controls, shows each one, and waits for a press of each. Nothing drives before that. Headset only; tested with pretend controllers. If they still mix them up: `gearbox.settings.pedals = "keep_brake"` (L2 stays brake, left thumbstick back = clutch).

**USB pedals or wheel** (much better than either): `learn_pedal(true)`, then `learn_pedal()` each frame while one pedal is pressed and let go; store the answer in `settings.usb.clutch`, `.brake`, `.go`, then `save()`. Never tried with real pedals.

## Lessons
Menu > Manual gears: moving off, hill start, stopping, gears for roundabouts, gears for bends, 1-2-3, the bite, after a stall. One short line at a time, on the dash and as a caption; it waits until the thing is done. When moving off, hill start and stopping are all clean, it offers the next clutch level. The road is made up; speeds are "about" and ours. Taught from DT1 annex 6, Highway Code 122 and gov.uk "Understanding your driving test result".

## Tell the learner, once
"Triggers cannot teach your foot the bite. Your real car does that." And in "Clutch works itself": "In your real car, press the clutch for every change."

## Reverse
The gate is now **1 3 5 over 2 4 R**: the learner kept hitting R instead of 1st, so nothing is left of 1st any more. Reverse is right and back. It opens only below 1 mph, and never straight out of 5th: let the lever rest in the middle first, as the lock in many real boxes makes you ([patent US5289734A](https://patents.google.com/patent/US5289734A/en)). The old six-speed gate is `settings.gate = "6"`.
**Tell the learner once: "Reverse may be somewhere else in your own car. Look at its gear knob."**
