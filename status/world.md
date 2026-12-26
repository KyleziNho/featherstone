# WORLD
**Now:** three whole routes exported with real hills: rio-10, rio-5 (Brewood Road, M54 J1) and rio-8 (Cannock/Essington, low bridge).
**Done**
- Stops, give-way points and events are measured from the painted line. Before, lights were about 6 m too far forward, and later events up to 3 m out.
- Signal crossings have a stop line. Every light on the routes has a visible signal.
- Robot drives with the pushed traffic code, all three routes: no contact. rio-10 stood still twice (see for-pc.md).
- Real hills from the Environment Agency survey. `world.ground_at(x, y)`, `world.slope_at(x, y, dir)` (uphill positive).
- Low bridges carry their signed height (from the map). tools/fixes.json: corrections traced from the photo, with sources.
- Scene files are gzipped; `tools/check_bin.gd` proves they unpack the same. The old .bin files are gone.
**Next**
- Cannock/Essington roundabout: the real south approach is wider, with a small island.
- Three Tuns Lane lights: the real approach is wider and its stop line looks further back.
- rio-9: exported on this Mac, not driven.
**Not known:** sign wording, most lane arrows, yellow boxes, bike boxes (none can be made out in the photo).
