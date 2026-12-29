import json,re
import os; OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','marking.json')
D='https://www.gov.uk/guidance/guidance-for-driving-examiners-carrying-out-driving-tests-dt1/'
T={}
def t(k,v,unit,src,why): T[k]={"v":v,"unit":unit,"from":src,"why":why}
E="estimate"; S="source"
t('pass_max',15,'driving faults',S,'gov.uk driving test: no more than 15')
t('repeat_warn',2,'misses',E,'DVSA gives no number')
t('repeat_serious',4,'misses',E,'DVSA gives no number')
t('repeat_share',0.5,'of opportunities',E,'DVSA gives no number')
t('settle',1.5,'s',E,'wait for the event to finish before judging (DT1 11.02 principle)')
t('merge',4.0,'s',E,'same cause within this time is one fault')
t('conflict_ignore',1.5,'m/s2',E,'gentler than this is normal traffic')
t('conflict_serious',3.5,'m/s2',E,'DT1: "brake heavily" is serious; the number is ours')
t('mirror_before',6.0,'s',E,'how early a mirror glance still counts')
t('mirror_after',0.7,'s',E,'grace so a near-simultaneous glance is not marked')
t('brake_start',1.2,'m/s2',E,'slowing that needs a mirror check')
t('signal_early_s',2.5,'s',E,'signal on at least this long before turning')
t('signal_early_m',25.0,'m',E,'or this far before; either is enough')
t('signal_ring_early',10.0,'m',E,'left signal this far before the previous exit misleads')
t('cancel_m',80.0,'m',E,'signal still on this far after the exit')
t('approach_driving',4.5,'m/s2',E,'braking needed to stop at the line')
t('approach_serious',6.5,'m/s2',E,'near the limit of the tyres')
t('glance',0.15,'s',E,'a look this long in the right place counts; no need to hold still')
t('roll_back',0.3,'m',E,'rolled back this far in a forward gear')
t('look_deg',22.0,'deg',E,'smallest head turn that counts as looking')
t('look_window',30.0,'m',E,'looks counted from this far before the line')
t('stop_mph',0.6,'mph',E,'slower than this is stopped')
t('stop_zone',6.0,'m',E,'stopped within this of the line counts at a stop sign')
t('hesitate',5.0,'s',E,'stationary while clearly safe to go')
t('lane_over',0.15,'m',E,'a wheel this far over the lane line of a roundabout')
t('lane_over_s',1.0,'s',E,'for this long')
t('ring_after',25.0,'m',E,'the lane is still judged this far past the exit, where the exit has two lanes that were read')
t('ring_stop',3.0,'s',E,'standing 12 to 40 m before a roundabout with nothing to wait for')
t('hesitate_serious',12.0,'s',E,'and with someone held up behind')
t('pos_turn',1.2,'m',E,'wrong side of the lane before turning; map is only good to 0.5 m')
t('wrong_side',0.6,'m',E,'body over the centre line')
t('lane_off',1.0,'m',E,'off the lane path; map is only good to 0.5 m')
t('kerb_near',0.25,'m',E,'driving too close to the kerb')
t('lat_driving',4.0,'m/s2',E,'cornering faster than comfortable control')
t('lat_serious',5.5,'m/s2',E,'close to losing grip')
t('speed_over',2.0,'mph',E,'DT1: tolerance "must be quite small"; the number is ours')
t('speed_hold',3.0,'s',E,'over the limit this long')
t('speed_serious',5.0,'mph',E,'over by this for speed_hold')
t('speed_way',10.0,'mph',E,'DT1: "well above speed limit" breaches the law; the number is ours')
t('view_factor',1.25,'x view',E,'HC rule 126: stop well within the distance you can see; margin is ours')
t('slow_share',0.7,'of sensible speed',E,'driving too slowly on a clear road')
t('slow_hold',12.0,'s',E,'for this long')
t('gap_time',2.0,'s',S,'HC rule 126 two-second gap, doubled when wet')
t('gap_driving',1.2,'s',E,'marked only when clearly under two seconds')
t('gap_serious',0.6,'s',E,'little margin for error')
t('gap_hold',3.0,'s',E,'for this long')
t('map_error',0.5,'m',E,'the map is not trusted more finely than this, so nothing about kerbs is marked within it')
t('bend_margin',2.0,'mph',E,'above the sensible speed for this spot before a bend is marked')
t('clear_driving',0.5,'m',E,'DVSA result guide says 1 m when possible; marked only when clearly less')
t('clear_serious',0.25,'m',E,'near miss')
t('amber_brake',3.0,'m/s2',E,'could have stopped comfortably')
t('react',0.8,'s',E,'reaction allowance')
t('green_wait',5.0,'s',E,'sitting at a green light with a clear road')
t('stop_kerb',0.6,'m',E,'too far from the kerb')
t('estop_react',1.0,'s',E,'slow reaction to the stop signal')
t('estop_react_serious',2.0,'s',E,'very slow reaction')
t('estop_decel',5.0,'m/s2',E,'HC typical stopping distances assume about 6.6')
t('estop_decel_serious',3.0,'m/s2',E,'far too gentle for an emergency')
t('shunts_driving',2,'corrections',E,'DT1: re-positioning is a driving fault; one small fix is let go')
t('shunts_serious',4,'corrections',E,'DT1: "excessive re-positioning"; the number is ours')
t('park_lengths',2.0,'car lengths',S,'DT1 1.27: complete within two car lengths')
t('obs_gap',8.0,'s',E,'longest time reversing without a look round')
t('harsh_brake',6.0,'m/s2',E,'harsh with nothing to brake for')
t('hazard_react',2.5,'s',E,'late reaction to a developing hazard')
t('box_hold',2.0,'s',E,'standing in a yellow box')
t('hands_off',2.5,'s',E,'no hand on the wheel above 10 mph')
t('wrong_hold',2.0,'s',E,'wrong signal held this long, so a fumble is let go')
t('slow_serious',30.0,'s',E,'and with someone held up behind')
t('clear_slow',0.4,'m',E,'at walking pace a smaller gap is normal')
t('right_lane_s',20.0,'s',E,'staying in the right lane with nothing to pass')
t('lane_hold',4.0,'s',E,'off the lane path this long')
t('move_look',8.0,'s',E,'how early a check before moving off still counts')
t('meet_late',4.5,'m/s2',E,'braking this hard to give way is a late reaction (DT1: late reaction is a driving fault)')
t('rider_room',1.5,'m',S,'HC rule 163: at least 1.5 m when passing cyclists at up to 30 mph, more if faster')
t('rider_slack',0.1,'m',E,'let go: nobody can judge 10 cm')
t('rider_near',1.0,'m',E,'so close it puts the cyclist at risk')
t('moto_room',1.0,'m',E,'HC rule 163: as much room as a car; the DVSA result guide says 1 m for cars')
t('moto_near',0.5,'m',E,'so close it puts the rider at risk')
t('stall_many',4,'stalls',E,'DVSA: "repeatedly stalling"; it gives no number')
t('stall_hold',12.0,'s',E,'someone held up behind this long after a stall')
t('no_gear',1.5,'s',E,'gas on in neutral when trying to go')
t('high_start',3,'gear',E,'DT1 12.02: too high a gear to pull away; third and up is ours')
t('hand_on',0.7,'s',E,'driving with the handbrake on')
t('hand_try',2.0,'s',E,'gas on against the handbrake, creeping or with the clutch right up')
t('hand_early',1.0,'m/s',E,'handbrake pulled while still moving')
t('hill',0.04,'slope',E,'steep enough to need a hill start')
t('roll_near',3.0,'m',E,'rolled back with a car this close behind is serious')
t('roll_far',1.5,'m',E,'rolled back this far is serious even with nobody near')
t('roll_forward',0.5,'m',E,'rolled forward this far from a stand in neutral')
t('jolt',2.5,'m/s2',E,'a push this hard as the clutch comes up')
t('coast_s',4.0,'s',E,'clutch down or neutral this long on the move')
t('coast_mph',6.0,'mph',E,'slower than this is not coasting')
t('coast_stop',15.0,'mph',E,'braking below this is stopping, so the clutch should go down')
t('lug_rpm',1100,'rpm',E,'engine struggling, unless the car sends its own number')
t('high_rpm',4200,'rpm',E,'time to change up, at a steady speed. Revving at a stand uses the number the car sends')
t('pull_rpm',2500,'rpm',E,'below this a lower gear would pull better')
t('still_pulling',0.7,'m/s2',E,'speeding up at least this much explains a low gear')
t('gear_hold',2.5,'s',E,'in the wrong gear this long; twice this for too low')
t('gear_long',5.0,'s',E,'DT1 12: the wrong gear for the road; three or more too high on light gas, this long')
t('first_mph',13.0,'mph',E,'DT1 12: the wrong gear for the road; second suits from about 10')
t('first_s',8.0,'s',E,'still in first above that speed, on a clear road')
t('look_down',20.0,'deg',E,'head down at the lever')
t('look_drift',0.6,'m',E,'the car moved this far across the lane meanwhile')
MAN={}
H=[]
def h(id,name,sec,detect,why,opp,sig,dr,se,da,kinds=None):
    H.append({"id":id,"name":name,"dt1":sec,"detect":detect,"why":why,"opportunity":opp,"signals":sig,"driving":dr,"serious":se,"dangerous":da,
      "kinds":{k:{"say":a,"show":b} for k,(a,b) in (kinds or {}).items()}})
