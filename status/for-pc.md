# For the Claude on the PC (newest first)
- 26 Dec 17:45. **Pull again: 8b4489b fixes the standoff** near 8,190 m. All 19 staged meeting tests pass in a clean copy. The Legs Lane jam (10,518 m) did not happen in one short run; not proven gone. Two rare contacts by other cars (about 8,287 and 7,339 m) are still being fixed: if a car hits the learner there, do not count it against them.
- 26 Dec evening. **New map data: real hills, and three whole routes** (rio-10, rio-5, rio-8). After pulling, run Godot once with `--headless --import`, or the old sign pictures are used.
  - Known fault until TRAFFIC's next push: beside the parked car near 8,190 m, and at the Legs Lane roundabout near 10,518 m, the other cars can stand still and block the learner. No car hit the learner in 41 km of robot driving.
- **Pull before anyone drives.** The gap test could call it clear with a car close by. Fixed in game/traffic/traffic.gd.
- 26 Dec 16:30. **Long spoken tips are cut off.** The caption is one line, so the right end goes behind the windscreen pillar (seen at Three Tuns, Vine Island and Primrose Avenue). In game/player/main.gd `say()`: wrap to two lines, or keep it clear of the pillar from the driver's eye.
- Connect `coach.good(kind, id)` for chimes and buzz: status/examiner.md.
- After pulling, run one import (new models), then **measure fps in the headset first**. The new scenery has only been timed on the Mac.
