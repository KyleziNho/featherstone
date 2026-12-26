# PLAYER state, 26 December 2026. Covers game/player, game/ui, main.tscn, project.godot, Play.bat

## Done (tested on a Mac only, flat screen or simulated controllers)
- Car, flat controls, three mirrors, cockpit, captions, sounds. All feel numbers are in feel.gd.
- Headset check (learn_coach.gd), with measured glances.
- Mock test: tell-me card, dash fault counter, exam conditions option, sat-nav strip, pause, resume after quitting, report, "Retry this bit".
- Show-me controls: horn, wash_front, wash_rear, lights, demist_front, demist_rear, window. Touch the centre screen, or keys H and 4 to 9. They light a button and make a sound only.
- Parking lessons: parking_geo.gd (paths), parking_lot.gd (place), parking_coach.gd (steps, arrows). Show me, Test me, On my own.

- Rewards (rewards.gd shows, reward_rules.gd decides, glance.gd counts looks of 0.15 s). Not tried in a headset.
  - It reads the examiner's own detectors after each tick. A look is praised only when it can no longer be marked as missed. Blind spot: told as the car moves.
  - Not praised: speed, extra looks, looking round while parking, a lane the examiner did not judge.
  - Options > Mode: Practice, or Exam (silent until the report, still counted).
  - "glance" lines in headset-test.log show how long real looks last. Tune Glance.LONG with them.
- look.gd refuses angles no head can have. Files without "version": 2 are ignored: the first look.json was written by a test, not by the learner. Until the headset check is done again, looks are neither marked nor praised.

## Open fault, first priority
- Real headset: VR starts, but no hands are seen and the car cannot be driven. The coordinator has this.
- The action map only has Touch, Index and khr simple. Godot ignores a controller whose profile is not in the map.
- Gloves are drawn only when get_has_tracking_data() is true (vr_rig.gd, _place_glove).
- Evidence: game\last-run.log and %APPDATA%\Godot\app_userdata\Featherstone Drive\headset-test.log. Look for "Controllers:" and "NOT TRACKED".

## Half done
- "On my own" parking has only been checked for its verdict maths, not driven from start to finish.
- No full 12 km test has been driven through this menu. Only the first metres and jumps were tested.
- The window and washers do not move anything you can see.

## Next
1. Controllers in the headset. 2. Drive a whole mock test. 3. Check text size and panel reach in the headset.

## Known faults
- Door mirrors at the normal setting show no ground nearer than about 6 to 8 m. Parking lessons tilt them down 7 degrees (Mirrors.DIP). Mock tests do not, so bay lines are harder to see there.
- In parking, some points are not in the mirror by design. The dash then says where to look instead.
- Mirror arrows are small on a flat screen.
- If art.gd fails to parse, the plain cockpit is used and it has no centre screen, so no fault counter or lesson text.
- Changing world.gd: after moving the car, main.gd must call world.car_moved(s), or marking by place stops.

## How to test (from the game folder, "godot" = the engine program)
- First: godot --headless --import
- godot --headless --fixed-fps 90 -s res://player/test/unit.gd
- godot --headless --fixed-fps 90 -s res://player/test/headset_sim.gd -- --level=learn --simvr --mute --nosave
- godot --headless --fixed-fps 90 -s res://player/test/parking.gd -- --mute --nosave --flat
- godot --resolution 1600x900 -s res://player/test/mock_flow.gd -- --mute --nosave --flat
- godot --headless --xr-mode off -s res://player/test/rewards.gd -- --mute --nosave   (reward and marking agree; --runs= --seed=)
- godot --headless --xr-mode off -s res://player/test/rewards_game.gd -- --mute --nosave --flat   (add --pics=<folder>, not headless)
- godot --headless --xr-mode off --fixed-fps 90 res://player/test/rewards_route.tscn -- --scene=rio-10 --from=6500 --to=8250
- Pictures go to user://. Start flags are listed at the top of main.gd, for example --level=park-parallel --mode=show.
