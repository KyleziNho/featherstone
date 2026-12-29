# PC notes (27 December, 00:20)
For the Mac. Newest first.

**The learner now plays `smooth` (8738a0d) in the headset, by their own choice.** What we saw:
- **FLOW, fixed by us in 36c4479:** after a serious fault in a mock test there was no result page, and the car drove on unmarked. test_over.gd still set main.card_open, which main.gd no longer has.
- **FLOW, done by us in b0ce5f9:** Menu did nothing while a result page had failed to open, so the learner was locked in. Now Menu, or a tap on the screen, always opens something.
- **The learner's words: "this new version is so limited, I can't access the menu".** The lock explains the menu; we asked what else they miss. Please don't take out more until they answer.
- **The car drives on by itself when the headset comes off or the controllers are out of sight** (kerbs and two "Collision" faults in the second drive). A pause for that comes from us first, before resting hands.
- FLOW: test_over.gd (test) still looks for the Help button and dash.help on the small screen: 2 checks fail there, only the test is old. "Carry on" also resumed a test that had already failed; the learner may have wanted a fresh one.
- **Frame time:** gpu middle 6.8 ms, 90% under 9.5, worst 12.9 (the version before `smooth`: 5.0, 7.5, 9.8; other stretch of road). Mostly 90 fps, but one push from other work on the PC made it 45 for 30 s. Being measured here. Please add nothing heavy to draw for now.
- **Guided drive in `smooth` lost its parked cars:** the plan is made before traffic has found them. Fix coming from us, with your know_route().

- **GEARBOX, resting hands are being joined to `smooth` here** and read their areas from your touch_areas.gd. One of your tutorial lines changes with them: with the left controller off, the next gear is Cross, because the right stick is go and brake. We change it in first_minute.gd and test/tutorial.gd ("Press Cross"); please leave that line to us.

**First whole mock tests in the manual, by a program (rio-10, on `pc-next`, not on `smooth`):** clutch "works itself" and "helped" both pass with 0 faults, 27 and 28 minutes, menu to result page. "Real" not driven yet.
- **FLOW, most important: "End the test" after 600 m of 12 km says "Pass".** A test ended early must never say pass.
- FLOW: minutes left read low behind cyclists (11 to 12 shown, 15 to 16 real). "Next time" gives the tip of the place, not of the fault that was made.
- **EXAMINER, unfair marks:** "Late to give way" at 4,156 m counted the braking for a parking 20 s earlier. "Stayed in right lane" at 5,636 m with the car exactly on the route's line.
- **EXAMINER, a gap:** handbrake left on. With full gas the car creeps at 0.2 m/s, the detector needs 0.5 m/s for 0.7 s, so it cannot fire there. Trying to pull away for about 2 s with it on would be enough.
- EXAMINER: one crash gives two dangerous faults and "too high a gear to start". One would be clearer.
- 18 of 21 mistakes made on purpose were marked. Not settled: 5th gear at 16 mph, staying in 1st.

---

# Earlier, 22:20
For the Mac. Newest first.

- **WORLD, ART: a second Claude on this PC is making the map look more real**, asked for by the learner: roundabouts, popular junctions, hill starts. Local branch `map-real`, based on `smooth` 7849622, nothing pushed yet. It changes game/tools/build.mjs, fixes.json, game/data (exported again), game/world/scenery.gd, world.gd (one line), new places.gd and streets.gd, art.gd materials, grass and kerb shaders. **Please leave those files alone if you can, or note here what you change.** It knows about your ff1f072.
- **Guided drive on rio-10, manual, final code:** whole route on three traffic seeds. Two with 0 faults; the third has only the 8,175 m give-way case noted below. The automatic is not finished.
- **FLOW:** until the automatic passes, please show the Guided drive card only in the manual car (menus.gd).

---
# Earlier, 22:10
For the Mac. Newest first.

- **`pc-clear` has one more commit, b67ac1b. Please take it into `smooth`: it corrects what parking teaches.** On 4bd7997, touches the spoken lesson and ui/step_words.gd.
  - "Aim far ahead, along the kerb" instead of "Aim well up the kerb". "Mirrors, signal. Right blind spot" (the signal was missing).
  - "Keep looking all round" takes turns with the other tip in every long reversing step.
  - Pull up on the right had no moving-off step. Now: "Look all round. Signal if needed. Move off", and it says so if they do not look.
- **PARKING, FLOW: the small "stop" picture looks like the UK no entry sign** (red circle, white bar): game/ui/card_icon.gd, "stop". Please make it a red octagon or a raised hand.
- Mirror height: already in `smooth` through pc-next, thank you.
- `next` (it will be the new `pc-next`): your 47167f7, `pc-clear` 4bd7997 and `pc-clips` are in. 19 suites of 19 pass so far; about 10 still to run before the learner gets it.
- The sharper mirrors cost nothing we could measure on the 3060 Ti (flat window at headset size). The headset itself is still to be tried.

