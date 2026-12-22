class_name GameSettings
extends RefCounted

## Game-wide constants: slots, groups, input actions, tuning for players, guns, projectiles, borders and
## the network protocol.

const PLAYER_ONE_SLOT: int = 1
const PLAYER_TWO_SLOT: int = 2

const GAME_WORLD_GROUP: StringName = &"game_world"
const PLAYERS_GROUP: StringName = &"players"
const LOCAL_PLAYERS_GROUP: StringName = &"local_players"
const MAP_BOUNDS_GROUP: StringName = &"map_bounds"
const PLAYER_ONE_SPAWN_MARKER: StringName = &"Spawn1"
const PLAYER_TWO_SPAWN_MARKER: StringName = &"Spawn2"

const PLAYER_ONE_SPAWN: Vector2 = Vector2(200.0, 480.0)
const PLAYER_TWO_SPAWN: Vector2 = Vector2(1100.0, 480.0)
const PLAYER_ONE_START_FACING: float = 1.0
const PLAYER_TWO_START_FACING: float = -1.0
const MATCH_WINS_NEEDED: int = 2
const BOT_MATCH_WINS_NEEDED: int = 5
const MATCH_INTRO_SECONDS: float = 2.6
const ROUND_INTRO_SECONDS: float = 1.3
const ONLINE_SET_KILLS_TO_WIN: int = 2
const ONLINE_MATCH_SET_WINS_TO_WIN: int = 5
const POINT_TRANSITION_SECONDS: float = 2.5
const ONLINE_KILL_BANNER_SECONDS: float = POINT_TRANSITION_SECONDS
const ONLINE_INTERMISSION_SECONDS: float = 60.0
const ONLINE_LOCKER_COUNTDOWN_SECONDS: float = 3.0
const START_WITH_ALL_ARMOR_ITEMS: bool = false
const START_WITH_ALL_WEAPON_EXTENSIONS: bool = false
const COIN_DAMAGE_STEP: int = 10
const COIN_SURVIVAL_STEP_SECONDS: float = 8.0
const COIN_BLOCK_DAMAGE_STEP: int = 20
const COIN_BLOCK_REWARD: int = 2
const COIN_FIRST_HIT_REWARD: int = 10
const SHOP_MIN_PRICE: int = 8
const SHOP_MAX_PRICE: int = 26
## New offers for the whole shop: the first restock of an intermission, and what each further one adds.
const SHOP_RESTOCK_COST: int = 3
const SHOP_RESTOCK_COST_STEP: int = 2
const EXTENSION_MAX_MARK: int = 3
const EXTENSION_MERGE_MK2_COST: int = 12
const EXTENSION_MERGE_MK3_COST: int = 20
const ARMOR_MERGE_MK2_COST: int = EXTENSION_MERGE_MK2_COST
const ARMOR_MERGE_MK3_COST: int = EXTENSION_MERGE_MK3_COST
const ONLINE_DEFAULT_LOCAL_COLOR: StringName = &"blue"
const ONLINE_DEFAULT_REMOTE_COLOR: StringName = &"red"
const MATCH_PHASE_LOCKER: StringName = &"locker"
const MATCH_PHASE_PLAYING_SET: StringName = &"playing_set"
const MATCH_PHASE_KILL_BANNER: StringName = &"kill_banner"
const MATCH_PHASE_INTERMISSION: StringName = &"intermission"
const MATCH_PHASE_FINAL: StringName = &"final"
const CAMERA_FOLLOW_SPEED: float = 5.0
const CAMERA_ZOOM_SPEED: float = 4.5
const CAMERA_MIN_ZOOM: float = 0.64
const CAMERA_MAX_ZOOM: float = 1.0
const CAMERA_ONLINE_ZOOM: float = 0.86
## Sky/abyss margin kept visible above and below the board.
const CAMERA_BOARD_MARGIN_Y: float = 22.0
## How strongly the duel camera follows the local player versus the map centre.
const CAMERA_PLAYER_FOCUS: float = 0.72
const CAMERA_DUEL_PADDING_X: float = 420.0
## The close duel view: how near the camera comes, the room (px) kept around the pair, how much closer it
## has to get before it moves in, and how far it sits above the pair.
const CAMERA_CLOSE_ZOOM: float = 1.7
const CAMERA_DUEL_PADDING: Vector2 = Vector2(480.0, 330.0)
const CAMERA_ZOOM_IN_STEP: float = 1.1
const CAMERA_DUEL_LIFT: float = -26.0
const CAMERA_Y: float = 360.0
const CAMERA_VERTICAL_FOLLOW: float = 0.22
const DEFAULT_MAP_BOUNDS: Rect2 = Rect2(0.0, 0.0, 2262.0, 720.0)
const DEFAULT_WORLD_SNAPSHOT_RATE: float = 8.0

