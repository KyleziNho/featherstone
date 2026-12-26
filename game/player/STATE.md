# PLAYER state, 26 December 2026. Covers game/player, game/ui, main.tscn, project.godot, Play.bat

## Done (tested on a Mac only, flat screen or simulated controllers)
- Car, flat controls, three mirrors, cockpit, captions, sounds. All feel numbers are in feel.gd.
- Headset check (learn_coach.gd), with measured glances.
- Mock test: tell-me card, dash fault counter, exam conditions option, sat-nav strip, pause, resume after quitting, report, "Retry this bit".
- Show-me controls are real ones: see "Car controls" below.
- Parking lessons: parking_geo.gd (paths), parking_lot.gd (place), parking_coach.gd (steps, arrows). Show me, Test me, On my own.

## Hands (26 December, tested with fake controllers only, not yet in the headset)
- hand_presence.gd: both hands always drawn. Lost: fades where it was, "Press PS on the left controller" after 5 s (2.5 s if never seen).
- hand_controls.gd: reach, glow, squeeze, move, for the selector and the stalk. wheel_grab.gd is the wheel.
- stalk_touch.gd: signalling with an open left hand, no squeeze: down is left, up is right, the other way back to the middle (a long push goes through to the other side). A push is a short, mostly upright stroke that starts AND ends at the stalk; it clicks as the hand slows. A stroke straight off the wheel, or by a hand that has just arrived, waits 0.25 s for a squeeze first. With L1 holding, only tilting the hand counts, and only with the wheel still. Squeezing the stalk, Square and Cross still work.
- Self-cancel (player_car.gd): after a clear turn towards the signal it goes off when the wheel is back at half of its furthest. Clear = 30 degrees of wheel and 20 degrees of road, or 60 degrees of wheel. Lane changes and gentle bends do not do it: the learner cancels, as in many real cars.
- Stalk is on the LEFT of the wheel. Down = left, up = right, as the model shows and as real cars do (NEXT-STEPS.md had it the other way round).
- player_car.gd `gear`: P R N D, `set_gear()`. `hold` and `reverse` still work and are the same thing underneath.
- In a mock test the trigger waits in P for the lever; after 2.5 s of go it slides over by itself. Keys, pad, robot, parking lessons and the thumbstick option just drive off.
- Out of P with no foot on the brake, the car waits for a pedal. With the brake on, letting go creeps.
- menu_hands.gd, dash_hands.gd, ui/poke.gd: poke with a fingertip, or point and pull either trigger.
- hand_hints.gd: L1 Hold, L2 Brake, R1 Hold, R2 Go, by each hand until used once.
- No grip value after 3 s at the wheel: hands hold by themselves. The log says "grip button works" or "no grip button".
- seat_watch.gd: first recentre waits for a still, upright head; later ones only in a menu.
- Tests that pass --nosave or --simvr write user://test-run.log, so the player's headset-test.log is kept.
- Rewards (rewards.gd shows and sounds; the examiner decides, through `coach.good(kind, id)`). Not tried in a headset.
  - Praise and marking come from the same test in coach/detectors.gd, so they cannot disagree. glance.gd is now only for the log and for which mirror gets the tick.
  - Not praised: speed, extra looks, looking round while parking, a lane the examiner did not judge.
  - Options > Mode: Practice, or Exam (silent until the report, still counted).
  - "glance" lines in headset-test.log show how long real looks last. Tune Glance.LONG with them.
- A pause stops the car dead. Carrying on from a pause at speed counts down 3 s first.
- T, Backspace and pad Y restart a practice bit at once, but ask before throwing away a whole test.
- Hands are only marked while a controller that can be seen is driving. Keys, a pad or the thumbstick are never marked for it.
- Captions wrap to two lines, 0.60 m wide, to stay clear of the windscreen pillar.
- look.gd refuses angles no head can have. Files without "version": 2 are ignored: the first look.json was written by a test, not by the learner. Until the headset check is done again, looks are neither marked nor praised.

## Steering and pedals (26 December, tested with made-up hands only, not yet in the headset)
- hand_drive.gd decides who steers: a hand that holds, else thumbstick or keys, else a lost hand (3 s), else the wheel straightens. Every change starts from the present steering.
- wheel_grab.gd: soft lock. A squeezed hand never drops the wheel, however far it drifts. The drawn hand stays on its bit of rim. Options > Steering: squeeze and hold, sticky hands, thumbstick.
- feel.gd: 200 degrees centre to lock, linear below 9 mph, calmer in the middle up to 40 mph (`wheel_to_steer`). The rim always matches the hands; only the road wheels change.
- stick_steer.gd: up and down never steer. Car and pedal numbers are in feel.gd.
- drive_recorder.gd: 10 lines a second in a headset, user://drive-trace.csv. The top of that file says how to read it.
- test/feel_bench.ps1 measures before and after and draws the pictures.
- **Not like a real car:** a real wheel needs about 500 degrees to full lock, so a tight left takes roughly 270 degrees there against about 115 here, with pull-push. The last moment of a gentle stop eases off by itself; in a real car the foot must do that. No force in the wheel.