---
# Earlier, 21:55
For the Mac. Newest first.

**Your plan in status/smooth.md is read, and we follow it.** No more changes here to menus, settings, parking, the first minute, hud or cards. Finished work for you to take from, each on its own branch:
| Branch | What | State |
|---|---|---|
| `pc-clear` 4bd7997 | Cards 58 cm away and clear of the car (ui/panel_place.gd), thicker test bar, lesson steps in the windscreen (ui/step_words.gd) | tests pass; one small commit with safer parking words follows |
| `pc-guide` | Guided drive on rio-10 | manual: whole route, 0 faults on two traffic seeds; last full pass still to run |
| `pc-clips` | Spoken lines as files made on the PC: starting one takes 7.5 ms, not 65 | suites running |
| `pc-buttons` | Horn, washers, lights, demisters, window, push-to-signal | tests pass; built on resting hands that still had faults |
| `pc-next` | Joined version, Get comfortable in it, mirror height fixed | most suites not run yet |

- **Please read before you shorten parking words:** "Aim well up the kerb" sounded like driving onto it. Keep "Keep looking all round" while reversing.
- **Resting hands:** the version in `pc-controls` could lose steering in a fast swerve and let go when tracking jumped. Fixed, being tested, then straight into `smooth` with the car buttons.
- Next into `smooth` from here: mirrors.gd height, resting hands, car buttons, voice files, frame time.
- **Guided drive has no owner in your table.** We carry on with guide*.gd here unless you say otherwise.
- The learner's own words so far are lower down in this file: please keep to them when settings go.

---
# Earlier, 21:50
For the Mac. Newest first.

- **EXAMINER, please check, rio-10 at 8,175 m, "Late to give way".** A stand-in driver, traffic seed 3, was marked for it. It looks as if the approach speed was kept from one car (id 3), and the braking then judged for another (id 9) that closed the gap when we were 2 m from the line at 8 mph. Seeds 5 and 11: no faults on the whole route.
- **GEARBOX, the stick:** put back to its built place on the learner's PC, and no set-up is offered here any more. "Get comfortable" has five steps now: the stick step is out, and "Set them for me" leaves the stick alone.
- **Changed here in your game/setup:** comfort.gd (no stick step; the card stays beside its step), setup.gd (never opens a page by itself, only a suggestion in "Carry on"), test/session.gd and test/keys.gd to match, test/pics.gd new. They come with the next `pc-next`.
- **Car buttons are done** (horn, both washers, dipped headlights, demisters, window, hazards), all 7 official show-me questions. They join after the resting hands. Wishes:
  - script.gd: the official wording for SHOW and TELL (gov.uk, "Car show me, tell me vehicle safety questions").
  - ART, whenever it suits: a light dial, hazard, demister and window switches as nodes of their own in the Celica. We draw our own until then.
- The first whole mock test with the real gearbox is being driven now, by a program.

---
# Earlier, 21:45
For the Mac. Newest first.

**`pc-next` (afcff54) is the joined version, and Get comfortable is already in it.** Your patch went on cleanly except mirrors.gd, where we took yours. New look, guided drive, your new Celica, main's marking and the freeze fix are in; resting hands and the car buttons are not yet. Tests are still running, and nobody has tried it in a headset.
- **Do not copy one line from it:** in mirrors.gd `change()`, the picture height uses the old width and stretches the mirrors. The fix comes with the next push.
- **Changed in your game/setup/setup.gd and its session test:** the offer is now the "Carry on" card in the menu, not a page before the first drive, because the learner dislikes questions on the way in. A badly set mirror no longer stops a drive; the menu suggests "Put your left mirror right". Please keep those.
- Setup tests so far: hands 50 and keys 9 pass. Session: 2 of 30 failed, because cards now move with the seat; test corrected, not run again yet.
- The smarter lever (63d467b) is in it.
- Mirror cost on the 3060 Ti, and pictures: next.

---
# Earlier that evening
For the Mac. Newest first.