const STEAM_APP_ID: int = 4714540
const STEAM_INIT_OK: int = 0
const STEAM_LOBBY_CREATE_OK: int = 1
const STEAM_OFFLINE_NAME: String = "Offline"
const STEAM_NOT_INITIALIZED_MESSAGE: String = "Steam not initialized"
const STEAM_CONNECT_LOBBY_ARG: String = "+connect_lobby"

const NETWORK_MODE_OFFLINE: StringName = &"offline"
const NETWORK_MODE_HOST: StringName = &"host"
const NETWORK_MODE_CLIENT: StringName = &"client"
const NETWORK_MODE_TRAINING: StringName = &"training"
const NETWORK_MODE_BOT: StringName = &"bot"
const NETWORK_PROTOCOL_VERSION: int = 2
const NETWORK_GAME_KEY: String = "blastfront"
const NETWORK_GAME_VERSION: String = "1"
const NETWORK_LOBBY_MODE: String = "friend_invite"
const NETWORK_LOBBY_MAX_MEMBERS: int = 2
const NETWORK_CHANNEL_CONTROL: int = 0
const NETWORK_CHANNEL_STATE: int = 1
const NETWORK_CHANNEL_EVENTS: int = 2
const NETWORK_DEFAULT_CHANNEL: int = -1
const NETWORK_PACKET_READ_LIMIT: int = 24
const NETWORK_STATE_PACKET_READ_LIMIT: int = 64
const NETWORK_PLAYER_STATE_RATE: float = 20.0
const NETWORK_PLAYER_HEARTBEAT_RATE: float = 5.0
const NETWORK_PLAYER_POSITION_EPSILON: float = 1.5
const NETWORK_PLAYER_VELOCITY_EPSILON: float = 8.0
const NETWORK_PLAYER_AIM_EPSILON: float = 3.0
const NETWORK_SHOT_SPAWN_TOLERANCE: float = 180.0
const NETWORK_FIRST_PROJECTILE_ID: int = 1
const NETWORK_LAST_SHOT_INITIAL_TIME: float = -1000000.0

const MODULE_BLOCK: StringName = &"block"
const MODULE_COMBAT: StringName = &"combat"
const MODULE_MOVEMENT: StringName = &"movement"
const MODULE_PLAYER: StringName = &"player"
const MODULE_PROJECTILE: StringName = &"projectile"
const MODULE_TIME: StringName = &"time"
const MODULE_WORLD: StringName = &"world"

