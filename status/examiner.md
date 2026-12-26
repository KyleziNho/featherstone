# EXAMINER
**Now:** waiting for GEARBOX (gearbox.gd) to try the manual marking on the real car, then TRAFFIC's riders and rule-breakers.
**Done**
- Manual car: stalls, clutch, gears, coasting, rolling back, hill starts, handbrake, starting in gear. DVSA's own lists decide where each goes. Only what the learner does at the chosen help level is marked. Made-up drives only so far.
- Results say which car was used and what was not judged. A pass with help or in the automatic ends with "Not a full manual test."
- Pulling out round a parked car on oncoming traffic is serious or dangerous, waiting is praised. Real road, 7,952 m and 8,199 m, also after a 30 s wait.
- Lights checked at all 5 sets on rio-10.
- Rules for cyclists, motorbikes and rule-breakers are ready, but cannot fire yet.
**Next:** real-road drives in the manual, then riders.
**PC must connect** (details in game/coach/INPUTS.md)
- **Results screen: show `drove` and `car_note` next to pass or fail.** Never show a pass without them.
- `coach.good(kind, id)`: chime, buzz, tick and streak. New kinds: `rider`, `hazard`, `hill_start`, `gear_change`.
- `fault` may carry `fix` and `spot`: show them on the report. `result().goods` has the totals for "what went well".
- `settings.exam` turns off tips and praise too. Its menu text says "Fault counter".