AD="Any of this that causes actual danger."
hit="A collision, or the other driver has no way to avoid one."
h('eyesight','Eyesight','Eyesight','no','A headset cannot test real eyesight.','once','none','Not applicable.','Cannot read the plate at 20 m.','Not applicable.')
h('vehicle_checks','Show me, tell me','Vehicle safety check questions','yes','Answers and button presses are exact. Only controls the car has are asked.','the two questions together','answer(i), control_used(name), lat, speed','One or both wrong: one driving fault.','Serious loss of control during the show-me.','Loss of control that causes actual danger.',
 {'wrong':("One safety question was wrong.","Safety question wrong"),'control':("You drifted while finding the control.","Lost control during show-me")})
h('controlled_stop','Controlled (emergency) stop','Controlled stop','partly','Reaction, braking and direction are measured. Wheel lock is not: the car has no skid model.','one stop, on about 1 test in 7','say time, brake, accel, yaw','DVSA: a short skid, brought back under control. Here: slow reaction or gentle braking.','DVSA: harsh braking and an uncontrolled skid. Here: very late or far too weak.',AD,
 {'slow':("React faster when I say stop.","Slow reaction to stop"),'weak':("Brake harder in an emergency.","Emergency braking too gentle"),'swerve':("Keep the car straight.","Not straight in emergency stop")})