const PACKET_BLOCK_STARTED: StringName = &"block_started"
const PACKET_BLOCK_ENDED: StringName = &"block_ended"
const PACKET_BLOCK_STATE: StringName = &"block_state"
const PACKET_HEALTH_CHANGED: StringName = &"health_changed"
const PACKET_STATUS_EFFECT_APPLIED: StringName = &"status_effect_applied"
const PACKET_PLAYER_HIT: StringName = &"player_hit"
const PACKET_PLAYER_SNAPSHOT: StringName = &"player_snapshot"
const PACKET_PROJECTILE_DESPAWNED: StringName = &"projectile_despawned"
const PACKET_PROJECTILE_SNAPSHOT: StringName = &"projectile_snapshot"
const PACKET_PROJECTILE_SPAWNED: StringName = &"projectile_spawned"
const PACKET_SHOT_REQUEST: StringName = &"shot_request"
const PACKET_WORLD_SNAPSHOT: StringName = &"world_snapshot"
const PACKET_WORLD_EVENT: StringName = &"world_event"
const PACKET_ONLINE_MATCH_STATE: StringName = &"online_match_state"
const PACKET_ONLINE_PLAYER_COLOR: StringName = &"online_player_color"
const PACKET_ONLINE_EXTENSION_LOADOUT: StringName = &"online_extension_loadout"
const PACKET_ONLINE_ARMOR_LOADOUT: StringName = &"online_armor_loadout"
const PACKET_ONLINE_LOCKER_READY: StringName = &"online_locker_ready"
const PACKET_ONLINE_INTERMISSION_READY: StringName = &"online_intermission_ready"
const PACKET_ONLINE_LOCKER_PLAYER_STATE: StringName = &"online_locker_player_state"
const PACKET_ONLINE_COIN_SPEND: StringName = &"online_coin_spend"
const PACKET_ONLINE_RESEARCH_PROFILE: StringName = &"online_research_profile"
const PACKET_ONLINE_COIN_ADD: StringName = &"online_coin_add"
const PACKET_RESEARCH_QUEST_STATE: StringName = &"research_quest_state"
const PACKET_RESEARCH_QUEST_EVENT: StringName = &"research_quest_event"
const PACKET_RESEARCH_POINTS_AWARDED: StringName = &"research_points_awarded"
const PACKET_AIRDROP_STATE: StringName = &"airdrop_state"
const PACKET_DASH: StringName = &"dash"
const PACKET_DASH_SHOCKWAVE: StringName = &"dash_shockwave"
const PACKET_KNOCKBACK: StringName = &"knockback"
const PACKET_TIME_CAST_REQUEST: StringName = &"time_cast_request"
const PACKET_TIME_CAST: StringName = &"time_cast"

const CONTROL_LOCAL: StringName = &"local"
const CONTROL_REMOTE: StringName = &"remote"
const CONTROL_AI: StringName = &"ai"

const INPUT_P1_MOVE_LEFT: StringName = &"p1_move_left"
const INPUT_P1_MOVE_RIGHT: StringName = &"p1_move_right"
const INPUT_P1_JUMP: StringName = &"p1_jump"
const INPUT_P1_SHOOT: StringName = &"p1_shoot"
const INPUT_P1_BLOCK: StringName = &"p1_block"
const INPUT_P1_RELOAD: StringName = &"p1_reload"
const INPUT_P1_TIME_CONTROL: StringName = &"p1_time_control"
const INPUT_P1_DASH: StringName = &"p1_dash"
const INPUT_P1_MOVE_DOWN: StringName = &"p1_move_down"
const INPUT_PAUSE: StringName = &"pause"
const INPUT_P2_MOVE_LEFT: StringName = &"p2_move_left"
const INPUT_P2_MOVE_RIGHT: StringName = &"p2_move_right"
const INPUT_P2_JUMP: StringName = &"p2_jump"
const INPUT_P2_SHOOT: StringName = &"p2_shoot"
const INPUT_P2_BLOCK: StringName = &"p2_block"

const DEFAULT_MAX_HEALTH: int = 100
const MIN_MAX_HEALTH: int = 1
const PROJECTILE_DAMAGE: int = 25

