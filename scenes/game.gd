extends Node2D
class_name Game

## The match world: arena, both players, projectiles and camera. Sets the mode up (sandbox, versus bot,
## online), runs offline rounds and scoring, and hands online state to GameSync.

signal point_awarded(winner_slot: int)
signal round_intro_started(round_number: int, duration: float)
signal match_finished(winner_slot: int)

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/projectiles/projectile.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

@onready var _player_1: Player = $Player1
@onready var _player_2: Player = $Player2
@onready var _projectiles: Node2D = $Projectiles
@onready var _camera: GameCamera = $Camera2D
@onready var _game_sync: GameSync = $GameSync

var _local_player: Player = null
var _offline_score: Dictionary = GameSettings.default_score()
var _offline_match_over: bool = false
## The first knockout decides a round: one that follows before the respawn scores nothing.
var _round_decided: bool = false
var _camera_bounds: Rect2 = GameSettings.DEFAULT_MAP_BOUNDS
var _dummy_players: Array[Player] = []
var _training_dummy_respawning: Dictionary = {}
var _round_number: int = 0
var _round_intro_running: bool = false
var _duel_zoom: float = 0.0
var _kill_focus_timer: float = 0.0
var _kill_focus_position: Vector2 = Vector2.ZERO
var _match_stats: Dictionary = {}
var _career: CareerTracker = null
var _kill_cam: KillCam = null


## Swaps the default arena for the selected world before anything reads map bounds or spawn markers.
func _enter_tree() -> void:
	var world_id: StringName = WorldCatalog.active_world_id()
	if world_id == WorldCatalog.DEFAULT_WORLD:
		return
	var current: Node = get_node_or_null(^"Arena")
	var scene: PackedScene = WorldCatalog.scene_for(world_id)
	if current == null or scene == null:
		return
	var index: int = current.get_index()
	remove_child(current)
	current.free()
	var world: Node = scene.instantiate()
	world.name = "Arena"
	add_child(world)
	move_child(world, index)


func _ready() -> void:
	add_to_group(GameSettings.GAME_WORLD_GROUP)
	TimeFlow.reset()
	_announce_presence()

	if NetworkSession.is_steam_match_active():
		OnlineMatch.phase_changed.connect(_on_online_phase_changed)
		OnlineMatch.state_changed.connect(_on_online_state_changed)
		_configure_steam_players()
		_game_sync.setup(self)
	elif NetworkSession.is_training():
		_configure_training_players()
	elif NetworkSession.is_bot_duel():
		_configure_bot_duel_players()
		if NetworkSession.uses_set_flow():
			OnlineMatch.phase_changed.connect(_on_online_phase_changed)
			_connect_set_flow_health()
		else:
			_connect_offline_health()
	else:
		_remove_offline_second_player()
		_configure_offline_players()
		_connect_offline_health()
	var world_light: WorldLight = WorldLight.new()
	world_light.name = "WorldLight"
	add_child(world_light)
	world_light.setup(get_node_or_null(^"Arena") as Node2D, WorldCatalog.active_world_id(), get_node_or_null(^"ScreenFx") as ScreenFx)
	if NetworkSession.is_bot_duel() or NetworkSession.is_steam_match_active():
		_career = CareerTracker.new()
		_career.name = "CareerTracker"
		add_child(_career)
		_career.setup(self)
	_connect_kill_cam()
	_kill_cam = KillCam.new()
	add_child(_kill_cam)
	_kill_cam.setup(self)

	if _local_player != null:
		_local_player.set_body_pattern(Career.pattern())
	_set_spawn_positions()
	_apply_camera_bounds()
	_camera.make_current()
	GameJuice.bind_camera(_camera)
	_update_camera_targets()
	_camera.snap_to_target()
	FxWarmup.run(self, _camera.get_screen_center_position())
	_spawn_initial_feedback()
	if NetworkSession.uses_set_flow():
		_apply_online_player_colors()
		if OnlineMatch.phase == GameSettings.MATCH_PHASE_PLAYING_SET:
			_prepare_online_round()
		else:
			_set_player_controls_enabled(false)
	elif NetworkSession.is_bot_duel():
		_start_round_intro.call_deferred(GameSettings.MATCH_INTRO_SECONDS)
	var fight_music: FightMusic = FightMusic.new()
	fight_music.name = "FightMusic"
	add_child(fight_music)
	fight_music.setup(self, WorldCatalog.active_world_id())
	var profile: MapProfile = MapProfile.current(get_tree())
	AudioDirector.play_ambience(profile.ambience if profile != null else &"ambience_wind")


func _exit_tree() -> void:
	GameJuice.clear_camera(_camera)
	ImpactDecals.clear_all()
	TimeFlow.reset()
	if OnlineMatch.phase_changed.is_connected(_on_online_phase_changed):
		OnlineMatch.phase_changed.disconnect(_on_online_phase_changed)
	if OnlineMatch.state_changed.is_connected(_on_online_state_changed):
		OnlineMatch.state_changed.disconnect(_on_online_state_changed)


func _process(delta: float) -> void:
	var real_delta: float = delta / maxf(Engine.time_scale, 0.0001)
	_kill_focus_timer = maxf(_kill_focus_timer - real_delta, 0.0)
	_update_camera_targets()


