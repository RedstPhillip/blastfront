extends "res://tools/testing/capture.gd"

## How a bot duel flows: for every round the seconds until the first shot, the first hit and the knockout,
## and shots, hits and blocks. Two bots of PACE_SKILL (0..2) play PACE_ROUNDS rounds in BF_WORLD, with
## PACE_P1 / PACE_P2 parts. Prints one line per round and "PACE <world>" with the medians.
##   run_probe.sh pace_probe.gd sim

var _rounds: Array[Dictionary] = []
var _round: Dictionary = {}
var _totals: Dictionary = {}
var _wanted: int = 6


func _build_script() -> void:
	_wanted = _setting("PACE_ROUNDS", "6").to_int()
	_at(0.1, "call", func():
		var settings: Node = root.get_node("UserSettings")
		settings.set_value(&"progress_bot_world", _setting("BF_WORLD", "verdant"))
		settings.set_value(&"gameplay_kill_cam", 0)
		settings.set_value(&"gameplay_bot_phase_shop", false))
	_at(0.3, "call", func(): _main._on_bot_requested(_setting("PACE_SKILL", "2").to_int()))
	_at(1.0, "call", func():
		var game: Node = _stress_game()
		_give_parts(1, _setting("PACE_P1", ""))
		_give_parts(2, _setting("PACE_P2", ""))
		game.get_player_by_slot(1).configure_ai_control(1, _setting("PACE_SKILL", "2").to_int())
		game.point_awarded.connect(func(slot: int): _finish(slot))
		_hooks.append(_watch))
	_at(420.0, "call", func(): _report("TIMEOUT "))


func _setting(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback


func _sum(key: String) -> float:
	var game: Node = _stress_game()
	return float(game.get_match_stats(1).get(key, 0.0)) + float(game.get_match_stats(2).get(key, 0.0))


func _watch() -> void:
	var game: Node = _stress_game()
	if game == null:
		return
	# The score never reaches match point, so one match gives as many rounds as asked for.
	game._offline_score[1] = mini(int(game._offline_score[1]), 1)
	game._offline_score[2] = mini(int(game._offline_score[2]), 1)
	var one: Node = game.get_player_by_slot(1)
	if not one.movement_enabled or game.is_round_intro_running():
		return
	if _round.is_empty():
		_round = {"start": _time, "shot": -1.0, "hit": -1.0, "far": 0.0, "shots0": _sum("shots"), "hits0": _sum("hits"), "blocks0": _sum("blocks")}
	var since: float = _time - float(_round["start"])
	if float(_round["shot"]) < 0.0 and _sum("shots") > float(_round["shots0"]):
		_round["shot"] = since
	if float(_round["hit"]) < 0.0 and _sum("hits") > float(_round["hits0"]):
		_round["hit"] = since


func _finish(winner: int) -> void:
	if _round.is_empty():
		return
	_round["end"] = _time - float(_round["start"])
	_round["shots"] = _sum("shots") - float(_round["shots0"])
	_round["hits"] = _sum("hits") - float(_round["hits0"])
	_round["blocks"] = _sum("blocks") - float(_round["blocks0"])
	print("ROUND winner=P%d first_shot=%.1f first_hit=%.1f knockout=%.1f shots=%d hits=%d blocks=%d" % [winner, _round["shot"], _round["hit"], _round["end"], _round["shots"], _round["hits"], _round["blocks"]])
	_rounds.append(_round)
	_round = {}
	if _rounds.size() >= _wanted:
		_report("")


func _report(prefix: String) -> void:
	var parts: PackedStringArray = PackedStringArray()
	for key in ["shot", "hit", "end", "shots", "hits", "blocks"]:
		var values: Array = _rounds.map(func(entry: Dictionary) -> float: return float(entry[key]))
		values.sort()
		parts.append("%s=%.1f" % [key, values[values.size() / 2] if not values.is_empty() else -1.0])
	print("%sPACE %s rounds=%d %s" % [prefix, _setting("BF_WORLD", "verdant"), _rounds.size(), " ".join(parts)])
	_done = true
