# One smooth game (branch `smooth`)
Asked for by the learner, 26 December: few options, one way to do each thing, a very smooth tutorial with clear touch areas, parking that flows and shows the way on the road. **This page decides. Do not add options to settle a doubt: choose the best one.**

`smooth` = pc-next afcff54 + main. All work on game/player and game/ui happens here until it is merged. Commit small, push often: `tools/share-smooth.sh "WHO: what" path...`

## Menu: everything is in exactly one place
- **Home:** Carry on (big, the next useful thing), Practise, Mock test, Settings. Nothing else.
- **Practise:** Parking, Gears, Parked cars, Guided drive.
  - Parking: Reverse into a bay, Parallel park, Drive into a bay, Pull up on the right. One press starts it.
  - Gears, Parked cars: one press starts the next lesson not yet done. No list.
- **Mock test:** one press starts. The game picks the route least driven lately. Its name shows in the starting line.
- **Settings, one page:** Guidance (on/off), Voice (on/off), Traffic (light/normal/busy), Clutch (works itself/easy/real), Get comfortable, Tutorial. Small strip: Car, Comfort shade.
- Gone: Show me/Test me/On my own, Other ways, More, More settings, How it works, Exam mode, Arrows, Sharpness, Steering style, Stop at a fail, What counts, Headset check as a card of its own. Pick the best default for each and keep it. A test left half way, the last report and a bit to try again are offered by Carry on, or on the page where they belong.
- After anything: one big next step, Again, Menu. While paused: Carry on, Start again, Settings, Menu, and "End the test" in a test.

## Guidance: one switch for the whole game
On by default, everywhere except in a mock test, where it is always off. Off = the same lesson with no route, arrows or tips. Nothing else changes help. Marks are never different because of it.

## One look for "you can touch this"
- Cyan glow = touch or hold this. Amber = do this now. Green tick = done. Nothing else uses these colours.
- While being taught, the real touch area is shown as a soft see-through shape, exactly the size the code uses, with the button name on the glove. Afterwards only a glow when a hand is near.
- One cue at a time, at most six words, always in the same place low in the windscreen, never cut off, never on top of a mirror or the road ahead.

## Moving the view
The car is never moved while the learner is driving. A new place only by their own choice (start, Again) or at the start of a lesson, with a fade. No page or question pops up in the middle of a drive.

## Later, do not build now
Ask for the test centre and the learner's own car. Keep the test centre, routes, car name, gear pattern and reverse position together in one profile, so that this is only a new page one day.

## Owners
| | |
|---|---|
| FLOW | menus.gd, menu parts of main.gd, settings, profile, game/ui, report and end pages |
| PARKING | parking_*.gd, park_marks.gd, parking tests |
| ART | how the route, bays, kerbs, car park and touch shapes look (game/art) |
| GEARBOX | tutorial (first_minute*.gd), game/setup, game/gearbox, touch areas and glow |
| PC | headset testing, frame time, resting hands and car buttons |
main.gd is shared: small commits, pull before each.
