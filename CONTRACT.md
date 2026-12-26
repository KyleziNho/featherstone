# Featherstone trainer: shared contract
Learner: manual car, ADHD, car test 6 January 2027. Test centre: Cat and Kittens Lane WV10 7JD (52.640545,-2.11383). UK, drives on LEFT.
Weak spots: roundabouts; too fast into bends; parking; stalling; "keep going vs slow and let them through"; advice that seems contradictory.
Tone: plain British English, SHORT. One idea per card, max ~20 words per line. No walls of text, no emoji, no hype, no invented facts.
Static site, no build step, served on http://localhost:8123 (Mac and Windows). Plain scripts; data files assign globals so index.html can use <script src>.
Shared map: data/osm-roads.json (Overpass `out body geom`; ways + give_way/signal/mini_roundabout nodes; bbox 52.595,-2.170,52.700,-2.020). READ-ONLY. OSM credit required wherever shown.
All coordinates [lat, lon]. Mark certainty honestly: confidence "high"|"medium"|"low" and a source URL. Never present anything as an official DVSA route.
Each agent writes ONLY its own files. Do not edit index.html or others' files.

## data/routes.js (agent: routes)
window.FS_ROUTES = [{id,name,source,sourceUrl,confidence,km,minutes,path:[[lat,lon]...] (road-snapped, <=600 pts),
 steps:[{at:[lat,lon],say:"examiner-style instruction",road:"name",kind:"roundabout|left|right|ahead|bend|speed|hazard",rb:"roundabout id or null",tip:"<=20 words"}]}]
window.FS_ROUTES_META = {checked:"2026-12-26",notes:[short strings],roadworks:[{title,detail,sourceUrl}]}

## data/roundabouts.js (agent: roundabouts) + img/rb/<id>.jpg
window.FS_ROUNDABOUTS = [{id,name,roads,center:[lat,lon],km (from centre),priority 1-3,signals:bool,mini:bool,
 img:"img/rb/<id>.jpg",imgBox:{n,s,e,w} (exact lat/lon bounds, web mercator),imgCredit,
 arms:[{id,name,bearing (deg from centre, 0=N),oneWay:"in|out|both",lanesIn,painted (names seen in the lanes),entry:[lat,lon],exit:[lat,lon]}] in CLOCKWISE order,
 moves:[{from,to,exitNo,lane:"left|middle|right|single" or "" = not known (say so); ask or score it only when laneSource says seen,laneSource:"osm|markings seen in imagery|general rule",signalOn:"left|none|right",signalOff:"left",path:[[lat,lon]...] following the real carriageway clockwise,note}],
 gotcha:"<=25 words",confidence}]
ids: kebab-case, e.g. m54-j1-featherstone, m54-j2-fordhouses

## data/coach.js (agent: rules)
window.FS_COACH = {contradictions:[{heard1,heard2,truth,rule,sourceUrl}], giveway:[{id,scene (one line),options:[..],answer (index),why,rule,sourceUrl}],
 stall:[{step,do,feel}], stallFix:[..], bends:[{..}], parking:[{id,name,steps:[{do,look}],failsTestIf}], test:{facts:[{fact,sourceUrl}]}, showTell:[{q,a}] }

## sim/ (agent: sim) -> sim/index.html, own page, linked from the app
URL params: ?rb=<roundabout id>&from=<arm>&to=<arm>, ?mode=stall|bends|parking|free
Saves results to localStorage key "fs-sim" as JSON array [{t (ms),mode,id,score 0-100,faults:[..]}]
