# Featherstone Drive: PC VR driving game (Godot 4.8, GDScript)
Player: UK learner, ADHD, car test 6 January 2027 at Featherstone (Wolverhampton). Disliked the browser sim. Wants a GOOD VR GAME: jump in, drive, no manual gears.
Target: Windows, Ryzen 5700X, RTX 3060 Ti (8 GB), PSVR2 through the PC adapter (SteamVR, OpenXR), Sense controllers. Developed and tested on this Mac WITHOUT a headset, so everything must also run flat (keyboard, Xbox pad).
Engine: ~/Featherstone/engine/mac/Godot.app/Contents/MacOS/Godot (Windows exe in engine/win). Project root: ~/Featherstone/game. No plugins that need accounts. No .NET.

## Rules
- Automatic car only: steer, go, brake, reverse. No clutch, gears or stall anywhere.
- UK: drive on the left, clockwise roundabouts, mph, right-hand drive.
- Teaching something wrong is the worst bug. Lane advice is "general rule" unless laneSource says seen. Never call a route official.
- VR: 90 fps budget (11 ms), Mobile or Forward+ renderer chosen by measurement, MSAA, no post effects that hurt VR, seated, recentre button, world-space UI only, no forced camera motion, comfort vignette option.
- Units metres. Map x east, y north -> Godot x = east, z = -north. Car forward = -Z.
- Text on screen: under 12 words at a time. Voice line plus caption.

## Game shape: MOCK TESTS ONLY (user decision, 26 December; replaces the nine levels and free drive)
- The game is a mock driving test on a real practice route, marked like the DVSA digital test report. No free drive, no level ladder.
- First route: rio-10 (12.2 km, about 29 min, 11 roundabouts incl. Vine Island, high confidence). Then the other high-confidence ones: rio-8, 9, 11, 12.
- Start menu: Mock test (pick route) / Resume / Headset check (the small "learn" pad: setup only, under 2 minutes, unmarked). After a test: "Retry this bit" restarts about 200 m before any fault.
- Order of a test: tell-me question, move off, directions, one show-me question while driving, one manoeuvre, a normal stop, emergency stop on about 1 test in 7, a long independent part following sat-nav or signs, return to the centre. Follow DT1 for wording and frequency.
- Pause at any time and resume from the same place: 30 minutes in VR is a lot, and pausing is not a fault.
- A serious fault does not end the drive. Carry on to the end, as a real test normally does.
- Live fault counter on the dash (user asked for it): driving n/15, serious, dangerous, and the latest fault in under 8 words. Option "exam conditions" hides it until the end.
- A wrong turn is NOT a fault in itself: re-route and carry on.

## Marking (source: DVSA DT1 section 11; saved copy game/tools/dt1-section11.txt)
- Pass = 15 or fewer driving faults and no serious or dangerous fault. 16 driving faults = fail.
- Serious = potentially dangerous, or a breach of the law (red light, stop sign, well above the limit). Dangerous = actual danger, or the examiner had to act. One of either = fail.
- Repeats: DVSA gives NO fixed number. A driving fault committed habitually in one aspect "can be assessed as potentially dangerous". So count opportunities as well as misses. Game estimate, always labelled as such: warn at 2 misses of one kind; escalate to serious only with 4 or more misses AND at least half of the opportunities missed. Keep both numbers in marking.json.
- Tiny slips are not recorded. Never mark one event twice (control and observation on a manoeuvre may both be marked). Judge after the event has finished.
- Every fault type in the game must be one that the game can really detect. Each entry has detect: "yes" | "partly" | "no". Anything "no" is listed on the results page as "not tested here: ask your instructor", never silently passed. When evidence is weak, do not mark; say "couldn't tell".
- Observation is judged by HEAD direction only (no eye tracking assumed). The headset check must teach "turn your head a little to the mirror", and thresholds must be measured from the player's own mirror glances.

## Folders and owners (write only in your own)
- game/tools/export.mjs, game/data/*, game/world/*, game/traffic/*  -> WORLD agent
- game/coach/* (examiner, marking.json, detectors, debrief data)  -> EXAMINER agent
- game/project.godot, game/main.tscn, game/player/* (VR rig, car, input), game/ui/*  -> PLAYER agent
- game/art/* (materials, vehicles, trees, sky, cockpit interior, lighting)  -> ART agent
- tools/* , game/tests/*  -> ROBOT agent

## Interfaces
- game/data/<scene>.json from export.mjs: {name, center, roads:[{id,pts:[[x,y,h]],half,lanes,limit,oneway,ring,lit}], rings, arms, edges, paths:[{from,to,exitNo,lane,laneSource,signalOn,signalOff,P:[[x,y,h]],sLine,sExit}], signs:[{type,x,y,h,dir,png,w,hgt}], signals, buildings, trees, lamps, spawns}
- World scene script: `func load_scene(name: String) -> void`, `func spawn(id: String) -> Transform3D`, `func height_at(p: Vector3) -> float`, signal `ready_to_drive`.
- Car node (class_name PlayerCar, RigidBody3D or custom): props speed_mph, steer (-1..1), throttle, brake, reverse, indicator (-1,0,1), look_target (""|"left"|"right"|"rear"|"shoulder_l"|"shoulder_r"); method reset_to(Transform3D).
- Input layer: `set_robot(dict or null)` overrides steer/throttle/brake/indicator for tests.
- Coach: `start(level: Dictionary, car, world)`, signals `say(text)`, `finished(result: {score, stars, good, fix, faults})`.
- Art: `Art.vehicle(kind, colour)`, `Art.tree(kind)`, `Art.material(name)`, `Art.cockpit()`; each returns a plain fallback if missing.
- Command line for tests: `-- --level=<id> --robot=<file.json> --shot=<png> --quit-after=<s>`.

## Parking lessons (user request, 26 December)
Besides mock tests, the start menu has "Parking lesson": the four car-test manoeuvres, taught step by step with an arrow on the reference point in the world AND in the door mirror, then without help. Never shown during a mock test.
Working reference: parking.html, parking.js (steps, wording, which point the arrow marks) and parking-geo.js (tested paths) in the project root. PLAYER owns it in the game; recompute the paths for the game car's wheelbase and turning circle, and keep "set your own reference points with your instructor".
