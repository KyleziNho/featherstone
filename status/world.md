# WORLD
**Now:** five whole routes with real hills: rio-10, rio-5, rio-8, rio-9, rio-6. Robot-driven only.
**Done**
- Matched to the photo: Wood Lane lights, Cannock/Essington, Legs Lane, right-turn lane at Paradise Lane, Brookhouse Lane mouth. All in tools/fixes.json, with how sure we are.
- Signs use the official pictures, the Transport alphabet and the official layout rules. The export stops if a name touches an arrow.
- Paint checked against the Traffic Signs Manual: line lengths, give-way lines and zig-zags corrected; six zebras added from the photo.
- Lane advice and lanes on the road agree on all five routes: `node game/tools/check-lanes.mjs`. Run it after every export.
- Nine roundabout entries (35 moves) now say "Lane not known here" in the web app. No quiz, tip or export gives a lane there, and check-lanes.mjs fails if one does.
- Quizzes ask for a lane only where the arrows were seen (11 moves). Everywhere else the app says "not confirmed", and route tips name no lane. check-lanes.mjs fails if that changes.
- Ground follows the survey more closely; the false 1 m bump on rio-5 is gone. A 12 cm lip is left at 3,928 m.
- The export stops if a route passes the wrong side of a keep-left sign.
- Traffic lines end at least 80 m before the next stop, so cars no longer jam at rio-9 1,693 m.
- Exports no longer hang on big maps (rio-6).
**For TRAFFIC:** drive_test.gd looks only 22 m ahead, so at 38 mph it ran into two cars queuing to turn right (rio-6, 3,602 m). Looking 50 m ahead fixes it. Other cars crossed a red on rio-9 (4,194 and 5,002 m) and rio-5 (11,019 m): not looked into.
**Guesses:** where the third lane starts at Hilton Cross and the extra lanes at M54 J2, the Wood Lane stop line, whether the Legs Lane strips are raised, the small Cannock/Essington triangle being kerbed.
**Not known:** zig-zag lengths at each crossing (standard 8 marks used), sign wording, most lane arrows. No yellow box or bike box can be made out in the photo, at Wood Lane or anywhere else we looked.
**Next:** rio-11 and rio-12 are not exported. No car park with bays.
