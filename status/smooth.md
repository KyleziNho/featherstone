# One smooth game (branch `smooth`)
Asked for by the learner, 26 December: few options, one way to do each thing, a very smooth tutorial with clear touch areas, parking that flows and shows the way on the road. **This page decides. Do not add options to settle a doubt: choose the best one.**

`smooth` = pc-next afcff54 + main. All work on game/player and game/ui happens here until it is merged. Commit small, push often: `tools/share-smooth.sh "WHO: what" path...`

## Menu: one board, nothing nested
Asked for by the learner, 29 December: the old menu was "very clunky": "Carry on" after parking led to a mock test, too many things inside other things.
- **One board.** Tabs down the left, what is in the open tab on the right. One press on a tab, one press to drive. Nothing is deeper.
  - **Mock tests:** the five routes, each with its own map, and Surprise me. A tick or a cross says how it went last.
  - **Parking:** the four manoeuvres. **Gears:** the drills. The next one not done yet says "Next".
  - **Roundabouts:** open. Which lane? (about a minute, no driving), Early lane (the way in), then each roundabout as a whole drive. Only Vine Island so far.
  - **On the road:** Parked cars, Coached drive.
  - **Settings:** Guidance, Voice, Traffic, Clutch, Parking help, Shade, Car, Get comfortable, Tutorial.
- One wide blue card may stand above the tiles, only for: the tutorial for somebody new, a test left half way, a fault from the last test.
- **Every drive is directed**, as with an examiner in the car. There is no free driving.
- **A button says what it does.** Never "Carry on". After a lesson: "Next: Parallel park", Try again, and the name of the tab it came from. What is next is always of the same kind. If it did not go well, Try again is the big one.
- After a test: Practise that bit (or Another route, by name), Try again, Mock tests, All faults.
- Paused: Keep going, Start again, Settings, Leave, and End test in a test. Leaving leads back to the tab it was started from.
- Under the hand a card comes forward and gets lighter. Pressed, it goes in and turns blue. Nothing is ever drawn over it.
- No letters under Board.SMALL. If it does not fit, use fewer words.

## Guidance: one switch for the whole game
On by default, everywhere except in a mock test, where it is always off. Off = the same lesson with no route, arrows or tips. Nothing else changes help. Marks are never different because of it.

## One look for "you can touch this"
- Cyan glow = touch or hold this. Amber = do this now. Green tick = done. Nothing else uses these colours.
- While being taught, the real touch area is shown as a soft see-through shape, exactly the size the code uses, with the button name on the glove. Afterwards only a glow when a hand is near.
- One cue at a time, at most six words, always in the same place low in the windscreen, never cut off, never on top of a mirror or the road ahead.

## The small screen in the dash: one thing, then Next
The learner: "way too much text on the mini screen", no title with a subtext that says the same.
- **Main thing:** one picture and at most four words, big. Example: a wheel turned left, "Full lock left".
- **Under it, smaller and dimmer:** "Next: reverse slowly". At most four words after "Next:". Nothing there if there is no next step.
- **Nothing else:** no title, no lesson name, no "1 of 4", no explanation, no second tip. Progress is a thin line along the edge, no words. Menu is a small icon in the corner.
- The words are the same as the windscreen cue and the voice, never a second wording. Why and how belongs in the voice, said once.
- Guided drive: the next turn and its distance. Mock test: only what a real car or sat nav shows, no tips, no "Next".
- Big enough to read in a glance of one second in the headset: main words at least 1.2 degrees high, "Next" at least 0.8. If it does not fit, use fewer words, never smaller letters.
- No picture may look like a UK road sign with another meaning. "Stop the car" is a raised flat hand: a red disc with a white bar is no entry, a red octagon is a STOP sign at a junction. New picture: check it against the Highway Code signs first.
- Every lesson gives `{icon, main, next}` and nothing more. A test fails on longer words, on repeats between the two lines, and on anything cut off.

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