func _update_camera_targets() -> void:
	var focus: Vector2 = Vector2(_get_camera_target_x(), _get_camera_target_y())
	var zoom_value: float = _get_camera_target_zoom()
	var look: Vector2 = _get_camera_look_ahead()
	if _kill_cam != null and _kill_cam.is_playing():
		var frame: Dictionary = _kill_cam.camera_frame(get_viewport_rect().size, _board_fit_zoom())
		focus = frame["focus"]
		zoom_value = frame["zoom"]
		look = Vector2.ZERO
	elif _kill_focus_timer > 0.0:
		var weight: float = clampf(_kill_focus_timer / 0.4, 0.0, 1.0) * 0.6
		var fallen: FighterWreck = _get_fallen_body()
		if fallen != null:
			_kill_focus_position = fallen.global_position
		focus = focus.lerp(_kill_focus_position, weight)
		zoom_value *= 1.0 + 0.22 * weight
		look = Vector2.ZERO
	_camera.focus_position = focus
	_camera.target_zoom = zoom_value
	_camera.look_ahead_target = look


## The kill cam cuts to its replay: the camera jumps to the replay's framing instead of gliding there.
func snap_camera_to_kill_cam() -> void:
	_update_camera_targets()
	_camera.snap_to_target()


func get_kill_cam() -> KillCam:
	return _kill_cam


## What this match did for the player's career, once it is over ({} before that and in the sandbox).
func get_career_report() -> Dictionary:
	return _career.report if _career != null else {}


## The local player took a supply drop (AirdropManager).
func note_career_drop(slot: int) -> void:
	if _career != null and slot == NetworkSession.local_player_slot:
		_career.note_drop()


func _track_round(winner_slot: int, kill: Dictionary, match_point_score: int, rival_score: int) -> void:
	if _career == null or _local_player == null or winner_slot == 0:
		return
	var health: HealthComponent = _local_player.health_component
	var ratio: float = float(health.health) / maxf(float(health.max_health), 1.0)
	_career.round_ended(winner_slot == NetworkSession.local_player_slot, kill, ratio, rival_score >= match_point_score)


## How victim_slot was just knocked out, for the kill banner's replay (OnlineMatch asks on the host).
func describe_kill(victim_slot: int) -> Dictionary:
	return _kill_cam.describe_kill(victim_slot) if _kill_cam != null else {}


func record_stat(slot: int, key: String, amount: float = 1.0) -> void:
	if slot <= 0 or NetworkSession.is_steam_match_active():
		return
	var stats: Dictionary = _match_stats.get(slot, {})
	stats[key] = float(stats.get(key, 0.0)) + amount
	_match_stats[slot] = stats
	if NetworkSession.is_bot_shop_duel() and OnlineMatch.is_playing_set():
		_report_set_flow_stat(slot, key, amount)


## Shop-enabled bot duels earn coins and progress orders from the same events online matches report.
func _report_set_flow_stat(slot: int, key: String, amount: float) -> void:
	var other_slot: int = GameSettings.PLAYER_TWO_SLOT if slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_ONE_SLOT
	match key:
		"damage":
			OnlineMatch.record_damage(slot, other_slot, int(round(amount)))
		"blocks":
			OnlineMatch.record_block(slot, GameSettings.PROJECTILE_DAMAGE)


func get_match_stats(slot: int) -> Dictionary:
	return _match_stats.get(slot, {})


func is_round_intro_running() -> bool:
	return _round_intro_running


func get_round_number() -> int:
	return _round_number


func get_wins_needed() -> int:
	if NetworkSession.uses_set_flow():
		return GameSettings.ONLINE_MATCH_SET_WINS_TO_WIN
	if NetworkSession.is_bot_duel():
		return GameSettings.BOT_MATCH_WINS_NEEDED
	return GameSettings.MATCH_WINS_NEEDED


func _configure_bot_duel_players() -> void:
	_local_player = _player_1
	_configure_local_player(
		_player_1,
		GameSettings.PLAYER_ONE_SLOT,
		GameSettings.INPUT_P1_MOVE_LEFT,
		GameSettings.INPUT_P1_MOVE_RIGHT,
		GameSettings.INPUT_P1_JUMP,
		GameSettings.INPUT_P1_SHOOT,
		GameSettings.INPUT_P1_BLOCK,
		true
	)
	_configure_common_player(_player_2, GameSettings.PLAYER_TWO_SLOT)
	_player_2.configure_ai_control(GameSettings.PLAYER_TWO_SLOT, UserSettings.get_int(UserSettings.BOT_DIFFICULTY))


func _start_round_intro(duration: float) -> void:
	if not is_inside_tree() or _offline_match_over:
		return
	_round_number += 1
	_round_intro_running = true
	_set_player_controls_enabled(false)
	round_intro_started.emit(_round_number, duration)
	await get_tree().create_timer(duration, false).timeout
	if not is_inside_tree() or _offline_match_over:
		return
	_round_intro_running = false
	_set_player_controls_enabled(true)


func _connect_kill_cam() -> void:
	for player in [_player_1, _player_2]:
		if player == null or not is_instance_valid(player):
			continue
		if not player.health_component.health_depleted.is_connected(_on_player_died_for_camera):
			player.health_component.health_depleted.connect(_on_player_died_for_camera.bind(player))


func _on_player_died_for_camera(player: Player) -> void:
	if player == null or not is_instance_valid(player) or player.health_component.health > 0:
		return
	if NetworkSession.is_training() and player != _local_player:
		return
	# Against the bot the camera stays with the player's own fighter; only their own knockout is framed.
	if not (NetworkSession.is_bot_duel() and player != _local_player):
		_kill_focus_position = player.global_position
		_kill_focus_timer = 1.1
	if not NetworkSession.is_steam_match_active():
		GameJuice.slow_motion(0.3, 0.45, 0.35)
		var screen_fx: ScreenFx = get_node_or_null("ScreenFx") as ScreenFx
		if screen_fx != null:
			screen_fx.set_desaturate(0.55)
			get_tree().create_timer(0.9, true, false, true).timeout.connect(screen_fx.set_desaturate.bind(0.0))


