# What the examiner needs, once per physics tick
Rule: leave a key OUT if you do not know it. Missing = "couldn't tell", never a fault. Units: m, s, mph. dir/yaw = radians clockwise from north. + = right.

## WORLD: `world.coach_frame(car) -> Dictionary`
| key | meaning |
|---|---|
| s | distance along data.route of the car's NOSE. Leave out while off route (wrong turn) |
| lat | car centre minus lane path, + = right |
| limit, sensible | mph. limit 0 = unknown. sensible = route.v here |
| lane, lanes | "left"/"middle"/"right" actually occupied, and count |
| lane_no | the lane from the left, 1 = left, while the lanes on the approach are known |
| beside_l, beside_r | true: somebody level with us and going our way in the next lane (not one waiting to come in) |
| also_lat | {lane: metres right of that lane's own line}, for other lanes that are painted for our exit |
| wrong_side | metres the car body is over the centre line of a two-way road (0 if none) |
| kerb_gap | metres from nearside tyres to kerb. On the right-hand kerb use kerb_gap_r |
| wheels_up | how many wheels are on the pavement |
| view | metres of road the driver can see to be clear (bend, crest, headlights at night) |
| wet | bool |
| lead | {id, gap (bumper to bumper), v mph} vehicle ahead in our lane |
| behind | {id, gap, v, held (bool: slowed by us)} |
| near | how many road users within 60 m who could use our signal |
| oncoming | metres to nearest oncoming vehicle |
| parked | [{id, clear (side gap, body to body), room (bool: 1 m was possible)}] while alongside |
| gap | {clear: bool} at the junction ahead, from traffic.gap(). The ONLY gap test |
| blocked | true if something legal stops us going (queue, pedestrian, red) |
| conflicts | [{id, kind, by:"player"/"other", decel m/s2, swerve bool, hit bool}] another road user reacting to us. kind: emerge, crossing (right turn across), meeting, overtake, lane, moveoff, manoeuvre, cyclist (rider had to react to being passed) |
| hazards | [{id, kind, on (bool)}] something needing us to slow now (car pulls out, bus signals out, ped steps out) |
| signals | {stop_id: "red"/"redamber"/"green"/"amber"} for stops within 120 m |
| peds | {event_id: "none"/"waiting"/"crossing"} for crossings and side roads. Go back to "none" once they are clear of our half |
| box | true while the car is inside a yellow box |
| breach | {id, type:"no_entry"/"keep_left"/"solid_line"/"no_turn"/"wrong_way_round"} on the tick it happens |
| stop_bad | "" or "driveway"/"junction"/"bus_stop"/"zigzag"/"opposite" for the place we stand |
| bay | {wheels_on_line, wheels_outside, angle} in a marked bay |
| car_lengths | parallel park: car lengths behind the parked car's rear |

## TRAFFIC: read from traffic.gd by route_track.gd
| name | meaning |
|---|---|
| `meeting`, `meetings` | the learner at a narrow place, live and finished: {id, pin (-1 = just on the wrong side), priority "other"/"player", dist, entered, clear, clear_in, seen, could_wait, held, held_id, by, why "went"/"stopped"/"wrong_side", oncoming}. Sent as `meet` and `met`. `by: "player"` must mean: they could see it, could stop, and should have waited. coach_frame empties `meetings` |
| Car.kind | "cycle", "motorbike", anything else = car. Makes `riders` |
| Car.breaking | the rule this driver breaks right now, "" if none: pulls_out, runs_red, over_line, cuts_in, speeding, tailgates, no_signal, wrong_signal, passes_close, stops_suddenly. Keep it on until the danger has passed. Sent as `breaking` {id: rule} |
| conflicts[].rule | set it when the rule-breaker caused this one, also after `breaking` has ended |
| conflicts[].swerve | true when a rider or car had to steer round the learner |

Conflicts, bumps and stand-offs with a rule-breaker are never marked. The learner's own reaction is: late or none = `awareness`, eased off in time = praise `hazard`. A crash counts only if they had 2.5 s and did nothing.

`riders` (made by route_track.gd): [{id, kind, ahead (centre to centre, + = in front), gap (along), side (+ right), clear (body to body), v mph, way "same"/"oncoming"/"across", moved (metres the rider came towards us by itself)}]

## GEARBOX: the manual car, read by adapter.gd from `car.gearbox`
`car.gearbox` = null in the automatic: nothing below is marked. `coach_frame()` each tick: help "gears"/"helped"/"real", learner {clutch, gears, handbrake, start} (what the learner really does), gear -1..6, gears, rpm, lug_rpm, high_rpm, clutch 0..1 (1 = down), handbrake, running, hill_hold.
Signals used: stalled({moving_off}), restarted({in_gear, clutch_down}). The rest I work out from the frame. Slope comes from route_track.gd.

| what | written under (DT1 12.02) | level |
|---|---|---|
| stall moving off | move off, control | driving. 4 in a drive (our number), or others had to react or were held up 12 s: serious |
| stall because the clutch was up when stopping | clutch | driving |
| stall in a manoeuvre | that manoeuvre, control | driving |
| stall in the emergency stop | not marked (our choice) | |
| started in gear, clutch up | precautions | driving. Jumps into the road or at someone: serious |
| rolled back 0.3 m | move off, control. Parking brake if just standing | driving. Someone within 3 m behind, or 1.5 m rolled: serious |
| handbrake still on, gas in neutral, third or higher to pull away | move off, control | driving |
| handbrake pulled while moving | parking brake | driving, serious if it affects someone |
| coasting 4 s, engine struggling, stuck in a low gear, drifting while looking at the lever | gears | driving |
| gear that slows the car suddenly | gears | driving, serious if someone behind must slow (DT1) |
| rough clutch after a change | clutch | driving |
| revving hard at a stand | accelerator | driving |

Gas on against the handbrake for 2 s (creeping, or the clutch right up) counts as moving off with it on, even if the car hardly moves. Holding the bite does not.
Fifth at 16 mph (three or more gears too high) for 5 s, or first above 13 mph for 8 s on a clear road, is a driving fault. DVSA lists "the wrong gear for the road and traffic conditions"; the numbers are ours.
One crash is one fault: touching again within 15 m, the stall and the gear it stopped in are not marked as well.
**Nobody driving:** call `coach.nobody()` each tick while the headset is off or both controllers are out of sight (lost_controller.gd does). Nothing is judged then, nor what began 1.5 s before.
A stall caused by starting in gear is one mistake, not two. So is a stall from driving against the handbrake.
Losing speed with the gas well down in 3rd or higher is "gear too high". A low gear at a steady speed is marked above 4200 rpm (about 21 mph in 1st, 36 in 2nd). Skipped at the "gears" help level: anything the clutch does.
While `gearbox.checking()` is true (controls check) nothing about gears, clutch or handbrake is marked.
Never a fault: skipping gears, a grind by itself, pulling away in second, clutch down while braking to a stop.

**The report must show the car.** `result()` has drove ("Manual car, no help" / "Manual car, with help" / "Automatic car"), full_manual (bool), not_judged (list), car_note, help. `why` already ends with "Not a full manual test." when it was not. If help was on for any part, it stays not full.

**Riders, checked against the Highway Code on gov.uk, 26 December 2026**
| what | rule | marked as |
|---|---|---|
| under 1.5 m passing a cyclist (10 cm let go) | 163 | judge_overtaking `rider`: driving, under 1 m serious (our number) |
| under 1 m passing a motorbike | 163 says as much room as a car; 1 m is ours | same, under 0.5 m serious |
| passed a cyclist, then turned left in front of them | 167, H3 | `cutoff` driving; if they brake or swerve `hook` serious; hit = dangerous |
| under 1.2 s behind a rider for 3 s | 126 | following `rider` |
| moved out to pass with no mirror check | 163 | mirrors_direction |
| solid line crossed to pass a cyclist | 129 | allowed at 10 mph or less |
| stopped in a bike box at red | 178 | lights `bikebox`. Needs `sBox` (first line) on the route event. Changed to red after you passed it = not marked |

Events in data.route.events, by s: {id, kind, s, sLine, sExit, ...}
- turn/giveway/stop/signals: turn "left"/"right"/"ahead", control "none"/"giveway"/"stop"/"signals", emerge (bool: joining a bigger road), stop_id, name
- roundabout with `ring` {sure, width, lane, n, allow: per lane true/false/null (not read), exit_two}: lane faults on the ring (detectors.gd, _ring). From data/lanes.json through world/ring_rounds.gd. sure false = nothing is marked, only a note.
- roundabout: + approach.arrows (one entry per lane, left to right: ["left","ahead","right"] as read, null = cannot be read; without it coach/arrows.json is used), exitNo, turn, lane, laneSource (advice only, never makes a fault), signalOn, signalOff, sPrev, mini, lanes
- crossing: type "zebra"/"signal"
- normal_stop: s = start of a safe stretch, sEnd
- manoeuvre: type "forward_bay"/"reverse_bay"/"parallel"/"reverse_right"
- emergency: s = start of a straight quiet stretch, sEnd

Also sent: sideways (m moved across in 3 s), lane_sure (event id while on an approach whose lanes are drawn, else ""), passing (bool), gap.safe.
hazards may carry `event`: the crossing it belongs to, so it is marked once with that crossing.
Optional map data, read if present: route event `approach` {from, n, width, mine, source}; data.boxes, data.solid, data.bays; people.list entries whose e is a `turn` event. Without them: "couldn't tell".

## Praise: coach signal `good(kind: String, id: String)`
Use this for the chime, buzz, tick and streak. **Do not work out good looks yourself**: this comes from the same test as the marking, so a praised look is never marked as missed.
| kind | when it is sent | draw |
|---|---|---|
| mirror | a needed mirror check was in time (before signalling, slowing, turning or changing lane) | chime + tick by the mirror |
| blind_spot | looked over the shoulder, then moved off. Sent as the car starts to move | chime |
| junction | looked both ways (right only at roundabouts) before the line. Sent as soon as the look is complete | chime |
| look_round | looked round before reversing | chime |
| gave_way | let someone cross at a zebra, or waited behind a parked car for oncoming traffic | warm sound |
| rider | passed a cyclist or motorbike with enough room, or stayed behind until they had gone | warm sound |
| hill_start | moved off uphill with no rolling back and no stall (manual) | warm sound |
| gear_change | smooth change into a gear that suits the speed (manual). At most one per 25 s | chime |
| hazard | eased off in time for someone who pulled out, stepped out or broke a rule | chime |
| clean_junction, clean_roundabout | nothing marked from approach to exit. Sent about 2.5 s after | warm sound, streak + 1 |
- A look counts after 0.15 s in the zone (`look_target`, or more than 22 degrees for left and right), moving or still. Change it with `glance` in tests/make_marking.py.
- Extra or badly timed looks send nothing. Each look is praised once per junction.
- Nothing is sent in exam conditions. The coach reads main.gd `settings.exam`, or `level.exam`. Totals are always in `result().goods` {kind: count} for the report.
- A streak should pause on the `fault` signal, not reset.
- **Ending a test:** only when `coach.ledger.ends_test()` is not empty, or on a `fault` with `sure` true, not `estimate`, and severity serious or dangerous. `sure` false means it may not have been the learner's fault; `doubt` says why. It stays on the report.
- `result().verdict` is "pass", "fail" or "unsure" (nothing but doubtful faults against a pass; `doubt` says why). `passed` is false for "unsure": show "Not sure", never "Fail".
- A fault at a known tricky place also has `fix` (up to 3 short steps) and `spot` (its name).

## PLAYER: read from the car
(A bump in the frame is {kind, id, speed, still}: `still` true when the other car was standing, so the learner drove into it.)
speed_mph, speed, accel, lateral_accel, steer, throttle, brake, reverse, indicator, look_target; signals kerb(strength), bumped(other, speed).
Please add on the car:
- head_yaw, head_pitch (degrees, + = right/up, car-relative)
- look_ok (bool: headset check done, or flat keys in use). false = observation is never marked
- mirrors_bad ({"left"/"rear"/"right": why in a few words}, only the badly set ones). Never a fault; the results say so in `notes`
- adjusting (true while the seat, wheel or a mirror is being set in a drive, only when stopped). Standing still then costs nothing
- hands (0..2 on the wheel, or -1 when the thumbstick or flat controls steer)
Please call on the coach: `answer(i)` for the tell-me card, `control_used(name)` for show-me, `repeat_last()`, `save_state()` / `load_state(d)`.
Coach signals: say(text), finished(result), ask(card {q, options}), fault(f {severity, show, heading, t, s}), counters(c {driving, serious, dangerous, last}), mode(m "examiner"/"satnav"/"signs").
`start(level, car, world)`: level.resume = saved state, level.from_s = "Retry this bit" start.
Also on the coach: `manoeuvre_done()` for a "finished" button during the manoeuvre (it also ends by itself when parked and still).
Direction words: an event may carry `say` to replace the examiner's line, and `sign_to` for "follow signs for ...".