const PLAYER_GRAVITY: float = 1350.0
const PLAYER_WALL_SLIDE_SPEED: float = 80.0
const PLAYER_AIR_SPEED: float = 120.0
const PLAYER_SPEED: float = 250.0
const PLAYER_GROUND_ACCELERATION: float = 6000.0
const PLAYER_GROUND_FRICTION: float = 5500.0
const PLAYER_AIR_ACCELERATION: float = 3000.0
const PLAYER_AIR_FRICTION: float = 1000.0
const PLAYER_FALL_GRAVITY_MULTIPLIER: float = 1.5
const PLAYER_LOW_JUMP_GRAVITY_MULTIPLIER: float = 2.5
const PLAYER_WALL_GRAVITY_MULTIPLIER: float = 0.55
const PLAYER_JUMP_VELOCITY: float = 500.0
const PLAYER_COYOTE_TIME: float = 0.12
const PLAYER_JUMP_BUFFER_TIME: float = 0.12
const PLAYER_WALL_COYOTE_TIME: float = 0.15
const PLAYER_MAX_FALL_SPEED: float = 720.0
const PLAYER_WALL_JUMP_VELOCITY: Vector2 = Vector2(320.0, -500.0)
const PLAYER_HOVER_DISTANCE: float = 24.0
const PLAYER_HOVER_SNAP_SPEED: float = 30.0
const PLAYER_EDGE_SLIDE_SPEED: float = 200.0
## Dash (Movement research): a flat burst of PLAYER_DASH_SPEED for PLAYER_DASH_TIME (~150 px), leaving at a
## little over run speed. Protection outlasts the burst by a short grace so a shot landing on the last
## frame still misses; the shockwave at the end throws the nearest enemies away from the dasher.
const PLAYER_DASH_SPEED: float = 880.0
const PLAYER_DASH_TIME: float = 0.17
const PLAYER_DASH_EXIT_SPEED_RATIO: float = 1.15
const PLAYER_DASH_BUFFER_TIME: float = 0.1
const PLAYER_DASH_PROTECTION_GRACE: float = 0.06
const PLAYER_DASH_SHOCKWAVE_RADIUS: float = 96.0
const PLAYER_DASH_SHOCKWAVE_KNOCKBACK: Vector2 = Vector2(470.0, -290.0)
const PLAYER_DASH_SHOCKWAVE_STUN: float = 0.16
## Sliding (Movement research): the body drops to PLAYER_SLIDE_HOVER above the floor with a flat capsule
## of PLAYER_SLIDE_RADIUS, so its top sits ~17 px up and a round at standing height (~24 px up) passes over.
## Under a ceiling too low to stand the slide turns into a crawl until there is room.
const PLAYER_SLIDE_HOVER: float = 10.0
const PLAYER_SLIDE_RADIUS: float = 7.0
const PLAYER_SLIDE_CRAWL_SPEED: float = 110.0
const PLAYER_SLIDE_BUFFER_TIME: float = 0.1
## Shortest gap between two slides, so nobody stays low for good by chaining them.
const PLAYER_SLIDE_LOCKOUT: float = 0.3
const PLAYER_SLIDE_STEER_ACCELERATION: float = 2400.0
## Mk III jump out of a slide: the slide's speed carries into the air and fades at this rate (px/s²).
const PLAYER_SLIDE_CARRY_DECAY: float = 260.0
## Wall Jumps Mk III: holding into a wall hangs there this long before the slide starts.
const PLAYER_WALL_CLING_TIME: float = 0.4
## Highest lip a dash climbs instead of stopping at it.
const PLAYER_DASH_STEP_HEIGHT: float = 18.0
## Ground Slam (Movement research): the beat the body hangs before the dive, the dive's speed, and how long
## after landing a jump still springs off it (Mk III).
const PLAYER_SLAM_HANG_TIME: float = 0.08
const PLAYER_SLAM_SPEED: float = 1250.0
const PLAYER_SLAM_SPRING_WINDOW: float = 0.22
## Air Jump: falling this close (px) above a floor, a jump press waits for the landing instead.
const PLAYER_AIR_JUMP_FLOOR_MARGIN: float = 30.0
## Player bodies are ~30 px round: centres closer than this mean they are stuck inside each other.
const PLAYER_OVERLAP_DISTANCE: float = 22.0
const PLAYER_OVERLAP_PUSH_SPEED: float = 360.0
const PLAYER_FOOT_SPREAD: float = 12.0
const PLAYER_HIP_Y_OFFSET: float = 13.5
const PLAYER_BOUNCE_AMPLITUDE: float = 1.5
const PLAYER_LOOK_AHEAD: float = 0.155
const PLAYER_STEP_TRIGGER: float = 7.5
const PLAYER_STEP_DURATION: float = 0.10
const PLAYER_STEP_ARC_HEIGHT: float = 5.0
const PLAYER_STRIDE_MIN_INTERVAL: float = 0.08
const PLAYER_AIR_FOOT_TUCK_X: float = 10.5
const PLAYER_AIR_FOOT_TUCK_Y: float = 7.5
const PLAYER_REMOTE_INTERPOLATION_SPEED: float = 25.0
const PLAYER_REMOTE_EXTRAPOLATION_SECONDS: float = 0.055
const PLAYER_REMOTE_SNAP_DISTANCE: float = 180.0
const PLAYER_FLOOR_NORMAL_Y_THRESHOLD: float = -0.5
const PLAYER_MIN_VECTOR_LENGTH_SQUARED: float = 0.0001
const PLAYER_REMOTE_AIM_DISTANCE: float = 80.0
const PLAYER_REMOTE_FACING_SPEED_THRESHOLD: float = 1.0
const PLAYER_VISUAL_SPEED_THRESHOLD: float = 20.0
const PLAYER_FLOOR_RAY_MIN_LENGTH: float = 8.0
const PLAYER_EDGE_GAP_MULTIPLIER: float = 1.25
const PLAYER_BOUNCE_SPEED: float = 8.0
const PLAYER_AIR_FOOT_HOVER_MULTIPLIER: float = 0.7
const PLAYER_AIR_FOOT_LERP_SPEED: float = 10.0
const PLAYER_VISUAL_ROTATION_SCALE: float = 0.08
## How far the drawn body leans into a run, on top of the rotation above (which also turns the hitbox).
const PLAYER_BODY_LEAN: float = 0.2
const PLAYER_VISUAL_ROTATION_LERP_SPEED: float = 10.0
const PLAYER_INITIAL_STEP_TIME: float = -1000.0
const PLAYER_BODY_SCALE_LERP_SPEED: float = 14.0
const PLAYER_BODY_PUNCH_RETURN_SPEED: float = 12.0
const PLAYER_HIT_FLASH_TIME: float = 0.16
const PLAYER_HIT_KNOCKBACK_X: float = 115.0
const PLAYER_HIT_KNOCKBACK_Y: float = 72.0
const PLAYER_HIT_SHAKE_STRENGTH: float = 3.2
const PLAYER_HIT_SHAKE_TIME: float = 0.10
const PLAYER_DEATH_SHAKE_STRENGTH: float = 4.8
const PLAYER_DEATH_SHAKE_TIME: float = 0.18
const TRAINING_DUMMY_COUNT: int = 1
const TRAINING_DUMMY_SPAWN_OFFSET_X: float = 300.0
const TRAINING_DUMMY_SPAWN_Y: float = 480.0
const PLAYER_RESPAWN_DELAY: float = POINT_TRANSITION_SECONDS
const PLAYER_SPAWN_SHAKE_STRENGTH: float = 1.2
const PLAYER_SPAWN_SHAKE_TIME: float = 0.08
const PLAYER_RUN_DUST_INTERVAL: float = 0.105
const PLAYER_STEP_SOUND_INTERVAL: float = 0.42
const PLAYER_LAND_EFFECT_MIN_SPEED: float = 190.0
const PLAYER_HEAVY_LAND_EFFECT_SPEED: float = 430.0