func get_config() -> Dictionary:
	return GameSettings.game_config()


func spawn_projectile(projectile: Node2D, spawn_position: Vector2) -> void:
	_projectiles.add_child(projectile)
	projectile.global_position = spawn_position


func request_shot(owner: Node, spawn_position: Vector2, direction: Vector2, projectile_data: Dictionary) -> void:
	if NetworkSession.uses_set_flow() and not OnlineMatch.is_playing_set():
		return

	var owner_slot: int = 0
	if owner != null:
		owner_slot = int(owner.player_slot)
	if NetworkSession.is_steam_match_active() and _game_sync != null:
		_game_sync.request_shot(owner_slot, spawn_position, direction, projectile_data)
		return

	var directions: Array[Vector2] = []
	directions.assign(projectile_data.get("volley_directions", [direction]))
	record_stat(owner_slot, "shots", float(directions.size()))
	for shot_direction in directions:
		var projectile: Projectile = PROJECTILE_SCENE.instantiate() as Projectile
		projectile.configure_from_data(0, owner_slot, shot_direction, projectile_data)
		spawn_projectile(projectile, spawn_position)


func request_block_state(owner: Node, active: bool, direction: Vector2, cooldown_ratio: float) -> void:
	if active and _career != null and owner == _local_player:
		_career.note_block()
	if not NetworkSession.is_steam_match_active() or _game_sync == null:
		return
	if not OnlineMatch.is_playing_set():
		return

	var owner_slot: int = 0
	if owner != null:
		owner_slot = int(owner.player_slot)
	if owner_slot == 0:
		return

	_game_sync.request_block_state(owner_slot, active, direction, cooldown_ratio)


## Casts the caster's Time Control: every other fighter (and every round they fire) runs slow for a few
## seconds. Online the host owns every cast: the host casts and replays it on the client, a client asks the
## host (its own checks only spare pointless requests). Returns false when nothing was cast or asked.
func request_time_control(caster: Player) -> bool:
	if caster == null:
		return false
	if not NetworkSession.is_steam_match_active():
		return not cast_time_control(caster).is_empty()
	var time_sync: Variant = _game_sync.get_module(GameSettings.MODULE_TIME) if _game_sync != null else null
	if time_sync == null:
		return false
	if NetworkSession.is_host():
		var cast: Dictionary = cast_time_control(caster)
		if cast.is_empty():
			return false
		time_sync.broadcast_cast(cast)
		return true
	if not _time_control_allowed(caster):
		return false
	time_sync.request_cast()
	return true


## Checks and applies a cast on this side; returns what was cast ({} when refused) so the host can replay
## the very same cast on the client. Refused during the round intro, between rounds and during the kill
## banner, while the caster is slowed or recharging.
func cast_time_control(caster: Player) -> Dictionary:
	if not _time_control_allowed(caster):
		return {}
	var profile: Dictionary = ResearchManager.get_time_control_profile(caster.player_slot)
	var targets: Array[Player] = []
	for node in get_tree().get_nodes_in_group(GameSettings.PLAYERS_GROUP):
		var other: Player = node as Player
		if other != null and other != caster and other.player_slot != caster.player_slot and not other.is_eliminated():
			targets.append(other)
	if targets.is_empty():
		return {}
	var cast: Dictionary = {
		"caster": caster.player_slot,
		"targets": [],
		"scale": float(profile["scale"]),
		"duration": float(profile["duration"]),
		"freeze": float(profile.get("freeze", 0.0)),
		"cooldown": float(profile["cooldown"]),
	}
	caster.begin_time_control_cooldown(cast["cooldown"], cast["duration"] + cast["freeze"])
	for target in targets:
		target.apply_time_slow(cast["scale"], cast["duration"], cast["freeze"])
		(cast["targets"] as Array).append(target.player_slot)
	return cast


func _time_control_allowed(caster: Player) -> bool:
	if caster == null or _round_intro_running or _offline_match_over:
		return false
	if NetworkSession.uses_set_flow() and not OnlineMatch.is_playing_set():
		return false
	return caster.can_cast_time_control() and not _is_kill_banner_up()


## A player started a dash (Movement research): online, the other side mirrors it.
func request_dash(owner: Node, direction: float, protected: bool, shockwave: bool) -> void:
	if not NetworkSession.is_steam_match_active() or _game_sync == null or owner == null:
		return
	var movement_sync: Variant = _game_sync.get_module(GameSettings.MODULE_MOVEMENT)
	if movement_sync != null:
		movement_sync.send_dash(int(owner.player_slot), direction, protected, shockwave)


## A dash shockwave (or a Ground Slam landing) went off: online the host decides who it throws, offline it
## is resolved right here.
func request_dash_shockwave(owner: Node, origin: Vector2, direction: float, slam: bool = false) -> void:
	var dasher: Player = owner as Player
	if dasher == null:
		return
	if NetworkSession.is_steam_match_active() and _game_sync != null:
		var movement_sync: Variant = _game_sync.get_module(GameSettings.MODULE_MOVEMENT)
		if movement_sync != null:
			movement_sync.request_shockwave(dasher.player_slot, origin, direction, slam)
		return
	for hit in dasher.get_dash_shockwave_hits(origin, direction, slam):
		KillLog.note_shove(hit["target"], dasher.player_slot, &"slam" if slam else &"dash")
		(hit["target"] as Player).receive_knockback(hit["velocity"], origin)


