# Plug in the manual car (PC, about 5 minutes)
Nothing here changes the automatic: `car.gearbox` is null there, and every added line starts with `if car.gearbox`.

**0. Pull first.** The new lever, the hand on the knob, the drill and the recording all come with the pull.
**1. Which wiring have you got?** From the repo folder:
`engine\...godot --headless --path game -s res://gearbox/test/which.gd`
It says one of these. Commit your own work, then:
| It says | Do |
|---|---|
| none | `git apply --3way game/gearbox/connect.patch` |
| first version, d659ef7 | `git apply game/gearbox/connect-2.patch`, then `git apply game/gearbox/connect-from-60c2f68.patch` |
| 60c2f68 | `git apply game/gearbox/connect-from-60c2f68.patch` |
| newest | nothing |
| home-made or half done | next line |

**Replace a home-made one:** commit it, so nothing is lost. `git diff 56ffd24 -- game/player game/ui` shows everything changed since the Mac's copy. Take out only the gear, clutch and lever parts by hand; keep your hands, comfort and speed work. Run which.gd again until it says "none", then `git apply --3way game/gearbox/connect.patch`. If git leaves `<<<<` marks, use the table below.

Then `engine\...godot --headless --path game --import`. By hand, if all else fails:
| File | What |
|---|---|
| player_car.gd | `var gearbox: Node = null`; after `input.sample(dt)`: `gearbox.before(dt)`; after `v` is worked out: `v = gearbox.step(dt, speed, Feel.BRAKE_MAX * _brk, _pitch) * dir` (this also drops the hill hold); `gearbox.reset()` in reset_to; Circle = handbrake |
| vr_rig.gd `_hands` | `car.gearbox.vr_hands(self, grips, dt)` just before `grab.update`, `car.gearbox.vr_pedals(self)` after the pedals |
| vr_rig.gd `_place_glove` | if `car.gearbox.holds(i)`: draw the glove at `car.gearbox.glove_transform()` |
| car_audio.gd | pitch from `gearbox.rpm`, loudness from `gearbox.load`, silent when stalled |
| cockpit.gd | letter = `gearbox.gear_text()`; `kind` "automatic" or "celica" |
| main.gd | `_set_manual(on)`, `_cabin(kind)` swaps cockpit, mirrors, eye height and menu place; "Manual gears" menu; Options rows; right stick click starts a stalled engine; `gearbox.hint` as captions; Options > Gear stick shows `gearbox.options()` and calls `gearbox.choose(id)` |
| vr_rig.gd | `eye` instead of `EYE` (Celica 1.085 m, automatic 1.20 m), `set_eye()` |

**2. Check:** `godot --headless --path game --fixed-fps 90 -s res://gearbox/test/drive.gd` ends with `DRIVE PASS`, `gearbox/test/feel.gd -- --level=gears-place --simvr --mute --nosave` with `FEEL PASS`, `gearbox/test/swap.gd -- --flat --mute --nosave` with `SWAP PASS`. Then `Play.bat --manual`, or Options > Car.

## Controls
| | VR | Keys | Pad |
|---|---|---|---|
| Gear lever | left hand, L1 near the knob, move it | `,` `.` down/up, N, B reverse, numpad 1-5 | right stick is the gate, d-pad down reverse |
| Go | R2 | W | RT |
| Clutch (only "easy" and "real") | L2 | Shift | X |
| Brake | L2 with "clutch works itself"; **right thumbstick pulled back** with the other two | S | LT |
| Handbrake | Circle, or L1 on it and lift or lower | J | B |
| Start after a stall | right stick click | G | right stick click |

**Why L2 is the clutch:** left hand = left foot, right hand = right foot. The bite needs the finest control, and a trigger is finer than a thumbstick. The hand on the lever can still press it. The right thumb brakes, so go and brake are never both pressed, as with one foot.
**When L2 changes job** (any change of clutch help, also inside a lesson, also the first drive of a session): the game brakes the car to a stop by itself, only then swaps the controls, shows each one, and waits for a press of each. Nothing drives before that. Headset only; tested with pretend controllers. If they still mix them up: `gearbox.settings.pedals = "keep_brake"` (L2 stays brake, left thumbstick back = clutch).

