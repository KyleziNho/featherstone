extends RefCounted
## Toyota Celica T230 1.8 VVT-i (UK, 140 bhp, 6 speed). S = sourced, E = our estimate.
## S: AA road test, Nov 2000: 6 speed, 140 bhp at 6400, 15.7 / 18.7 / 22.3 mph per 1000 rpm in 4th / 5th / 6th.
##    An owner's list gives 3.17 1.9 1.31 1.03 0.86 0.73, final 4.31. The AA speeds agree with it.
##    Other lists have 1.392 and 0.815 for 3rd and 5th; those do not fit the AA speeds.
## S: Top Gear: 0-62 mph 8.7 s, 127 mph. Torque 170 Nm at 4200, power 105 kW at 6400 (1ZZ-FE data).
const RATIO := {-1: -3.250, 0: 0.0, 1: 3.166, 2: 1.904, 3: 1.310, 4: 1.031, 5: 0.864, 6: 0.725}
const FINAL := 4.312
const WHEEL_R := 0.298               ## S: worked back from the AA speeds
const TOP_GEAR := 6                 ## gears we have numbers for. How many are in use: gear_lever.gd top_gear
const MASS := 1240.0                 ## E: about 1160 kg plus driver
const SPIN_MASS := 35.0              ## E: wheels and gears turning
const ENGINE_I := 0.15               ## E: kg m2 with flywheel
const EFF := 0.90                    ## E: gearbox losses
const AIR := 0.5 * 1.2 * 0.32 * 2.0 / MASS   ## E: drag area
const ROLL := 0.12                   ## E: m/s2
const TRACTION := 4.9                ## E: front tyres, dry road, m/s2
const IDLE := 750.0                  ## E
const REDLINE := 6800.0              ## E
const STALL := 430.0                 ## E
const CLUTCH_NM := 260.0             ## E: most the clutch can carry
const HANDBRAKE := 3.2               ## E: m/s2
## rpm, full throttle Nm. Peak and 6400 point S, the rest E.
const TORQUE := [[0, 40], [500, 80], [1000, 118], [1500, 135], [2000, 145], [3000, 159], [4200, 170], [5000, 167], [6000, 160], [6400, 157], [6800, 146], [7400, 110], [9000, 40]]


static func torque(rpm: float) -> float:
	for i in range(1, TORQUE.size()):
		if rpm < TORQUE[i][0]:
			return remap(rpm, TORQUE[i - 1][0], TORQUE[i][0], TORQUE[i - 1][1], TORQUE[i][1])
	return 40.0


static func drag(rpm: float) -> float:          ## engine braking, E
	return 14.0 + 0.0042 * rpm


## Engine rpm at this road speed (m/s) with the clutch up.
static func rpm_at(gear: int, v: float) -> float:
	return absf(v * RATIO[gear] * FINAL / WHEEL_R) * 60.0 / TAU
