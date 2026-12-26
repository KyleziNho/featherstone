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
**Checked (stand-in driver, eba8d61):** rio-10 whole route, 4 seeds: no hits, no touches, no jams, no wrong blame. rio-5, 6, 8, 9, one seed each: learner never hit, blamed or stuck.
**Known faults on rio-5, 6, 8, 9:** traffic cars brushed each other 7 times (up to 0.3 m), cars vanished in view 7 times (44 to 147 m away) where their line ends, one traffic car stood stuck for 37 s.
**Next:** those faults. Rule-breakers start only when braking can be gentle, but the stand-in still braked at up to 3.7 m/s2.
**Needs from the PC:** menu switches for `set_density` and `rule_breakers`; frame time in the headset at normal and busy.
