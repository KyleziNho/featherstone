# EXAMINER
**Now:** manual car marking is done. Riders and rule-breakers done.
**Done**
- Manual car: stalls, clutch, gears, coasting, rolling back, hill starts, handbrake, starting in gear. DVSA's own lists decide where each goes. Only what the learner does at the chosen help level is marked. Tested on the real gearbox (straight road, hills). Not yet by a person.
- Results say which car was used and what was not judged. A pass with help or in the automatic ends with "Not a full manual test."
- Pulling out round a parked car on oncoming traffic is serious or dangerous, waiting is praised. Real road, 7,952 m and 8,199 m, also after a 30 s wait.
- Lights checked at all 5 sets on rio-10.
- Retries ("Retry this bit") now start clear of junctions, and are not judged as pulling out from the kerb.
- PC's 75 bhp engine: gear_run passes. Driving against the handbrake until it stalls is now one fault, not two.
- Hilton Cross (rio-5 4,159 m, rio-6 5,384 m): middle lane is right; left or right lane is one driving fault. Changing lane late is fine if you look, a mirror fault if you do not. Lane choice is not marked where the lane is only general advice or unknown. **Check:** the photo shows only the middle arrow clearly, so the left lane may allow ahead too.
- Cyclists and motorbikes work with TRAFFIC's real riders: room when passing, following too close, cutting in, turning left across one or making them stop. Bike boxes still need map data.
- Rule-breakers, real road: their mistake is not yours. Easing off early for someone pulling out or stopping suddenly is praised (`hazard`). Watching one creep out and driving into it is dangerous. Nobody has run a red in a test drive yet, so that one is unproven.
- Fixed a wrong serious mark on Legs Lane (10,523 m): a keep-left sign on the wrong side of the map. WORLD has removed that sign; rechecked on the new map.
**Next:** the real gearbox on the real route once the PC has applied connect.patch.
**PC must connect** (details in game/coach/INPUTS.md)
- **Results screen: show `drove` and `car_note` next to pass or fail.** Never show a pass without them.
- `coach.good(kind, id)`: chime, buzz, tick and streak. New kinds: `rider`, `hazard`, `hill_start`, `gear_change`.
- `fault` may carry `fix` and `spot`: show them on the report. `result().goods` has the totals for "what went well".
- `settings.exam` turns off tips and praise too. Its menu text says "Fault counter".
