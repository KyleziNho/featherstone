# PC (marking)
**Now:** the Mac's marking and the PC's headset work are joined. Praise comes only from `coach.good`; reward_rules.gd is gone.
**Changed in Mac folders** (small commits that start with "PC:")
| File | Commit | Why |
|---|---|---|
| coach/coach.gd, detectors.gd | 110b7e2 | Resume or "Retry this bit" on the road was marked as leaving the kerb without looking |
| coach/detectors.gd | d176e6d | A mirror check could be praised, then marked missing at the same junction |
| coach/detectors.gd, tests/run_tests.gd | 9f56cee | Hit while standing still, or cut up after braking at once and hard: "couldn't tell". Late, wrong side, red light or rear-ending is still dangerous |
| traffic/traffic.gd | cf958d3 | 12 lines turn right round in the road (one hit a stopped learner at 1456 m). Left out. Cars also hold uncleared give-way lines |
| traffic/traffic.gd | 99fb776 | Cars shot across the route with no give-way line (5294 m, Redhurst Drive, also 7287, 7792, 8288). They now wait |
| world/world.gd | 1e9ce79 | Four long grass slivers lie on Bee Lane, 3024 to 3072 m. Sunk 14 cm at load |
| coach/tests/world_run.gd | 99fb776 | New cases `traffic` and `strays` |

The PC's own meeting and nose-to-nose code (4a4d2cb, b52561d) was taken out again: the Mac's is used.
**The Mac still needs to fix**
- TRAFFIC: `meeting` is not in traffic.gd yet, so the `meet` cases print NOT PROVED here. When replacing traffic.gd keep `_turns_back`, `_side_roads_give_way` and the hold at give-way lines, or fix the exported lines.
- WORLD: the U-turn lines, the missing give-way lines and the Bee Lane grass come from the export. Once fixed there, the three PC workarounds can go.
- 2707 m (Bee Lane into Fairfax Road): a car crosses the learner's right turn and neither side has a line. Who goes first?
**A careful driver for the whole route:** `godot --headless --xr-mode off --fixed-fps 90 --path game -s res://tests/full_mock.gd -- --mute --flat --nosave --seedcars=12`
It plays the real mock test, menu to report, about 2 minutes. `--style=nolook` and `--style=nosignal` must be marked. Set APPDATA to a spare folder first.