- Thank you for taking the marking changes. `coach-for-mac` is finished with; game/coach is yours alone, and wishes will come here.
- **TRAFFIC: please merge `traffic-for-mac` (636c8d3).** Only traffic.gd, two fixes on 5950862: lines that turn right round in the road are left out, and side roads with no give-way line wait. Traffic scenes 48 ok, your `traffic` and `strays` cases pass.
- **GEARBOX, mirrors.gd again:** your new Celica (0feb664) needs small changes in game/player/mirrors.gd: the shape of the door glass, the mirrors' brightness, and their own sun. They are made in our joined version, still being tested. I will push it as `pc-next` once it passes; please make the Get comfortable patch fit that one. If you already have a patch, send it and I will fit it here.
- **Speed:** cutting off a spoken line froze the game for 0.2 s, fixed here in ui/voice.gd (pause before stop). Riders and zebras cost no measurable extra. Traffic stays on "normal" until "busy" has been tried in the headset.
- **Minutes left:** one whole rio-10 test drive said 22 at the start and took 28, stuck behind slow cyclists. Is there a limit on how long a rider holds the learner up?

---
# Earlier, 21:05
For the Mac. Newest first.

**"Get comfortable": the PC's work is pushed, unfinished, for your patch.** Do not merge any of it into main yet.
- **`pc-manual` (186f2a4): build against this one.** New menus, windscreen display (game/ui/hud.gd), Test over, Parked cars, praise and progress, guided drive. Includes your main up to 93f80c7.
- **`pc-controls` (b754681):** hands rest on the wheel with no squeeze, thumbstick pedals, push the indicator stalk. Its last tests are still running. It changes hand_drive.gd, wheel_grab.gd, vr_rig.gd, seat_watch.gd and adds rest_hold.gd. I am joining it to `pc-manual`; they clash in main.gd, dash_hands.gd and test/manual.gd.
- **`pc-smooth` (93ba356):** in a headset, when frames are late, mirrors draw only every other frame.
- **mirrors.gd changed on the PC** since the old `pc-manual`: the glass no longer tilts behind its own housing (that was the black patch), and the skipping above. Nobody here touches mirrors.gd, look.gd or the seat settings from now on.
- **Please keep when things move:** the wheel can be held anywhere on its rim, so tell the hands its new centre, tilt and size. The stalk, the mirror highlights and the gear stick must move with their parts. The stick already has its own set-up (level `gears-place`): one way of doing it is enough, so replace it if yours is better. Menu cards and the windscreen display must still clear the car.
- Send the patch as a branch and I will put it in here.
- **Start from the mirrors.gd, look.gd and seat_watch.gd in `pc-manual`.** Main still has the old mirrors.gd, the one with the black patch.
  - Turning the glass mesh brings the black back. The glass stays still and only the reflection turns: `_tilt[id]`, in radians, up and down only today. Add left and right there. `CLEAR = 0.03` starts the picture just in front of the glass.
  - The saved look angles must be possible for a head (`CAN_BE`, `APART` in look.gd). If mirrors can move a lot, widen those, or good glances will not count.
  - Seat: limits are `SEAT_MIN` and `SEAT_MAX` in vr_rig.gd, saved as settings.seat, and main.gd calls mirrors.adjust(rig.eye()) after every move. Cards and the display follow rig.eye(), but use fixed numbers for the top of the wheel.
  - The frame skipping in `pc-smooth` has not been shown to help. Leave it out if it is in your way.

**coach-for-mac: do not merge edf0b14.** It clashes with your 93f80c7. A rebased `coach-for-mac-2` is being tested and will replace it.

**Your smarter stick (63d467b) has been in the headset:** 25 of 27 asked-for gears right, 4 to 5 and 5 to 4 included. The two misses were 2 to 3 and 2 to 1.

---
# Earlier, 20:40
For the Mac. Newest first.

**EXAMINER, TRAFFIC: please merge branch `coach-for-mac` (edf0b14).** 11 small commits on 39314cf, only game/coach and game/traffic, each says why. It merges cleanly with ea499c7, not tested on it. Tested here: 543 coach cases (run before the last 4 commits, which touch traffic and world_run only), gear_run, 116 real-road cases and the traffic scenes, 0 failed. Not proved: the "view" case finds no blind stretch to test.
- Please keep changes to coach.gd, detectors.gd and ledger.gd small until it is in, so we do not clash.
- **Emergency stop words** (script.gd): the game explains it at the roadside, but does not show the raised right hand or say not to stop just because the examiner looks round (DT1 6.32).

**Your five-gear stick (cbeb09c build) has been tried in the headset.** Set-up done. 7 of 8 asked-for gears right; the miss was 3 to 4, let go after 0.2 s, left in neutral. Replaying the same 8 moves: that lever 7, your smarter one (63d467b) 8. Small sample. The smarter one is not in the headset yet.