KEEP={'reverse_right':['stall','shunts','kerb','mount','far','contact'],'reverse_park':['stall','shunts','line','outside','kerb','mount','far','long','contact'],'forward_park':['stall','shunts','line','outside','kerb','mount','contact']}
for id,n,sec,dr,se in [('reverse_right','Pull up on the right','Reverse right',"Misjudges an approaching car when moving over, safely.","An approaching driver has to brake heavily."),
 ('reverse_park','Reverse park (bay or road)','Reverse park road / car park',"Has to re-position to fix a loss of accuracy.","Excessive re-positioning, or finishes outside the bay."),
 ('forward_park','Forward park','Forward park',"One or two wheels finish on the bay line.","One or two wheels fully in the next bay.")]:
    h(id+'_control',n+': control',sec,'partly' if id!='forward_park' else 'yes','Final position, corrections and kerb contact are measured. Kerb brushing without a bump is not.' if id!='forward_park' else 'Final position, corrections and contact are measured.','the manoeuvre','bay, kerb_gap, car_lengths, kerb, reverse, speed',dr if id!='reverse_right' else 'Here: touches the kerb or ends far from it.',se if id!='reverse_right' else 'Here: mounts the pavement.',"Examiner must act to prevent a collision, or there is one.",
     {k:v for k,v in {'stall':("You stalled. Clutch down, start again.","Stalled in the manoeuvre"),'shunts':("That took several corrections.","Too many corrections"),'line':("You finished on the bay line.","Wheel on the bay line"),'outside':("You finished outside the bay.","Finished outside the bay"),'kerb':("You touched the kerb.","Touched the kerb"),'mount':("You went onto the pavement.","Mounted the pavement"),'far':("You finished too far from the kerb.","Too far from kerb"),'long':("That took more than two car lengths.","Over two car lengths"),'contact':("You hit something while parking.","Collision while parking")}.items() if k in KEEP[id]})
    h(id+'_obs',n+': observation',sec,'partly','Head direction only, so glances with the eyes alone are not seen.','the manoeuvre','look_target, head_yaw, look_ok, conflicts',dr if id=='reverse_right' else 'Looks round, but late or with long gaps.','No observation at the start, or does not react to someone.' if id!='reverse_right' else se,AD,
     {'none':("You did not look round before moving.","No look round before moving"),'gaps':("Keep looking round while moving.","Not enough looking round"),'late':("Look round before you move.","Looked round too late"),'conflict':("Someone had to avoid you.","Someone had to avoid you")})
