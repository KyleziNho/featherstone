# EXAMINER
**Now:** waiting for TRAFFIC (stable meeting code, riders, rule-breakers) to retest on the real road.
**Done**
- Pulling out round a parked car and blocking oncoming traffic is now serious; hard braking, swerving or a hit is dangerous. Waiting gets praise. Tested on the real road at 7952 m and 8198 m, needs TRAFFIC's new traffic.gd.
- "Too far from kerb" no longer appears when held up in traffic.
- Rules for cyclists and motorbikes, checked on the current Highway Code: passing gap, following, turning left across one, bike boxes, solid lines. Made-up drives only so far.
- Lights rechecked after WORLD moved the stop lines: all 5 sets on rio-10. Stopping just over the line at a crossing was marked twice, now once.
- A rule-breaker's mistake is never the learner's fault. Only a late or missing reaction is marked.
**Next:** real-road cases for riders and rule-breakers. The wait at 8198 m does not end yet in my test.
**PC must connect** (details: "Praise" in game/coach/INPUTS.md)
- `coach.good(kind, id)`: chime, buzz, tick and streak. New kinds: `rider`, `hazard`. Do not detect looks separately.
- `fault` may carry `fix` and `spot`: show them on the report. `result().goods` has the totals for "what went well".
- `settings.exam` turns off tips and praise too. Its menu text says "Fault counter".
- Show-me controls: list the ones that work in game/coach/levels.json, "controls".