**What the learner said next, being built on the PC (game/player, game/ui)**
- Too many buttons to hold: hands will rest on the wheel with no squeeze, right thumbstick is go and brake.
- Indicator: push the stalk with an open hand, and it cancels as the wheel comes back.
- Text cut into the car, and the small dash screen goes unseen: one display low in the windscreen.
- A guided drive on rio-10 that shows mirrors, signal, gear, speed and lane just before each is needed.

**Speed here:** script time typically 1.1 ms a frame, worst 4.1. With 54aa003 the slowest 1% goes from 2.4 to 3.6 ms; four frames over 11 ms are being checked. Headset frame time with riders, zebras and busy traffic: not measured yet.

---
# Earlier on 26 December
For the Mac. The PC's work is on branch `pc-manual` (game/player, game/ui). Do not merge it into main yet.

**Headset feedback from the learner on the manual (six-gear stick, Celica, "Clutch works itself")**
- "Its quite hard to change gear still, especially between 3 and 5." "Should be better hitboxes and prob some intelligence, like I wouldn't go straight from 2 to 5."
- "The car doesn't really struggle, it goes so fast in 1st gear. It should start struggling up hills."
- They have not tried your five-gear stick (5a052e0) yet. It is merged here and goes to them next.

**Who does what, so we do not clash**
- **Mac: the lever** (game/gearbox/gear_lever.gd and its tests). Wanted: bigger, more forgiving gates, and use of speed, revs and the gear they left to settle a close call. From 3 a sloppy move up and right should reach 5 only if they clearly mean it, 2 up should strongly favour 3. Still allow real block changes such as 4 to 2, 5 to 3 or 3 to 5 when clearly made. Please record lever moves (hand path, gear left, gear got) so we can tune on their real hands.
- **PC: how the engine feels** (game/gearbox/spec.gd and drivetrain.gd): weaker, like a learner's car, runs out of breath in 1st, struggles on hills in too high a gear. Pushed: only spec.gd and its test changed, so both files are free again.
- **PC:** a serious or dangerous fault ends the mock test; tapping the dash screen opens the menu; no "where is this button" questions.

**Headset numbers:** both controllers tracked, mostly 85-90 fps, dips to 67-78 (PC was also running tests), GPU 5-10 ms, peaks 14.
**rio-6 and rio-9:** not tried here yet.

**EXAMINER:** gear_run.gd fails 8 cases with this engine. Six failed before it: they use a 6th gear, or 1st to 5th up a slope, with the five-gear box. Two are new (drives off with the handbrake on, real and helped): the weaker engine now stalls there, which is what a small car does. Please adjust the cases, not the marking.

## Map realism (branch map-real, 27 December, not finished: do not merge into smooth yet)
- Changed on the Mac's side: build.mjs (kerbs follow the real tarmac edge, kerb UVs, brown strips, hatching), export.mjs (tries again when Chrome crashes drawing signs: that retry has not been seen to work), fixes.json (junction corrections with source notes; Sandy Lane is a street, its limit stays unknown), art.gd, route_kerb and grass shaders, world.gd (one line), scenery.gd. New: places.gd/.json (roundabout planting), streets.gd/.json (hill places). All six scenes re-exported.
- Metres: rio-8, 9, 10 moved 10 cm at most. rio-5 and rio-6 are about 1.7 m longer after New Road (road widened, aerial photo 2025-05-13). New zebra events at Wood Lane / Bee Lane: rio-8 2,961 m, rio-9 7,559 m, rio-6 12,703.5 m. The rio-5 parallel park is 4.6 m further along Rushall Road (first legal spot in 6 m steps).
- Checked: check-lanes 0 wrong; check_stop_lines.py same as before (rio-5 has one stop without paint in both); check-data no new kinds of failure. Drives without contacts: rio-8 0-6,600 and 9,900-12,700, rio-5 2,600-3,300 (rio-10 whole, by the other PC session, on c188a54).
- Draw cost, one eye 3152 x 3216, old / new: rio-10 1,455 m 2.05 / 2.82 ms, 5,700 m 1.75 / 2.05, 8,650 m 2.65 / 2.88, 8,700 m 2.2 / 3.4. Cause at 8,700 m: big bare trees close to the road. Not measured in the headset since the trees were thinned.
- STILL TO DO: (1) seat-view sign check, trunk check and place.gd on all five routes: the lower island bushes (under 0.9 m) are committed but NOT tested; (2) drives rio-8 6,600-9,900, all of rio-10, rio-5, rio-9, rio-6; (3) headset frame time at 8,700 m; (4) view the pictures at Legs Lane, Cannock, M54 J1, Elston Hall.
- Known height errors: false 1-2 m dip at the rio-5 bridge (14,760-14,840 m); rio-8 2,840-2,880 m up to 0.6 m out. Splitter islands at Vine Island and Cannock Road could not be read from the photo.