## Between a knockout and the next round (the kill banner), nobody casts. The sandbox respawns its dummies
## on their own and has no banner.
func _is_kill_banner_up() -> bool:
	if NetworkSession.is_training():
		return false
	for player in [_player_1, _player_2]:
		if player != null and is_instance_valid(player) and player.is_eliminated():
			return true
	return false


func build_authoritative_shot(owner_slot: int) -> Dictionary:
	if NetworkSession.is_steam_match_active() and not OnlineMatch.is_playing_set():
		return {}

	var player: Player = _get_player_by_slot(owner_slot)
	if player == null:
		return {}

	var gun: Gun = player.get_gun()
	if gun == null:
		return {}

	var shot_data: Dictionary = gun.build_shot_data()
	if shot_data.is_empty():
		return {}

	var direction: Vector2 = Vector2.LEFT
	var dir_variant: Variant = shot_data["direction"]
	if dir_variant is Vector2 and dir_variant.length_squared() > GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		direction = dir_variant.normalized()

	return {
		"spawn_position": shot_data["spawn_position"],
		"direction": direction,
		"directions": shot_data["directions"],
		"fire_interval": shot_data["fire_interval"],
		"projectile": shot_data["projectile"],
	}


func _configure_offline_players() -> void:
	_local_player = _player_1
	_configure_local_player(
		_player_1,
		GameSettings.PLAYER_ONE_SLOT,
		GameSettings.INPUT_P1_MOVE_LEFT,
		GameSettings.INPUT_P1_MOVE_RIGHT,
		GameSettings.INPUT_P1_JUMP,
		GameSettings.INPUT_P1_SHOOT,
		GameSettings.INPUT_P1_BLOCK,
		true
	)


func _configure_training_players() -> void:
	_local_player = _player_1
	_configure_local_player(
		_player_1,
		GameSettings.PLAYER_ONE_SLOT,
		GameSettings.INPUT_P1_MOVE_LEFT,
		GameSettings.INPUT_P1_MOVE_RIGHT,
		GameSettings.INPUT_P1_JUMP,
		GameSettings.INPUT_P1_SHOOT,
		GameSettings.INPUT_P1_BLOCK,
		true
	)

	_dummy_players.clear()

	_configure_dummy_player(_player_2, GameSettings.PLAYER_TWO_SLOT)
	_dummy_players.append(_player_2)

	for i in range(GameSettings.TRAINING_DUMMY_COUNT - 1):
		var spawn_x: float = GameSettings.PLAYER_ONE_SPAWN.x + GameSettings.TRAINING_DUMMY_SPAWN_OFFSET_X * float(i + 2)
		var dummy: Player = _spawn_dummy_at(Vector2(spawn_x, GameSettings.TRAINING_DUMMY_SPAWN_Y))
		if dummy != null:
			_dummy_players.append(dummy)

	_connect_training_health()


func _configure_dummy_player(dummy: Player, slot: int) -> void:
	dummy.player_slot = slot
	dummy.configure_ai_control(slot, BotBrain.Difficulty.DUMMY)
	dummy.add_to_group(GameSettings.PLAYERS_GROUP)
	dummy.remove_from_group(GameSettings.LOCAL_PLAYERS_GROUP)
	dummy.set_eliminated(false)
	dummy.health_component.heal(dummy.health_component.max_health)


func _spawn_dummy_at(position: Vector2) -> Player:
	var dummy: Player = PLAYER_SCENE.instantiate() as Player
	if dummy == null:
		return null
	dummy.name = "Dummy%d" % (_dummy_players.size() + 1)
	add_child(dummy)
	dummy.global_position = position
	_configure_dummy_player(dummy, GameSettings.PLAYER_TWO_SLOT + _dummy_players.size())
	return dummy


func _connect_training_health() -> void:
	for dummy in _dummy_players:
		if dummy != null and is_instance_valid(dummy):
			var health: HealthComponent = dummy.health_component
			if health != null and not health.health_depleted.is_connected(_on_training_dummy_health_depleted):
				health.health_depleted.connect(_on_training_dummy_health_depleted.bind(dummy))
	if _player_1 != null and is_instance_valid(_player_1):
		var health: HealthComponent = _player_1.health_component
		if health != null and not health.health_depleted.is_connected(_on_training_player_health_depleted):
			health.health_depleted.connect(_on_training_player_health_depleted)


func _on_training_dummy_health_depleted(dummy: Player) -> void:
	if dummy != null and dummy.health_component != null and dummy.health_component.health > 0:
		return
	var dummy_id: int = dummy.get_instance_id()
	if _training_dummy_respawning.get(dummy_id, false):
		return
	_training_dummy_respawning[dummy_id] = true
	await get_tree().create_timer(GameSettings.PLAYER_RESPAWN_DELAY).timeout
	if not is_inside_tree():
		return
	_training_dummy_respawning.erase(dummy_id)
	if dummy != null and is_instance_valid(dummy):
		var dummy_index: int = maxi(_dummy_players.find(dummy), 0)
		dummy.global_position = _get_dummy_spawn_position(dummy_index)
		if dummy.ai_brain != null:
			dummy.ai_brain.reset_home()
		dummy.health_component.heal(dummy.health_component.max_health)
		dummy.set_eliminated(false)
		dummy.velocity = Vector2.ZERO
		_spawn_respawn_feedback(dummy)


func _on_training_player_health_depleted() -> void:
	if _player_1 != null and _player_1.health_component != null and _player_1.health_component.health > 0:
		return
	_heal_and_respawn_after_delay()