h('control_accelerator','Control: accelerator','Control','no','The game car limits its own pull and shows no over-revving.','each time you stand','manual','DT1 12.02: uncontrolled use, or excessive revs.','Uncontrolled use affecting others.',AD,
 {'revs':('Less gas. Find the bite first.','Too many revs')})
MAN['control_accelerator']='Revving hard while standing is seen. Rough use on the move is not.'
h('control_clutch','Control: clutch','Control','no','Automatic car: no clutch.','each stop and gear change','manual','DT1 12.02: clutch not down before stopping, so it stalls.','A stall that affects others, or many of them.',AD,
 {'stop':('Clutch down just before you stop.','Stalled while stopping'),'jerk':('Bring the clutch up more gently.','Rough clutch after changing')})
MAN['control_clutch']='Stalling as you stop and a rough clutch after a change are seen.'
h('control_gears','Control: gears','Control','no','Automatic car: no gears.','each gear change','manual','DT1: wrong gear slows the car, no risk. Also coasting.','DT1: wrong gear slows the car suddenly and traffic behind must react.',AD,
 {'coast':('Clutch up. Do not coast.','Coasting'),'high':('Change down. The engine is struggling.','Gear too high'),'low':('That gear was too low.','Changed down too early'),'stayed':('Change up. The engine is working hard.','Stayed in a low gear'),'looked':('Eyes up when you change gear.','Drifted looking at the lever')})
MAN['control_gears']='Coasting, a gear that does not suit the speed, and drifting while looking down are seen.'
h('control_footbrake','Control: footbrake','Control','yes','Braking force is exact. Not marked when a hazard explains it.','each firm use of the brake','accel, brake, hazards, conflicts, signals','Late or harsh braking.','Harsh braking that affects traffic behind.',AD,
 {'harsh':("Brake earlier and more gently.","Harsh braking")})
h('control_parking_brake','Control: parking brake','Control','no','The game car has no parking brake.','each stop','manual','DT1 12.02: rolls because it was not applied, or applied whilst in motion.','Rolls towards others.',AD,
 {'roll':('Use the handbrake to hold the car.','Rolled, handbrake not on'),'moving':('Stop first, then the handbrake.','Handbrake on while moving')})
