class_name CareerTracker
extends Node

## Watches one match for the career (added by Game, not in the sandbox): turns the way each round ended into
## marks or, after a lost one, into a short debrief note, and sums the match up for the results screen.

const NOTE_DELAY: float = 0.9
const CLUTCH_RATIO: float = 0.25
const PERFECT_RATIO: float = 0.999
const LOW_ACCURACY: float = 0.2
const LOW_ACCURACY_SHOTS: int = 6

## What the match did for the career, for HudVictoryScreen: xp_before, xp_after, marks. Empty until it ended.
var report: Dictionary = {}

var _game: Game = null
var _xp_before: int = 0
var _new_marks: Array[StringName] = []
var _rounds_won: int = 0
var _rival_on_match_point: bool = false
var _blocked_this_round: bool = false
var _stats_at_round: Dictionary = {}
var _finished: bool = false


func setup(game: Game) -> void:
	_game = game
	_xp_before = Career.count("xp")


## The local player raised the shield.
func note_block() -> void:
	_blocked_this_round = true


## The local player took a supply drop.
func note_drop() -> void:
	Career.add("drops", 1)
	if Career.count("drops") >= Career.SUPPLY_DROPS:
		_earn(&"supply")


## A round ended. kill is KillCam.describe_kill's answer; local_ratio the local player's health, 0..1.
func round_ended(won: bool, kill: Dictionary, local_ratio: float, rival_on_match_point: bool) -> void:
	if _finished:
		return
	_rival_on_match_point = _rival_on_match_point or rival_on_match_point
	Career.add("rounds", 1 if won else 0)
	if won:
		_rounds_won += 1
		var tags: Variant = kill.get("tags", [])
		if tags is Array:
			for tag in tags:
				_earn(StringName(str(tag)))
		if local_ratio >= PERFECT_RATIO:
			_earn(&"perfect")
		elif local_ratio <= CLUTCH_RATIO:
			_earn(&"clutch")
	elif UserSettings.get_bool(UserSettings.DEBRIEF_NOTES):
		_debrief(kill)
	_stats_at_round = _game.get_match_stats(NetworkSession.local_player_slot).duplicate()
	_blocked_this_round = false


func match_ended(won: bool, difficulty: int, world_id: StringName) -> void:
	if _finished:
		return
	_finished = true
	var stats: Dictionary = _game.get_match_stats(NetworkSession.local_player_slot)
	for key in ["shots", "hits", "blocks"]:
		Career.add(key, int(stats.get(key, 0)))
	Career.finish_match(won, difficulty, world_id, _rounds_won)
	if Career.count("blocks") >= Career.GUARD_BLOCKS:
		_earn(&"guard")
	if won:
		if _rival_on_match_point:
			_earn(&"comeback")
		if difficulty >= Career.HARD:
			_earn(&"hardline")
		if Career.won_everywhere():
			_earn(&"tourist")
	report = {"xp_before": _xp_before, "xp_after": Career.count("xp"), "marks": _new_marks.duplicate()}


func _earn(id: StringName) -> void:
	if not Career.earn(id):
		return
	_new_marks.append(id)
	HudToasts.notify(CareerText.MARK_EARNED, str(CareerText.MARKS[id][0]), UiStyle.ACCENT, &"reward")


func _debrief(kill: Dictionary) -> void:
	var cause: StringName = StringName(str(kill.get("note", "")))
	if not CareerText.NOTES.has(cause):
		cause = _own_part()
	var line: String = Career.next_note(cause)
	if line == "" and cause != &"generic":
		line = Career.next_note(&"generic")
	if line == "":
		return
	await get_tree().create_timer(NOTE_DELAY, true, false, true).timeout
	if is_inside_tree():
		HudToasts.notify(CareerText.NOTES_HEADING, line, UiStyle.TEXT_DIM, &"")


## A plain hit ended the round: what the player's own round had to do with it.
func _own_part() -> StringName:
	var stats: Dictionary = _game.get_match_stats(NetworkSession.local_player_slot)
	var shots: float = float(stats.get("shots", 0.0)) - float(_stats_at_round.get("shots", 0.0))
	var hits: float = float(stats.get("hits", 0.0)) - float(_stats_at_round.get("hits", 0.0))
	if not _blocked_this_round:
		return &"shot_no_block"
	if shots >= LOW_ACCURACY_SHOTS and hits / shots < LOW_ACCURACY:
		return &"low_accuracy"
	return &"shot_blocked"