## First minute (26 December, tested with made-up hands only, not yet in the headset)
- first_minute.gd, in order: left hand on the wheel, right hand, brake + D, go, brake, stalk left and right, Square, Cross, brake + R, then looks: middle mirror, left, right, left shoulder, right shoulder. Level "learn", mode "first". Menu > How it works > The controls. Offered once at the first start (user://first-minute.done; --first offers it again).
- It judges what the car does, not which button did it. So no grip button, thumbstick, keys and pad all work. Words change with what is in use. Glove labels say LEFT or RIGHT.
- Held still in P except for go and brake; at most 12 mph, and it stops before the first bend. The lever goes back to P if moved without the brake. Only this lesson does that: elsewhere the lever still moves without it.
- Stuck 8 s: an arrow. 16 s: another way (Square, Cross, Circle, thumbstick).
- Looks count by the game's own test (look.gd), and a quick one is enough. look_meter.gd measures the angles, shared with the headset check, which skips its looks once they are known.
- Skip: the dash button, Tab, or the pause menu. Nothing is marked.
- what_counts.gd: "Game sees / Game can't see". The test checks its words against coach/marking.json, so change both together.

## Car controls (26 December, tested with made-up hands, keys and pad only, not yet in the headset)
- car_controls.gd: horn (wheel centre), washers (right stalk: pull = front, push = rear), light dial (by the door), front and rear demister buttons and hazard (centre), window switch (driver's door). Works on both cockpits. Nothing depends on the gears; either hand can press.
- Places: `PLACES` in car_controls.gd and `PANES` in glass_fx.gd, one line per cockpit (automatic, celica, plain), chosen by `art.kind`. Wheel, right stalk and dials are found by node. setup() can run again, so the controls follow when the cockpit is swapped.
- A press is a push (dash_hands.gd): sideways movement is ignored, and the horn also wants 0.08 s or in and out. In real sessions a passing hand had sounded it.
- symbols.gd draws every symbol and diagram. glass_fx.gd: spray, wipers, warm air, side window; drawn only while in use.
- dash_hands.gd presses with a fingertip; hand_controls.gd takes hold of the washer stalk (item "wiper").
- What answers the examiner: lights and demisters switched ON; the window opened AND closed. Hazard is never asked for.
- Keys: H, 4 to 9, 0 = hazard. Pad: left stick press horn, D-pad up/down washers, left/right demisters, X lights (held: hazard), right stick press window.
- "Show me, tell me" is OFF in the mock test unless switched on (settings.checks, or --checks): no card, no question, nothing marked, and the report says "not included". Switched on: one tell-me card before driving, then one show-me done by working the real control.
- Menu > How it works > More: that switch, find_controls.gd (mode "find", each control once, no quiz) and tell_me.gd. Never offered anywhere else: the learner finds "where is it" questions useless. Official words from gov.uk, checked 26 December 2026.
- **Not like a real car:** the window switch is pressed again to close; real ones are lifted. The rear window is only seen in the middle mirror.

## One controller off (spare_brake.gd, controller_watch.gd), all levels
- "Off" = lost, and no button from it for 5 s. The caption then says which one, again and again.
- Left off: the right thumbstick pulled straight back is the brake. Not when pushed up, sideways, diagonal, flicked, or while the left one is seen or in use.
- Left off for 20 s or never on: the car will not leave a standstill until that brake, a key or a pad has been used.

## Half done
- "On my own" parking has only been checked for its verdict maths, not driven from start to finish.
- Full 12 km tests have only been driven by a test robot (tests/full_mock.gd), never by a person.

## Next
1. Try the hands in the headset, and read the log for the grip line. 2. Drive a whole mock test. 3. Check text size and panel reach in the headset.

## Known faults
- Door mirrors at the normal setting show no ground nearer than about 6 to 8 m. Parking lessons tilt them down 7 degrees (Mirrors.DIP). Mock tests do not, so bay lines are harder to see there.
- In parking, some points are not in the mirror by design. The dash then says where to look instead.
- Mirror arrows are small on a flat screen.
- If art.gd fails to parse, the plain cockpit is used and it has no centre screen, so no fault counter or lesson text.
- Changing world.gd: after moving the car, main.gd must call world.car_moved(s), or marking by place stops.

## How to test (from the game folder, "godot" = the engine program)
- First: godot --headless --import
- godot --headless --fixed-fps 90 -s res://player/test/unit.gd
- godot --headless --fixed-fps 90 -s res://player/test/handling.gd -- --level=learn --mute --nosave --flat
- powershell -File player\test\feel_bench.ps1 -Out <folder>
- Set APPDATA to a spare folder first, so tests never touch the player's own files.
- godot --headless --fixed-fps 90 -s res://player/test/headset_sim.gd -- --level=learn --simvr --mute --nosave
- godot --headless --fixed-fps 90 -s res://player/test/hands_sim.gd -- --simvr --mute --nosave   (--mock: real route, heavy. --pics: pictures, not headless)
- godot --headless --fixed-fps 90 -s res://player/test/parking.gd -- --mute --nosave --flat
- godot --resolution 1600x900 -s res://player/test/mock_flow.gd -- --mute --nosave --flat
- godot --headless --xr-mode off -s res://player/test/rewards.gd -- --mute --nosave   (reward and marking agree; --runs= --seed=)
- godot --headless --xr-mode off -s res://player/test/rewards_game.gd -- --mute --nosave --flat   (add --pics=<folder>, not headless)
- godot --headless --xr-mode off -s res://player/test/fair_play.gd -- --simvr --mute --nosave   (pause, restart, retry, hands, captions; pictures without --headless)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/signal.gd -- --simvr --mute --nosave   (--manual, --seed=2, --only=push,pass,rim,both,cancel)
- godot --headless --xr-mode off --fixed-fps 90 res://player/test/signal_route.tscn -- --scene=rio-10 --from=0 --to=6000 --exam   (the examiner and the self-cancel on the real route)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/first_minute.gd -- --simvr --mute --nosave   (--flat: keys and pad. --pics=<folder>: pictures, not headless)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/controls.gd -- --simvr --mute --nosave   (--manual, --plain, --mock, --flat, --pics=<folder>)
- Pictures go to user://. Start flags are listed at the top of main.gd, for example --level=park-parallel --mode=show.