MAN['control_parking_brake']='Rolling with nothing holding the car, and pulling it on while moving, are seen.'
h('control_steering','Control: steering','Control','partly','Bumping a kerb and letting go of the wheel are seen. A light tyre brush is not.','each two minutes of driving','kerb, wheels_up, hands','Bumps a kerb at low speed.','Mounts the pavement.',"Mounts the pavement beside people.",
 {'kerb':("You hit the kerb.","Hit the kerb"),'mount':("You mounted the pavement.","Mounted the pavement"),'hands':("Keep a hand on the wheel.","No hands on the wheel")})
h('precautions','Precautions before starting','Precautions','no','The game starts with the engine ready.','each engine start','manual','DT1: tries to start in gear after a stall.','DT1: starts in gear and enters the road.',AD,
 {'ingear':('Neutral or clutch down, then start.','Started in gear')})
MAN['precautions']='Starting in gear with the clutch up is seen.'
h('ancillary','Ancillary controls','Ancillary controls','no','Wipers, demisters and heater are not needed in the game.','-','none','Unsure of a control, no effect on safety.','Loses control finding one.',AD)
h('move_off_safely','Move off: safely','Move off','partly','Shoulder checks need a clear head turn, so they are seen well. Eyes-only glances are not.','each move off from the roadside','look_target, head_yaw, look_ok, conflicts','Blind spot check at the wrong time, no risk to others.','Moves into the path of traffic, or no observation at all.',hit,
 {'none':("You moved off without looking.","Moved off without looking"),'blind':("Check the blind spot before moving.","No blind spot check"),'late':("Check the blind spot before moving.","Blind spot check too late"),'conflict':("You moved off in front of someone.","Moved off into traffic")})
h('move_off_control','Move off: under control','Move off','no','The automatic has hill hold, so it cannot roll back, and it cannot stall.','each time you move off','manual, speed, reverse','DT1 12.02: a stall, rolling back a little, handbrake left on, no gear or too high a gear.','Rolls back towards others, a stall that affects others, or repeated stalls.',AD,
 {'rollback':("You rolled back. Find the bite first.","Rolled back"),'stall':("You stalled. Clutch down, start again.","Stalled moving off"),'handbrake':("The handbrake is still on.","Drove with the handbrake on"),'nogear':("You are in neutral. Choose first gear.","No gear when moving off"),'highgear':("Move off in first gear.","Too high a gear to start")})
MAN['move_off_control']='Stalls, rolling back, the handbrake and the gear are exact.'
for id,n,o,dr,se,k in [('mirrors_signal','Mirrors: before signalling','each signal you start','Checks after or as the signal goes on.','DVSA: a missing check can be serious. Here it stays a driving fault, because head direction is weak evidence.',("Check your mirrors before you signal.","No mirror before signalling")),
 ('mirrors_direction','Mirrors: changing direction','each turn, lane change, or roundabout exit','Late use of the door mirror.','DVSA: no door mirror before a significant change of direction. Here it stays a driving fault, because head direction is weak evidence.',("Check the mirror before you move across.","No mirror before moving across")),
 ('mirrors_speed','Mirrors: changing speed','each planned slowing','Checks late when slowing.','DVSA: a missing check can be serious. Here it stays a driving fault, because head direction is weak evidence.',("Check your mirror before you brake.","No mirror before braking"))]:
    h(id,n,'Use of mirrors','partly','Head direction only. Marked only when the head never moved towards a mirror.',o,'look_target, head_yaw, look_ok, indicator, accel, lat',dr,se,AD,{'none':k})
h('signals_necessary','Signals: necessary','Signals','yes','The indicator is exact, and the route says what is needed.','each turn or exit that needs a signal','indicator, event, near','Signal cancelled before the turn is finished, or missed.','Essential signal left out when others needed it.',AD,
 {'missing':("That needed a signal.","No signal"),'dropped':("Keep the signal on until you turn.","Signal cancelled too soon")})
h('signals_correctly','Signals: correct','Signals','yes','The indicator is exact.','each junction or roundabout','indicator, event','Wrong or misleading signal, or left on.','A wrong signal that others act on.',AD,
 {'wrong':("That was the wrong signal.","Wrong signal"),'left_on':("Cancel your signal after the turn.","Signal left on")})
