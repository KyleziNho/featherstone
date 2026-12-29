# PLAYER state, 26 December 2026. Covers game/player, game/ui, main.tscn, project.godot, Play.bat

## Done (tested on a Mac only, flat screen or simulated controllers)
- Car, flat controls, three mirrors, cockpit, captions, sounds. All feel numbers are in feel.gd.
- The tutorial (first_minute.gd), which also measures the glances (look_meter.gd).
- Mock test: sat nav on the small screen, pause, resume after quitting, report, one thing to practise with a button.
- Show-me controls: horn, wash_front, wash_rear, lights, demist_front, demist_rear, window. Touch the centre screen, or keys H and 4 to 9. They light a button and make a sound only.

## Coached drive (26 December, robot and flat screen only, not yet in the headset)
- On the road > Coached drive: rio-10 with every step shown when it is due, stars for what was really done. Starts at once; carries on where they left off.
- Roundabouts tab > Which lane? (ring_quiz.gd): the real roundabout from above, pick the lane, then the signal. Only ways where every lane was read. Early lane (ring_early.gd): the way in only, scored in metres before the line; prompts the first time each way, none after a clean go. ring_ticks.gd: the ticks on the result, from ledger.checks. Tests: ring_games.gd, ring_early.gd. Not tried in the headset.
- Pictures: ui/rings/, made by tools/ring_pics.gd. **Run it after a roundabout or lanes.json changes** (ring_games.gd fails until then). They are also what shows while one loads.
- Roundabouts tab > Vine Island: one way in and out after another, about 40 s each, starting on the move; a short result, then the next by itself. ring_practice.gd (order, guidance, result), world/ring_rounds.gd (the ways, from data/lanes.json only). A new place: its scene, its lanes, one line in PLACES. Test: test/ring.gd. Not tried in the headset.
- guide_plan.gd makes the plan from the route events, the route's own speeds and the marking numbers. To read it: guide_plan_rio-10.txt, written by `test/guide.gd -- --plan`. Write it again after every map export; `--rules` fails if it is out of date. Then run test/make_stop_places.gd.
- guide.gd decides and counts, from the examiner's own record only (detectors.seen, .act, last_frame). guide_show.gd draws. Words go through `_say` to ui/hud.gd.
- It never says go. A lane is named only where its arrows were seen in the photo; elsewhere "Follow the signs" and a dashed ribbon.
- Two good goes at a place: its cues come 2 s later. Four: none. Less than 3 stars: all back. Kept in settings.guide.
- Never in a mock test: its plan is not even built there.
- test/guide.gd is a driver who only knows the cues. A new route: add it to GuidePlan.ROUTES after that driver has done it and someone has looked at the pictures.
- About right, not rules: speeds, gears, how early each cue comes.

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
- Rewards (rewards.gd shows and sounds; the examiner decides, through `coach.good(kind, id)`). Not tried in a headset.
  - Praise and marking come from the same test in coach/detectors.gd, so they cannot disagree. glance.gd is now only for the log and for which mirror gets the tick.
  - Not praised: speed, extra looks, looking round while parking, a lane the examiner did not judge.
  - A mock test is silent until the report, still counted.
  - "glance" lines in headset-test.log show how long real looks last. Tune Glance.LONG with them.
- A pause stops the car dead. Carrying on from a pause at speed counts down 3 s first.
- T, Backspace and pad Y restart a practice bit at once, but ask before throwing away a whole test.
- Hands are only marked while a controller that can be seen is driving. Keys, a pad or the thumbstick are never marked for it.
- Everything shown while driving goes through ui/hud.gd: `main.hud.show_cue(kind, words, icon, secs)`, `drop(kind)`. One thing at a time, low in the windscreen, fixed to the car. Nothing else may draw words in front of the driver. test/hud.gd checks every card and label against both cars at the seat limits; run it after any change to the cockpit art.
- ui/voice.gd: a direction is always spoken to the end. Car messages wait or are only shown; after a safety message the direction is said again.
- Settings > Traffic (light, normal, busy) needs `traffic.set_density` (main 2742473). Until that is merged it does nothing.
- look.gd refuses angles no head can have. Files without "version": 2 are ignored: the first look.json was written by a test, not by the learner. Until the headset check is done again, looks are neither marked nor praised.

