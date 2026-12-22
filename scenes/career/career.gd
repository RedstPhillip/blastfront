class_name Career
extends RefCounted

## What stays with the player between matches: experience and rank, marks for ways a round was won, the
## lifetime record and the body pattern they wear. Cosmetic only; nothing here changes a fight.
##
## Static and kept in its own small file, so no autoload has to know it. Game reports rounds and matches
## (CareerTracker), the title screen's dossier and the results screen read it. The sandbox does not count.

const SAVE_PATH: String = "user://career.cfg"
const SECTION: String = "career"
## Experience needed for each rank (CareerText.RANKS).
const RANK_XP: Array[int] = [0, 120, 320, 640, 1100, 1700, 2500, 3500, 4800, 6500]
## Rank at which each pattern (CareerText.PATTERNS order) can be worn.
const PATTERN_RANK: Array[int] = [0, 1, 2, 3, 4, 5, 6, 8]
const XP_ROUND: int = 12
const XP_MATCH: int = 25
const XP_WIN: int = 45
const XP_MARK: int = 40
## By bot difficulty; an online match counts like a Hard one.
const DIFFICULTY_FACTOR: Array[float] = [0.6, 1.0, 1.5]
const GUARD_BLOCKS: int = 50
const SUPPLY_DROPS: int = 10
const HARD: int = 2
const COUNTERS: Array[String] = ["xp", "matches", "wins", "rounds", "shots", "hits", "blocks", "drops", "streak", "best_streak"]

static var _loaded: bool = false
static var _counters: Dictionary = {}
static var _marks: Dictionary = {}
static var _worlds: Dictionary = {}
static var _notes: Dictionary = {}
static var _pattern: int = 0


# --- Reading ------------------------------------------------------------------------------------------------

static func count(key: String) -> int:
	_ensure_loaded()
	return int(_counters.get(key, 0))


static func rank_for(xp: int) -> int:
	var rank: int = 0
	for index in range(RANK_XP.size()):
		if xp >= RANK_XP[index]:
			rank = index
	return rank


static func rank() -> int:
	return rank_for(count("xp"))


static func rank_name(index: int) -> String:
	return CareerText.RANKS[clampi(index, 0, CareerText.RANKS.size() - 1)]


## How far into its rank an amount of experience is, 0..1 (1 at the last rank).
static func rank_progress(xp: int) -> float:
	var at: int = rank_for(xp)
	if at >= RANK_XP.size() - 1:
		return 1.0
	return float(xp - RANK_XP[at]) / float(RANK_XP[at + 1] - RANK_XP[at])


static func has_mark(id: StringName) -> bool:
	_ensure_loaded()
	return _marks.has(id)


static func mark_count() -> int:
	_ensure_loaded()
	return _marks.size()


static func pattern() -> int:
	_ensure_loaded()
	return _pattern if pattern_unlocked(_pattern) else 0


static func pattern_unlocked(index: int) -> bool:
	return index >= 0 and index < PATTERN_RANK.size() and rank() >= PATTERN_RANK[index]


# --- Writing ------------------------------------------------------------------------------------------------

static func wear_pattern(index: int) -> void:
	if not pattern_unlocked(index) or index == _pattern:
		return
	_pattern = index
	save()


## Adds a mark; true when it is new.
static func earn(id: StringName) -> bool:
	_ensure_loaded()
	if not CareerText.MARKS.has(id) or _marks.has(id):
		return false
	_marks[id] = true
	_counters["xp"] = count("xp") + XP_MARK
	save()
	return true


static func add(key: String, amount: int) -> void:
	_ensure_loaded()
	_counters[key] = maxi(count(key) + amount, 0)


## Counts a finished match and returns the experience it was worth.
static func finish_match(won: bool, difficulty: int, world_id: StringName, rounds_won: int) -> int:
	_ensure_loaded()
	var factor: float = DIFFICULTY_FACTOR[clampi(difficulty if difficulty >= 0 else HARD, 0, HARD)]
	var gain: int = int(roundf((XP_MATCH + rounds_won * XP_ROUND + (XP_WIN if won else 0)) * factor))
	add("xp", gain)
	add("matches", 1)
	if won:
		add("wins", 1)
		add("streak", 1)
		_counters["best_streak"] = maxi(count("best_streak"), count("streak"))
		_worlds[world_id] = true
	else:
		_counters["streak"] = 0
	save()
	return gain


## True once a match has been won on every world.
static func won_everywhere() -> bool:
	_ensure_loaded()
	for id in WorldCatalog.ids():
		if not _worlds.has(id):
			return false
	return true


## The next line for a way to lose a round, or "" once its lines have been read often enough: the notes
## step back by themselves as a player learns.
static func next_note(cause: StringName) -> String:
	_ensure_loaded()
	var lines: Array = CareerText.NOTES.get(cause, [])
	var seen: int = int(_notes.get(cause, 0))
	if seen >= lines.size() * 2:
		return ""
	_notes[cause] = seen + 1
	return str(lines[seen % lines.size()])


# --- File ---------------------------------------------------------------------------------------------------

static func save() -> void:
	var config: ConfigFile = ConfigFile.new()
	for key in COUNTERS:
		config.set_value(SECTION, key, count(key))
	config.set_value(SECTION, "marks", _names(_marks))
	config.set_value(SECTION, "worlds", _names(_worlds))
	config.set_value(SECTION, "pattern", _pattern)
	var notes: Dictionary = {}
	for cause in _notes.keys():
		notes[str(cause)] = _notes[cause]
	config.set_value(SECTION, "notes", notes)
	# Written beside the old file and swapped in, so a crash mid-write cannot cost the career.
	var fresh: String = SAVE_PATH + ".new"
	if config.save(fresh) == OK:
		DirAccess.rename_absolute(fresh, SAVE_PATH)


## Forgets what is in memory and reads the file again (tests).
static func reload() -> void:
	_loaded = false
	_ensure_loaded()


static func _names(set_of: Dictionary) -> Array[String]:
	var names: Array[String] = []
	for key in set_of.keys():
		names.append(str(key))
	return names


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_counters = {}
	_marks = {}
	_worlds = {}
	_notes = {}
	_pattern = 0
	var config: ConfigFile = ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	for key in COUNTERS:
		var stored: Variant = config.get_value(SECTION, key, 0)
		_counters[key] = maxi(int(stored), 0) if stored is int or stored is float else 0
	var marks: Variant = config.get_value(SECTION, "marks", [])
	if marks is Array:
		for id in marks:
			if CareerText.MARKS.has(StringName(str(id))):
				_marks[StringName(str(id))] = true
	var worlds: Variant = config.get_value(SECTION, "worlds", [])
	if worlds is Array:
		for id in worlds:
			_worlds[StringName(str(id))] = true
	var notes: Variant = config.get_value(SECTION, "notes", {})
	if notes is Dictionary:
		for cause in (notes as Dictionary).keys():
			_notes[StringName(str(cause))] = int(notes[cause])
	var stored_pattern: Variant = config.get_value(SECTION, "pattern", 0)
	_pattern = clampi(int(stored_pattern), 0, PATTERN_RANK.size() - 1) if stored_pattern is int else 0