h('signals_timed','Signals: timed','Signals','yes','The moment it goes on is exact.','each turn or exit that needs a signal','indicator, s, event','Too late to help, or early enough to mislead.','Badly timed signal that others act on.',AD,
 {'late':("Signal a little earlier.","Signalled too late"),'early':("Signal after the exit before yours.","Signalled too early")})
h('junction_speed','Junctions: approach speed','Junctions','yes','Speed and distance to the line are exact.','each junction where you may need to stop','speed, s, sLine','Too fast or too slow, others not affected.','Too fast to stop at the line.',AD,
 {'fast':("Slow down earlier for the junction.","Too fast towards the junction")})
h('junction_obs','Junctions: observation','Junctions','partly','Effect on other drivers is exact. Looking is judged by head direction only.','each time you join or cross a road','head_yaw, look_ok, conflicts','Misjudges an approaching car, which slows safely.','Pulls out so someone must brake hard. DVSA also counts not looking at all as serious; from head direction alone we mark it as driving.',hit,
 {'conflict':("Someone had to slow for you.","Pulled out on someone"),'nolook':("Look both ways before you go.","Did not look at junction"),'hook':("Let the rider pass before you turn.","Turned across a rider")})
h('junction_right','Junctions: turning right','Junctions','partly','Position is seen, but road widths are estimates, so only clear errors count.','each right turn','lat, event','Too far left before turning right.','Position that puts others at risk.',AD,
 {'position':("Move towards the centre to turn right.","Too far left turning right")})
h('junction_left','Junctions: turning left','Junctions','partly','Position is seen, but road widths are estimates, so only clear errors count.','each left turn','lat, event','Swings out, or is too far from the kerb.','Swings out in front of others.',AD,
 {'position':("Keep left before you turn left.","Too far right turning left")})
h('junction_cut','Junctions: cutting corners','Junctions','partly','Centre lines are estimates, so only clear errors count.','each right turn into a two-way road','wrong_side, oncoming, event','Cuts the corner, nobody there.','Cuts the corner towards an oncoming vehicle.',hit,
 {'cut':("You cut the corner.","Cut the corner")})
h('judge_overtaking','Judgement: overtaking','Judgement','partly','The gap to cyclists and motorbikes is exact. For cars only the effect on others is seen.','each overtake','conflicts, riders','Overtakes with a small margin.','Cuts in, or overtakes where it is unsafe.',hit,{'conflict':("That overtake made someone slow.","Unsafe overtake"),'rider':("Leave more room, or wait behind.","Too close passing a rider"),'cutoff':("Stay behind the cyclist when turning left.","Passed cyclist, then turned left")})
h('judge_meeting','Judgement: meeting traffic','Judgement','partly','Seen at parked cars and when you are over the centre line. Marked only when oncoming traffic really had to react.','each time the road is too narrow for two','meet, conflicts','Late reaction when meeting an approaching vehicle.','Drives on when you should clearly give way.',hit,{'conflict':("You should have given way there.","Did not give way when meeting"),'late':("Slow sooner when someone is coming.","Late to give way")})
h('judge_crossing','Judgement: crossing traffic','Judgement','yes','The oncoming driver either had to slow or did not.','each right turn across traffic','conflicts','Oncoming vehicle slows slightly.','Oncoming vehicle has to brake or swerve.',hit,{'conflict':("You turned across someone.","Turned across traffic")})
h('position_normal','Positioning: normal driving','Positioning','partly','Map widths are good to about 0.5 m, so only clear errors count.','each two minutes of driving','lat, kerb_gap, wrong_side, oncoming','Too close to the kerb or the centre.','Keeps too close, putting others at risk.',AD,
 {'off':("Keep to the middle of your lane.","Out of position"),'kerb':("You are too close to the kerb.","Too close to kerb"),'wrong':("Keep to your side of the road.","Over the centre line"),'cutting':("Follow the curve of the roundabout.","Straight-lined the roundabout")})