func _remove_offline_second_player() -> void:
	if _player_2 == null:
		return
	var removed_player: Player = _player_2
	_player_2 = null
	remove_child(removed_player)
	removed_player.queue_free()


func _configure_steam_players() -> void:
	_configure_common_player(_player_1, 1)
	_configure_common_player(_player_2, 2)

	var local_slot: int = NetworkSession.local_player_slot
	var remote_slot: int = GameSettings.PLAYER_TWO_SLOT if local_slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_ONE_SLOT

	_local_player = _get_player_by_slot(local_slot)
	var remote_player: Player = _get_player_by_slot(remote_slot)

	if _local_player != null:
		_configure_local_player(
			_local_player,
			local_slot,
			GameSettings.INPUT_P1_MOVE_LEFT,
			GameSettings.INPUT_P1_MOVE_RIGHT,
			GameSettings.INPUT_P1_JUMP,
			GameSettings.INPUT_P1_SHOOT,
			GameSettings.INPUT_P1_BLOCK,
			true
		)

	if remote_player != null:
		remote_player.configure_remote_control(remote_slot)
		remote_player.remove_from_group(GameSettings.LOCAL_PLAYERS_GROUP)
	_apply_online_player_colors()


func _configure_local_player(player: Player, slot: int, move_left: StringName, move_right: StringName, jump: StringName, shoot: StringName, block: StringName, allow_shoot: bool) -> void:
	_configure_common_player(player, slot)
	player.configure_local_control(slot, move_left, move_right, jump, shoot, block, allow_shoot)
	player.add_to_group(GameSettings.LOCAL_PLAYERS_GROUP)


func _configure_common_player(player: Player, slot: int) -> void:
	player.player_slot = slot
	player.add_to_group(GameSettings.PLAYERS_GROUP)
	player.remove_from_group(GameSettings.LOCAL_PLAYERS_GROUP)


func get_player_by_slot(slot: int) -> Player:
	return _get_player_by_slot(slot)


func get_local_player() -> Player:
	return _local_player


func get_score_for_slot(slot: int) -> int:
	return int(_offline_score.get(slot, 0))


func is_match_over() -> bool:
	if NetworkSession.uses_set_flow():
		return OnlineMatch.phase == GameSettings.MATCH_PHASE_FINAL
	return _offline_match_over


func get_winner_slot() -> int:
	if not _offline_match_over:
		return 0
	if int(_offline_score[GameSettings.PLAYER_ONE_SLOT]) >= get_wins_needed():
		return GameSettings.PLAYER_ONE_SLOT
	if int(_offline_score[GameSettings.PLAYER_TWO_SLOT]) >= get_wins_needed():
		return GameSettings.PLAYER_TWO_SLOT
	return 0


func get_projectiles_root() -> Node2D:
	return _projectiles


## The last round's knocked-out body and whatever still smokes or sparks does not belong in the next one.
func _clear_transient_fx() -> void:
	for effect in get_tree().get_nodes_in_group(GameJuice.TRANSIENT_FX_GROUP):
		effect.queue_free()


func respawn_players() -> void:
	_clear_transient_fx()
	if _kill_cam != null:
		_kill_cam.on_round_reset()
	_set_spawn_positions()
	_player_1.reset_research_round_state()
	_player_1.reset_network_state_to_current_transform()
	_player_1.set_eliminated(false)
	_player_1.set_controls_enabled(true)
	_player_1.velocity = Vector2.ZERO
	_spawn_respawn_feedback(_player_1)
	if NetworkSession.is_training():
		for dummy in _dummy_players:
			if dummy != null and is_instance_valid(dummy):
				dummy.reset_research_round_state()
				dummy.reset_network_state_to_current_transform()
				dummy.set_eliminated(false)
				dummy.velocity = Vector2.ZERO
	elif _has_player_two():
		_player_2.reset_research_round_state()
		_player_2.reset_network_state_to_current_transform()
		_player_2.set_eliminated(false)
		_player_2.set_controls_enabled(true)
		_player_2.velocity = Vector2.ZERO
		_spawn_respawn_feedback(_player_2)


## A duel round starts within a shot of the rival, on another level of the map every round. Both peers of an
## online match count the same rounds, so they agree on the spot without sending it.
func _duel_start(slot: int) -> Vector2:
	var marker: StringName = GameSettings.PLAYER_ONE_SPAWN_MARKER if slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_TWO_SPAWN_MARKER
	var fallback: Vector2 = GameSettings.PLAYER_ONE_SPAWN if slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_TWO_SPAWN
	var profile: MapProfile = MapProfile.current(get_tree())
	var bounds_node: Node = get_tree().get_first_node_in_group(GameSettings.MAP_BOUNDS_GROUP)
	if profile == null or profile.duel_starts.is_empty() or bounds_node == null:
		return _get_spawn_position(marker, fallback)
	var played: int = get_score_for_slot(GameSettings.PLAYER_ONE_SLOT) + get_score_for_slot(GameSettings.PLAYER_TWO_SLOT)
	if NetworkSession.uses_set_flow():
		played = int(OnlineMatch.match_points.get(GameSettings.PLAYER_ONE_SLOT, 0)) + int(OnlineMatch.match_points.get(GameSettings.PLAYER_TWO_SLOT, 0)) + OnlineMatch.small_round_number - 1
	var spot: Vector2 = profile.duel_starts[posmod(played, profile.duel_starts.size())]
	if slot == GameSettings.PLAYER_TWO_SLOT:
		spot.x = (bounds_node.bounds as Rect2).get_center().x * 2.0 - spot.x
	return spot


