# What the examiner needs, once per physics tick
Rule: leave a key OUT if you do not know it. Missing = "couldn't tell", never a fault. Units: m, s, mph. dir/yaw = radians clockwise from north. + = right.

## WORLD: `world.coach_frame(car) -> Dictionary`
| key | meaning |
|---|---|
| s | distance along data.route of the car's NOSE. Leave out while off route (wrong turn) |
| lat | car centre minus lane path, + = right |
| limit, sensible | mph. limit 0 = unknown. sensible = route.v here |
| lane, lanes | "left"/"middle"/"right" actually occupied, and count |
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
| conflicts | [{id, kind, by:"player"/"other", decel m/s2, swerve bool, hit bool}] another road user reacting to us. kind: emerge, crossing (right turn across), meeting, overtake, lane, moveoff, manoeuvre, cyclist |
| hazards | [{id, kind, on (bool)}] something needing us to slow now (car pulls out, bus signals out, ped steps out) |
| signals | {stop_id: "red"/"redamber"/"green"/"amber"} for stops within 120 m |
| peds | {event_id: "none"/"waiting"/"crossing"} for crossings and side roads. Go back to "none" once they are clear of our half |
| box | true while the car is inside a yellow box |
| breach | {id, type:"no_entry"/"keep_left"/"solid_line"/"no_turn"} on the tick it happens |
| stop_bad | "" or "driveway"/"junction"/"bus_stop"/"zigzag"/"opposite" for the place we stand |
| bay | {wheels_on_line, wheels_outside, angle} in a marked bay |
| car_lengths | parallel park: car lengths behind the parked car's rear |

Events in data.route.events, by s: {id, kind, s, sLine, sExit, ...}
- turn/giveway/stop/signals: turn "left"/"right"/"ahead", control "none"/"giveway"/"stop"/"signals", emerge (bool: joining a bigger road), stop_id, name
- roundabout: + exitNo, turn, lane, laneSource, signalOn, signalOff, sPrev, mini, lanes
- crossing: type "zebra"/"signal"
- normal_stop: s = start of a safe stretch, sEnd
- manoeuvre: type "forward_bay"/"reverse_bay"/"parallel"/"reverse_right"
- emergency: s = start of a straight quiet stretch, sEnd

## PLAYER: read from the car
speed_mph, speed, accel, lateral_accel, steer, throttle, brake, reverse, indicator, look_target; signals kerb(strength), bumped(other, speed).
Please add on the car:
- head_yaw, head_pitch (degrees, + = right/up, car-relative)
- look_ok (bool: headset check done, or flat keys in use). false = observation is never marked
- hands (0..2 on the wheel, or -1 when the thumbstick or flat controls steer)
Please call on the coach: `answer(i)` for the tell-me card, `control_used(name)` for show-me, `repeat_last()`, `save_state()` / `load_state(d)`.
Coach signals: say(text), finished(result), ask(card {q, options}), fault(f {severity, show, heading, t, s}), counters(c {driving, serious, dangerous, last}), mode(m "examiner"/"satnav"/"signs").
`start(level, car, world)`: level.resume = saved state, level.from_s = "Retry this bit" start.
Also on the coach: `manoeuvre_done()` for a "finished" button during the manoeuvre (it also ends by itself when parked and still).
Direction words: an event may carry `say` to replace the examiner's line, and `sign_to` for "follow signs for ...".
