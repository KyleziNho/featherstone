# Featherstone: driving test practice (read this first)
Work moved from the learner's Mac to this Windows PC on 26 December 2026. You are the Claude that continues it.

## The person
UK learner with ADHD. Car test **6 January 2027, in a MANUAL car**, Featherstone DVSA, Cat and Kittens Lane, Wolverhampton WV10 7JD.
Weak spots: roundabouts, too fast into bends, parking, when to go or let others through, advice that seems to clash.
Wants short, active, visual practice. **No walls of text**, in the app or in your replies.
PC: Ryzen 5700X, RTX 3060 Ti, PSVR2 with Sony's PC adapter, SteamVR, Sense controllers.

## What they asked for (latest wins)
- A good VR game: **marked mock tests on real Featherstone practice routes only, no free driving**. Their test is manual (told us 26 December), so the manual car matters most now: Mac builds it in game/gearbox and game/art. The automatic stays as the easy choice and works until then.
- Count every fault as they drive and mark like a DVSA examiner, including repeated minors. Every fault type must really be detectable.
- Step-by-step parking lessons with an arrow on the same corner from above and in the mirror (parking.html is done; a VR version is wanted).
- Rejected: the browser 3D sim in sim/. parking.js still uses sim/assets.js and sim/three.js, so do not delete them.

## Do this first
**In the headset they could not see their hands and did not know how to move the car.** Cause NOT yet known.
1. Run 1-Get-engine.bat once, start SteamVR, press PS on both controllers, run game\Play.bat.
2. Read game\last-run.log yourself, and headset-test.log in %APPDATA%\Godot\app_userdata\ (look in the game's folder). They say whether each controller was TRACKED, its profile, grip, trigger and fps.
   - NOT TRACKED, profile none: the controllers are off or not paired, or SteamVR is not offering Touch bindings. See game/player/openxr_action_map.tres and SteamVR > Controller settings > bindings. Neither OpenXR nor Godot 4.8 has a PSVR2 Sense profile.
   - The map only has Touch, Index and khr simple. A profile outside the map is ignored completely: no hands, no buttons.
   - Without controllers, the keyboard or an Xbox pad should drive in VR too. That gets them practising while you fix it.
   - Tracked: it was the dark gloves or unclear start, which the changes below address.
3. Changed on the Mac on 26 December, **never tried in a headset**: gloves are bright orange; the car can drive at once in the headset check (before, it stayed locked until the wheel was held, then through six head-turn steps); head-turn steps come last; the menu says when no controllers are found.
4. Then check fps: 90 fps is 11 ms a frame. Stutter causes sickness, so fix it before adding anything. If they feel sick, stop.

**Then work through NEXT-STEPS.md**: visible hands, gripping the wheel and gear lever, quick glances that count, and rewards.

## Two computers, one private repo
- **This PC: game/player, game/ui, Play.bat** (headset, controls, comfort, speed). **The Mac: game/world, game/traffic, game/coach, game/tools, game/data, game/art, the web app.** Keep to your side, so the two never clash.
- `git pull` before you start. Commit and push when something works. Put what you learn about the headset in PC-NOTES.md.
- engine/ is not in the repo (too big): 1-Get-engine.bat downloads it.

## Then, to make the mock test real
- game/coach/STATE.md, game/world/STATE.md, game/player/STATE.md: done, half done, known faults, test commands. game/SPEC.md: design and folder owners.
- Known joins missing: speak wrong-turn directions from track.direction; route_track.gd must send the signals listed in game/coach/INPUTS.md. Until then many fault types **cannot fire in the game**: 16 DT1 headings work, 24 partly, 10 not. Never tell the learner all faults are detected.
- Only route rio-10 is built (12.1 km). rio-8, 9, 11 and 12 are not exported. No car park with bays yet.
- Whole mock test with a person driving: never done. Nothing except the first headset check has run on Windows.
- Mock tests start and end in the Featherstone test centre yard (game/world/test_centre.gd, traced from the aerial photo; heights, sign and parked cars are guesses).

## The web app (works now)
`python -m http.server 8124` in this folder, then http://127.0.0.1:8124 : roundabout quizzes, gap game, routes, and "Parking, step by step" under Drills. Plain JS, no build. CONTRACT.md has the data shapes.

## Rules
- Teaching something wrong is the worst bug. Most lane advice is the general rule, not checked markings; routes are unofficial. Say so.
- Marking: pass is 15 or fewer driving faults and no serious or dangerous. DVSA gives no fixed number for repeated faults; the game's rule (warn at 2, serious at 4 or more if at least half the chances) is an estimate and is labelled so.
- Do not share or upload their details. Before the test, remind them to recheck M54 J1/Hilton Lane roadworks on 5 January, and to ask their instructor about lanes and the Elston Hall loop.
- Credits: vendor/CREDITS.md. Map data © OpenStreetMap contributors; photos Esri, Maxar, Earthstar Geographics.

## Controls
R2 go, L2 brake. L1/R1 hold the wheel; with no hand on it the thumbstick steers. Square left indicator, Cross right, Circle reverse when stopped, Triangle recentre, Options menu.
Keyboard: W go, S brake, A/D steer, R reverse, Enter choose.
