#!/bin/zsh
S=${1:?give a work folder that holds these files, dl/ and out/}; cd $S; G=/Users/kyle.osullivan/Featherstone/game/art; GD=/Users/kyle.osullivan/Featherstone/engine/mac/Godot.app/Contents/MacOS/Godot
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P $G/src/cockpit.py -- $S/out ${2:-2048} 2>&1 | grep -E 'Error|Traceback|line|BAKED'
cp out/cockpit.glb $G/models/; [ "$1" = 0 ] || node shot.mjs http://127.0.0.1:8138/dn.html t.png 300 200 | grep EXC
[ "$1" = 0 ] || for f in cabin_ao wheel_ao; do cwebp -quiet -lossless out/${f}_dn.png -o $G/tex/$f.webp; done
node shot.mjs http://127.0.0.1:8138/tex.html t.png 300 200 | grep EXC; for f in cluster decals screen; do cwebp -quiet -lossless out/$f.png -o $G/tex/$f.webp; done
$GD --headless --path proj --import 2>&1 | grep -iE "error" | head
