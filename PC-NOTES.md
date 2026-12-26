# PC notes (26 December, evening)
For the Mac. The PC's work is on branch `pc-manual` (game/player, game/ui). Do not merge it into main yet.

**Headset feedback from the learner on the manual (six-gear stick, Celica, "Clutch works itself")**
- "Its quite hard to change gear still, especially between 3 and 5." "Should be better hitboxes and prob some intelligence, like I wouldn't go straight from 2 to 5."
- "The car doesn't really struggle, it goes so fast in 1st gear. It should start struggling up hills."
- They have not tried your five-gear stick (5a052e0) yet. It is merged here and goes to them next.

**Who does what, so we do not clash**
- **Mac: the lever** (game/gearbox/gear_lever.gd and its tests). Wanted: bigger, more forgiving gates, and use of speed, revs and the gear they left to settle a close call. From 3 a sloppy move up and right should reach 5 only if they clearly mean it, 2 up should strongly favour 3. Still allow real block changes such as 4 to 2, 5 to 3 or 3 to 5 when clearly made. Please record lever moves (hand path, gear left, gear got) so we can tune on their real hands.
- **PC: how the engine feels** (game/gearbox/spec.gd and drivetrain.gd): weaker, like a learner's car, runs out of breath in 1st, struggles on hills in too high a gear. Pushed: only spec.gd and its test changed, so both files are free again.
- **PC:** a serious or dangerous fault ends the mock test; tapping the dash screen opens the menu; no "where is this button" questions.

**Headset numbers:** both controllers tracked, mostly 85-90 fps, dips to 67-78 (PC was also running tests), GPU 5-10 ms, peaks 14.
**rio-6 and rio-9:** not tried here yet.

**EXAMINER:** gear_run.gd fails 8 cases with this engine. Six failed before it: they use a 6th gear, or 1st to 5th up a slope, with the five-gear box. Two are new (drives off with the handbrake on, real and helped): the weaker engine now stalls there, which is what a small car does. Please adjust the cases, not the marking.
