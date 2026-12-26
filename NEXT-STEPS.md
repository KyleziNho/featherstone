# Next steps for Claude on the PC
Asked for by the learner on 26 December 2026. Do them in this order. After each one, let them try it in the headset for two minutes before the next.
Your folders: game/player, game/ui, Play.bat.

## 1. Hands you can always see
Before: no hands at all. Since then the gloves were made bright orange and the menu warns when no controllers are found. **That may not be the fix: a missing controller still means no hands.** Find the cause from the logs first (CLAUDE.md, "Do this first").
- Both hands show from the first second, in the menu too, and follow the controllers with no lag.
- If a controller sleeps or loses tracking, keep a faded hand where it was last and say "Press PS on the left controller". Never let a hand just vanish.
- Fingers close as L1/R1 is squeezed. Sony's finger touch only if SteamVR passes it on.
**Done when:** they put the headset on and find both hands without being told anything.

## 2. Hands that work the car
Rule: **reach for it, it glows, squeeze, it moves.** One grip button for everything, like a real hand.
| Thing | What the hand does |
|---|---|
| Steering wheel | Grip the rim, one or two hands, hand over hand |
| Gear selector (P R N D) | Grip the lever and slide it. It clicks into each place, with a buzz and the letter lit on the dash. Refuses R or P while moving, with a dull buzz |
| Indicator stalk | Push up for left, down for right on a left-hand stalk; check the side and direction the cockpit model shows. It cancels itself after the turn |
| Screen buttons | Touch with a fingertip |
- Pedals stay on the triggers: R2 go, L2 brake.
- Keep the button shortcuts as a backup (Circle reverse, Square and Cross indicate), and the thumbstick for steering.
- **Their real test is in a manual.** Until the manual car is plugged in, the automatic (P, R, N, D) is the default. After that, ask which car on the start menu, manual first. **New on 26 December: they also want a manual car as a choice**, like the last Toyota Celica, with a proper gear stick. The Mac is building it in game/gearbox (logic, lever, clutch) and game/art (car). Do not build your own: finish visible hands and gripping first, and plug it in from game/gearbox/CONNECT.md when status/gearbox.md says it is ready.
- The art has separate `Selector`, `IndicatorStalk` and `WiperStalk` nodes, and `set_gear()` already slides the lever. wheel_grab.gd shows how gripping works now.
- A mock test starts in P, so moving off is: brake, grip the lever into D, look round, go. Check that main.gd `car.hold` lets go when D is chosen.
**First minute:** one short hands-on lesson. Each item glows in turn and waits until it is done: wheel, D, go, brake, indicate, R. No text longer than six words. It can be skipped and repeated.

## 3. A quick look counts, and feels good
- **A brief glimpse is enough.** Count a look when the head reaches the mirror or shoulder zone for about 0.15 s, with no need to hold still. (The 0.55 s stillness in learn_coach.gd is only for measuring their angles, so keep it there.) Start with 0.15 s, then tune it with their own logged glances.
- It must be the right place at the right time: a quick blind-spot check before moving off or changing lane counts, and the same glimpse after moving does not.
- Only head direction is known, not eyes. If they glance with their eyes alone, the game cannot see it: say that once, kindly.
- **The reward must agree with the marking.** Use the same test for both: look.gd `target()` and the examiner's `_saw()` in game/coach/detectors.gd. Never praise a look and then mark it as missed. The marking lives in game/coach, which the Mac owns, so ask there for changes.

## 4. Doing it right feels good
- **At once:** a soft two-note chime, a light buzz in the hand and a small tick by that mirror for a well-timed look. Under half a second, never over the road ahead.
- **After a junction or roundabout done properly:** one warm sound and up to three words, such as "Lovely roundabout".
- **Streak:** a small count of clean junctions on the dash. A fault pauses it; it does not wipe out what they earned.
- **Report:** open with what went well, then the one thing to fix next.
- Reward good judgement, including waiting. Never reward speed, and never reward looking around for its own sake: no points for extra glances.
- Vary the sounds a little and keep them quiet, so they do not become noise.
- Two modes: **Practice** has rewards on; **Exam conditions** has none until the report, because the real examiner gives none and they need to be used to that.

## 5. Then
Smooth 90 fps, then one whole mock test driven by the learner. Write what you find in PC-NOTES.md, commit and push.