h('position_lane','Positioning: lane discipline','Positioning','partly','A lane is marked wrong only where its own arrow was read and does not allow the way you go. Anywhere else it is not judged.','each marked roundabout or two-lane road','lane, laneSource, lanes, conflicts','Straddles lanes or stays in the wrong one.','Changes lane into someone.',hit,
 {'choice':("You were in the wrong lane.","Wrong lane"),'right':("Move back to the left lane.","Stayed in right lane"),'conflict':("You moved over on someone.","Moved over on someone"),
  'ring':("Stay in one lane all the way round.","Changed lane on the roundabout"),'drift':("Stay between the lines on the roundabout.","Drifted over the lane line"),
  'straddle':("Pick one lane and stay in it.","Drove between two lanes"),'exit':("Stay in your lane as you leave.","Left your lane when leaving")})
h('pedestrian_crossings','Pedestrian crossings','Pedestrian crossings','yes','The game knows who is waiting, who is crossing, and when you passed.','each crossing with someone on or waiting','peds, signals, s, speed','Late to react to someone at a crossing.','Does not give way to someone who has started to cross.',"Someone is hit or has to jump clear.",
 {'crossing':("Someone was on the crossing.","Did not stop for pedestrian"),'waiting':("Someone was waiting to cross.","Passed a waiting pedestrian"),'stopped_on':("Do not stop on a crossing.","Stopped on the crossing")})
h('normal_stop','Position: normal stops','Position/normal stops','yes','The game knows where you stopped and what is there.','each time you are asked to pull up','kerb_gap, stop_bad','Part-blocks a driveway, or is far from the kerb.','Blocks someone, or stops somewhere illegal.',AD,
 {'far':("Stop closer to the kerb.","Stopped too far from kerb"),'place':("Choose a safer place to stop.","Poor place to stop"),'illegal':("You must not stop there.","Stopped on crossing zigzags")})
h('awareness','Awareness and planning','Awareness / planning','partly','Seen when a game hazard needs a response: cars pulling out, buses, people at side roads.','each hazard that needs you to slow','hazards, peds, accel, brake','Late reaction to what others do.','Sudden last-minute reaction that puts them at risk.',AD,
 {'late':("Look further ahead and ease off sooner.","Late reaction to hazard"),'sudden':("You reacted at the last moment.","Last-moment reaction"),'ped':("Give way to people crossing side roads.","Did not give way to pedestrian")})
h('clearance','Clearance to obstructions','Clearance – obstructions','yes','The side gap to game cars is exact.','each parked vehicle passed','parked','Too close when there was room.','Narrowly misses it.',"Hits it, or dangerously close.",
 {'close':("Leave more room for parked cars.","Too close to parked car"),'hit':("You hit a parked vehicle.","Hit a parked vehicle")})
h('following','Following distance','Following distance','yes','Gap and speed are exact.','each vehicle followed','lead, wet','Does not keep the full gap.','So close there is little margin for error.',"Dangerously close.",
 {'close':("Drop back. Leave two seconds.","Too close to car ahead"),'rider':("Drop back. Give the rider space.","Too close behind a rider")})
h('speed','Use of speed','Use of speed','yes','Speed is exact. Not marked where the limit is unknown.','each two minutes, and each bend','speed, limit, lateral_accel, view, wet','Too fast for the conditions for a short time.','Too fast for the conditions, or over the limit.',"Driving far too fast.",
 {'limit':("Watch your speed.","Over the speed limit"),'bend':("Slow down before the bend.","Too fast in the bend"),'view':("Slow down until you can see further.","Too fast for the view")})
h('progress_speed','Progress: appropriate speed','Progress','yes','Compared with a sensible speed for that road. Not marked near junctions, bends or traffic.','each two minutes of clear road','speed, sensible, lead, event','Too slow for a clear road.','Holds others up for a long time.',AD,
 {'slow':("The road is clear. Build up speed.","Too slow for the road")})
