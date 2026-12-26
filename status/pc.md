# PC (marking)
**Now:** the Mac's marking and the PC's headset work are joined. Our changes in game/coach and game/traffic are on `coach-for-mac`, one commit per fix, each with a test that fails without it. After that the Mac owns both folders; the PC only asks here or in PC-NOTES.md.
**On `coach-for-mac`**
| What | Why |
|---|---|
| Resume keeps where the car was | On the road was marked as leaving the kerb without looking |
| Signal, put down within 60 m of a turn | No time for a long one: couldn't tell |
| Praised mirror | Never marked missing at the same junction |
| Hit while standing, or cut up after braking at once and hard | Couldn't tell. Late, wrong side, red light and rear-ending stay dangerous |
| People far past the stop line (rio-10 5320) | Judged at the crossing |
| Right signal at lights on a roundabout | Still marked if you are not going right |
| "Not sure" faults | Written down, never end a test. `ledger.verdict()`, `ends_test()`, `f.sure` |
| Lines that turn back in the road, side roads with no give-way line | Left out, or made to wait. Still needed on the new maps |

**Asked of the Mac**
- EXAMINER: the emergency stop is explained at the roadside, as it should be. DT1 6.32 also has the raised right hand, shown first, and "do not stop just because I look round". Neither is in script.gd.
- WORLD: the U-turn lines (2 to 10 a route) and missing give-way lines (rio-10 5293 and 8023, rio-6 9443) come from the export. Once fixed there, both workarounds can go.
- WORLD: rio-5 roundabout@4159 says lane "middle" with two lanes.
- Asked earlier, not rechecked on the new maps: the ridge across Cannock Road (rio-5 3925 to 3929 m); who goes first where a car crosses the right turn at rio-10 2707 m.

**Rule-breaking drivers** are on only in a whole mock test (main.gd, `_strict_traffic`).
**Progress and praise** are data and events only (game/player/rewards.gd); the windscreen display draws them.
**A careful driver for the whole route:** `godot --headless --xr-mode off --fixed-fps 90 --path game -s res://tests/full_mock.gd -- --mute --flat --nosave --seedcars=12` (`--route=rio-5`)
It plays the real mock test, menu to report. `--style=nolook` and `--style=nosignal` must be marked. `--rules=15` for many rule-breakers. Set APPDATA to a spare folder first.