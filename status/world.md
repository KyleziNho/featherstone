# WORLD
**Now:** three whole routes exported with real hills: rio-10, rio-5 (Brewood Road, M54 J1) and rio-8 (Cannock/Essington, low bridge).
**Done**
- Stops, give-way points and events are measured from the painted line. Before, lights were about 6 m too far forward, and later events up to 3 m out.
- Signal crossings have a stop line. Every light on the routes has a visible signal.
- Robot drives with the pushed traffic code, all three routes: no contact. rio-10 stood still twice (see for-pc.md).
- Real hills from the Environment Agency survey. `world.ground_at(x, y)`, `world.slope_at(x, y, dir)` (uphill positive).
- Low bridges carry their signed height (from the map). tools/fixes.json: corrections traced from the photo, with sources.
- Scene files are gzipped; `tools/check_bin.gd` proves they unpack the same. The old .bin files are gone.
- 26 Dec evening: new rio-10. Wood Lane lights and Legs Lane match the photo. The export now stops if the route passes the wrong side of a keep-left sign.
- **rio-10, 7,850 to 8,020 m, for TRAFFIC:** nothing was edited there. The road moved 5.6 cm sideways at most (7,924 m) and 6 cm in height. Give-way line 7,920.79 (was 7,919.79). Parked car 7,952.54 (was 7,952.09), same spot. **But 89 of 90 traffic lines changed**: they are picked at random again when the road graph changes, so other cars come through. The wrong blame may just be hidden, not fixed.
**Next**
- Known fault, also in rio-10: a traffic line can end about 20 m before a give-way, so a car joins its next line too fast to stop. Seen on rio-9 at 1,693 m: three cars jammed. Fixing in the exporter.
- rio-5, 8, 9 and 6: exported on this Mac with photo fixes, still being driven. Not pushed.
**Not known:** sign wording, most lane arrows, yellow boxes, bike boxes (none can be made out in the photo).
