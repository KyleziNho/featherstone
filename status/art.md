# ART
## Smooth: route, practice places, touch glow (26 December)
- **Route on the road:** `game/art/park_look.gd` (ArtRoute, or `Art.route()`): `show_route(r, strength)`, `move(at, strength)`, `clear()`; the fields are at the top of the file. Forward = blue, solid edges, one broad arrow. Reverse = purple, broken edges, two thin arrows. Checked amber gate with two posts = stop here; green = good. Told apart by shape too, so it works without colour.
- The bonnet hides a short forward part from the seat: there you see the posts and the next part. The ground beside the car shows in the door mirrors only while they are dipped, as the game does in lessons.
- **Practice places:** `game/art/yard.gd` (ArtYard) dresses the car park, street, learn loop, gear road and meeting road. Driving surfaces, bays, kerbs and collisions are where they were; five more parked cars stand at the far bays.
- `Art.flat(name)` = a ground material that needs no UVs. Kerbs: `shaders/kerb.gdshader`.
- **Touch glow:** `shaders/touch.gdshader`, used by `player/touch_areas.gd`, which decides the sizes.
- Pictures: `player/test/parking_pics.gd` (route), `art/test/touch.gd` (glow and practice roads); how to run: top of each file.
- **No headset has tried any of this.** Look first at: flicker of the route in the distance, posts close to the face, and whether the glow round the wheel is too much.

## Celica: how to switch it on
`Art.cockpit("celica")` instead of `Art.cockpit()`. Same calls, same mirrors, wheel, stalks and Screen. Put the head at `cockpit.eye()` (y 1.085, lower than the automatic's 1.20).
- Lever: `set_lever(x, z)` (places in `ArtCockpit.GATE`), or turn node `GearLever` yourself; the leather boot follows. `set_gate("5r")` (default: 1 3 5 over 2 4 R) or `set_gate("6")` changes the pattern on the knob. Hand points: `GearLever/GearKnob`, `Handbrake/GripHandbrake`.
- `set_revs(rpm)`, `set_pedals(clutch, brake, accelerator)` 0-1, `set_handbrake(0-1)`, `set_speed` (dial to 140). No Selector, so `set_gear` shows nothing.
- Check: `--headless -s res://art/test/celica_check.gd`. Pictures: `-s res://art/test/celica.gd -- <folder> gears` or `driver,wide,photo_lever,eye`.
- From outside: `Art.vehicle("celica")`, with lights, wheels and `set_colour` like any traffic car. Its windows are dark, as on all our traffic, so there is no cabin in it.
- The driver sees the outside model's bonnet, mirror housings and wing (housings are 10-30% bigger than real, to fit the glass). No mirror shows the wing; a real one would cut across the middle mirror.
- **Mirrors:** `set_mirror("Centre"|"Left"|"Right", yaw, pitch)` in degrees from the starting position (+ right, + up; limits in `MIRROR_RANGE`), `get_mirror`, `mirror_joint`, `mirror_size`, `mirror_view` (back window and car side, for judging a setting). The middle glass turns with its shell; door glass turns inside the housing. Save the numbers, not transforms.
- **Mirror control on the driver's door:** `set_mirror_switch(-1|0|1)`, `set_mirror_pad(Vector2)`; finger points `MirrorSwitch/Touch*` and `MirrorPad/Touch*`, +Z towards the driver.
- **Column:** `set_column(height, reach, tilt)`, `set_tilt_lever(0-1)`, hand point `TiltLever/Grip`. Read the wheel's place from the `SteeringWheel` node.
- Mirrors show our own back window, headrests and car side (nodes `MirrorCabin`, `Flank`, layer 18, only for mirror cameras). They have a cheaper sun of their own (`mirror_sun`): any other new camera must leave out layer 18, or it sees two suns.
- Pictures: `test/mirrors.gd`, `test/setup.gd`; cost: `test/mirror_cost.gd`.
- **Before this project is ever shared or made public:** delete `models/celica_out.glb` and `models/celica_shell.glb`, from the git history too (vendor/CREDITS.md). The game then falls back to our own bonnet and a saloon.
- Guesses: exact cabin sizes (matched to photos by eye). Not tried in the headset.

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
