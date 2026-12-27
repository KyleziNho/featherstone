# Marking and examiner: state, 26 Dec 2026

## Done
- `ledger.gd` counts and merges. `detectors.gd` marks and praises. `script.gd` speaks. `hotspots.gd` gives tips. `coach.gd` is the node the game loads.
- `world/route_track.gd` measures everything the examiner reads. Names and praise: INPUTS.md.
- `marking.json` is made by `tests/make_marking.py`. Edit that, not the JSON.

## Fair starts and map doubts
- "Retry this bit" starts in the lane, not at the kerb, so moving off is not judged there. The start moves back so it is never in or just before a junction.
- If the map contradicts itself (middle lane wanted but only two drawn, route line on the wrong side), nothing is marked.
- Lights inside a roundabout do not judge signals. The roundabout does.
- Driving against the handbrake until it stalls is one mistake.
- Riders, tested with the real ones on rio-10 (`world_run --only=riders`, 11 drives). Turning left with a cyclist alongside, or making one stop even gently, is serious (Highway Code H3). One incident gives one mark.
- Stopping in a narrow part because a car is already coming at you is never blamed. Stopping there for nothing is serious.

## Headings: which car
| car | can be marked | never |
|---|---|---|
| Automatic | 40 of 50 | 10: eyesight, accelerator, clutch, gears, parking brake, precautions, ancillary controls, moving off under control, traffic controllers, eco |
| Manual, real clutch | 46 of 50 | 4: eyesight, ancillary controls, traffic controllers, eco |
| Manual, easy clutch | 45 of 50 | precautions (it restarts itself) and those 4 |
| Manual, clutch works itself | 43 of 50 | clutch, accelerator, precautions and those 4 |

Only the real clutch can give a "full manual" result. `manual.gd` does the marking. Checked three ways: made-up drives, the real gearbox on a straight road with slopes (`tests/gear_run.gd`), and a careful manual driver on the real rio-10 route (`route_run.gd --manual`, pretend gears). **Not checked: a person, the headset, or the real gearbox on the real route.**
Not seen: rough gas on the move, looking for the lever without drifting, a handbrake not fully off, dry steering.

## Headings in the game on rio-10 (automatic)
- **Work (13):** footbrake, signals (3), junction speed, crossing traffic, pedestrian crossings, normal stops, clearance, following, progress (2), traffic lights.
- **Partly (21):** (bays at the test centre are read, but no parking there is on this route) looks (head only), show me (no controls built), speed (no blind bends here), lane choice (only where lanes are known), positions, steering, planning, signs, parallel park, emergency stop, and other judgement headings.
- **Cannot happen on this route yet (6):** pull up on the right (2), forward park (2), road markings, buses pulling out.
- **Never (10):** eyesight, accelerator, clutch, gears, parking brake, precautions, ancillary controls, moving off under control, traffic controllers, eco.

## Waiting for map data (the reader is built and tested with pretend data)
Yellow boxes and solid lines: none could be made out in the photos, so they are never marked.
Real data now in use: lanes at Three Tuns and Vine Island, bays at the test centre, people at side roads.
Vine Island lane choice is still not marked: the lane count is known, the arrows are not.

## Meeting traffic, riders, rule-breakers (26 Dec, evening)
- Meeting: DT1 levels. Late = driving, made them wait = serious, hard braking, swerve or hit = dangerous. Traffic decides who should have waited (`meeting`), so cars and marking use one rule. Waiting behind the parked car is praised. Being held up is never judged as pulling up.
- Stopping to give way is not judged as pulling up, however long, unless they signal left (or 60 s pass).
- Rule-breakers: tested on the real road (`world_run.tscn -- --only=breakers`, and `route_run` with `--rule=pulls_out`, `--rule=none` for nobody). Running a red has never happened in a test drive, so it is unproven.
- Bike boxes: made-up drives only. They need `sBox` in the map data.

## Known limits
- `gap()` in traffic.gd used to say "clear" with a car about to arrive. Fixed by WORLD on 26 Dec; `world_run -- --only=emerge` guards it.
- Rolling back cannot happen: `player_car.gd` has hill hold. The check is ready. If the car changes, set `move_off_control` to "partly" in make_marking.py.
- Stopping place only knows roads, entrances and crossings on the map, not house driveways or bus stops.
- View ahead counts walls, buildings and hills, not hedges.
- Thresholds: 4 from a source, 90 game estimates. The repeat rule is an estimate: DVSA gives no number.
- False marks found by whole robot drives on rio-10 and fixed: a jolt while stopping in a queue counted as late for a parked car further on (8,175 m); stopping for someone crossing inside a turn (2,704 m); staying out just past a cyclist with no room to pull in (3,035 m).
- Crashes: no blame for being hit while properly stopped, or cut up after braking at once and hard. Still dangerous: wrong side, sideways into someone, red light, rolling back, stopped across a junction mouth, late braking. Who caused it not seen: written down as "not sure".
- NOT seen by this: stopping in a silly place on an open road and being hit from behind gives "couldn't tell".
- Staying in the wrong lane safely is one driving fault at most. A wrong turn is not a fault.
- NOT tested: a person driving, the headset, real head tracking, the real car's parking.

## How to test (from `game/`; on Windows use the Godot console exe)
- Made-up drives: `godot --headless --xr-mode off --path . --script res://coach/tests/run_tests.gd`
- Good and bad drives on the real map: `godot --headless --xr-mode off --fixed-fps 90 --path . res://coach/tests/world_run.tscn` (`-- --only=stop`)
- Whole route: `godot --headless --xr-mode off --fixed-fps 90 --path . res://coach/tests/route_run.tscn -- --scene=rio-10 --from=0 --to=2000` (`--do=nolook`, `--do=nosignal`, `--em`, `--exam`)
