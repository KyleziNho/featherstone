# Free assets used by the simulator

The MIT licence in `LICENSE` covers this project's own code. Everything listed here keeps its own licence. Map data is © OpenStreetMap contributors (ODbL). The aerial photos in `img/` are from Esri, Maxar and Earthstar Geographics and are not open source.

All models and textures are CC0 1.0 (public domain dedication: https://creativecommons.org/publicdomain/zero/1.0/). Credit is not required; it is given anyway. Licences were checked on the source pages on 26 December 2026. None of the items has a version number, so the published or file date is given.

## Models

| Item | Author | Source | Licence | Version |
|---|---|---|---|---|
| Hatchback, saloon, SUV, van, bus, articulated lorry (`assets/vehicles.glb`), from "Free Low Poly Vehicles Pack" | Raphael Gonçalves (rgsdev) | https://opengameart.org/content/free-low-poly-vehicles-pack | CC0 1.0 (page and License.txt) | 12 July 2022 |
| Conifer and evergreen tree meshes only (`assets/trees.glb`), from "Trees PSX" / "Ps1 Trees" | Elbolilloduro | https://elbolilloduro.itch.io/trees-psx (downloaded from https://opengameart.org/content/ps1-trees) | CC0 1.0 for the models | 7 March 2024 |

The textures in the "Trees PSX" pack are NOT used: its author says some came from Textures.com, which does not allow redistribution.

## Textures

| Item | Author | Source | Licence | Version |
|---|---|---|---|---|
| Leafless trees (`tree_bare.webp`) and evergreen bark (`tree_evergreen.webp`), from "free vegetation asset pack" | rubberduck | https://opengameart.org/content/free-vegetation-asset-pack | CC0 1.0 | 23 January 2015 |
| Hedge and evergreen leaves (`hedge_atlas.webp`, `hedge_leaves.webp`, `tree_evergreen.webp`), from "Free Hedges" | Yughues / Nobiax | https://opengameart.org/content/free-hedges | CC0 1.0 (page and readme.txt) | 10 May 2014 |
| Fir twigs and bark (`tree_conifer.webp`), from "Fir Tree 01" | Poly Haven (Rob Tuytel, Rico Cilliers) | https://polyhaven.com/a/fir_tree_01 | CC0 1.0 | published 16 June 2023 |
| `asphalt.webp`: Clean Asphalt | Dimitrios Savva | https://polyhaven.com/a/clean_asphalt | CC0 1.0 | published 13 January 2026 |
| `grass.webp`: Leafy Grass | Charlotte Baglioni | https://polyhaven.com/a/leafy_grass | CC0 1.0 | published 27 May 2023 |
| `brick_red.webp`, `wall_red.webp`: Red Brick | Rob Tuytel | https://polyhaven.com/a/red_brick | CC0 1.0 | published 17 October 2024 |
| `brick_brown.webp`, `wall_brown.webp`: Brick Wall 10 | Dimitrios Savva | https://polyhaven.com/a/brick_wall_10 | CC0 1.0 | published 31 October 2024 |
| `wall_render.webp`: White Stucco 02 | Dimitrios Savva | https://polyhaven.com/a/white_stucco_02 | CC0 1.0 | published 5 October 2026 |
| `roof_grey.webp`: Grey Roof Tiles 02 | Rob Tuytel | https://polyhaven.com/a/grey_roof_tiles_02 | CC0 1.0 | published 25 September 2019 |
| `roof_clay.webp`: Clay Roof Tiles | Amal Kumar | https://polyhaven.com/a/clay_roof_tiles | CC0 1.0 | published 20 June 2024 |
| `sky_*.webp`: Kloofendal Overcast (Pure Sky) | Greg Zaal | https://polyhaven.com/a/kloofendal_overcast_puresky | CC0 1.0 | published 28 July 2023 |

Poly Haven licence: https://polyhaven.com/license

## Code

| Item | Author | Source | Licence | Version |
|---|---|---|---|---|
| three.js, and `addons/GLTFLoader.js`, `addons/BufferGeometryUtils.js` (import paths changed only) | three.js authors | https://github.com/mrdoob/three.js | MIT, see `three-LICENSE.txt` | 0.170.0 |

## Changes made

Vehicles were rescaled to typical UK sizes, turned to face -z, recoloured and given a yellow rear plate. Textures were resized, tinted and compressed. The windows on the wall textures, the street lamp, the hedge shape and the leafless tree shapes were made for this project.

## Godot game (`game/art/`)

Checked on the source pages on 26 December 2026. All CC0 1.0.

| Item | Author | Source | Licence | Version |
|---|---|---|---|---|
| Dash and leather grain (`grain_n`): Leather White | Rob Tuytel | https://polyhaven.com/a/leather_white | CC0 1.0 | published 19 June 2020 |
| Headlining, carpet and seat cloth (`weave_n`): Bi Stretch | colormass, Rico Cilliers | https://polyhaven.com/a/bi_stretch | CC0 1.0 | published 5 September 2025 |
| Seat and door inserts (`cloth_n`): Poly Wool Herringbone | colormass, Rico Cilliers | https://polyhaven.com/a/poly_wool_herringbone | CC0 1.0 | published 5 September 2025 |
| Kerbs and concrete (`concrete`): Concrete Floor Worn 001 | Dimitrios Savva, Rico Cilliers | https://polyhaven.com/a/concrete_floor_worn_001 | CC0 1.0 | published 3 August 2021 |
| Bare tree bark (`bare`): Pine Bark | Dimitrios Savva | https://polyhaven.com/a/pine_bark | CC0 1.0 | published 5 September 2023 |
| Sky and daylight (`sky/overcast.hdr`): Kloofendal Overcast (Pure Sky), 2k | Greg Zaal | https://polyhaven.com/a/kloofendal_overcast_puresky | CC0 1.0 | published 28 July 2023 |
Also reused from the lists above: Clean Asphalt, Leafy Grass, Red Brick, Brick Wall 10, White Stucco 02, Grey Roof Tiles 02, Clay Roof Tiles, Fir Tree 01, Free Hedges and the bark from the free vegetation asset pack. Files were resized, tinted and compressed.

Made for this project in Blender 5.3 (scripts in `game/art/src/`): the cockpit, all six vehicles, trees, lamp column, signal head, bollard and walker. No Kenney, Quaternius or rgsdev models are used in the Godot game. The dial faces, icons, centre screen and bare twigs were drawn for this project.

The street scenery (`models/street.glb`, `tex/treeline.webp`, the twigs in `tex/bare.webp`, hedge leaves, fields, road wear, brick, sheds and wires) was also made for this project: `game/art/src/street.py`, `src/props.py`, `src/web/` and `game/art/shaders/`. No new outside assets.

The bicycles, motorbikes and their riders (`models/riders.glb`, `game/art/src/riders.py`, `rider.gd`, `shaders/rider.gdshader`) were made for this project too. No outside models, pictures or brand names.

## Ground heights
- Environment Agency LIDAR Composite DTM (1 m, read at 5 m), Open Government Licence v3.0. Contains public sector information licensed under the Open Government Licence v3.0. File: `game/tools/heights.bin.gz`, fetched by `game/tools/get-heights.mjs`.

The Celica cockpit (`models/celica_cockpit.glb`, `tex/celica*.webp`, `game/art/src/celica_cockpit.py`, `src/web/celica.html`) was made for this project, by eye from photos used as reference only; no photo or outside model is in it. The Toyota emblem is our own drawing of Toyota's trademark. The MIT licence does not cover it, and this project is not connected with Toyota.

The Celica from outside, and the bonnet, mirror housings and wing the driver sees, and the car's side in the mirrors (`models/celica_out.glb`, `models/celica_shell.glb`, cut down by `game/art/src/st205.py`): This work is based on "Toyota Celica ST205 GT4" (https://sketchfab.com/3d-models/toyota-celica-st205-gt4-af4fec1626f047339857d98b4f0f7273) by Rtag63 (https://sketchfab.com/Rtag63) licensed under CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)
Changes: cut down, simplified into three detail levels and recoloured. We could not confirm who first made the model; if it is yours, open an issue.

## Official road signs (`game/tools/signs/`, `game/tools/faces.js`, `game/art/src/bus970.json`)
Traffic signs are Crown copyright. Contains public sector information licensed under the Open Government Licence v3.0 (https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/). Checked on 26 December 2026.

| Item | Source | Licence |
|---|---|---|
| Sign pictures 510, 512, 543, 602, 606, 610, 611.1, 629.2A, 670, 671 | Department for Transport, https://www.gov.uk/guidance/traffic-sign-images | Crown copyright, OGL v3.0 |
| Transport alphabet, medium and heavy (`transport.json`), taken from the official drawings | Department for Transport, https://www.gov.uk/government/publications/traffic-signs-working-drawings-tsrgd-2016-schedule-17 | Crown copyright, OGL v3.0 |
| Layout rules for direction signs and road markings (no pictures copied) | Traffic Signs Manual, chapters 3, 5, 6 and 7, https://www.gov.uk/government/publications/traffic-signs-manual | Crown copyright, OGL v3.0 |
| Bus stop sign, 970 | UK Government, https://commons.wikimedia.org/wiki/File:UK_traffic_sign_970.svg | OGL v1.0 |
| Chevron board, 515: proportions measured, then redrawn | UK Government, https://commons.wikimedia.org/wiki/File:UK_traffic_sign_515.svg | marked public domain there |

Changed by us: backgrounds removed, 512 also mirrored for left bends, numbers added to blank 670 and 629.2A. The words on direction signs come from the map, not from the real signs. Street name plates are not official pictures.