**USB pedals or wheel** (much better than either): `learn_pedal(true)`, then `learn_pedal()` each frame while one pedal is pressed and let go; store the answer in `settings.usb.clutch`, `.brake`, `.go`, then `save()`. Never tried with real pedals.

## How the lever feels now (new, nobody has tried it in a headset)
- **First time: Menu > Manual gears > Set up the gear stick.** They rest their left hand on the stick and squeeze. **The stick never moves from its place in the car.** If the hand is more than 6 cm out, it offers a small seat move that happens slowly, only while they hold L1 (R1 leaves the seat alone). The grab area, not drawn, learns where this hand comes down. Then 8 slow changes teach it which way their arm pulls. Then the one-minute drill.
- Only movement since the grab counts, in the car's own directions. Turning the wrist does nothing. The hand is drawn palm over the knob while the real one may drift.
- Close calls go to the gear that makes sense: the table `EASY` in gear_lever.gd, plus revs and speed. A clear move always wins. It also learns their arm from ordinary changes.
- It glows and buzzes within about 17 cm. Forward gears give one sharp tick, back gears two dull ones, reverse three long ones.
- A small gate picture shows while they hold it, so they need not look down.
- Options > Gear stick: hold L1 or press once; left hand or thumbstick flick (left stick forward = up a gear, back = down, long pull back standing still = reverse; with "keep_brake", the right stick); picture; 5 or 6 gears; recording.

**Why these:** VTOL VR keeps hold when the real hand drifts to a comfier place ([Road to VR](https://roadtovr.com/vtol-vr-hands-on-developer-interview-paolo-encarnacion/)). Players there asked to grab from further away or move the controls ([Steam](https://steamcommunity.com/app/667970/discussions/0/598514446184331966)). Downtown Club, a car game with a hand shifter, was praised for swapping to the thumbstick at any time; its reviewer found grip plus trigger on one hand took practice ([UploadVR](https://www.uploadvr.com/downtown-club-review/)). Meta says to snap the hand's pose to fixed things such as levers ([docs](https://developers.meta.com/vr/documentation/unity/unity-isdk-hand-grab-best-practices/)) and to make it glow and sound when in reach ([docs](https://developers.meta.com/vr/design/grab_bp/)). No player reviews about picking wrong gears by hand were found, so the gate sizes are our own.

## Real changes, for tuning (please do this)
Each grab is saved on this PC in `user://gear-shifts.jsonl` (%APPDATA%\Godot\app_userdata\, the game's folder): hand path, gears, speed, time taken, and for each gear which slot the hand was nearest and whether the bias changed it. No name, date, voice or route. **Tell the learner it is there, and ask before sharing it with the Mac.** If they say yes, copy it to `game/gearbox/test/shifts.jsonl` and commit it.
`-s res://gearbox/test/replay.gd` plays it through the lever as it is now and lists each wrong gear. Change a number in gear_lever.gd, run it again.

## Lessons
Menu > Manual gears: set up the gear stick, one-minute gear drill, moving off, hill start, stopping, gears for roundabouts, gears for bends, 1-2-3, the bite, after a stall. One short line at a time, on the dash and as a caption; it waits until the thing is done. When moving off, hill start and stopping are all clean, it offers the next clutch level. The road is made up; speeds are "about" and ours. Taught from DT1 annex 6, Highway Code 122 and gov.uk "Understanding your driving test result".

## Tell the learner, once
"Triggers cannot teach your foot the bite. Your real car does that." And in "Clutch works itself": "In your real car, press the clutch for every change."

## Reverse
The gate is now **1 3 5 over 2 4 R**: the learner kept hitting R instead of 1st, so nothing is left of 1st any more. Reverse is right and back. It opens only below 1 mph, and never straight out of 5th: let the lever rest in the middle first, as the lock in many real boxes makes you ([patent US5289734A](https://patents.google.com/patent/US5289734A/en)). The old six-speed gate is `settings.gate = "6"`.
**Tell the learner once: "Reverse may be somewhere else in your own car. Look at its gear knob."**