const PLAYER_BLOCK_DURATION: float = 0.35
const PLAYER_BLOCK_COOLDOWN: float = 1.15
const PLAYER_BLOCK_BUFFER_TIME: float = 0.16
const PLAYER_BLOCK_CONE_DEGREES: float = 128.0
const PLAYER_BLOCK_REMOTE_COOLDOWN_RATIO: float = 1.0
const PLAYER_HEALING_FIELD_DURATION: float = 2.0

const AIRDROP_WARNING_SECONDS: float = 1.8
const AIRDROP_DROP_DELAY_SECONDS: float = 15.0
const AIRDROP_DESCENT_SECONDS: float = 4.2
const AIRDROP_BASE_CAPTURE_SECONDS: float = 4.0
const AIRDROP_BASE_CAPTURE_RADIUS: float = 92.0
const AIRDROP_BASE_RESEARCH_REWARD: int = 5
const AIRDROP_STATE_RATE: float = 15.0
const AIRDROP_CAPTURE_DECAY_RATE: float = 0.3
const AIRDROP_SPAWN_GROUP: StringName = &"airdrop_spawn"
const PLAYER_BLOCK_FEEDBACK_SHAKE_STRENGTH: float = 1.0
const PLAYER_BLOCK_FEEDBACK_SHAKE_TIME: float = 0.065

