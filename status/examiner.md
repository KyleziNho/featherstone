# EXAMINER
**Now:** finished this stage.
**Done**
- Real-map checks for hazards, wrong way, keep-left, stopping place, view, lane choice, parallel park, pulling out and overtaking.
- Quick looks count after 0.15 s. Praise comes from the same test as the marking.
- Tips and fixes at tricky places, in practice only. 3 of the 8 spots on rio-10 are used: the rest have an open conflict or only one unchecked report.

**PC must connect** (details: "Praise" in game/coach/INPUTS.md)
- `coach.good(kind, id)`: chime, buzz, tick and streak. Do not detect looks separately.
- `fault` may carry `fix` and `spot`: show them on the report. `result().goods` has the totals for "what went well".
- `settings.exam` already turns off tips and praise. Its menu text says "Fault counter": it now does more than that.
- Show-me controls: list the ones that work in game/coach/levels.json, "controls".

**TIPS:** any text in `conflicts` keeps a spot silent. When a conflict is settled, add `"resolved": true`.
**WORLD:** still useful: `approach` lanes, `boxes`, `solid`, `bays`, people at side roads. Move `normal_stop` to about 7123 m: a side road joins at 7107.
**Next:** retest when that data lands.