func _set_spawn_positions() -> void:
	_player_1.global_position = _duel_start(GameSettings.PLAYER_ONE_SLOT) if _has_player_two() and not NetworkSession.is_training() else _get_spawn_position(GameSettings.PLAYER_ONE_SPAWN_MARKER, GameSettings.PLAYER_ONE_SPAWN)
	_player_1.last_dir = GameSettings.PLAYER_ONE_START_FACING
	if NetworkSession.is_training():
		for i in range(_dummy_players.size()):
			var dummy: Player = _dummy_players[i]
			if dummy == null or not is_instance_valid(dummy):
				continue
			dummy.global_position = _get_dummy_spawn_position(i)
			dummy.last_dir = GameSettings.PLAYER_TWO_START_FACING
			if dummy.ai_brain != null:
				dummy.ai_brain.reset_home()
	elif _has_player_two():
		_player_2.global_position = _duel_start(GameSettings.PLAYER_TWO_SLOT)
		_player_2.last_dir = GameSettings.PLAYER_TWO_START_FACING
		if _player_2.ai_brain != null:
			_player_2.ai_brain.reset_home()


func _get_dummy_spawn_position(index: int) -> Vector2:
	var marker: Node = find_child("DummySpawn%d" % (index + 1), true, false)
	if marker is Node2D:
		return (marker as Node2D).global_position
	return Vector2(
		GameSettings.PLAYER_ONE_SPAWN.x + GameSettings.TRAINING_DUMMY_SPAWN_OFFSET_X * float(index + 1),
		GameSettings.TRAINING_DUMMY_SPAWN_Y
	)


func _get_spawn_position(marker_name: StringName, fallback_position: Vector2) -> Vector2:
	var marker: Node = find_child(str(marker_name), true, false)
	if marker is Node2D:
		return (marker as Node2D).global_position
	return fallback_position


func _apply_camera_bounds() -> void:
	var bounds_node: Node = get_tree().get_first_node_in_group(GameSettings.MAP_BOUNDS_GROUP)
	var bounds: Rect2 = _camera_bounds
	if bounds_node != null:
		var b: Variant = bounds_node.bounds
		if b is Rect2:
			bounds = b

	_camera_bounds = bounds
	_camera.bounds = bounds


func _get_camera_target_x() -> float:
	if (NetworkSession.is_steam_match_active() or NetworkSession.is_bot_duel()) and _local_player != null:
		var wide: float = lerpf(_get_map_center_x(), _local_player.global_position.x, GameSettings.CAMERA_PLAYER_FOCUS)
		return lerpf(wide, _duel_center().x, _duel_closeness())

	if NetworkSession.is_training():
		return lerpf(_local_player.global_position.x, _duel_center().x, _duel_closeness())

	if not _has_player_two():
		return _player_1.global_position.x

	return (_player_1.global_position.x + _player_2.global_position.x) * 0.5


func _get_camera_target_y() -> float:
	var anchor: Player = _local_player if _local_player != null and is_instance_valid(_local_player) else _player_1
	if anchor == null or anchor.is_eliminated():
		return lerpf(GameSettings.CAMERA_Y, _duel_center().y, _duel_closeness())
	var wide: float = GameSettings.CAMERA_Y + (anchor.global_position.y - GameSettings.CAMERA_Y) * GameSettings.CAMERA_VERTICAL_FOLLOW
	return lerpf(wide, _duel_center().y, _duel_closeness())


## How closely both fighters fit one frame decides how close the camera comes: the zoom that shows the pair
## with room to aim around them, never wider than the whole board and never tighter than CAMERA_CLOSE_ZOOM.
## It holds still for small changes, so the world does not breathe under the crosshair.
func _update_duel_zoom() -> void:
	var board: float = _board_fit_zoom()
	if _duel_zoom <= 0.0:
		_duel_zoom = board
	var rival: Node2D = _get_camera_rival()
	var wanted: float = board
	if rival != null:
		var gap: Vector2 = (rival.global_position - _local_player.global_position).abs()
		var view: Vector2 = get_viewport_rect().size
		var padding: Vector2 = GameSettings.CAMERA_DUEL_PADDING
		wanted = clampf(minf(view.x / (gap.x + padding.x), view.y / (gap.y + padding.y)), board, GameSettings.CAMERA_CLOSE_ZOOM)
	elif _kill_focus_timer > 0.0 or _round_intro_running:
		return
	# Out at once when the pair no longer fits, in only once the gain is worth the move.
	if wanted < _duel_zoom or wanted > _duel_zoom * GameSettings.CAMERA_ZOOM_IN_STEP or is_equal_approx(wanted, board):
		_duel_zoom = wanted


## 0 while the pair is too far apart for one frame (the view follows the own fighter), 1 once it is framed.
func _duel_closeness() -> float:
	return smoothstep(0.0, 0.22, _duel_zoom - _board_fit_zoom()) if _get_camera_rival() != null else 0.0


## Between the fighters, leaning towards the player's own.
func _duel_center() -> Vector2:
	var rival: Node2D = _get_camera_rival()
	if rival == null:
		return _local_player.global_position if _local_player != null else Vector2(_get_map_center_x(), GameSettings.CAMERA_Y)
	return _local_player.global_position.lerp(rival.global_position, 0.44) + Vector2(0.0, GameSettings.CAMERA_DUEL_LIFT)


