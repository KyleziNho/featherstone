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
const WHEEL_LOCK_DEG := 200.0        ## steering wheel turn from centre to full lock. A real car needs about 500
const WHEEL_CENTRE := 0.39           ## at speed the first degrees of wheel do this share: about 15:1, as in a real car
const WHEEL_CALM_FROM := 4.0         ## m/s where the wheel starts to get calmer (9 mph)...
const WHEEL_CALM_TO := 18.0          ## ...and is as calm as it gets (40 mph)
const STEER_RATE := 1.9              ## fastest change of steer (full locks per second)
const STEER_RATE_WHEEL := 3.5        ## the same with hands on the wheel, so the car never trails behind them
const UNDERSTEER := 0.0016           ## turn eases off as speed rises: 1/(1+k v^2)
const YAW_LAG := 0.07                ## body follows the front wheels this late
const LATERAL_GRIP := 7.6            ## m/s^2, where tyres start to wash wide

# --- Keyboard and pad ---
const KEY_LATERAL := 3.4             ## m/s^2 a held key may ask for, so it never twitches at speed
const PAD_LATERAL := 4.6
const STICK_LATERAL := 3.4           ## VR thumbstick
const KEY_TURN_TIME := 0.42          ## seconds from straight to that limit
const KEY_RETURN_TIME := 0.26
const PAD_EXPO := 1.6
const STICK_DEADZONE := 0.14
const STICK_SLOPE := 0.18            ## the further up or down the thumb is, the more sideways it must go to count
const STICK_EXPO := 1.4
const STICK_IN_TIME := 0.38          ## seconds from straight to the limit
const STICK_BACK_TIME := 0.30        ## and back when let go
const STICK_SMOOTH := 0.045
const KEY_GO_TIME := 0.55            ## seconds to full pedal
const KEY_GO_MAX := 0.75
const KEY_BRAKE_TIME := 0.75
const KEY_BRAKE_MAX := 0.62          ## S alone; Space is the full emergency brake

# --- VR wheel ---
const GRAB_ON := 0.35                ## grip value that takes hold
const GRAB_OFF := 0.20               ## and lets go
const GRAB_REACH := 0.20             ## hand this close to the rim can take hold
const GRAB_SLIDE := 0.08             ## a hand squeezed long before it arrives takes hold this close
const GRAB_LATE := 0.6               ## seconds a squeeze still counts while the hand is on its way
const STICKY_BREAK := 0.55           ## sticky hands only: this far from the rim lets go. A squeezed hand never does
const LOST_HOLD := 3.0               ## seconds a hand that cannot be seen keeps its hold
const LOST_STICK := 0.5              ## seconds before the thumbstick or keys may take over from it
const LOST_BLINK := 0.35             ## a loss this short is caught up smoothly; after a longer one the wheel stays put
const HAND_CALM := 1.6               ## Hz. Hand shake quicker than this is smoothed at speed, with a still hand
const HAND_CALM_SLOW := 3.0          ## the same at a crawl
const HAND_QUICK := 0.12             ## Hz more for each deg/s of turning, so real turns have no lag
const WHEEL_RETURN_BASE := 25.0      ## deg/s of self centring at a crawl
const WHEEL_RETURN_SPEED := 26.0     ## extra deg/s for each m/s
const WHEEL_RETURN_MAX := 260.0
const WHEEL_RETURN_START := 700.0    ## deg/s^2, how gently it gets going
const DETENT_DEG := 15.0             ## a light tick in the hand every so often

# --- Go ---
const DRIVE_ACCEL := 3.5             ## m/s^2 best pull; 0 to 30 mph in about 4.5 s, a normal small automatic
const POWER_PER_KG := 52.0           ## W/kg, fades the pull as speed rises
const GO_CURVE := 1.1               ## >1 = gentle first half of the trigger
const CRUISE_BASE := 2.2             ## m/s a feather-light pedal settles at...
const CRUISE_SPAN := 33.2            ## ...plus this much at full, so a steady trigger holds a steady speed
const CRUISE_CURVE := 1.25           ## 20 mph at a quarter pull, 30 at about 0.4, 60 at 0.8
const CRUISE_EASE := 2.6             ## m/s below that speed where the pull starts to ease off
const GO_LAG := 0.16
const REVERSE_SCALE := 0.55
const REVERSE_MAX_MPH := 12.0
const TOP_MPH := 80.0

# --- Creep, as in a real automatic ---
const CREEP_MPH := 4.2
const CREEP_ACCEL := 0.75
const CREEP_RISE := 0.55             ## seconds for creep to build once the brake is off
const CREEP_BRAKE := 0.10            ## this much brake cancels creep; less only weakens it

# --- Slow down ---
const COAST := 0.32                  ## m/s^2 engine drag with no pedal
const COAST_PER_MS := 0.022
const AIR := 0.00042                 ## times v^2
const BRAKE_MAX := 8.4               ## m/s^2
const BRAKE_CURVE := 1.9
const BRAKE_FIRST := 0.15            ## share of the pedal that answers straight away, so a light touch does something
const BRAKE_SETTLE := 0.55           ## share of braking left at the last moment of a gentle stop: no lurch
const BRAKE_SETTLE_MS := 1.3         ## m/s below which that happens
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


# --- Steering wheel to road wheels ---
# The rim you see always turns with your hands. Only what the road wheels do with it changes:
# at a crawl every degree counts the same, so a junction needs no second grip; at speed the
# middle of the wheel is as calm as a real rack, and full lock is still full lock.

static func wheel_centre(v: float) -> float:
	return lerpf(1.0, WHEEL_CENTRE, smoothstep(WHEEL_CALM_FROM, WHEEL_CALM_TO, absf(v)))


## Wheel angle in degrees to steer, -1 to 1, at v m/s.
static func wheel_to_steer(deg: float, v: float) -> float:
	var x := clampf(deg / WHEEL_LOCK_DEG, -1.0, 1.0)
	var g := wheel_centre(v)
	return x * (g + (1.0 - g) * x * x)


## The other way round: where the wheel must be for this much steer.
static func steer_to_wheel(steer: float, v: float) -> float:
	var g := wheel_centre(v)
	var s := clampf(absf(steer), 0.0, 1.0)
	var x := minf(s / g, 1.0)
	for i in 6: x -= (x * (g + (1.0 - g) * x * x) - s) / (g + 3.0 * (1.0 - g) * x * x)
	return signf(steer) * clampf(x, 0.0, 1.0) * WHEEL_LOCK_DEG


# --- Pedals ---

## Speed in m/s that a steady go pedal settles at on the flat.
static func cruise(go: float) -> float:
	return CRUISE_BASE + CRUISE_SPAN * pow(go, CRUISE_CURVE)


## Pedal 0..1 to share of full braking. Straight at first, then progressive.
static func brake_bite(pedal: float) -> float:
	return BRAKE_FIRST * pedal + (1.0 - BRAKE_FIRST) * pow(pedal, BRAKE_CURVE)