const DEFAULT_LIMB_COLOR: Color = Color8(238, 130, 238, 255)

const LEG_UPPER_LENGTH: float = 9.75
const LEG_LOWER_LENGTH: float = 9.0
const LEG_BEZIER_POINTS: int = 10
const LEG_KNEE_SMOOTH: float = 8.0
const LEG_WALL_HIP_X: float = 8.5
const LEG_WALL_FOOT_X: float = 15.5
const LEG_WALL_FOOT_GAP: float = 9.0
const LEG_WALL_MIN_Y_VELOCITY: float = -20.0
const LEG_HIP_OFFSET: float = 4.0
const LEG_HIP_SPREAD_MULTIPLIER: float = 0.4
const LEG_WALL_KNEE_SMOOTH_MULTIPLIER: float = 1.5
const LIMB_REACH_MARGIN: float = 0.5
const IK_MIN_EXTENSION: float = 0.01

const ARM_UPPER_LENGTH: float = 12.5
const ARM_LOWER_LENGTH: float = 12.0
const ARM_SHOULDER_Y: float = -2.0
const ARM_SHOULDER_SPREAD: float = 6.75
const ARM_BEZIER_POINTS: int = 10
const ARM_GUARD_HAND_X: float = 30.0
const ARM_GUARD_HAND_Y: float = 6.5
const ARM_GUARD_FOLLOW_X: float = 4.0
const ARM_GUARD_FOLLOW_Y: float = 5.0
const ARM_SHIELD_ROTATION_OFFSET_DEGREES: float = 0.0
const ARM_BLOCK_HAND_DISTANCE: float = 31.0
const ARM_BLOCK_HAND_LERP_SPEED: float = 24.0

const GUN_ORBIT_RADIUS: float = 30.0
const GUN_AIM_ANGLE_OFFSET_DEGREES: float = 180.0
const GUN_FIRE_INTERVAL: float = 0.5
## A click this close before the gun is ready still fires the moment it is.
const GUN_SHOT_BUFFER_TIME: float = 0.2
## Right-stick aiming places the aim point this far from the player.
const GAMEPAD_AIM_DISTANCE: float = 240.0
const GUN_AUTOMATIC_FIRE: bool = false
const GUN_PROJECTILE_SPEED: float = 1000.0
const GUN_PROJECTILE_GRAVITY: float = 2600.0
const GUN_PROJECTILE_LINEAR_DAMPING: float = 0.0
const GUN_PROJECTILE_MAX_DISTANCE: float = 1400.0
const GUN_RECOIL_DISTANCE: float = 10.0
const GUN_RECOIL_RETURN_SPEED: float = 70.0
const GUN_RECOIL_ROTATION_DEGREES: float = 5.0
const GUN_FIRE_SHAKE_STRENGTH: float = 1.2
const GUN_FIRE_SHAKE_TIME: float = 0.055

