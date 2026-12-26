# World, traffic, tools, data: state on 26 December 2026
## Done
- `game/tools/export.mjs` makes a scene in `game/data` (.json, .bin.gz, -signs.png). It fails if an exit number disagrees with data/roundabouts.js.
- Sign faces: `game/tools/faces.js` with the official pictures and alphabet in `game/tools/signs/`. After a change of look only: `node game/tools/export.mjs <scene> --signs` writes just the picture, and refuses if the map itself would differ. Crossings marked only "uncontrolled" in OpenStreetMap: `crossings` in fixes.json says which are zebras (seen in the photo).
- Exported: `rio-10` (12.1 km), `rio-5` (16.7 km), `rio-8` (12.7 km), `rio-9` (13.7 km), `rio-6` (16.7 km) and `vine-island`. Ground heights come from the survey; `world.ground_at` and `slope_at` read them. Real corrections live in `game/tools/fixes.json`.
- Every stop and give-way position is measured from the painted line. Check: `python3 game/tests/check_stop_lines.py`.
- `world/world.gd` loads a scene. `world/route_track.gd`: place on route, wrong-turn way back, `coach_frame(car)` (see coach/INPUTS.md).
- `traffic/traffic.gd`: 14 vehicles at real sizes. `gap()` is the ONLY clear-gap test: never write a second one.
- `traffic/people.gd`: people at zebras and light crossings.
- No streaming: everything loads at the start (about 4 s here) and far parts are hidden. Simpler, and nothing loads mid-drive.
## Half done
- `coach_frame` leaves out: view, hazards, box, breach, stop_bad, bay, car_lengths. The examiner must say "couldn't tell".
- main.gd moves the car with reset_to but never calls `world.car_moved(s)`. Call it after every start or retry (`world.spawn_at(s)` gives the place).
- `track.direction(text)` is sent after a wrong turn; nothing speaks it yet. Way back has no gap test.
- Parallel park: Winchester Road, `data.places.manoeuvre`. No car park bays built. Only 6 parked cars on the route.
- Signal lens position against the new signal head: not checked from the front.
## Next
1. Drive all five routes with the real car. 2. Export rio-11 and rio-12.
4. Car park with bays at the test centre (clear 68 m square about 100 m east of it), for parking lessons.
## Known faults
- Near 5294 m (Patshull Avenue lights) a side-road car once braked hard (6.3 m/s2) for the learner. It is marked by "other".
- Wobaston Road lights: a stop line is drawn at a slant. White paint slivers show on some kerbs and islands.
- A4510 bridge over the M54: only 1.4 to 2.6 m of clearance. Not on rio-10.
- Way out of the test centre: one bend is tighter than 4 m radius (about 120 to 140 m).
- check-data "keeps left" also counts passing parked cars. "warning signs on the left" counts legal right-hand pairs: signs now have `side`.
- Estimates, not map facts: road widths, 5.5 m rail bridges, light timings, the lights at Patshull Avenue and Fordhouse Road (from the instructor's list), "uncontrolled" crossings drawn as zebras. Elston Hall one-way loop is uncertain.
## Test (from the project root; GODOT = engine/win exe or the Mac app)
- After copying: `GODOT --path game --headless --import`
- Drive by itself: `GODOT --path game --headless --fixed-fps 90 res://world/drive_test.tscn -- --from=4500 --to=6700` (add `--mode=rude`, or `--mode=wrong --wrong_at=8450`). Want: hits [], reds 0, clear_then_blame 0.
- Pictures: `GODOT --path game res://world/preview.tscn -- --scene=rio-10 --cam=x,y,height,heading,pitch --shot=file.png`
- Data: `node tools/check-data.mjs -v`
## Export again
- `node game/tools/export.mjs rio-10` (about 1 to 2 minutes). Needs Node 20.11 or newer, and Chrome or Edge to draw signs (set CHROME if not found). TIME=1 shows stages.
- Mac only: nothing in these four folders has a Mac-only path. Windows paths were added but not tested on Windows.
