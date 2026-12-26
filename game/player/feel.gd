class_name Feel
extends RefCounted
## Every number that decides how the car feels, in one place.
## Units: metres, seconds, radians unless the name says otherwise.

const MPH := 2.23694

# --- Size (small hatchback) ---
const WHEELBASE := 2.55
const TRACK := 1.50
const HALF_WIDTH := 0.89
const HALF_LENGTH := 2.02
const WHEEL_RADIUS := 0.31

# --- Steering ---
const MAX_ROAD_WHEEL := 0.60         ## full lock; about a 10.5 m kerb-to-kerb circle
const WHEEL_LOCK_DEG := 400.0        ## steering wheel turn from centre to full lock
const STEER_RATE := 1.9              ## fastest change of steer (full locks per second)
const UNDERSTEER := 0.0016           ## turn eases off as speed rises: 1/(1+k v^2)
const YAW_LAG := 0.07                ## body follows the front wheels this late
const LATERAL_GRIP := 7.6            ## m/s^2, where tyres start to wash wide

# --- Keyboard and pad ---
const KEY_LATERAL := 3.4             ## m/s^2 a held key may ask for, so it never twitches at speed
const PAD_LATERAL := 4.6
const STICK_LATERAL := 4.2           ## VR thumbstick
const KEY_TURN_TIME := 0.42          ## seconds from straight to that limit
const KEY_RETURN_TIME := 0.26
const PAD_EXPO := 1.6
const STICK_DEADZONE := 0.14
const KEY_GO_TIME := 0.55            ## seconds to full pedal
const KEY_GO_MAX := 0.75
const KEY_BRAKE_TIME := 0.75
const KEY_BRAKE_MAX := 0.62          ## S alone; Space is the full emergency brake

# --- VR wheel ---
const GRAB_ON := 0.55                ## grip value that takes hold
const GRAB_OFF := 0.35               ## and lets go
const GRAB_REACH := 0.13             ## hand this close to the rim can take hold
const GRAB_BREAK := 0.38             ## hand this far away has let go
const WHEEL_RETURN_BASE := 40.0      ## deg/s of self centring at a crawl
const WHEEL_RETURN_SPEED := 42.0     ## extra deg/s for each m/s
const WHEEL_RETURN_MAX := 420.0

# --- Go ---
const DRIVE_ACCEL := 3.1             ## m/s^2 best pull
const POWER_PER_KG := 52.0           ## W/kg, fades the pull as speed rises
const GO_CURVE := 1.2                ## >1 = gentle first half of the trigger
const HOLD_BASE := 7.0               ## m/s a feather-light pedal settles at...
const HOLD_SPAN := 42.0              ## ...plus this much at full, so a steady trigger holds a steady speed
const GO_LAG := 0.20
const REVERSE_SCALE := 0.55
const REVERSE_MAX_MPH := 12.0
const TOP_MPH := 80.0

# --- Creep, as in a real automatic ---
const CREEP_MPH := 4.2
const CREEP_ACCEL := 0.75

# --- Slow down ---
const COAST := 0.32                  ## m/s^2 engine drag with no pedal
const COAST_PER_MS := 0.022
const AIR := 0.00042                 ## times v^2
const BRAKE_MAX := 8.4               ## m/s^2
const BRAKE_CURVE := 1.45
const BRAKE_LAG := 0.07
const BRAKE_HOLD := 0.06             ## pedal that beats creep and holds the car

# --- Body movement (looks only, never moves the wheels) ---
const BODY_PITCH := 0.0042           ## rad per m/s^2
const BODY_ROLL := 0.0060
const BODY_FREQ := 9.0               ## rad/s
const BODY_DAMP := 0.75
const BODY_VR := 0.4                 ## share of it felt in a headset, for comfort
const HEAVE_FREQ := 15.0
const HEAVE_DAMP := 0.85
const TILT_LAG := 0.10

const KERB_STEP := 0.035             ## m, sudden wheel height change that counts as a kerb
const KERB_MEMORY := 0.15            ## seconds over which the change is judged
const GEAR_CHANGE_MPH := 2.0
const LEVER_WAIT := 2.5              ## seconds of go in P before the lever slides over by itself

## Largest steer (0..1) that asks for no more than `lateral` m/s^2 at this speed.
static func steer_limit(v: float, lateral: float) -> float:
	var vv := maxf(v * v, 0.01)
	return clampf(atan(WHEELBASE * lateral * (1.0 + UNDERSTEER * vv) / vv) / MAX_ROAD_WHEEL, 0.02, 1.0)
