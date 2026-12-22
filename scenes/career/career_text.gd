class_name CareerText
extends RefCounted

## Every player-facing word of the career: ranks, marks, body patterns, debrief notes and labels.
## Debrief notes name what just happened and leave the conclusion to the player.

const RANKS: Array[String] = [
	"Blank", "Primer", "Propellant", "Charge", "Flashpoint",
	"Ignition", "Detonation", "Shockwave", "Overpressure", "Ground Zero",
]

const MARKS: Dictionary = {
	&"ricochet": ["Bank Shot", "Deciding hit off a surface"],
	&"wallbang": ["Through Cover", "Finished through solid cover"],
	&"longshot": ["Far Contact", "Round won from long range"],
	&"blast": ["Blast Radius", "Settled by a blast"],
	&"slam": ["Hard Landing", "Won right off a Ground Slam"],
	&"edge": ["Off Limits", "Rival sent over the edge"],
	&"inferno": ["Burn Zone", "Rival shoved into fire"],
	&"shark": ["High Tide", "Sharks took the rival"],
	&"slowtime": ["Still Frame", "Decided under Time Control"],
	&"perfect": ["Untouched", "Round won with zero damage"],
	&"clutch": ["Thin Margin", "Won on critical health"],
	&"comeback": ["Reversal", "Taken back from match point"],
	&"guard": ["Stonewall", "Blocked rounds in volume"],
	&"supply": ["Requisition", "Secured repeated supply drops"],
	&"hardline": ["Hardline", "Cleared a Hard bot match"],
	&"tourist": ["All Fronts", "Match won on every world"],
}

const PATTERNS: Dictionary = {
	&"plain": "Matte", &"bands": "Banded", &"split": "Split", &"hex": "Hexgrid",
	&"tiger": "Tiger", &"shatter": "Splinter", &"topo": "Contour", &"scan": "Scanline",
}

const NOTES: Dictionary = {
	&"shot_no_block": ["Shield stayed down all round", "One-second recharge on an unused shield"],
	&"shot_blocked": ["Open gap while the shield recharges", "One aimed side covered per block"],
	&"long_range": ["Long travel time on distant shots", "Long lane left open to range"],
	&"ricochet": ["Hit from the wall, not the barrel", "Every surface a possible firing angle"],
	&"wallbang": ["Solid cover, not a sure stop", "Safe from sight, not from a drill"],
	&"blast": ["No direct hit needed in blast range", "Blast radius and shove on tight ground"],
	&"fire": ["Fire on the floor, open air above", "Lingering fire on contested ground"],
	&"poison": ["One poison hit, shorter clock", "Damage carried past the exchange"],
	&"slam": ["Caught directly under the drop", "Open ground under an airborne rival"],
	&"edge": ["Half health lost past the boundary", "Little room for shove near the edge"],
	&"shark": ["Low ground lost to the rising tide", "Too long below the waterline"],
	&"slowtime": ["Slowed motion, slowed rounds", "Brief slow, hard window to trade"],
	&"low_accuracy": ["Three-round mag, one-second reload", "Mag emptied without a clean read"],
	&"generic": ["Early reload, or one round held", "Same arena, another angle"],
}

const MENU: String = "DOSSIER"
const MARKS_HEADING: String = "MARKS"
const RECORD_HEADING: String = "RECORD"
const PATTERN_HEADING: String = "PATTERNS"
const RANK_UP: String = "RANK UP"
const MARK_EARNED: String = "MARK EARNED"
const PATTERN_UNLOCKED: String = "PATTERN UNLOCKED"
const NOTES_HEADING: String = "DEBRIEF"
const NOTES_SETTING: String = "Debrief Notes"
const STATS: Dictionary = {
	&"matches": "MATCHES", &"wins": "WINS", &"rounds": "ROUNDS",
	&"accuracy": "ACCURACY", &"blocks": "BLOCKS", &"streak": "MAX STREAK",
}
