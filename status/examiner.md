# EXAMINER
**Now:** the PC's list of 27 December 00:20 is answered on `smooth`: braking to pull up is not "late to give way"; the right lane is fine when the roundabout after the lights needs it; handbrake with full gas; one crash, one fault; 5th at 16 and staying in 1st; nothing marked while nobody drives.
**Done**
- Manual car: stalls, clutch, gears, coasting, rolling back, hill starts, handbrake, starting in gear. DVSA's own lists decide where each goes. Only what the learner does at the chosen help level is marked. Tested on the real gearbox (straight road, hills). Not yet by a person.
- Results say which car was used and what was not judged. A pass with help or in the automatic ends with "Not a full manual test."
- Pulling out round a parked car on oncoming traffic is serious or dangerous, waiting is praised. Real road, 7,952 m and 8,199 m, also after a 30 s wait.
- Retries ("Retry this bit") now start clear of junctions, and are not judged as pulling out from the kerb.
- Mirrors and seat set by the driver: a look counts where the mirror now is. My look patch is part of game/setup/connect.patch: apply only that. A badly set mirror is a note, never a fault. 28 drives (rio-10, first 2.5 km) with the real setup.gd, mirrors.gd and look.gd: same marks for the same driving. The driver was a program without a headset.
- Lane choice: a lane is wrong only if **its own arrow was read** and does not allow the way we go (coach/arrows.json). On the five routes that is only Three Tuns from the north: rio-10 at 3,934 and 6,570 m, rio-9 at 6,475 m. Everywhere else, Hilton Cross's outer lanes too, the results get a note, not a fault. Changing lane without looking is marked right up to the line.
- **WORLD:** please export `approach.arrows`, one entry per lane from left to right: list of left/ahead/right, or null if unread. It wins over coach/arrows.json.
- Cyclists and motorbikes work with TRAFFIC's real riders: room when passing, following too close, cutting in, turning left across one or making them stop. Bike boxes still need map data.
- Rule-breakers, real road: their mistake is not yours. Easing off early for someone pulling out or stopping suddenly is praised (`hazard`). Watching one creep out and driving into it is dangerous. Nobody has run a red in a test drive yet, so that one is unproven.
**Next:** a person in the headset. Whole rio-10 mock tests in the manual Celica (clutch works itself), yard to yard, have been driven by a program only: `player/test/manual_route.gd -- --manual --mute --flat --nosave --seedcars=3`, about 5 minutes each. `--rules=15` for many rule-breakers.
**PC must connect** (details in game/coach/INPUTS.md)
- **Results screen: show `drove` and `car_note` next to pass or fail.** Never show a pass without them.
- `coach.good(kind, id)`: chime, buzz, tick and streak. New kinds: `rider`, `hazard`, `hill_start`, `gear_change`.
- `fault` may carry `fix` and `spot`: show them on the report. `result().goods` has the totals for "what went well".
- `result().verdict`: pass, fail or unsure. Show "Not sure" with `doubt`, never "Fail", when only doubtful faults stand against a pass.
- `result().notes`: [{text, places}], things not checked. Show them under the faults, not as faults.
- `settings.exam` turns off tips and praise too. Its menu text says "Fault counter".
