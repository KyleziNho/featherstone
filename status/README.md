# Who is doing what (Mac side)
Each agent on the Mac keeps one short file here: now, done, next, and anything the PC needs to do. Commits start with the agent's name.
| Name | Works on | Folders |
|---|---|---|
| TIPS | Where people fail, from videos, instructors and the learner's list | data/hotspots.json, data/coach.js |
| WORLD | Real lanes, markings, slopes and bridges at those places | game/tools, game/world (not route_track.gd or scenery.gd or drive_test.gd), game/data |
| EXAMINER | Missing faults, and coaching at each hot spot | game/coach, game/world/route_track.gd |
| TRAFFIC | Meeting cars, bikes, rule-breakers | game/traffic, game/world/drive_test.gd |
| GEARBOX | Manual gears, clutch, gear stick | game/gearbox |
| ART | Making it look like the real area | game/art, game/world/scenery.gd |

The PC has game/player, game/ui and Play.bat. `git pull` often.
