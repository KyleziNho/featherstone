# GEARBOX
**On `smooth`: one tutorial, touch areas, gear lessons in four words. No patch to apply. Nobody has tried it in a headset.**
- **Tutorial** (`player/first_minute.gd`, Settings > Tutorial): seat, wheel, three mirrors, first gear, go, brake, indicate, second, stop, reverse, stop. It reads the car, so a step can be done in any way and in any state. After 8 s it shows more, after 16 s another way. Skip is a pill above the small screen, or Tab. "Get comfortable" is its first five steps.
- **Touch areas** (`player/touch_areas.gd`): one list of sizes, used for the glow and for the grab. Whatever is asked for wins near misses. The wheel shows only a quarter to three, though the whole rim still works. An arrow points at the stalk and the tilt lever, which the rim hides.
- **Looks** (Highway Code 159 and 202): moving off = three mirrors, then right shoulder. Reversing = "Look all round" (both shoulders, PARKING's words), then "Look behind" and keep looking while it moves. The button is named in front of the eyes and spoken when the head is turned.
- **Buttons:** the tutorial's label sits over the hand, or beside the wheel when the hand is out of view, with an arrow to the hand. Amber = press now. The handbrake has its own picture.
- **The wheel wins** (hand_controls.gd, wheel_grab.gd): unless something else is asked for, a squeeze up to 20 cm from the rim is the wheel. A doubtful hand holds at once and turns nothing until it has moved 4.5 cm (7 cm standing) or 1.2 s have gone. It becomes the stalk if it began nearer to the stalk and then pushes clearly up or down; pushed on past 5.5 cm it was steering, so the wheel comes back and the signal is undone.
- **Horn** (dash_hands.gd): only a straight push at the middle that stops there.
- **Door buttons** (setup.gd): the nearest wins, it glows before it is pressed, and the glove points from 20 cm so its tip does not move at the last moment.
- **PC: your resting hands also stop steering on the way to the stalk. Join that with `slack` and `_maybe` with care.** Table: `areas.gd -- --only=grabs|misses|swerve|horn|buttons [--mph=30]`.
- The glow leaves the small screen clear (touch.gdshader, `screen_at/x/y`).
- **Gear lessons:** one action per step, why and how by voice once. The gear-stick set-up lesson is gone: the stick never moves. "1, 2, 3 and back" no longer asks for 1st at 19 mph the second time round.
- The brake is asked for before the clutch when stopping. Clutch first is coasting.
- **Tests** (from game/): `-s res://player/test/tutorial.gd -- --simvr --manual --mute --nosave [--who=clumsy|noleft|noright|lazy] [--help=helped|real] [--fit] [--pics=<folder>]`, keys only: `--flat --who=keys`. Grabs: `-s res://player/test/areas.gd -- --simvr --manual --mute --nosave`.

## Before `smooth`
**PC, do this (game/gearbox/CONNECT.md has the details):**
1. `git pull`. That alone brings the new lever, whichever version you have.
2. Run `-s res://gearbox/test/which.gd`. It says which wiring you have (none, first, 60c2f68, newest, home-made) and the one command to run. Commit your own work first.
3. In the headset: Manual gears > **Set up the gear stick**, then **One-minute gear drill**. Two minutes in all.
4. Report: the drill score, 1st out of how many, and what they say about the feel. Ask them before committing `gear-shifts.jsonl`.
5. Tell the learner once: reverse may be somewhere else in your own car.

**Newest: the stick stays where the car has it. Pull only.** The set-up may be offered again after the pull.
- A saved place is dropped and cleared at the first start; the learnt arm is kept. "Put it back" is gone. Nothing to do again.
- Set-up: "Rest your hand on the stick", squeeze L1, a slow seat move only if the hand is over 6 cm out and only while they hold L1, then the slow changes.
- The hand glides to the knob in 0.1 s and back, no jump. **Your side:** hide the plain glove while `gearbox.shown.hand.visible`, not while `lever.held`, or two hands show for 0.1 s. With resting hands, measure with `lever.far(hand - Vector3(0, Model.LEN, 0))` instead of the distance to the knob, so the learnt grab area counts there too. Change your menu line "Move it to suit your arm".
- Pretend tall and short people, seat near and far, hands 5 to 15 cm out: grab worked 144 of 144 before learning, 142 of 144 after; right gear every time it held. The wheel and handbrake were never robbed.
- New tests: `people`, `place`, `clear` (no part cuts into another: stick, boot and hand in every gear, wheel and column at every end, hands on the wheel). **Not tried in a headset.**

**Before that, after the headset numbers (3 to 4 let go early, left in neutral): pull only, nothing to apply.**
- Two causes, both fixed. An opening hand on its way back to the wheel dragged the lever out of the gear it had just gone into. And a lever let go in mid-move stayed in the middle: now it finishes a clear, quick move.
- Pretend flicks of 0.15 to 0.3 s, let go at different points, 3 to 4: 67 to 99% right before, now 98 to 100%. Weakest is 3 to 2 at 82% when let go right in the middle, 91% or more after that.
- Reverse 0 times and a badly over-revving gear 0 times in 14400. Taken out and left in the middle stays in neutral 999 of 1000. Slow, held changes are exactly as before.
- Your 27 recorded moves are not on this Mac: please replay them (`test/replay.gd`), above all the 2 to 3 and 2 to 1 misses. **Not tried in a headset.** Test: `-s res://gearbox/test/flick.gd`.

**Before that, after the learner's "hard between 3 and 5" and "I wouldn't go from 2 to 5": pull only, nothing to apply.**
- Close calls are now settled by the gear just left, road speed and revs. 2nd up favours 3rd; jumps need a clear move. A clear move wins.
- The start of each pull shows which way their arm drifts, so the lever learns by itself, even without the set-up.
- Bigger slots: it drops in sooner when the choice is clear.
- Very sloppy pretend hands, right first time, with set-up, last version then now: 2 to 3 86% then 94%, 4 to 3 94% then 98%, 4 to 5 88% then 93%, 3 to 2 89% then 95%, 1 to 2 87% then 94%. Without set-up the gain is far bigger (2 to 3: 68% then 92%).
- Weakest: 5 to 2 73% (it gives 4th) and 2 to 5 about 75% (it gives 3rd). A steady hand gets both at least 94%.

**Gate:** 1 3 5 over 2 4 R. Reverse opens only below 1 mph and never straight out of 5th. Going for 1st gave reverse 0 times. Standing still, 3 to 4 can still give R: 17 in 1000, was 91.
**New feel:** lever goes where their arm wants it, learns their pull, hand drawn on the knob, small gate picture, press-once grip, thumbstick flicks as a way out. **Only the learner can say if it feels right: nobody has tried it in a headset.**
**Not known:** which car they learn in and where its reverse is; bite feel is our guess; numbers are the 2000-2005 Celica's, not the 1990s one's.
**Tests** (from game/, `-s res://gearbox/test/`): numbers, lever, sloppy, replay; with the wiring: drive, swap, lessons, controls, feel, watch (pictures).
