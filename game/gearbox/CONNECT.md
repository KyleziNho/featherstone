# Plug in the manual car (PC, about 5 minutes)
Nothing here changes the automatic: `car.gearbox` is null there, and every added line starts with `if car.gearbox`.

**1. From the repo folder:** `git apply game/gearbox/connect.patch`, then `engine\...godot --headless --path game --import`.
It adds about 45 lines to player_car, vr_rig, car_audio, cockpit and main. If it no longer applies, add them by hand; this is all of it:
| File | What |
|---|---|
| player_car.gd | `var gearbox: Node = null`; after `input.sample(dt)`: `gearbox.before(dt)`; after `v` is worked out: `v = gearbox.step(dt, speed, Feel.BRAKE_MAX * _brk, _pitch) * dir` (this also drops the hill hold); `gearbox.reset()` in reset_to; Circle = handbrake |
| vr_rig.gd `_hands` | `car.gearbox.vr_hands(self, grips, dt)` just before `grab.update`, `car.gearbox.vr_pedals(self)` after the pedals |
| vr_rig.gd `_place_glove` | if `car.gearbox.holds(i)`: draw the glove at `car.gearbox.glove_transform()` |
| car_audio.gd | pitch from `gearbox.rpm`, loudness from `gearbox.load`, silent when stalled |
| cockpit.gd | letter = `gearbox.gear_text()` |
| main.gd | `_set_manual(on)`, two Options rows, right stick click starts a stalled engine, `gearbox.hint` as captions |

**2. Check:** `godot --headless --path game --fixed-fps 90 -s res://gearbox/test/drive.gd` ends with `DRIVE PASS`. Then `Play.bat --manual`, or Options > Car.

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
**Risk:** L2 changes from brake to clutch between levels. Say so on screen when the level changes. If they grab the wrong one, set `gearbox.settings.pedals = "keep_brake"`: L2 stays brake, left thumbstick back = clutch.
**USB pedals or wheel** (much better than either): `learn_pedal(true)`, then `learn_pedal()` each frame while one pedal is pressed and let go; store the answer in `settings.usb.clutch`, `.brake`, `.go`, then `save()`. Never tried with real pedals.

## Tell the learner, once
"Triggers cannot teach your foot the bite. Your real car does that." And in "Clutch works itself": "In your real car, press the clutch for every change."

## Reverse
Left and forward, beside 1st, lift the hand as you push left. Six gears are sourced; the reverse position is likely but NOT confirmed. **Ask which car they learn in**: `settings.gears = 5` and `settings.lift_for_reverse = false` are there, other reverse positions are not yet.
