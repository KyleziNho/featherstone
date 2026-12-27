# TRAFFIC
**Now:** nothing running.
**Done**
- Meeting beside parked cars: whoever has the car on their side waits, well back, not on a junction or mini roundabout. Nobody goes in without room to come out. After a long wait a kind driver lets you through (no flashing). Nose to nose: traffic reverses out, the back of the queue first.
- What the examiner reads about it: `meeting`, `meetings` in traffic.gd (names in game/coach/INPUTS.md).
- Traffic joining or crossing where the map has no give-way line holds back for you.
- Cyclists and motorbikes, 3 of the 14 vehicles (`bikes` in traffic.gd). Cyclists ride 0.8 m from the kerb, mid-lane near junctions and parked cars, look and signal before moving. Traffic leaves 1.65 m (2.1 m above 30 mph) or waits behind; never near a junction, bend or parked car.
- Drivers who break a rule: one at a time, a wait of 50 to 110 s after each, names in `RULES` in traffic.gd. Each starts only where the learner has 2.5 s and then room to brake gently. Off switch: `traffic.rule_breakers = false`. `Car.breaking` says what is happening now, `traffic.broken` lists what happened.
- Traffic stops for amber unless it is too late to, so nobody runs a red by accident.
- How busy: `traffic.set_density("light" | "normal" | "busy")` = 8, 14 or 22 vehicles. Normal is the default. Cost on the Mac, median and worst 1%: 0.1/0.4, 0.2/0.8, 0.3/1.3 ms a tick. Call it in the menu, not while driving.
- Set-piece tests: `res://traffic/tests/scenes.tscn` headless, options `--only=words --trace`.
**Not done:** the map has no solid lines or bike boxes, so those rules have nothing to act on. No riding two abreast. No unlit cyclist as a rule-breaker: it is daytime in the game. Motorbikes do not filter through queues, cyclists do not pass queues.
- A cyclist who holds the learner up for about 30 s (also at the head of a slow queue) looks left, pulls onto the pavement at a quiet straight place, stops, and stays in view. Then no new cyclist for 60 s.
- Cars whose paths meet with no line or light between them: the one that would run into the other holds back.
- Cars change to a road that goes on before their own line ends. Lines that lead nowhere, or turn right round in the road (PC's fix), are not used. List: `res://traffic/tests/line_ends.tscn -- --scene=rio-9`.
- Pulling out: the car now waits at a fair side road for the learner and dawdles across. rio-10 has 12 such places. Same room to brake as before, more if the learner is speeding up.
- Scenes now cover all ten rules, measured from outside. Red lights: rio-10 5,320, rio-9 4,861, rio-8 3,596 (`--scene=rio-9`, `rio-8`, `rio-6` run their own).
- Cars start passing a cyclist only if there is road under their wheels until they are back in (EXAMINER's fix, central reservation on Stafford Road).
- A car that backs out goes forward again once its way is clear. A learner who stands and waits at a narrow place is seen to be waiting, so a car at its give-way line comes through.
- Where two lanes join, a car stays behind a cyclist until there is 1.5 m, or the cyclist waits if the car is already ahead. Test of every such place, 0 too close on all five routes (it was 22): `res://traffic/tests/merges.tscn -- --scene=rio-9 --part=0` (parts 0 to 2). Scene for rio-10 3,241 m.
- A car that turned across someone and is stuck nose to nose goes back to its line. A car going past a cyclist finishes that before it changes road.
**Checked (stand-in driver, not a person):** rio-10 whole, normal traffic, seeds 1 to 4 (closest pass 1.6 m), and busy traffic on rio-10 (2 seeds) and rio-5, 6, 8, 9 (1 seed each, in stretches): no hits, touches, wrong blame or cars vanishing in view.
**Long standstills, busy traffic:** two are real queues: rio-5 about 2,800 m: some 10 vehicles at a red light with a short green (40 s on an earlier version, 25 s now), and rio-6 about 7,560 m, a line turning right through steady oncoming traffic (29 s). Not a queue: rio-8 about 8,100 m: 17 s, two cars blocking each other until one backs out.
**Rule-breakers in those 4 whole drives (28):** speeding 11, wrong_signal 5, pulls_out 4, no_signal 3, stops_suddenly 2, tailgates 2, over_line 1, passes_close 0, runs_red 0, cuts_in 0. The last three are shown in scenes; passes_close (0.75 m, no touch) also came up in a busy rio-5 run.
**Known limits:** on rio-10 cars only cross the learner's road at one set of lights (5,320). Finding the line changes and side roads takes about 2 s once while a route loads (Mac); side roads used to freeze the game for 2.2 s about 40 s into a test (FLOW found it).
**Next:** the other routes in one go, normal traffic; make red-light jumpers and cutting in come up more.
**Needs from the PC:** menu switches for `set_density` and `rule_breakers`; frame time in the headset at normal and busy.