h('progress_hesitation','Progress: undue hesitation','Progress','yes','Uses the same clear-gap test as the traffic.','each time you wait at a line','gap, blocked, signals, speed, behind','Does not go when it is safe.','Stops and waits when it is safe to go.',"Unlikely, unless others take risks to get past.",
 {'wait':("It was clear. You could go.","Waited when it was clear"),'green':("The light is green. You can go.","Waited at a green light"),'early':("Do not stop before the line.","Stopped before the line")})
h('signs','Response: traffic signs','Response to signs and signals','partly','Stop, no entry and keep left are seen. Speed signs count under speed.','each stop sign or banned way','breach, speed, sLine','Late response with no effect.','Does not obey: a breach of the law.',AD,
 {'stop':("Stop fully at a stop sign.","Did not stop at sign"),'breach':("You passed a sign that says no.","Ignored a road sign")})
h('markings','Response: road markings','Response to signs and signals','partly','Box junctions and solid lines are seen where they are mapped.','each box junction or solid line','box, breach','Stops briefly in a box junction.','Breaks a marking that is law, and it matters.',AD,
 {'box':("Keep the yellow box clear.","Stopped in the yellow box"),'solid':("Do not cross the solid line.","Crossed a solid line")})
h('lights','Response: traffic lights','Response to signs and signals','yes','Light colour and line crossing are exact.','each set of lights','signals, s, sLine','Late reaction to amber, no effect on safety.','Goes through a red light.',hit,
 {'red':("You went through a red light.","Went through a red light"),'amber':("You could have stopped for amber.","Went through amber"),'over':("Stop behind the line.","Stopped over the line"),'bikebox':("Stop at the first white line.","Stopped in the bike box")})
h('controllers','Response: traffic controllers','Response to signs and signals','no','No police or school crossing patrols in the game.','-','none','Late response.','Does not obey.',AD)
h('road_users','Response: other road users','Response to signs and signals','partly','Seen only where the game traffic gives a signal, such as a bus pulling out.','each signal from another road user','hazards','Late response to a signal.','Ignores a signal and causes risk.',AD,
 {'late':("Watch for signals from others.","Missed another driver's signal")})
h('eta','Examiner took action','Definitions (ETA)','partly','The examiner cannot brake in the game. A collision stands in for it.','-','bumped, conflicts','Not applicable.','Not applicable.',"Examiner has to act, or there is a collision.",
 {'collision':("That was a collision.","Collision")})
h('eco','Fuel-efficient driving','Fuel efficient driving','no','Not part of pass or fail.','-','none','Not part of the result.','Not part of the result.','Not part of the result.')
for x in H:
    if x["id"] in MAN: x["manual"]=MAN[x["id"]]
doc={"checked":"2026-12-26","source":D+"11-guide-to-assessment-and-marking","source_recording":D+"12-finding-and-recording-faults-on-the-digital-test-report",
"note":"Practice marking from DVSA public guidance. Not an official result.","repeat_note":"Game estimate: DVSA gives no fixed number for repeats.","thresholds":T,"headings":H}
bad=[]
ids=set()
for x in H:
    assert x['id'] not in ids; ids.add(x['id'])
    for k,v in x['kinds'].items():
        for w in v.values():
            if len(w.split())>=8: bad.append((x['id'],k,w))
    if (x['detect']=='no')!=(not x['kinds']) and x['id'] not in MAN: bad.append(x['id'])
print('manual, no help:',{d:sum((x['detect'] if x['id'] not in MAN else 'partly')==d for x in H) for d in('yes','partly','no')})
print(len(H),{d:sum(x['detect']==d for x in H) for d in('yes','partly','no')},bad)
print({s:sum(v['from']==s for v in T.values()) for s in(S,E)})
json.dump(doc,open(OUT,'w'),indent=1,ensure_ascii=False)
