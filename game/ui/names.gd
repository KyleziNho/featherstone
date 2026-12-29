class_name Names
extends RefCounted
## One name for one thing, on every card, screen, in the voice and in the results. Use these, never your own.
## test/names.gd reads all the scripts and fails on a word in GONE.

const CARRY_ON := "Carry on"
const AGAIN := "Again"
const START_AGAIN := "Start again"
const MENU := "Menu"
const PAUSED := "Paused"
const PRACTISE := "Practise"
const MOCK := "Mock test"
const SETTINGS := "Settings"
const PARKING := "Parking"
const GEARS := "Gears"
const CARS := "Parked cars"
const RINGS := "Roundabouts"
const GUIDED := "Guided drive"
const GUIDANCE := "Guidance"
const PARK_HELP := "Parking help"
const TUTORIAL := "Tutorial"
const COMFORT := "Get comfortable"
const END_TEST := "End the test"
const FAULTS := "All faults"
const TRY_BIT := "Try that bit"

## [what must not be shown any more, what it is called now]
const GONE := [["Perfect drive", GUIDED], ["Manual gears", GEARS], ["Go or wait: ", CARS], ["The controls", TUTORIAL], ["First minute", TUTORIAL], ["Headset check", TUTORIAL], ["Help ON", GUIDANCE], ["Help OFF", GUIDANCE], ["help on", GUIDANCE],
	["Test me", ""], ["On my own", ""], ["On your own", ""], ["Other ways", ""], ["Exam mode", ""], ["exam mode", ""], ["Exam conditions", ""], ["More settings", SETTINGS], ["How it works", ""], ["What counts", ""], ["Sticky hands", ""], ["Sharpness", ""],
	["Try again", AGAIN], ["Once more", AGAIN], ["Main menu", MENU], ["New test", MOCK], ["Full report", FAULTS], ["Retry this bit", TRY_BIT], ["Try that bit again", TRY_BIT], ["Stick set-up", ""], ["Set up the gear stick", ""]]