## The fighter the view shares its frame with. Once knocked out, that is the body flying off.
func _get_camera_rival() -> Node2D:
	if _local_player == null or not is_instance_valid(_local_player) or _local_player.is_eliminated():
		return null
	if NetworkSession.is_training():
		var nearest: Player = null
		for dummy in _dummy_players:
			if dummy == null or not is_instance_valid(dummy) or dummy.is_eliminated():
				continue
			if nearest == null or dummy.global_position.distance_squared_to(_local_player.global_position) < nearest.global_position.distance_squared_to(_local_player.global_position):
				nearest = dummy
		return nearest
	var rival: Player = _player_2 if _local_player == _player_1 else _player_1
	if rival == null or not is_instance_valid(rival):
		return null
	if rival.is_eliminated():
		return _get_fallen_body()
	return rival if rival.visible else null


func _get_fallen_body() -> FighterWreck:
	var wreck: FighterWreck = get_tree().get_first_node_in_group(FighterWreck.GROUP) as FighterWreck
	return wreck if wreck != null and wreck.visible and not wreck.is_queued_for_deletion() else null


func _get_camera_look_ahead() -> Vector2:
	if _local_player == null or not is_instance_valid(_local_player) or _local_player.is_eliminated():
		return Vector2.ZERO
	if _local_player.control_mode != GameSettings.CONTROL_LOCAL:
		return Vector2.ZERO
	# With a mouse the camera must not chase the cursor: that slides the world under a still cursor and
	# drags the aim point with it. Only the stick (aim relative to the player) gets a look-ahead.
	if not InputDevice.using_gamepad:
		return Vector2.ZERO
	var to_aim: Vector2 = _local_player.get_aim_world_position() - _local_player.global_position
	var reach: float = clampf(to_aim.length() / 420.0, 0.0, 1.0)
	return to_aim.normalized() * GameCamera.LOOK_AHEAD_DISTANCE * reach * Vector2(1.0, 0.55)


func _get_camera_target_zoom() -> float:
	if NetworkSession.is_steam_match_active() or NetworkSession.is_training() or NetworkSession.is_bot_duel():
		_update_duel_zoom()
		return _duel_zoom

	if not _has_player_two():
		return GameSettings.CAMERA_MAX_ZOOM

	var player_distance: float = absf(_player_1.global_position.x - _player_2.global_position.x)
	var desired_world_width: float = maxf(
		player_distance + GameSettings.CAMERA_DUEL_PADDING_X,
		get_viewport_rect().size.x
	)
	var target_zoom: float = get_viewport_rect().size.x / desired_world_width
	return clampf(target_zoom, GameSettings.CAMERA_MIN_ZOOM, GameSettings.CAMERA_MAX_ZOOM)


## Zoom at which the whole board height fills the view with only a thin margin of sky and abyss.
func _board_fit_zoom() -> float:
	var visible_height: float = _camera_bounds.size.y + GameSettings.CAMERA_BOARD_MARGIN_Y * 2.0
	return clampf(get_viewport_rect().size.y / maxf(visible_height, 1.0), GameSettings.CAMERA_MIN_ZOOM, GameSettings.CAMERA_MAX_ZOOM)


func _get_map_center_x() -> float:
	return _camera_bounds.position.x + _camera_bounds.size.x * 0.5


func _connect_offline_health() -> void:
	_player_1.health_component.health_depleted.connect(_on_offline_health_depleted.bind(1))
	if _has_player_two():
		_player_2.health_component.health_depleted.connect(_on_offline_health_depleted.bind(2))


func _on_offline_health_depleted(slot: int) -> void:
	if _offline_match_over:
		return
	var depleted_player: Player = _get_player_by_slot(slot)
	if depleted_player != null and depleted_player.health_component != null:
		if depleted_player.health_component.health > 0:
			return

	if not _has_player_two():
		_heal_and_respawn_after_delay()
		return

	if _round_decided:
		return
	_round_decided = true
	var source_slot: int = GameSettings.PLAYER_TWO_SLOT if slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_ONE_SLOT
	_offline_score[source_slot] = _offline_score[source_slot] + 1
	_track_round(source_slot, describe_kill(slot), get_wins_needed() - 1, get_score_for_slot(GameSettings.PLAYER_TWO_SLOT))
	point_awarded.emit(source_slot)

	if _offline_score[source_slot] >= get_wins_needed():
		_offline_match_over = true
		_clear_projectiles()
		_set_player_controls_enabled(false)
		_report_match_result(source_slot)
		match_finished.emit(source_slot)
		return

	_set_player_controls_enabled(false)
	_heal_and_respawn_after_delay()


func _heal_and_respawn() -> void:
	_round_decided = false
	_player_1.health_component.heal(_player_1.health_component.max_health)
	if NetworkSession.is_training():
		for dummy in _dummy_players:
			if dummy != null and is_instance_valid(dummy):
				dummy.health_component.heal(dummy.health_component.max_health)
	elif _has_player_two():
		_player_2.health_component.heal(_player_2.health_component.max_health)
	respawn_players()


func _heal_and_respawn_after_delay() -> void:
	await get_tree().create_timer(GameSettings.PLAYER_RESPAWN_DELAY, false, false, true).timeout
	if not is_inside_tree():
		return
	_clear_projectiles()
	_heal_and_respawn()
	if NetworkSession.is_bot_duel():
		_start_round_intro(GameSettings.ROUND_INTRO_SECONDS)


func _get_player_by_slot(slot: int) -> Player:
	if slot == GameSettings.PLAYER_ONE_SLOT:
		return _player_1
	if slot == GameSettings.PLAYER_TWO_SLOT and _has_player_two():
		return _player_2
	for dummy in _dummy_players:
		if dummy != null and is_instance_valid(dummy) and dummy.player_slot == slot:
			return dummy
	return null


