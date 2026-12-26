# TRAFFIC
**Now:** drivers who break the rules (rare, seeded, can be switched off).
**Done**
- Meeting beside parked cars: whoever has the car on their side waits, well back, not on a junction or mini roundabout. Nobody goes in without room to come out. After a long wait a kind driver lets you through (no flashing). Nose to nose: traffic reverses out, the back of the queue first.
- What the examiner reads about it: `meeting`, `meetings` in traffic.gd (names in game/coach/INPUTS.md).
- Traffic joining or crossing where the map has no give-way line holds back for you.
- Cyclists and motorbikes, 3 of the 14 vehicles (`bikes` in traffic.gd). Cyclists ride 0.8 m from the kerb, mid-lane near junctions and parked cars, look and signal before moving. Traffic leaves 1.65 m (2.1 m above 30 mph) or waits behind; never near a junction, bend or parked car.
- Set-piece tests: `res://traffic/tests/scenes.tscn` headless, options `--only=words --trace`.
**Not done:** the map has no solid lines or bike boxes, so those rules have nothing to act on. No riding two abreast. Motorbikes do not filter through queues, cyclists do not pass queues.
**Next:** traffic density setting.
**Needs from the PC:** frame time with riders on the road.