const PROJECTILE_MUZZLE_SPEED: float = 1000.0
const PROJECTILE_GRAVITY: float = 2600.0
const PROJECTILE_MAX_DISTANCE: float = 1400.0
const PROJECTILE_LINEAR_DAMPING: float = 0.0
const PROJECTILE_ROTATE_TO_VELOCITY: bool = true
const PROJECTILE_SNAPSHOT_INTERPOLATION: float = 0.6
const PROJECTILE_REMOTE_COLLISION_MASK: int = 0
const PROJECTILE_IMPACT_SHAKE_STRENGTH: float = 0.7
const PROJECTILE_IMPACT_SHAKE_TIME: float = 0.05

const MAP_BORDER_WARN_DISTANCE: float = 50.0
const MAP_BORDER_LINE_LENGTH: float = 60.0
const MAP_BORDER_LINE_THICKNESS: float = 5.0
## Default barrier tint (moonlit green of Verdant Ridge); worlds set their own in MapProfile.border_color.
const MAP_BORDER_COLOR: Color = Color(0.62, 1.0, 0.72)
## Hits flash towards this warm white whatever the world's tint, so they still read as a hit.
const MAP_BORDER_HIT_COLOR: Color = Color(1.0, 0.9, 0.74)
const MAP_BORDER_THICKNESS: float = 24.0
const MAP_BORDER_KNOCKBACK_SPEED: float = 1250.0
const MAP_BORDER_KNOCKBACK_LIFT: float = 380.0
const MAP_BORDER_BOTTOM_KNOCKBACK_SPEED: float = 1500.0
const MAP_BORDER_DAMAGE: int = 50
const MAP_BORDER_HIT_COOLDOWN: float = 0.25
const MAP_BORDER_INITIAL_HIT_TIME: float = -1000.0
const MAP_BORDER_COLLISION_MASK: int = 2
const MAP_BORDER_LINE_Z_INDEX: int = 100
const MAP_BORDER_SIDE_LEFT: StringName = &"left"
const MAP_BORDER_SIDE_RIGHT: StringName = &"right"
const MAP_BORDER_SIDE_TOP: StringName = &"top"
const MAP_BORDER_SIDE_BOTTOM: StringName = &"bottom"

const PLAYER_COLOR_RED: StringName = &"red"
const PLAYER_COLOR_BLUE: StringName = &"blue"
const PLAYER_COLOR_GREEN: StringName = &"green"
const PLAYER_COLOR_YELLOW: StringName = &"yellow"
const PLAYER_COLOR_ORANGE: StringName = &"orange"
const PLAYER_COLOR_PURPLE: StringName = &"purple"
const PLAYER_COLOR_CYAN: StringName = &"cyan"
const PLAYER_COLOR_PINK: StringName = &"pink"
const PLAYER_COLOR_WHITE: StringName = &"white"
const PLAYER_COLOR_CHARCOAL: StringName = &"charcoal"


static func game_config() -> Dictionary:
	return {
		"spawn_left": PLAYER_ONE_SPAWN,
		"spawn_right": PLAYER_TWO_SPAWN,
		"wins_needed": MATCH_WINS_NEEDED,
		"camera_follow_speed": CAMERA_FOLLOW_SPEED,
		"camera_y": CAMERA_Y,
		"snapshot_rate": DEFAULT_WORLD_SNAPSHOT_RATE,
	}


static func default_score() -> Dictionary:
	return {
		PLAYER_ONE_SLOT: 0,
		PLAYER_TWO_SLOT: 0,
	}


