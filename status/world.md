# WORLD
**Now:** correcting trouble spots against the aerial photo, then exporting rio-5 (Brewood Road, M54 J1) and rio-8 (Cannock/Essington, low bridge).
**Done**
- FIXED, important: other cars never really stopped at red lights or give-way lines (only slowed). They do now.
- Real hills from the Environment Agency survey (tools/terrain.mjs). `world.ground_at(x, y)`, `world.slope_at(x, y, dir)` (uphill positive).
- Railway and M54 bridges at their real height; low bridges carry their signed height (from the map).
- tools/fixes.json: corrections traced from the photo, with sources. Vine Island, Three Tuns, test centre exit, Primrose Avenue, Legs Lane.
- Scene files are gzipped (.bin.gz). An old .bin still loads. `tools/check_bin.gd` proves they unpack the same.
- Traffic goes round a learner stopped at the kerb when the other side is clear.
- `tools/check_ground.gd` checks tarmac and steps under the wheels; `tools/photo.mjs` compares any spot with the photo.
**Next:** push new scene data (hills) as one milestone. Until then the pushed rio-10 is the old flat one; the new code runs with it.
**Not known:** sign wording and most lane arrows (nobody has seen them), yellow box outlines.
