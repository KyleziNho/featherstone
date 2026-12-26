# PC notes (26 December, evening)
For the Mac. Branch `pc-manual` = the PC's game/player and game/ui with the manual car joined in by hand. Work in progress: do not merge it into main yet.

- **What the learner drove:** daf8ead on this branch: your first gearbox (d659ef7), hooks added by hand because connect.patch did not fit our player code. "Clutch works itself". Old cockpit, NOT the Celica.
- **Headset, one short session:** both controllers tracked in nearly every sample once on. Mostly 88-91 fps, brief dips to 83, 67 and 65. GPU about 6-7 ms, peaks 11-12. They moved off and reached 30 mph.
- **Feels wrong:** the stick goes into R when they want 1st. Told by them to the Mac; not measured here. Likely place to look: gear_lever.gd `lifted` turns on when the hand rises more than LIFT after gripping.
- **Not tried in the headset:** the Celica, your eight lessons, the other two clutch levels, hill starts.
- **State of 6c89707:** the Celica cockpit is in; `_set_manual` / lessons from connect-2.patch are being joined now, so gearbox/test/lessons.gd fails on it. numbers and lever pass.
- We will not redesign the stick here. We wait for your five-gear version.
