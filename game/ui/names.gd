class_name Names
extends RefCounted
## One name for one thing, on every card, screen, in the voice and in the results. Use these, never your own.
## test/names.gd reads all the scripts and fails on a word in GONE.

const KEEP_ON := "Keep going"
const AGAIN := "Try again"
const NEXT := "Next: "
const START_AGAIN := "Start again"
const MENU := "Menu"
const PAUSED := "Paused"
const MOCK := "Mock test"
const TESTS := "Mock tests"
const ANY_ROUTE := "Surprise me"
const ANOTHER := "Another route"
const RINGS := "Roundabouts"
const LANES := "Which lane?"
const EARLY := "Early lane"
const ROAD := "On the road"
const SETTINGS := "Settings"
const PARKING := "Parking"
const GEARS := "Gears"
const CARS := "Parked cars"
const GUIDED := "Coached drive"
const GUIDANCE := "Guidance"
const PARK_HELP := "Parking help"
const TUTORIAL := "Tutorial"
const COMFORT := "Get comfortable"
const END_TEST := "End test"
const FAULTS := "All faults"
const TRY_BIT := "Practise that bit"
const FINISH := "Finish your test"

## [what must not be shown any more, what it is called now]
const GONE := [["Perfect drive", GUIDED], ["Guided drive", GUIDED], ["Manual gears", GEARS], ["Go or wait: ", CARS], ["The controls", TUTORIAL], ["First minute", TUTORIAL], ["Headset check", TUTORIAL], ["Help ON", GUIDANCE], ["Help OFF", GUIDANCE], ["help on", GUIDANCE],
	["Test me", ""], ["On my own", ""], ["On your own", ""], ["Other ways", ""], ["Exam mode", ""], ["exam mode", ""], ["Exam conditions", ""], ["More settings", SETTINGS], ["How it works", ""], ["What counts", ""], ["Sticky hands", ""], ["Sharpness", ""],
	["Again", AGAIN], ["Once more", AGAIN], ["Main menu", MENU], ["New test", MOCK], ["Full report", FAULTS], ["Retry this bit", TRY_BIT], ["Try that bit", TRY_BIT], ["Stick set-up", ""], ["Set up the gear stick", ""]]
