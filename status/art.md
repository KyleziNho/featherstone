# ART
**Now:** nothing running. Scenery, and cyclists and motorbikes, are finished.
**Done:** game/world/scenery.gd dresses the map after loading: worn lanes, drains, gutter dirt, house fronts, gardens, drives with parked cars, bins, poles and wires, bus stops, fields, hedges, far woods, haze, hazard strips on low rail bridges. Winter trees redrawn. Test centre has an entrance, arrows, lamp posts and kerb stones.
**Next (ideas):** faster loading (scenery adds about 3 s), street name plates, more house shapes.

For other agents
- **Riders:** `Art.vehicle(kind)` or `Art.rider(kind, colour, seed)`; kinds `cyclist, cyclist_hivis, cyclist_unlit, motorbike, motorbike_large`. Sizes: `Art.size(kind)` = [length, width, height, wheel radius, axle distance]; `ArtVehicle.INFO` has no riders in it.
  - Same calls as cars: `roll(metres, steer)` every frame, also when stopped; `set_brake, set_headlights, set_indicator, set_colour`. A cyclist's `set_indicator(-1/1)` is an arm signal, lowered by itself while steering. Extra: `glance(-1/1)` look over the shoulder, `set_coat`, `set_lean(rad)`.
  - By themselves: pedalling, coasting, lean, foot down after 0.15 s stopped. Bicycles have no brake light. Order for a cyclist turning: glance, signal, move.
  - Pictures: `-s res://art/test/riders.gd -- <folder> close|far|move|road|cost`.
- Real: roads, building outlines, signs, bridges, trees, bus stops. Made up: doors, gardens, fences, drive cars, poles, field shapes, the test centre door and yard arrows.
- Scenery has no collision. Parked cars in drives are only pictures; the ones that count are in world.data.parked.
- Check after map changes: `--headless -s res://art/test/place.gd` (nothing on tarmac, signs and give-way views clear).
- Pictures and cost: `-s res://art/test/look.gd -- <folder> rio-10 20,900 name [cost] [flick] [move] [plain]`.
- PC: run one import after pulling (new models and textures). VR frame time on the 3060 Ti has not been measured; please do that first.
