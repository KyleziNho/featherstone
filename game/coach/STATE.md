# Marking and examiner: state, 26 Dec 2026

## Done
- `marking.json`: 50 headings of the test report. 16 yes, 24 partly, 10 no. Made by `tests/make_marking.py`: edit that, not the JSON.
- `ledger.gd`: counts, merges, 15/16 rule, serious, dangerous, repeat estimate, save and resume, result.
- `detectors.gd`: every fault kind. `adapter.gd`: builds each tick from car + `world.coach_frame`.
- `script.gd`: directions, tell-me, show-me, normal stop, sat-nav, manoeuvre, emergency stop, end. `coach.gd`: the node the game loads.

## Tested
- Made-up drives: 247 cases, 0 failed; every fault kind is caught at least once.
- Real rio-10 route with real traffic, in sections, by a careful stand-in: only "too far from kerb" (true: it never pulls in).
  After the last fixes 3150-4130 and 9100-end were not driven again.
- NOT tested: a person driving, the headset, real head tracking, parking with the real car.

## Half done: the detector works, but the world does not send the signal yet, so these cannot fire in the game
- `breach` (no entry, solid line), `box`, `stop_bad` (driveway, zigzag), `hazards` (late reactions, bus signals), `view`.
- `bay` (on the line, outside the bay) and `car_lengths`: finishing position in parking.
- Conflict kinds `overtake`, `moveoff`, `manoeuvre`, and `swerve`. People at side roads (`peds` by junction id).
- Lane choice at roundabouts: `lane` is only sent on one-way roads.

## Next
1. Send those signals from `world/route_track.gd` (names in INPUTS.md).
2. Put built show-me controls in `levels.json` "controls". It is [] now, so show-me is skipped. Names: SHOW in script.gd.
3. Drive the whole route in the headset and check every fault feels fair.

## Known faults
- Ground map says "pavement" mid-lane on Bee Lane, about 3030-3065 m. Hidden by `map_error`; the map needs fixing.
- One "did not give way" near 7969 m (Hammond Avenue) in a careful run. Not seen again, not explained.
- Mirrors and junction looks use head direction, not eyes. They stay driving faults unless there was no look at all when moving off.

## Thresholds
- From a source: `pass_max` 15, `gap_time` 2 s, `park_lengths` 2. The other 63 are game estimates, marked "estimate" in marking.json.
- The repeat rule (warn at 2; serious at 4 or more and half of chances) is an estimate. DVSA gives no number.

## How to test (from `game/`; on Windows use the Godot console exe)
- All: `godot --headless --xr-mode off --path . --script res://coach/tests/run_tests.gd` (Mac: `coach/tests/run.sh`), about 6 s.
- Real route: `godot --headless --xr-mode off --fixed-fps 90 --path . res://coach/tests/route_run.tscn -- --scene=rio-10 --from=4850 --to=7000`
  Add `--do=nolook`, `--do=nosignal` or `--em` (emergency stop).