static func default_block_state() -> Dictionary:
	return {
		PLAYER_ONE_SLOT: false,
		PLAYER_TWO_SLOT: false,
	}


static func default_ready_state() -> Dictionary:
	return {
		PLAYER_ONE_SLOT: false,
		PLAYER_TWO_SLOT: false,
	}


static func default_player_colors() -> Dictionary:
	return {
		PLAYER_ONE_SLOT: ONLINE_DEFAULT_LOCAL_COLOR,
		PLAYER_TWO_SLOT: ONLINE_DEFAULT_REMOTE_COLOR,
	}


static func default_extension_loadouts() -> Dictionary:
	return {
		PLAYER_ONE_SLOT: {},
		PLAYER_TWO_SLOT: {},
	}


static func default_armor_loadouts() -> Dictionary:
	return {
		PLAYER_ONE_SLOT: {},
		PLAYER_TWO_SLOT: {},
	}


static func player_color_ids() -> Array[StringName]:
	return [
		PLAYER_COLOR_RED,
		PLAYER_COLOR_BLUE,
		PLAYER_COLOR_GREEN,
		PLAYER_COLOR_YELLOW,
		PLAYER_COLOR_ORANGE,
		PLAYER_COLOR_PURPLE,
		PLAYER_COLOR_CYAN,
		PLAYER_COLOR_PINK,
		PLAYER_COLOR_WHITE,
		PLAYER_COLOR_CHARCOAL,
	]


static func is_valid_player_color(color_id: StringName) -> bool:
	return player_color_ids().has(color_id)


static func player_color_value(color_id: StringName) -> Color:
	match color_id:
		PLAYER_COLOR_RED:
			return Color8(235, 80, 80, 255)
		PLAYER_COLOR_BLUE:
			return Color8(80, 170, 255, 255)
		PLAYER_COLOR_GREEN:
			return Color8(80, 210, 125, 255)
		PLAYER_COLOR_YELLOW:
			return Color8(245, 220, 80, 255)
		PLAYER_COLOR_ORANGE:
			return Color8(245, 145, 55, 255)
		PLAYER_COLOR_PURPLE:
			return Color8(170, 100, 245, 255)
		PLAYER_COLOR_CYAN:
			return Color8(70, 220, 220, 255)
		PLAYER_COLOR_PINK:
			return Color8(245, 115, 190, 255)
		PLAYER_COLOR_WHITE:
			return Color8(235, 235, 235, 255)
		PLAYER_COLOR_CHARCOAL:
			return Color8(55, 62, 72, 255)
		_:
			return player_color_value(ONLINE_DEFAULT_LOCAL_COLOR)


static func player_color_display_name(color_id: StringName) -> String:
	match color_id:
		PLAYER_COLOR_RED:
			return "Red"
		PLAYER_COLOR_BLUE:
			return "Blue"
		PLAYER_COLOR_GREEN:
			return "Green"
		PLAYER_COLOR_YELLOW:
			return "Yellow"
		PLAYER_COLOR_ORANGE:
			return "Orange"
		PLAYER_COLOR_PURPLE:
			return "Purple"
		PLAYER_COLOR_CYAN:
			return "Cyan"
		PLAYER_COLOR_PINK:
			return "Pink"
		PLAYER_COLOR_WHITE:
			return "White"
		PLAYER_COLOR_CHARCOAL:
			return "Charcoal"
		_:
			return "Blue"


static func player_slots() -> Array[int]:
	return [PLAYER_ONE_SLOT, PLAYER_TWO_SLOT]


static func border_sides() -> Array[StringName]:
	return [
		MAP_BORDER_SIDE_LEFT,
		MAP_BORDER_SIDE_RIGHT,
		MAP_BORDER_SIDE_TOP,
		MAP_BORDER_SIDE_BOTTOM,
	]
