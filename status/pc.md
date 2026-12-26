# PC (marking)
**Now:** the Mac's marking and the PC's headset work are joined. Praise comes only from `coach.good`; reward_rules.gd is gone.
**Changed in Mac folders** (small commits that start with "PC:")
| File | Commit | Why |
|---|---|---|
| coach/coach.gd, detectors.gd | 110b7e2 | Resume or "Retry this bit" on the road was marked as leaving the kerb without looking |
| coach/detectors.gd | d176e6d | A mirror check could be praised, then marked missing at the same junction |
| coach/detectors.gd, tests/run_tests.gd | 9f56cee | Hit while standing still, or cut up after braking at once and hard: "couldn't tell". Late, wrong side, red light or rear-ending is still dangerous |
| traffic/traffic.gd | cf958d3 | 12 lines turn right round in the road (one hit a stopped learner at 1456 m). Left out. |
| traffic/traffic.gd | 99fb776 | Cars shot across the route with no give-way line (rio-10: 5294, 7286, 7791, 8023 m. rio-5: 9656, 9706. rio-8: 2937, 2988, 10342). They now wait |
| coach/tests/world_run.gd | 99fb776, 7015b4a | New cases `traffic` and `strays`; nobody crosses during the lights cases |
| coach/detectors.gd, tests/run_tests.gd | 59f7d9d | rio-5 4159: the data wants the middle lane of a two-lane approach, so any lane was wrong. Now "couldn't tell" |
| coach/detectors.gd, tests/run_tests.gd | 59f7d9d and the one after 5c8eab6 | Lights inside a roundabout (rio-5 12051) or just inside a turn (rio-8 1916): the right signal for that junction was marked wrong |
| coach/detectors.gd, tests/run_tests.gd | 5c8eab6 | At big junctions people cross about 25 m past the stop line (rio-10 5320). "Did not give way" was judged at the line, now at the crossing |

The PC's own meeting and nose-to-nose code (4a4d2cb, b52561d) was taken out again: the Mac's is used.
**The Mac still needs to fix**
- TRAFFIC: **waiting 30 s in lane is still blamed** ("went", held 33.6 s) at pin 1, 12, 15 and 18 m behind. `scenes.tscn --only='waits 30'`: 3 bad on plain 1b1302b on this PC too. The learner would get a serious fault for it.
- TRAFFIC: keep `_turns_back` and `_side_roads_give_way`, or fix the exported lines. The PC's hold at give-way lines is gone.
- WORLD: **rio-5 has a ridge about half a metre high across Cannock Road, 3925 to 3929 m**, where c_road_8_2 meets c_road_8_1. It stopped the car dead and was marked dangerous. The car now drives over it and nothing is marked, but it needs flattening.
- WORLD: rio-5 roundabout@4159 says lane "middle" with two lanes.
- WORLD: the U-turn lines (13 on rio-10, 10 on rio-5, 9 on rio-8) and the missing give-way lines come from the export. Once fixed there, both workarounds can go. The Bee Lane grass is fixed in 92448fb, so that workaround is gone.
- 2707 m (Bee Lane into Fairfax Road): a car crosses the learner's right turn and neither side has a line. Who goes first?
**A careful driver for the whole route:** `godot --headless --xr-mode off --fixed-fps 90 --path game -s res://tests/full_mock.gd -- --mute --flat --nosave --seedcars=12` (`--route=rio-5`)
It plays the real mock test, menu to report, about 2 minutes. `--style=nolook` and `--style=nosignal` must be marked. Set APPDATA to a spare folder first.