func _connect_set_flow_health() -> void:
	for slot in [GameSettings.PLAYER_ONE_SLOT, GameSettings.PLAYER_TWO_SLOT]:
		var player: Player = _get_player_by_slot(slot)
		if player != null:
			player.health_component.health_depleted.connect(_on_set_flow_health_depleted.bind(slot))


func _on_set_flow_health_depleted(slot: int) -> void:
	var player: Player = _get_player_by_slot(slot)
	if player == null or player.health_component.health > 0 or not OnlineMatch.is_playing_set():
		return
	var winner_slot: int = GameSettings.PLAYER_TWO_SLOT if slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_ONE_SLOT
	OnlineMatch.record_kill(winner_slot)


func _on_online_phase_changed(next_phase: StringName) -> void:
	if next_phase == GameSettings.MATCH_PHASE_PLAYING_SET:
		_prepare_online_round()
	elif next_phase == GameSettings.MATCH_PHASE_KILL_BANNER:
		_set_player_controls_enabled(false)
		_track_set_flow_round()
	elif next_phase == GameSettings.MATCH_PHASE_FINAL:
		_clear_projectiles()
		_set_player_controls_enabled(false)
		_report_match_result(OnlineMatch.final_winner_slot)


## In sets the rival is on match point one kill away from the set that decides it.
func _track_set_flow_round() -> void:
	var rival: int = GameSettings.PLAYER_TWO_SLOT if NetworkSession.local_player_slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_ONE_SLOT
	var deciding: bool = int(OnlineMatch.match_points.get(rival, 0)) >= GameSettings.ONLINE_MATCH_SET_WINS_TO_WIN - 1
	var kills: int = int(OnlineMatch.set_kills.get(rival, 0)) if deciding else 0
	_track_round(OnlineMatch.last_winner_slot, OnlineMatch.last_kill, GameSettings.ONLINE_SET_KILLS_TO_WIN - 1, kills)


## What Steam friends see while this match runs.
func _announce_presence() -> void:
	var mode: String = "Offline"
	if NetworkSession.is_steam_match_active():
		mode = "Online duel"
	elif NetworkSession.is_training():
		mode = "Sandbox"
	elif NetworkSession.is_bot_duel():
		mode = "Versus bot"
	SteamService.set_presence("%s · %s" % [mode, WorldCatalog.display_name(WorldCatalog.active_world_id())])


## Tells Steam how the match ended for the local player (achievements and stats).
func _report_match_result(winner_slot: int) -> void:
	if winner_slot == 0:
		return
	var local_slot: int = NetworkSession.local_player_slot
	var loser_slot: int = GameSettings.PLAYER_TWO_SLOT if winner_slot == GameSettings.PLAYER_ONE_SLOT else GameSettings.PLAYER_ONE_SLOT
	var difficulty: int = UserSettings.get_int(UserSettings.BOT_DIFFICULTY) if NetworkSession.is_bot_duel() else -1
	var loser_points: int = int(OnlineMatch.match_points.get(loser_slot, 0)) if NetworkSession.uses_set_flow() else get_score_for_slot(loser_slot)
	if _career != null:
		_career.match_ended(winner_slot == local_slot, difficulty, WorldCatalog.active_world_id())
	SteamService.report_match_result(winner_slot == local_slot, difficulty, WorldCatalog.active_world_id(), loser_points == 0)


func _on_online_state_changed() -> void:
	_apply_online_player_colors()


func _prepare_online_round() -> void:
	_clear_projectiles()
	_heal_players()
	respawn_players()
	_set_player_controls_enabled(true)
	_apply_online_player_colors()
	if NetworkSession.is_bot_shop_duel():
		_set_player_controls_enabled(false)
		_start_round_intro.call_deferred(GameSettings.MATCH_INTRO_SECONDS if OnlineMatch.small_round_number <= 1 else GameSettings.ROUND_INTRO_SECONDS)


func _set_player_controls_enabled(enabled: bool) -> void:
	_player_1.set_controls_enabled(enabled)
	if _has_player_two():
		_player_2.set_controls_enabled(enabled)


func _heal_players() -> void:
	_player_1.health_component.heal(_player_1.health_component.max_health)
	if _has_player_two():
		_player_2.health_component.heal(_player_2.health_component.max_health)


func _clear_projectiles() -> void:
	for child in _projectiles.get_children():
		child.queue_free()


func _apply_online_player_colors() -> void:
	_player_1.set_player_color(OnlineMatch.get_player_color_id(GameSettings.PLAYER_ONE_SLOT))
	if _has_player_two():
		_player_2.set_player_color(OnlineMatch.get_player_color_id(GameSettings.PLAYER_TWO_SLOT))


func _spawn_respawn_feedback(player: Player) -> void:
	if player == null:
		return
	var tint: Color = player.get_visual_tint()
	var spawn_position: Vector2 = player.global_position + Vector2(0.0, player.hover_dist - 4.0)
	GameJuice.spawn_burst(&"spawn", spawn_position, Vector2.UP, tint)
	AudioDirector.play_at(&"spawn", player.global_position, 0.75)
	GameJuice.shake(GameSettings.PLAYER_SPAWN_SHAKE_STRENGTH, GameSettings.PLAYER_SPAWN_SHAKE_TIME)


func _spawn_initial_feedback() -> void:
	if NetworkSession.is_training():
		_spawn_respawn_feedback(_player_1)
		return
	_spawn_respawn_feedback(_player_1)
	if _has_player_two():
		_spawn_respawn_feedback(_player_2)


func _has_player_two() -> bool:
	return _player_2 != null and is_instance_valid(_player_2)
