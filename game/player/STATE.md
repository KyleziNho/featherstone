# PLAYER state, 26 December 2026. Covers game/player, game/ui, main.tscn, project.godot, Play.bat

## Done (tested on a Mac only, flat screen or simulated controllers)
- Car, flat controls, three mirrors, cockpit, captions, sounds. All feel numbers are in feel.gd.
- Headset check (learn_coach.gd), with measured glances.
- Mock test: tell-me card, dash fault counter, exam conditions option, sat-nav strip, pause, resume after quitting, report, "Retry this bit".
- Show-me controls: horn, wash_front, wash_rear, lights, demist_front, demist_rear, window. Touch the centre screen, or keys H and 4 to 9. They light a button and make a sound only.
- Parking lessons: parking_geo.gd (paths), parking_lot.gd (place), parking_coach.gd (steps, arrows). Show me, Test me, On my own.

## Hands (26 December, tested with fake controllers only, not yet in the headset)
- hand_presence.gd: both hands always drawn. Lost: fades where it was, "Press PS on the left controller" after 5 s (2.5 s if never seen).
- hand_controls.gd: reach, glow, squeeze, move, for the selector and the stalk. wheel_grab.gd is the wheel.
- Stalk is on the LEFT of the wheel. Down = left, up = right, as the model shows and as real cars do (NEXT-STEPS.md had it the other way round).
- player_car.gd `gear`: P R N D, `set_gear()`. `hold` and `reverse` still work and are the same thing underneath.
- In a mock test the trigger waits in P for the lever; after 2.5 s of go it slides over by itself. Keys, pad, robot, parking lessons and the thumbstick option just drive off.
- Out of P with no foot on the brake, the car waits for a pedal. With the brake on, letting go creeps.
- menu_hands.gd, dash_hands.gd, ui/poke.gd: poke with a fingertip, or point and pull either trigger.
- hand_hints.gd: L1 Hold, L2 Brake, R1 Hold, R2 Go, by each hand until used once.
- No grip value after 3 s at the wheel: hands hold by themselves. The log says "grip button works" or "no grip button".
- seat_watch.gd: first recentre waits for a still, upright head; later ones only in a menu.
- Tests that pass --nosave or --simvr write user://test-run.log, so the player's headset-test.log is kept.
- Rewards (rewards.gd shows, reward_rules.gd decides, glance.gd counts looks of 0.15 s). Not tried in a headset.
  - It reads the examiner's own detectors after each tick. A look is praised only when it can no longer be marked as missed. Blind spot: told as the car moves.
  - Not praised: speed, extra looks, looking round while parking, a lane the examiner did not judge.
  - Options > Mode: Practice, or Exam (silent until the report, still counted).
  - "glance" lines in headset-test.log show how long real looks last. Tune Glance.LONG with them.
- look.gd refuses angles no head can have. Files without "version": 2 are ignored: the first look.json was written by a test, not by the learner. Until the headset check is done again, looks are neither marked nor praised.

## Steering and pedals (26 December, tested with made-up hands only, not yet in the headset)
- hand_drive.gd decides who steers: a hand that holds, else thumbstick or keys, else a lost hand (3 s), else the wheel straightens. Every change starts from the present steering.
- wheel_grab.gd: soft lock. A squeezed hand never drops the wheel, however far it drifts. The drawn hand stays on its bit of rim. Options > Steering: squeeze and hold, sticky hands, thumbstick.
- feel.gd: 200 degrees centre to lock, linear below 9 mph, calmer in the middle up to 40 mph (`wheel_to_steer`). The rim always matches the hands; only the road wheels change.
- stick_steer.gd: up and down never steer. Car and pedal numbers are in feel.gd.
- drive_recorder.gd: 10 lines a second in a headset, user://drive-trace.csv. The top of that file says how to read it.
- test/feel_bench.ps1 measures before and after and draws the pictures.
- **Not like a real car:** a real wheel needs about 500 degrees to full lock, so a tight left takes roughly 270 degrees there against about 115 here, with pull-push. The last moment of a gentle stop eases off by itself; in a real car the foot must do that. No force in the wheel.

## Parked cars: go or wait? (26 December, scripted drivers only, not yet in the headset)
- Menu > Parked cars. "meet-guide": nine situations in order, yellow Decide band and one short question. "meet-solo": mixed, no help. Card after each: one good, one fix, "See it from above", Again, Next.
- meeting_road.gd (made-up road, NOT a real place, `plan_for(kind, seed)` makes every go different), meeting_driver.gd (oncoming drivers), meeting_rules.gd (the judge, with the Highway Code and DT1 wording quoted at the top), meeting_coach.gd (flow, prompts, card), meeting_replay.gd (plan view on a board).
- `rules.meet` has the keys of coach/INPUTS.md `meeting` and agrees with traffic.gd: own lane is never blamed, backing out counts as letting you through, stopping over 5 s in the narrow part while they wait is blamed.
- Ours, not from a source: every number in meeting_rules.gd (seconds in hand, 6 and 9 s of waiting, how far back the band is) and tucking into a gap. Rule 155 is for single-track roads only.
## Half done
- "On my own" parking has only been checked for its verdict maths, not driven from start to finish.
- No full 12 km test has been driven through this menu. Only the first metres and jumps were tested.
- The window and washers do not move anything you can see.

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
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/meeting.gd -- --seeds=30   (add --only=<situation> --who=<driver> --trace --v)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/meeting_flow.gd -- --mute --nosave --flat   (--pics=<folder>: pictures, not headless)
- godot --resolution 1600x900 -s res://player/test/mock_flow.gd -- --mute --nosave --flat
- godot --headless --xr-mode off -s res://player/test/rewards.gd -- --mute --nosave   (reward and marking agree; --runs= --seed=)
- godot --headless --xr-mode off -s res://player/test/rewards_game.gd -- --mute --nosave --flat   (add --pics=<folder>, not headless)
- godot --headless --xr-mode off --fixed-fps 90 res://player/test/rewards_route.tscn -- --scene=rio-10 --from=6500 --to=8250
- Pictures go to user://. Start flags are listed at the top of main.gd, for example --level=park-parallel --mode=show.