## Steering and pedals (26 December, tested with made-up hands only, not yet in the headset)
- hand_drive.gd decides who steers: a hand that holds, else thumbstick or keys, else a lost hand (3 s), else the wheel straightens. Every change starts from the present steering.
- wheel_grab.gd: soft lock. A squeezed hand never drops the wheel, however far it drifts. The drawn hand stays on its bit of rim. With no hand on the wheel the thumbstick steers.
- feel.gd: 200 degrees centre to lock, linear below 9 mph, calmer in the middle up to 40 mph (`wheel_to_steer`). The rim always matches the hands; only the road wheels change.
- stick_steer.gd: up and down never steer. Car and pedal numbers are in feel.gd.
- drive_recorder.gd: 10 lines a second in a headset, user://drive-trace.csv. The top of that file says how to read it.
- test/feel_bench.ps1 measures before and after and draws the pictures.
- **Not like a real car:** a real wheel needs about 500 degrees to full lock, so a tight left takes roughly 270 degrees there against about 115 here, with pull-push. The last moment of a gentle stop eases off by itself; in a real car the foot must do that. No force in the wheel.

## First minute (26 December, tested with made-up hands only, not yet in the headset)
- first_minute.gd, in order: left hand on the wheel, right hand, brake + D, go, brake, stalk left and right, Square, Cross, brake + R, then looks: middle mirror, left, right, left shoulder, right shoulder. Level "learn", mode "first". Settings > Tutorial, and the menu offers it until it is done (user://first-minute.done).
- It judges what the car does, not which button did it. So no grip button, thumbstick, keys and pad all work. Words change with what is in use. Glove labels say LEFT or RIGHT.
- Held still in P except for go and brake; at most 12 mph, and it stops before the first bend. The lever goes back to P if moved without the brake. Only this lesson does that: elsewhere the lever still moves without it.
- Stuck 8 s: an arrow. 16 s: another way (Square, Cross, Circle, thumbstick).
- Looks count by the game's own test (look.gd), and a quick one is enough. look_meter.gd measures the angles, shared with the headset check, which skips its looks once they are known.
- Skip: the dash button, Tab, or the pause menu. Nothing is marked.

## Menus, flow and the small screen (27 December, not yet in the headset)
- status/smooth.md is the plan and decides. test/clear_menus.gd is the plan as a test: run it twice, with --flat and with --simvr, always with --manual.
- menus.gd says what is on every page, ui/board.gd where it stands, ui/card_face.gd how a card looks. The menu is one board with tabs (`Menus.TABS`); `menus.tab` is the open one, kept in settings.tab. To look at every page at once: test/menu_pics.gd.
- next_step.gd: `after()` is what follows a lesson or a test, always of the same kind; `first_thing()` is the one card above the tiles. Also reads settings saved by older versions. profile.gd + data/profile.json: test centre, routes, car, gear pattern. Read those there, never write a car or centre name in code.
- The maps and miles on the test cards: data/route-cards.json, made by tools/route_cards.py. **Run it after a route is exported again** (`--check` only compares).
- ui/names.gd: one name for each thing. test/names.gd fails on a name that is gone.
- **Menu always works**: every way in ends in `main._press_menu()`, in every state. Each start has a number (`_start_no`): code that waits during a start checks it after every wait and stops when it is no longer its own. A half built town is kept in `_half`. test/always_menu.gd presses it everywhere, test/gone_names.gd finds uses of main.x that is gone.
- **Tips**: tips.gd has one for each heading/kind in coach/marking.json. Never taken from another fault or from the place. A new kind of fault needs a line there and one in test/tips.gd, which fails without.
- **Endings are short**: `menus.end()` draws one big heading and at most two lines (`Rewards.lines()` after a test), in letters no smaller than on the other pages. What was not judged is said there only when it changes the result ("Clutch not marked" beside a pass). "Not every fault is checked" and the rest is under All faults, which is always there (`Rewards.left_out()`).
- A test ended early is "Not finished", and Try again is its big button. `main.saved_test()` is the only way to a test that was left: one that has failed is never given back.
- Every end page and the pause page come from `menus.end()` / `menus.pause()`: what is next by its name, Try again, back to its tab.
- **Guidance**: `main.help_on()` is the one place to ask, `help_changed` the signal, `set_guidance()` to change it, `settings.guidance` keeps it. Always off in a mock test.
- **Small screen** (ui/dash_screen.gd): a coach emits `lesson({icon, main, next})`, 4 words each at most, nothing else; {} brings the clock back. The windscreen shows the same words. test/small_screen.gd fails on long, repeated or cut off words. In a mock test only the sat nav or the clock.
- Changing place: main.gd goes dark, builds, signs up the starting line, opens. A town is built on a thread (`_load_world`), then put in the scene a few ms per frame (`_add_slowly`). So nothing called from DriveWorld.setup may use get_tree(), global_* or the player. test/start_times.gd measures it.
- A pick (CardPanel.press): card goes in and turns blue, others fade, 0.24 s (0.1 s for a tab or a setting), then `chosen` once.
- park_marks.gd is PARKING's. stop_marks.gd, routes: arrow at a red light or a zebra with someone at it, hollow triangle at a give way or roundabout, box for "Pull up on the left". From the examiner's own events. Only with Guidance.
- stop_places.json: the places where the painted line agrees with the examiner's line; anywhere else gets no marker. **After the Mac changes a route or its paint, run** test/make_stop_places.gd (`-- --check` only compares).
- screen_tap.gd: a tap on the dash screen itself = the pause page. An open hand, straight at it, and back or resting. Pointing only standing still, within 32 cm, away from the lever.
- test_over.gd: a sure serious or dangerous fault, or the 16th driving fault, ends a whole mock test. "Finish the drive" goes on from the same spot; the result stays a fail. Not for doubtful faults, a lost controller, the gear controls check, a bit tried again or lessons.
- Door mirrors: the glass no longer turns inside its housing for parking. Only the reflection tilts.
- A test ends by itself: test/test_end.gd stops it after an error in the test or after --limit=<minutes> (20). Never wait for frame_post_draw when headless: it does not come.

## Parking (27 December, pretend drivers only, not yet in the headset)
- Four lessons, one way to do each: one drive from start to finish. **The car is never moved** except at the start and on Again. No modes. Guidance off = the same drive, only what is asked for is shown, and a calm result.
- parking_geo.gd: the places and what counts as an end. parking_plan.gd: finds a way in from wherever the car is, with its real turning circle, on another thread. parking_coach.gd: follows, bends the route when the car strays, one cue at a time, judges the end. park_marks.gd: draws it (look: art/park_look.gd) and the small steering bar: white is the wheel, amber where it should be, green when they meet.
- Two corrections that fail: "Out, then start again", with a gentler curve. After each failed go, the steering cue comes a little sooner, for someone who turns late.
- parking_passer.gd: every other go one car comes by. It waits or goes past, never hits or pushes anyone.
- What to do is from gov.uk and DVSA's DT1 1.27 (list at the top of parking_coach.gd). **Ours, no source:** every distance and speed, 60 cm as close enough to the kerb, and the steering points. The voice says once that the instructor's own reference points come first.
- Looks and signals: across to the right = mirrors, signal right, right blind spot (Highway Code 161, 159); moving off again = look all round, signal if needed (159); reversing = all round before and all the way (202); signal off after (103). "Look both ways" on the way out of a bay: no rule found. Signals are really checked; looks only when the headset can tell. Neither is marked like on the test: the result names one thing kindly.
- Cost: a new cue checks its words, fills the screens and speaks in three ticks, not one; the other car is made while the lesson loads. Worst tick about 0.8 ms on the Mac (test/parking.gd --time --save, --merge).

## One controller off (spare_brake.gd, controller_watch.gd), all levels
- "Off" = lost, and no button from it for 5 s. The caption then says which one, again and again.
- Left off: the right thumbstick pulled straight back is the brake. Not when pushed up, sideways, diagonal, flicked, or while the left one is seen or in use.
- Left off for 20 s or never on: the car will not leave a standstill until that brake, a key or a pad has been used.

## Parked cars: go or wait? (26 December, scripted drivers only, not yet in the headset)
- Menu > Practise > Parked cars starts "meet-cars" at once: nine situations in order, then mixed. Yellow Decide band and one short question with Guidance. Card after each: one good, one fix, a film from above.
- meeting_road.gd (made-up road, NOT a real place, `plan_for(kind, seed)` makes every go different), meeting_driver.gd (oncoming drivers), meeting_rules.gd (the judge, with the Highway Code and DT1 wording quoted at the top), meeting_coach.gd (flow, prompts, card), meeting_replay.gd (plan view on a board).
- `rules.meet` has the keys of coach/INPUTS.md `meeting` and agrees with traffic.gd: own lane is never blamed, backing out counts as letting you through, stopping over 5 s in the narrow part while they wait is blamed.
- Ours, not from a source: every number in meeting_rules.gd (seconds in hand, 6 and 9 s of waiting, how far back the band is) and tucking into a gap. Rule 155 is for single-track roads only.

## Half done
- Full 12 km tests have only been driven by a test robot (tests/full_mock.gd), never by a person.
- The window and washers do not move anything you can see.

## Next
1. Try the hands in the headset, and read the log for the grip line. 2. Drive a whole mock test. 3. Check text size and panel reach in the headset.

## Known faults
- Door mirrors at the normal setting show no ground nearer than about 6 to 8 m. Parking lessons tilt them down 7 degrees (Mirrors.DIP). Mock tests do not, so bay lines are harder to see there.
- Mirror arrows are small on a flat screen.
- Raising or lowering the seat a lot shifts the door mirror view to sky or road: the mirrors are not re-aimed for the seat.
- 70 of 128 stop places have no marker, because the paint and the examiner's line do not clearly agree there (mostly zebras where no line was found, and give ways where the paint is split, curved or missing).
- If art.gd fails to parse, the plain cockpit is used and it has no centre screen, so no fault counter or lesson text.
- Changing world.gd: after moving the car, main.gd must call world.car_moved(s), or marking by place stops.

## How to test (from the game folder, "godot" = the engine program)
- First: godot --headless --import
- godot --headless --fixed-fps 90 -s res://player/test/unit.gd
- godot --headless --fixed-fps 90 -s res://player/test/handling.gd -- --level=learn --mute --nosave --flat
- powershell -File player\test\feel_bench.ps1 -Out <folder>
- Set APPDATA to a spare folder first, so tests never touch the player's own files.
- godot --headless --fixed-fps 90 -s res://player/test/hands_sim.gd -- --simvr --mute --nosave   (--mock: real route, heavy. --pics: pictures, not headless)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/parking.gd -- --mute --nosave --flat --onethread   (four pretend drivers; --manual --seeds= --only= --who= --v; --nohelp: guidance off; --time without --onethread: what it costs)
- godot --xr-mode off --resolution 1280x800 --fixed-fps 90 -s res://player/test/parking_pics.gd -- --mute --nosave --flat --onethread --out=<folder>   (--only= --manual)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/meeting.gd -- --seeds=30   (add --only=<situation> --who=<driver> --trace --v)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/meeting_flow.gd -- --mute --nosave --flat   (--pics=<folder>: pictures, not headless)
- godot --resolution 1600x900 -s res://player/test/mock_flow.gd -- --mute --nosave --flat
- godot --headless --xr-mode off -s res://player/test/rewards.gd -- --mute --nosave   (reward and marking agree; --runs= --seed=)
- godot --headless --xr-mode off -s res://player/test/rewards_game.gd -- --mute --nosave --flat   (add --pics=<folder>, not headless)
- godot --headless --xr-mode off -s res://player/test/fair_play.gd -- --simvr --mute --nosave   (pause, restart, retry, hands, captions; pictures without --headless)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/tutorial.gd -- --simvr --mute --nosave   (--flat: keys and pad. --pics=<folder>: pictures, not headless)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_menus.gd -- --flat --manual --mute --nosave   and again with --simvr for --flat   (pages, picks; --pics=<folder>, not headless)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_marks.gd -- --flat --mute --nosave   (arrows on the routes; --pics=<folder>)
- godot --headless --xr-mode off -s res://player/test/mirror_black.gd   (no black in the mirrors)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/test_over.gd -- --simvr --mute --nosave   (test over, screen tap, Help; --taps: only the screen; --pics=<folder>)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/clear_quiet.gd -- --flat --mute   (clears the saves: spare APPDATA only)
- Pictures go to user://. Start flags are listed at the top of main.gd, for example --level=park-parallel --mode=show.
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/hitches.gd -- --manual --mute --nosave --flat --from=60 --to=1000 --save=a.var   (script time per frame by part. Run three times, then --merge=a.var,b.var,c.var: other programs pause a run by 10 to 50 ms, and only the quickest of three shows our own code. --density=light, normal or busy)
- godot --xr-mode off --resolution 640x360 -s res://player/test/draw_cost.gd -- --manual --mute --nosave --flat --at=900,6580   (picture cost at the headset's pixels, needs a window: never while the learner plays)
- godot --xr-mode off --resolution 640x360 -s res://player/test/voice_cost.gd   (cutting off a spoken line must not freeze the game. Silent, needs a window)
- Spoken lines are played from sound files made on this computer by Play.bat before the game starts (ui/voice_lines.gd lists them, ui/make-voice.ps1 makes them, about 12 s the first time, then 0.3 s, never more than 30 s; about 60 MB in user://voice). Never commit those files. A line without one is spoken by Windows as before, costs one 60 ms frame, and has a file at the next start.
- godot --xr-mode off --resolution 640x360 -s res://player/test/voice_clips.gd   (starts without stopping the game, heard to its end. Silent, needs a window and the files)
- godot --headless --xr-mode off --fixed-fps 90 -s res://player/test/voice_coverage.gd -- --manual --mute --nosave --flat --from=60 --to=2500   (which spoken lines of a mock test have no sound file; ui/voice_lines.gd first)
