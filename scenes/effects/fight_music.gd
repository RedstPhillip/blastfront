class_name FightMusic
extends Node

## Reads how hot the duel is and tells the music. It only looks at what every peer can see (rounds in the
## air, health, the score), so it needs no messages and works the same in every mode.

## How fast the heat of a single shot is forgotten, per second.
const COOLING: float = 0.07
const HEAT_ROUND_RUNNING: float = 0.24
const HEAT_SHOT: float = 0.5
const HEAT_HIT: float = 0.14
const HEAT_CLOSE: float = 0.12
const HEAT_MATCH_POINT: float = 0.22
const HEAT_NEARLY_DOWN: float = 0.38
const CLOSE_RANGE: float = 420.0
const NEARLY_DOWN_RATIO: float = 0.4

var _game: Node = null
var _activity: float = 0.0
var _health: Dictionary = {}
var _was_down: bool = false


func setup(game: Node, world_id: StringName) -> void:
	_game = game
	AudioDirector.play_fight_music(world_id)


func _process(delta: float) -> void:
	if _game == null or NetworkSession.is_training():
		return
	var fighters: Array[Player] = []
	var someone_down: bool = false
	var weakest: float = 1.0
	for node in get_tree().get_nodes_in_group(GameSettings.PLAYERS_GROUP):
		var fighter: Player = node as Player
		if fighter == null or fighter.health_component == null:
			continue
		fighters.append(fighter)
		someone_down = someone_down or fighter.is_eliminated()
		var ratio: float = float(fighter.health_component.health) / maxf(float(fighter.health_component.max_health), 1.0)
		weakest = minf(weakest, ratio)
		var id: int = fighter.get_instance_id()
		if ratio < float(_health.get(id, 1.0)) - 0.001:
			_activity = minf(maxf(_activity, HEAT_SHOT) + HEAT_HIT, 1.0)
		_health[id] = ratio
	if someone_down or _game.is_match_over():
		_activity = 0.0
		if not _was_down:
			AudioDirector.set_fight_heat(0.0, true)
		_was_down = true
		return
	_was_down = false
	if _game.is_round_intro_running():
		AudioDirector.set_fight_heat(HEAT_MATCH_POINT if _is_match_point() else 0.0)
		return
	if _game.get_projectiles_root().get_child_count() > 0:
		_activity = maxf(_activity, HEAT_SHOT)
	var heat: float = maxf(_activity, HEAT_ROUND_RUNNING)
	if fighters.size() == 2 and fighters[0].global_position.distance_to(fighters[1].global_position) < CLOSE_RANGE:
		heat += HEAT_CLOSE
	if _is_match_point():
		heat += HEAT_MATCH_POINT
	if weakest < NEARLY_DOWN_RATIO:
		heat += HEAT_NEARLY_DOWN * (1.0 - 0.5 * weakest / NEARLY_DOWN_RATIO)
	AudioDirector.set_fight_heat(heat)
	_activity = maxf(_activity - COOLING * delta / maxf(Engine.time_scale, 0.0001), 0.0)


## One more knockout by either side decides the match.
func _is_match_point() -> bool:
	for slot in [GameSettings.PLAYER_ONE_SLOT, GameSettings.PLAYER_TWO_SLOT]:
		if NetworkSession.uses_set_flow():
			if int(OnlineMatch.match_points.get(slot, 0)) >= GameSettings.ONLINE_MATCH_SET_WINS_TO_WIN - 1 and int(OnlineMatch.set_kills.get(slot, 0)) >= GameSettings.ONLINE_SET_KILLS_TO_WIN - 1:
				return true
		elif _game.get_score_for_slot(slot) >= _game.get_wins_needed() - 1:
			return true
	return false
