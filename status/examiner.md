# EXAMINER
**Now:** waiting for TRAFFIC. **Pulling out on oncoming traffic is mostly NOT marked in the game yet**: near the parked car `meeting.clear` turns true too early. Sent to TRAFFIC with a repeatable test. Then riders and rule-breakers.
**Done**
- Pulling out round a parked car and blocking oncoming traffic is now serious; hard braking, swerving or a hit is dangerous. Waiting gets praise. Needs the fix above.
- "Too far from kerb" no longer appears when held up in traffic.
- Rules for cyclists and motorbikes, checked on the current Highway Code: passing gap, following, turning left across one, bike boxes, solid lines. Made-up drives only so far.
- Lights rechecked after WORLD moved the stop lines: all 5 sets on rio-10. Stopping just over the line at a crossing was marked twice, now once.
- A rule-breaker's mistake is never the learner's fault. Only a late or missing reaction is marked.
**Next:** real-road cases for riders and rule-breakers.
**PC must connect** (details: "Praise" in game/coach/INPUTS.md)
- `coach.good(kind, id)`: chime, buzz, tick and streak. New kinds: `rider`, `hazard`. Do not detect looks separately.
- `fault` may carry `fix` and `spot`: show them on the report. `result().goods` has the totals for "what went well".
- `settings.exam` turns off tips and praise too. Its menu text says "Fault counter".
- Show-me controls: list the ones that work in game/coach/levels.json, "controls".
