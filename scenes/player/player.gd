extends CharacterBody2D
class_name Player

## One fighter: movement (the State children run it, including the researched dash), aim, block, ammo
## through its Gun, health, armor and research effects, and all body feedback. Driven by local input, a
## BotBrain or network snapshots.

const DEFAULT_BODY_TEXTURE: Texture2D = preload("res://assets/player/body/blue.png")
const BODY_SHADER: Shader = preload("res://scenes/player/player_body.gdshader")
const BODY_TEXTURE_PATH: String = "res://assets/player/body/%s.png"
const LOW_HEALTH_RATIO: float = 0.3
const HITSTOP_MIN_DAMAGE: int = 12
const WALL_SLIDE_FEEDBACK_INTERVAL: float = 0.09

const HEALING_AREA_SEGMENTS: int = 72
const HEALING_AREA_FILL_COLOR: Color = Color(0.0, 0.95, 0.38, 0.24)
const HEALING_AREA_RING_COLOR: Color = Color(0.0, 0.78, 0.22, 0.96)
## Share of the wind speed that turns into drift on the ground and in the air (Mars storms).
const WIND_GROUND_SHARE: float = 0.3
const WIND_AIR_SHARE: float = 0.62
## Seconds a Time Control slow takes to settle in and to wear off, so the change reads instead of snapping.
const TIME_RAMP_SECONDS: float = 0.18
## Online: how far (s) a Time Control timer may drift from the host's before the snapshot moves it.
const TIME_SYNC_TOLERANCE: float = 0.25
## Rimefall ice: the share of ground grip (acceleration, friction) left on it, the faster glide it allows,
## and how much further hits shove you while you stand on it.
const ICE_ACCELERATION_SCALE: float = 0.16
const ICE_FRICTION_SCALE: float = 0.07
const ICE_SPEED_SCALE: float = 1.15
const ICE_KNOCKBACK_SCALE: float = 1.8
const ICE_SLIDE_MIN_SPEED: float = 60.0
const ICE_SPRAY_INTERVAL: float = 0.07
## Tidewater water. Wading (feet under) slows you; once the water closes over the body you swim: slower,
## buoyant, floating with the head out. Depths are of the body centre below the surface, in px.
const WADE_SPEED_SCALE: float = 0.72
const SWIM_SPEED_SCALE: float = 0.56
const SWIM_ACCELERATION: float = 1500.0
const SWIM_FRICTION: float = 700.0
const SWIM_ENTER_DEPTH: float = 8.0
const SWIM_FLOAT_DEPTH: float = 2.0
## A jump this close to the surface leaps out of the water; deeper down it is a stroke upward.
const SWIM_LEAP_DEPTH: float = 18.0
## Feet on the ground with the centre this shallow (or out of the water entirely): back on foot.
const SWIM_WADE_DEPTH: float = 4.0
const SWIM_EXIT_DEPTH: float = -10.0
## A kick off the water carries further than a jump on land, so every ledge near the tide line is in reach.
const SWIM_LEAP_SCALE: float = 1.18
const SWIM_STROKE_SPEED: float = 260.0
const BUOYANCY_SPRING: float = 70.0
const WATER_DRAG: float = 7.0
const SWIM_RIPPLE_INTERVAL: float = 0.32
## The feet in the air: at this speed (px/s) the jump or fall pose is fully taken; a longer hop in one frame is a
## respawn, not a movement.
const AIR_POSE_SPEED: float = 420.0
const AIR_CARRY_MAX: float = 90.0

static var _body_texture_cache: Dictionary = {}
static var _body_texture_exists_cache: Dictionary = {}

@export var gravity: float = GameSettings.PLAYER_GRAVITY
@export var wall_slide_speed: float = GameSettings.PLAYER_WALL_SLIDE_SPEED
@export var air_speed: float = GameSettings.PLAYER_AIR_SPEED
@export var speed: float = GameSettings.PLAYER_SPEED
@export var ground_acceleration: float = GameSettings.PLAYER_GROUND_ACCELERATION
@export var ground_friction: float = GameSettings.PLAYER_GROUND_FRICTION
@export var air_acceleration: float = GameSettings.PLAYER_AIR_ACCELERATION
@export var air_friction: float = GameSettings.PLAYER_AIR_FRICTION
@export var fall_gravity_multiplier: float = GameSettings.PLAYER_FALL_GRAVITY_MULTIPLIER
@export var low_jump_gravity_multiplier: float = GameSettings.PLAYER_LOW_JUMP_GRAVITY_MULTIPLIER
@export var jump_velocity: float = GameSettings.PLAYER_JUMP_VELOCITY
@export var coyote_time: float = GameSettings.PLAYER_COYOTE_TIME
@export var jump_buffer_time: float = GameSettings.PLAYER_JUMP_BUFFER_TIME
@export var wall_coyote_time: float = GameSettings.PLAYER_WALL_COYOTE_TIME
@export var max_fall_speed: float = GameSettings.PLAYER_MAX_FALL_SPEED
@export var wall_jump_velocity: Vector2 = GameSettings.PLAYER_WALL_JUMP_VELOCITY
@export var hover_dist: float = GameSettings.PLAYER_HOVER_DISTANCE
@export var hover_snap_speed: float = GameSettings.PLAYER_HOVER_SNAP_SPEED
@export var foot_spread: float = GameSettings.PLAYER_FOOT_SPREAD
@export var hip_y_offset: float = GameSettings.PLAYER_HIP_Y_OFFSET
@export var bounce_amp: float = GameSettings.PLAYER_BOUNCE_AMPLITUDE

@export var look_ahead: float = GameSettings.PLAYER_LOOK_AHEAD
@export var step_trigger: float = GameSettings.PLAYER_STEP_TRIGGER
@export var step_duration: float = GameSettings.PLAYER_STEP_DURATION
@export var step_arc_h: float = GameSettings.PLAYER_STEP_ARC_HEIGHT
@export var stride_min_interval: float = GameSettings.PLAYER_STRIDE_MIN_INTERVAL

@export var air_foot_tuck_x: float = GameSettings.PLAYER_AIR_FOOT_TUCK_X
@export var air_foot_tuck_y: float = GameSettings.PLAYER_AIR_FOOT_TUCK_Y

@export var remote_interpolation_speed: float = GameSettings.PLAYER_REMOTE_INTERPOLATION_SPEED
@export var block_duration: float = GameSettings.PLAYER_BLOCK_DURATION
@export var block_cooldown: float = GameSettings.PLAYER_BLOCK_COOLDOWN
@export var block_cone_degrees: float = GameSettings.PLAYER_BLOCK_CONE_DEGREES

var player_slot: int = 0
var control_mode: StringName = GameSettings.CONTROL_LOCAL
var move_left_action: StringName = GameSettings.INPUT_P1_MOVE_LEFT
var move_right_action: StringName = GameSettings.INPUT_P1_MOVE_RIGHT
var jump_action: StringName = GameSettings.INPUT_P1_JUMP
var shoot_action: StringName = GameSettings.INPUT_P1_SHOOT
var block_action: StringName = GameSettings.INPUT_P1_BLOCK
var reload_action: StringName = GameSettings.INPUT_P1_RELOAD
var time_control_action: StringName = GameSettings.INPUT_P1_TIME_CONTROL
var dash_action: StringName = GameSettings.INPUT_P1_DASH
var down_action: StringName = GameSettings.INPUT_P1_MOVE_DOWN
var shooting_enabled: bool = true
var movement_enabled: bool = true
var player_color_id: StringName = &""

var foot_pos_l: Vector2
var foot_pos_r: Vector2
## Where the body was when the feet were last placed: in the air they travel with it.
var _feet_carried_from: Vector2 = Vector2.INF
var bounce_t: float = 0.0
var last_dir: float = 1.0
var _last_visual_move_dir: float = 0.0
var _was_visual_grounded: bool = false

var _network_target_position: Vector2 = Vector2.ZERO
var _network_target_velocity: Vector2 = Vector2.ZERO
var _network_aim_world_position: Vector2 = Vector2.ZERO
var _has_network_target: bool = false
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _block_buffer_timer: float = 0.0
var _wall_coyote_timer: float = 0.0
var _wall_coyote_dir: float = 0.0
## Wall Jumps research: kicks used since the ground (the limit comes from the marks), the Mk III cling
## (once per wall contact), and a running count of wall jumps the network snapshot carries so the other
## side can show each kick.
var _wall_jumps_used: int = 0
var _wall_cling_timer: float = 0.0
var _wall_cling_used: bool = false
var _wall_jump_count: int = 0
## Air Jump (Movement research): jumps used since the last floor or wall, the running count the other side
## mirrors for its feedback, and whether jump was pressed this very step (an air jump needs a fresh press, so
## a press buffered just before landing still becomes the ground jump).
var _air_jumps_used: int = 0
var _air_jump_count: int = 0
var _jump_pressed_now: bool = false
## Ground Slam (Movement research): the dive itself, the short hang before it, and the window after landing
## in which a jump springs higher (Mk III).
var _slamming: bool = false
var _slam_hang_timer: float = 0.0
var _slam_spring_timer: float = 0.0
## What the owner reported about its wall contact (remote copies are moved by snapshots, not physics).
var _remote_wall_x: float = 0.0
var _remote_clinging: bool = false
var _step_clock: float = 0.0
var _last_stepped: int = 1
var _last_step_time_l: float = GameSettings.PLAYER_INITIAL_STEP_TIME
var _last_step_time_r: float = GameSettings.PLAYER_INITIAL_STEP_TIME
var _step_from_l: Vector2 = Vector2.ZERO
var _step_to_l: Vector2 = Vector2.ZERO
var _step_t_l: float = 1.0
var _step_from_r: Vector2 = Vector2.ZERO
var _step_to_r: Vector2 = Vector2.ZERO
var _step_t_r: float = 1.0
var _can_shoot_when_controls_enabled: bool = true
var _body_base_scale: Vector2 = Vector2.ONE
var _body_motion_scale: Vector2 = Vector2.ONE
var _body_punch_scale: Vector2 = Vector2.ONE
var _hit_flash_timer: float = 0.0
var _hit_feedback_guard_timer: float = 0.0
## How much of the wind reaches the player (terrain upwind gives shelter; Mars storms).
var _wind_exposure: float = 1.0
## Share of the feet standing on ice (Rimefall), kept from the last ground contact while airborne.
var _ice_contact: float = 0.0
var _ice_sliding: bool = false
var _ice_spray_timer: float = 0.0
var _last_ground_speed: float = 0.0
var _last_water_depth: float = -INF
var _ripple_timer: float = 0.0
## Hits landing in the same frame (shotgun pellets, multi-barrel volleys, splash) are gathered here and
## played as one combined hit at the end of the frame: one burst, one sound, one shove sized by the total.
var _pending_hit_damage: int = 0
var _pending_hit_count: int = 0
var _pending_hit_direction: Vector2 = Vector2.ZERO
## The latest hit, for the way a knocked-out body flies.
var _last_hit_direction: Vector2 = Vector2.ZERO
var _last_hit_damage: int = 0
## Flight direction of the round that just struck, and until when it explains the hit (msec).
var _round_direction: Vector2 = Vector2.ZERO
var _round_direction_until: int = 0
var _run_dust_timer: float = 0.0
var _step_sound_timer: float = 0.0
var _last_feedback_grounded: bool = false
var _last_feedback_velocity_y: float = 0.0
var _idle_visual_time: float = 0.0
var _is_eliminated: bool = false
var _default_collision_layer: int = 0
var _default_collision_mask: int = 0
var _block_active: bool = false
var _block_timer: float = 0.0
var _block_cooldown_timer: float = 0.0
var _block_direction: Vector2 = Vector2.LEFT
var _remote_block_state_initialized: bool = false
var _stun_timer: float = 0.0
var _status_fx_timer: float = 0.0
var _status_fx_phase: float = 0.0
var _passive_heal_progress: float = 0.0
var _phoenix_used: bool = false
var _armor_attributes: Dictionary = {}
var _base_speed: float = GameSettings.PLAYER_SPEED
var _base_air_speed: float = GameSettings.PLAYER_AIR_SPEED
var _base_jump_velocity: float = GameSettings.PLAYER_JUMP_VELOCITY
var _external_launch: bool = false
var _base_wall_jump_velocity: Vector2 = GameSettings.PLAYER_WALL_JUMP_VELOCITY
var _base_block_duration: float = GameSettings.PLAYER_BLOCK_DURATION
var _base_block_cooldown: float = GameSettings.PLAYER_BLOCK_COOLDOWN
var _base_block_cone_degrees: float = GameSettings.PLAYER_BLOCK_CONE_DEGREES
var _base_max_health: int = GameSettings.DEFAULT_MAX_HEALTH
var _adrenaline_timer: float = 0.0
var _healing_field_progress: float = 0.0
var _healing_field_timer: float = 0.0
var _healing_field_radius: float = 0.0
var _healing_field_rate: float = 0.0
var _healing_field_position: Vector2 = Vector2.ZERO
var _healing_field_has_position: bool = false
var _healing_area_visual_radius: float = 0.0
var _healing_area_visual_phase: float = 0.0
var _frosty_aura_timer: float = 0.0
var _face: PlayerFace = null
var _headband: FighterHeadband = null
var _halo: Sprite2D = null
var _body_material: ShaderMaterial = null
var _in_world_light: bool = false
var _light_direction: Vector2 = Vector2.ZERO
var _wall_slide_timer: float = 0.0
## Dash (Movement research). The burst itself only runs on the owner; remote copies mirror its timers from
## the dash packet so the host can honour the protection and the HUD can show the cooldown.
var _dash_cooldown_timer: float = 0.0
var _dash_buffer_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_direction: float = 1.0
var _dash_protection_timer: float = 0.0
var _dash_shockwave_armed: bool = false
var _dashing: bool = false
var _dash_fx: DashFx = null
## Slide (Movement research): owner-side state, the remote copy's mirror, and the speed a Mk III jump out
## of a slide carries into the air.
var _sliding: bool = false
var _remote_sliding: bool = false
var _slide_direction: float = 1.0
var _slide_timer: float = 0.0
var _slide_time_total: float = 0.4
var _slide_start_speed: float = 0.0
var _slide_steer: bool = false
var _slide_carry: bool = false
var _slide_buffer_timer: float = 0.0
var _slide_lockout: float = 0.0
var _slide_dust_timer: float = 0.0
var _carried_speed: float = 0.0
var _slide_shape: CollisionShape2D = null
var ai_brain: BotBrain = null
## How fast this player's own clock runs (Time Control): movement, gun, block and bot thinking advance by
## delta * time_scale, and TimeFlow hands the same value to the rounds they fired. 1 is normal time.
var time_scale: float = 1.0
var _time_slow_scale: float = 1.0
var _time_slow_timer: float = 0.0
var _time_slow_duration: float = 0.0
## Mk III: a full stop before the slow. Health cannot drop below the floor set when it began.
var _time_freeze_timer: float = 0.0
var _time_control_cooldown: float = 0.0
var _time_control_cooldown_total: float = 0.0
## While this player's own cast holds the opponent slowed (drives the HUD dial).
var _time_control_active_timer: float = 0.0
var _time_control_active_total: float = 0.0
## Kill cam puppet (see KillCam): a copy of a fighter that only shows recorded poses. It runs none of the
## gameplay, only the visuals, at replay_rate times its own delta (the replay's pace over the engine's).
var replay_puppet: bool = false
var replay_rate: float = 1.0
## Colour the body sprite currently shows (texture + base modulate are only swapped when it changes) and
## the last values pushed to the body shader, so idle frames do not re-set unchanged uniforms.
var _body_color_id: StringName = &""
var _shader_flash: float = -1.0
var _shader_status: float = -1.0

@onready var _healing_area: Node2D = $HealingArea
@onready var _healing_area_fill: Polygon2D = $HealingArea/Fill
@onready var _healing_area_ring: Line2D = $HealingArea/Ring
@onready var _body_sprite: Sprite2D = $Sprite2D
@onready var _shield: Sprite2D = $ArmRenderer/Shield
@onready var _armor_visual_root: ArmorVisualRoot = $ArmorVisualRoot
@onready var _leg_renderer: Node = $LegRenderer
@onready var _arm_renderer: Node = $ArmRenderer
@onready var _gun: Gun = $Gun
@onready var _ray_l: RayCast2D = $RayL
@onready var _ray_r: RayCast2D = $RayR
@onready var _state_machine: StateMachine = $State
@onready var _standing_shape: CollisionPolygon2D = $CollisionPolygon2D
@onready var health_component: HealthComponent = $HealthComponent
@onready var status_effect_manager: StatusEffectManager = $StatusEffectManager


func _ready() -> void:
	_capture_base_stats()
	if _healing_area != null:
		_healing_area.top_level = true
	_default_collision_layer = collision_layer
	_default_collision_mask = collision_mask
	_body_base_scale = _body_sprite.scale
	_setup_visual_extras()
	_update_ground_rays()
	_initialize_feet()
	_network_target_position = global_position
	_network_aim_world_position = global_position + Vector2.LEFT * GameSettings.PLAYER_REMOTE_AIM_DISTANCE
	_apply_control_mode()
	_apply_player_palette()
	_last_feedback_grounded = is_grounded()
	_last_feedback_velocity_y = velocity.y
	status_effect_manager.effect_added.connect(_on_status_effect_added)
	health_component.health_changed.connect(_on_health_changed)
	health_component.health_depleted.connect(_on_health_depleted)
	ArmorInventory.player_loadout_changed.connect(_on_armor_loadout_changed)
	_refresh_armor_visuals()
	_refresh_armor_stats()


func _exit_tree() -> void:
	if ArmorInventory.player_loadout_changed.is_connected(_on_armor_loadout_changed):
		ArmorInventory.player_loadout_changed.disconnect(_on_armor_loadout_changed)
	if time_scale < 1.0:
		TimeFlow.set_scale(player_slot, 1.0, global_position)


func _process(delta: float) -> void:
	if replay_puppet:
		_update_feedback_visuals(delta * replay_rate)
		return
	if _is_eliminated:
		return
	_update_time_control(delta)
	var own_delta: float = delta * time_scale
	_update_block_timers(own_delta)
	_update_dash_timers(own_delta)
	_stun_timer = maxf(_stun_timer - own_delta, 0.0)
	_adrenaline_timer = maxf(_adrenaline_timer - own_delta, 0.0)
	_update_status_effect_feedback(own_delta)
	_update_block_armor_effects(own_delta)
	_update_research_healing(own_delta)
	# Body feedback keeps moving a little even when frozen, so a hit on a frozen player still reads.
	_update_feedback_visuals(delta * maxf(time_scale, 0.3))


func _physics_process(delta: float) -> void:
	if replay_puppet:
		_update_ground_rays()
		update_visual_movement(delta * replay_rate)
		return
	if _is_eliminated:
		return
	_update_ground_rays()
	_update_ice_contact()
	if control_mode == GameSettings.CONTROL_REMOTE:
		_step_clock += delta
		_physics_process_remote(delta)
		return
	var own_delta: float = delta * time_scale
	_step_clock += own_delta
	_update_time_control_input()
	_update_block_input()
	_update_movement_timers(own_delta)
	_update_dash_input(own_delta)
	_update_slide_input(own_delta)
	_update_slam_input()
	update_wall_coyote(own_delta)
	_update_wind_exposure(own_delta)
	_push_out_of_players(own_delta)
	_slide_off_unsupported_floor()
	_update_water()


## The water closing over the body hands movement to SwimState (Tidewater's tide); it hands it back.
func _update_water() -> void:
	if WorldConditions.water_level == INF or _state_machine == null or _state_machine.current_state == null:
		return
	# A leap on its way out of the water is not pulled back in.
	if velocity.y < -SWIM_STROKE_SPEED:
		return
	if get_water_depth() > SWIM_ENTER_DEPTH and _state_machine.current_state.name != &"SwimState":
		_state_machine.change_state("SwimState")


## Depth of the body centre below the water surface; -INF on a map without water.
func get_water_depth() -> float:
	if WorldConditions.water_level == INF:
		return -INF
	return global_position.y - WorldConditions.water_level


func is_swimming() -> bool:
	if control_mode == GameSettings.CONTROL_REMOTE or _state_machine == null or _state_machine.current_state == null:
		return get_water_depth() > SWIM_ENTER_DEPTH
	return _state_machine.current_state.name == &"SwimState"


## Water reaches the feet (wading or swimming).
func is_in_water() -> bool:
	return get_water_depth() > -hover_dist


## Floats the body at the surface: a spring towards the floating depth against strong water drag.
func apply_buoyancy(delta: float) -> void:
	var lift: float = -BUOYANCY_SPRING * (get_water_depth() - SWIM_FLOAT_DEPTH)
	velocity.y += clampf(lift, -gravity * 1.2, gravity * 0.6) * delta
	velocity.y *= exp(-WATER_DRAG * delta)


func swim_leap() -> void:
	velocity.y = -jump_velocity * SWIM_LEAP_SCALE
	_coyote_timer = 0.0
	consume_jump_buffer()
	_body_punch_scale = Vector2(0.8, 1.2)
	if control_mode == GameSettings.CONTROL_LOCAL:
		ResearchQuestManager.record_local_action(ResearchQuestManager.EVENT_JUMP)
	AudioDirector.play_at(&"splash", global_position, -4.0)


func swim_stroke() -> void:
	velocity.y = minf(velocity.y, -SWIM_STROKE_SPEED)
	consume_jump_buffer()
	AudioDirector.play_at(&"swim", global_position)


func _update_ice_contact() -> void:
	var left: int = _foot_on_ice(_ray_l)
	var right: int = _foot_on_ice(_ray_r)
	var feet: int = int(left >= 0) + int(right >= 0)
	if feet > 0:
		_ice_contact = float(maxi(left, 0) + maxi(right, 0)) / float(feet)


## 1 when this foot ray stands on ice, 0 on other ground, -1 in the air.
func _foot_on_ice(ray: RayCast2D) -> int:
	if not _is_floor_ray(ray):
		return -1
	return 1 if WorldConditions.is_ice(ray.get_collider()) else 0


## Standing on ice (Rimefall): at least half of the feet are on it.
func is_on_ice() -> bool:
	return _ice_contact >= 0.5 and is_grounded()


## Ground movement for RunState: ice keeps your momentum (little grip, a slightly faster glide), water
## at the feet slows you down.
func apply_ground_movement(delta: float) -> float:
	var ice: float = _ice_contact if is_grounded() else 0.0
	var max_speed: float = speed * lerpf(1.0, ICE_SPEED_SCALE, ice)
	if is_in_water():
		max_speed *= WADE_SPEED_SCALE
	return apply_horizontal_movement(
		delta,
		max_speed,
		ground_acceleration * lerpf(1.0, ICE_ACCELERATION_SCALE, ice),
		ground_friction * lerpf(1.0, ICE_FRICTION_SCALE, ice)
	)


## Ground friction the player has right now (bots plan their braking with it).
func get_ground_friction() -> float:
	var ice: float = _ice_contact if is_grounded() else 0.0
	return ground_friction * lerpf(1.0, ICE_FRICTION_SCALE, ice) * get_status_speed_multiplier()


## Two players that end up inside each other (a remote player's position catching up into you) would each
## stand on the other and float off together, glued. Step sideways out of the other body, walls still block.
func _push_out_of_players(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(GameSettings.PLAYERS_GROUP):
		var other: Player = node as Player
		if other == null or other == self or (collision_mask & other.collision_layer) == 0:
			continue
		var offset: Vector2 = global_position - other.global_position
		if offset.length_squared() >= GameSettings.PLAYER_OVERLAP_DISTANCE * GameSettings.PLAYER_OVERLAP_DISTANCE:
			continue
		var side: float = signf(offset.x) if absf(offset.x) > 0.5 else (-1.0 if player_slot < other.player_slot else 1.0)
		add_collision_exception_with(other)
		move_and_collide(Vector2(side * GameSettings.PLAYER_OVERLAP_PUSH_SPEED * delta, 0.0))
		remove_collision_exception_with(other)


## Standing needs ground under a foot ray. When the round body rests on something neither ray sees (a
## platform's corner between them, another player's head), the slope it touches still counts as floor, and
## with no gravity on the ground the player would hang there half off the edge, or get pinned on a shoulder
## while pushing towards its middle. Slide off instead: the way the player is heading while that gets them
## anywhere (carrying over a head), else away from the contact (jumping off still works). The floor normal
## tilts away from what the body rests on and stays set while floor snapping holds a still body in place,
## when no slide collision is reported.
func _slide_off_unsupported_floor() -> void:
	if not is_on_floor() or _is_floor_ray(_ray_l) or _is_floor_ray(_ray_r):
		return
	var away: float = signf(get_floor_normal().x) if absf(get_floor_normal().x) > 0.05 else 0.0
	if away == 0.0 and get_slide_collision_count() > 0:
		away = signf(global_position.x - get_last_slide_collision().get_position().x)
	if away == 0.0:
		away = last_dir if last_dir != 0.0 else 1.0
	var side: float = signf(get_move_direction())
	if side == 0.0 or get_real_velocity().x * side < 1.0:
		side = away
	if signf(velocity.x) != side or absf(velocity.x) < GameSettings.PLAYER_EDGE_SLIDE_SPEED:
		velocity.x = side * GameSettings.PLAYER_EDGE_SLIDE_SPEED


func configure_local_control(slot: int, move_left: StringName, move_right: StringName, jump: StringName, shoot: StringName, block: StringName, allow_shoot: bool) -> void:
	player_slot = slot
	control_mode = GameSettings.CONTROL_LOCAL
	move_left_action = move_left
	move_right_action = move_right
	jump_action = jump
	shoot_action = shoot
	block_action = block
	_can_shoot_when_controls_enabled = allow_shoot
	ResearchManager.set_bot_marks(slot, {})
	shooting_enabled = movement_enabled and _can_shoot_when_controls_enabled
	_apply_control_mode()
	_apply_player_palette()
	_refresh_armor_visuals()
	_refresh_armor_stats()


func configure_remote_control(slot: int) -> void:
	player_slot = slot
	control_mode = GameSettings.CONTROL_REMOTE
	ResearchManager.set_bot_marks(slot, {})
	_sliding = false
	_remote_sliding = false
	_set_low_profile(false)
	_can_shoot_when_controls_enabled = false
	shooting_enabled = false
	_block_active = false
	_block_timer = 0.0
	_block_cooldown_timer = 0.0
	_remote_block_state_initialized = false
	_network_target_position = global_position
	_network_target_velocity = Vector2.ZERO
	_network_aim_world_position = global_position + Vector2.LEFT * GameSettings.PLAYER_REMOTE_AIM_DISTANCE
	_has_network_target = false
	_apply_control_mode()
	_apply_player_palette()
	_refresh_armor_visuals()
	_refresh_armor_stats()


func configure_ai_control(slot: int, bot_difficulty: int) -> void:
	player_slot = slot
	control_mode = GameSettings.CONTROL_AI
	_can_shoot_when_controls_enabled = bot_difficulty != BotBrain.Difficulty.DUMMY
	shooting_enabled = movement_enabled and _can_shoot_when_controls_enabled
	if ai_brain == null:
		ai_brain = BotBrain.new()
		ai_brain.name = "BotBrain"
		add_child(ai_brain)
	ai_brain.setup(self, bot_difficulty)
	ResearchManager.set_bot_marks(slot, BotBrain.research_marks(bot_difficulty))
	_has_network_target = false
	_apply_control_mode()
	_apply_player_palette()
	_refresh_armor_visuals()
	_refresh_armor_stats()


func set_controls_enabled(enabled: bool) -> void:
	movement_enabled = enabled and not _is_eliminated
	shooting_enabled = movement_enabled and _can_shoot_when_controls_enabled
	if not movement_enabled:
		_block_active = false
		_block_timer = 0.0
		_dash_buffer_timer = 0.0


func reset_research_round_state() -> void:
	_phoenix_used = false
	_passive_heal_progress = 0.0
	_clear_time_slow()
	_dash_cooldown_timer = 0.0
	_dash_protection_timer = 0.0


func reset_network_state_to_current_transform() -> void:
	var aim_dir: float = signf(last_dir)
	if aim_dir == 0.0:
		aim_dir = 1.0
	_network_target_position = global_position
	_network_target_velocity = Vector2.ZERO
	_network_aim_world_position = global_position + Vector2(aim_dir, 0.0) * GameSettings.PLAYER_REMOTE_AIM_DISTANCE
	if control_mode == GameSettings.CONTROL_REMOTE:
		_has_network_target = true


func set_player_color(color_id: StringName) -> void:
	if not GameSettings.is_valid_player_color(color_id):
		return
	player_color_id = color_id
	_apply_player_palette()


func _on_armor_loadout_changed(changed_player_slot: int = 0) -> void:
	var effective_slot: int = _get_effective_armor_player_slot()
	if changed_player_slot == 0 or changed_player_slot == effective_slot:
		_refresh_armor_visuals()
		_refresh_armor_stats()


func _refresh_armor_visuals() -> void:
	if _armor_visual_root == null:
		return
	var effective_slot: int = _get_effective_armor_player_slot()
	_armor_visual_root.apply_loadout(ArmorInventory.get_loadout_for_player(effective_slot))


func _capture_base_stats() -> void:
	_base_speed = speed
	_base_air_speed = air_speed
	_base_jump_velocity = jump_velocity
	_base_wall_jump_velocity = wall_jump_velocity
	_base_block_duration = block_duration
	_base_block_cooldown = block_cooldown
	_base_block_cone_degrees = block_cone_degrees
	if health_component != null:
		_base_max_health = health_component.max_health


func _refresh_armor_stats() -> void:
	var effective_slot: int = _get_effective_armor_player_slot()
	var loadout: ArmorLoadout = ArmorInventory.get_loadout_for_player(effective_slot)

	_armor_attributes = {}
	if loadout != null:
		_armor_attributes = loadout.get_scaled_attributes()

	speed = maxf(60.0, _base_speed + _get_armor_attribute(&"move_speed"))
	air_speed = maxf(40.0, _base_air_speed + _get_armor_attribute(&"air_speed"))
	jump_velocity = maxf(120.0, _base_jump_velocity + _get_armor_attribute(&"jump_velocity"))
	var wall_jump_y_bonus: float = _get_armor_attribute(&"jump_velocity")
	wall_jump_velocity = Vector2(
		_base_wall_jump_velocity.x,
		_base_wall_jump_velocity.y - wall_jump_y_bonus * 0.45
	)

	var block_strength: float = _get_armor_attribute(&"block_strength")
	block_duration = maxf(0.12, _base_block_duration + block_strength * 0.004)
	block_cooldown = maxf(0.35, _base_block_cooldown - block_strength * 0.003)
	block_cone_degrees = clampf(_base_block_cone_degrees + block_strength * 0.55, 72.0, 178.0)

	if health_component != null:
		var old_max_health: int = health_component.max_health
		var was_full_health: bool = health_component.health >= old_max_health
		health_component.max_health = maxi(
			GameSettings.MIN_MAX_HEALTH,
			int(roundf(float(_base_max_health) + _get_armor_attribute(&"max_health")))
		)
		if was_full_health:
			health_component.health = health_component.max_health


func _get_effective_armor_player_slot() -> int:
	if player_slot != 0:
		return player_slot
	return ArmorInventory.get_local_player_slot()


func get_visual_tint() -> Color:
	return GameSettings.player_color_value(_get_effective_color_id())


func note_damage_dealt() -> void:
	if ai_brain != null:
		ai_brain.on_damage_dealt()
	var duration: float = _get_armor_attribute(&"adrenaline_duration")
	if duration > 0.0:
		_adrenaline_timer = maxf(_adrenaline_timer, duration)


func apply_incoming_damage(
	amount: int,
	source_slot: int = 0,
	source_position: Vector2 = Vector2.ZERO,
	allow_delay: bool = true,
	armor_pierce: float = 0.0
) -> int:
	if amount <= 0 or health_component == null:
		return 0
	if is_dash_protected():
		play_dash_dodge_feedback()
		return 0

	var modified_damage: int = get_modified_incoming_damage(amount, armor_pierce)
	var delay_duration: float = _get_armor_attribute(&"delayed_damage_duration")
	if allow_delay and delay_duration > 0.0 and modified_damage > 1:
		_run_delayed_damage(modified_damage, delay_duration, source_slot, source_position)
		return 0

	var applied: int = apply_resolved_damage(modified_damage, source_position)
	_record_world_stat(source_slot, "hits", 1.0)
	_record_world_stat(source_slot, "damage", float(applied))
	return applied


func _record_world_stat(slot: int, key: String, amount: float) -> void:
	if slot <= 0 or amount <= 0.0 or not is_inside_tree():
		return
	var world: Node = get_tree().get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	if world != null and world.has_method(&"record_stat"):
		world.record_stat(slot, key, amount)


func apply_resolved_damage(amount: int, source_position: Vector2 = Vector2.ZERO) -> int:
	if amount <= 0 or health_component == null:
		return 0
	var old_health: int = health_component.health
	if _time_freeze_timer > 0.0 and old_health <= health_component.damage_floor:
		# The freeze's damage cap is used up: the hit glances off the stopped clock.
		GameJuice.spawn_burst(&"reflect", global_position, (global_position - source_position).normalized(), TimeFlow.COLOR)
		AudioDirector.play_at(&"time_absorb", global_position)
		return 0
	apply_hit_feedback(source_position, amount)
	health_component.damage(amount)
	return old_health - health_component.health


## armor_pierce (Armor Piercing rounds) is the share of the armor's reduction the hit ignores.
func get_modified_incoming_damage(amount: int, armor_pierce: float = 0.0) -> int:
	var reduction: float = get_armor_reduction() * (1.0 - clampf(armor_pierce, 0.0, 1.0))
	var reduced_damage: int = int(roundf(float(amount) - reduction))
	if amount > 0:
		return maxi(1, reduced_damage)
	return 0


## Flat damage this player's armor takes off a hit right now (the stationary bonus included).
func get_armor_reduction() -> float:
	var reduction: float = _get_armor_attribute(&"damage_reduction")
	if _is_stationary_for_armor():
		reduction += _get_armor_attribute(&"stationary_damage_reduction")
	return reduction


func get_delayed_damage_duration() -> float:
	return _get_armor_attribute(&"delayed_damage_duration")


func adjust_status_effect_data(effect_name: StringName, params: Dictionary) -> Dictionary:
	if effect_name != &"freeze":
		return params
	var resistance: float = clampf(_get_armor_attribute(&"freeze_resistance"), 0.0, 0.9)
	if resistance <= 0.0:
		return params

	var adjusted: Dictionary = params.duplicate(true)
	adjusted["duration"] = maxf(0.05, float(adjusted.get("duration", 0.0)) * (1.0 - resistance))
	if adjusted.has("speed_multiplier"):
		var speed_multiplier: float = float(adjusted.get("speed_multiplier", 1.0))
		adjusted["speed_multiplier"] = clampf(lerpf(speed_multiplier, 1.0, resistance), 0.05, 1.0)
	return adjusted


func try_reflect_projectile(projectile: Projectile) -> bool:
	if projectile == null or projectile.owner_slot == player_slot:
		return false
	# Armor Piercing MK II / III: reflective armor cannot turn these rounds.
	if float(projectile.get_effect("pierce").get("no_reflect", 0.0)) > 0.0:
		return false
	var chance: float = clampf(_get_armor_attribute(&"reflect_chance"), 0.0, 0.95)
	if chance <= 0.0 or randf() > chance:
		return false

	var reflect_direction: Vector2 = -projectile.velocity.normalized()
	if reflect_direction.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		reflect_direction = (projectile.global_position - global_position).normalized()
	if reflect_direction.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		reflect_direction = Vector2(signf(last_dir), 0.0)

	projectile.owner_slot = player_slot
	projectile.direction = reflect_direction.normalized()
	projectile.velocity = reflect_direction.normalized() * maxf(projectile.velocity.length(), projectile.muzzle_speed)
	projectile.initial_velocity = projectile.velocity
	projectile.global_position += reflect_direction.normalized() * maxf(8.0, projectile.projectile_scale * 8.0)
	GameJuice.spawn_burst(&"reflect", projectile.global_position, reflect_direction, Color(0.96, 0.96, 1.0, 0.9))
	AudioDirector.play_at(&"reflect", projectile.global_position)
	return true


func is_eliminated() -> bool:
	return _is_eliminated


func get_gun() -> Gun:
	return _gun


func set_eliminated(eliminated: bool) -> void:
	if _is_eliminated == eliminated:
		visible = not eliminated
		collision_layer = 0 if eliminated else _default_collision_layer
		collision_mask = 0 if eliminated else _default_collision_mask
		return

	_is_eliminated = eliminated
	visible = not eliminated
	collision_layer = 0 if eliminated else _default_collision_layer
	collision_mask = 0 if eliminated else _default_collision_mask
	velocity = Vector2.ZERO
	_hit_flash_timer = 0.0
	_hit_feedback_guard_timer = 0.0
	_healing_field_timer = 0.0
	_healing_field_progress = 0.0
	_healing_field_has_position = false
	_update_healing_area_visual(0.0, 0.0)

	if eliminated:
		_clear_time_slow()
		movement_enabled = false
		shooting_enabled = false
		_has_network_target = false
		_block_active = false
		_block_timer = 0.0
		_block_cooldown_timer = 0.0
		_cancel_dash()
		_dash_protection_timer = 0.0
		_sliding = false
		_remote_sliding = false
		_slamming = false
		_slam_spring_timer = 0.0
		_set_low_profile(false)
		if _state_machine != null:
			_state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		_phoenix_used = false
		_passive_heal_progress = 0.0
		_apply_control_mode()
		shooting_enabled = movement_enabled and _can_shoot_when_controls_enabled
		_block_active = false
		_block_timer = 0.0
		_block_cooldown_timer = 0.0
		_dash_cooldown_timer = 0.0
		if _state_machine != null and _state_machine.current_state != null and _state_machine.current_state.name in [&"DashState", &"SlideState", &"SlamState"]:
			_state_machine.change_state("FallState")
		if status_effect_manager != null:
			status_effect_manager.clear_all()
		_initialize_feet()
		_last_feedback_grounded = is_grounded()
		_last_feedback_velocity_y = velocity.y


func apply_remote_snapshot(snapshot: Dictionary) -> void:
	var snapshot_position: Variant = snapshot.get("position", global_position)
	var snapshot_velocity: Variant = snapshot.get("velocity", velocity)
	var snapshot_aim: Variant = snapshot.get("aim", _network_aim_world_position)
	var snapshot_facing: Variant = snapshot.get("facing", last_dir)
	var snapshot_ammo: int = int(snapshot.get("ammo", 0))
	var snapshot_reloading: bool = snapshot.get("reloading", false) == true
	var snapshot_reload_ratio: float = float(snapshot.get("reload_ratio", 1.0))
	var had_network_target: bool = _has_network_target
	var aim_origin: Vector2 = _network_target_position

	if snapshot_position is Vector2:
		_network_target_position = snapshot_position
		aim_origin = snapshot_position
	if snapshot_velocity is Vector2:
		_network_target_velocity = snapshot_velocity
		_network_target_position += _network_target_velocity * GameSettings.PLAYER_REMOTE_EXTRAPOLATION_SECONDS
	if snapshot_aim is Vector2:
		_network_aim_world_position = snapshot_aim
		var aim_vector: Vector2 = snapshot_aim - aim_origin
		if aim_vector.length_squared() > GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
			_gun.set_aim_direction(aim_vector.normalized())
	if (snapshot_facing is float or snapshot_facing is int) and absf(float(snapshot_facing)) > 0.0:
		last_dir = signf(float(snapshot_facing))
	if snapshot.has("ammo"):
		_gun.apply_remote_ammo_state(snapshot_ammo, snapshot_reloading, snapshot_reload_ratio)
	_apply_remote_wall_state(snapshot, had_network_target)
	_apply_remote_slide_state(snapshot)

	_has_network_target = true
	if not had_network_target:
		global_position = _network_target_position
		velocity = _network_target_velocity


## Wall moves of a remote player: its wall contact (slide dust), the Mk III cling and each wall jump (the
## running count steps up), so they read the same as on the owner's screen.
func _apply_remote_wall_state(snapshot: Dictionary, had_network_target: bool) -> void:
	_remote_wall_x = float(snapshot.get("wall", 0.0))
	var clinging: bool = snapshot.get("cling", false) == true
	if clinging and not _remote_clinging:
		_play_wall_cling_feedback(_remote_wall_x)
	_remote_clinging = clinging
	if snapshot.has("wall_jumps"):
		var count: int = int(snapshot["wall_jumps"])
		if had_network_target and count != _wall_jump_count:
			_emit_jump_feedback(Vector2(-signf(_network_target_velocity.x), 0.35))
		_wall_jump_count = count
	if snapshot.has("air_jumps"):
		var air_count: int = int(snapshot["air_jumps"])
		if had_network_target and air_count != _air_jump_count:
			_play_air_jump_feedback()
		_air_jump_count = air_count


## What the owner tells the other side about its moves: wall contact, cling and wall jumps (see
## _apply_remote_wall_state) and the slide (see _apply_remote_slide_state).
func get_move_snapshot() -> Dictionary:
	return {"wall": get_wall_contact_x(), "cling": is_wall_clinging(), "wall_jumps": _wall_jump_count, "air_jumps": _air_jump_count, "slide": is_sliding()}


func get_border_check_position() -> Vector2:
	if control_mode == GameSettings.CONTROL_REMOTE and _has_network_target:
		return _network_target_position
	return global_position


func get_move_direction() -> float:
	if control_mode == GameSettings.CONTROL_AI:
		if ai_brain == null or not movement_enabled or _stun_timer > 0.0:
			return 0.0
		return clampf(ai_brain.move_direction, -1.0, 1.0)
	if not _can_read_input(movement_enabled):
		return 0.0
	return clampf(Input.get_action_strength(move_right_action) - Input.get_action_strength(move_left_action), -1.0, 1.0)


func is_jump_pressed() -> bool:
	return _is_action_available(jump_action, movement_enabled, true)


func is_jump_held() -> bool:
	return _is_action_available(jump_action, movement_enabled, false)


func is_shoot_pressed() -> bool:
	return _is_action_available(shoot_action, shooting_enabled, true)


func is_block_pressed() -> bool:
	return _is_action_available(block_action, movement_enabled, true)


func is_dash_pressed() -> bool:
	return _is_action_available(dash_action, movement_enabled, true)


## Held trigger keeps firing for local players; bots and remote players fire on discrete presses.
func is_shoot_held() -> bool:
	if control_mode != GameSettings.CONTROL_LOCAL:
		return false
	return _is_action_available(shoot_action, shooting_enabled, false)


func is_reload_pressed() -> bool:
	if control_mode != GameSettings.CONTROL_LOCAL or not InputMap.has_action(reload_action):
		return false
	return _is_action_available(reload_action, shooting_enabled, true)


func _is_action_available(action: StringName, enabled: bool, just_pressed: bool) -> bool:
	if control_mode == GameSettings.CONTROL_AI:
		return _is_ai_action_active(action, enabled, just_pressed)
	if not _can_read_input(enabled):
		return false
	return Input.is_action_just_pressed(action) if just_pressed else Input.is_action_pressed(action)


func _is_ai_action_active(action: StringName, enabled: bool, just_pressed: bool) -> bool:
	if ai_brain == null or not enabled or _stun_timer > 0.0 or _time_freeze_timer > 0.0:
		return false
	if action == jump_action:
		return ai_brain.jump_pressed if just_pressed else ai_brain.jump_held
	if action == shoot_action:
		return ai_brain.shoot_pressed
	if action == block_action:
		return ai_brain.block_pressed
	if action == time_control_action:
		return ai_brain.time_control_pressed
	if action == dash_action:
		return ai_brain.dash_pressed
	if action == down_action:
		return ai_brain.slide_pressed
	return false


func _can_read_input(enabled: bool) -> bool:
	return control_mode == GameSettings.CONTROL_LOCAL and enabled and _stun_timer <= 0.0 and _time_freeze_timer <= 0.0


func is_blocking() -> bool:
	return _block_active


func get_block_cooldown_ratio() -> float:
	if _block_cooldown_timer <= 0.0 or block_cooldown <= 0.0:
		return 1.0
	return clampf(1.0 - (_block_cooldown_timer / block_cooldown), 0.0, 1.0)


func get_block_direction() -> Vector2:
	if _block_direction.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		var fallback_dir: float = signf(last_dir)
		if fallback_dir == 0.0:
			fallback_dir = 1.0
		return Vector2(fallback_dir, 0.0)
	return _block_direction.normalized()


func is_blocking_projectile(projectile_position: Vector2, projectile_velocity: Vector2 = Vector2.ZERO) -> bool:
	if not _block_active or is_guard_broken():
		return false

	var to_projectile: Vector2 = projectile_position - global_position
	if to_projectile.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		to_projectile = -projectile_velocity
	if to_projectile.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		return true

	var block_direction: Vector2 = get_block_direction()
	var half_angle_radians: float = deg_to_rad(block_cone_degrees * 0.5)
	return block_direction.dot(to_projectile.normalized()) >= cos(half_angle_radians)


func apply_block_feedback(projectile_position: Vector2) -> void:
	var block_direction: Vector2 = get_block_direction()
	GameJuice.spawn_burst(&"block", projectile_position, block_direction, Color(0.72, 0.96, 1.0, 0.92))
	AudioDirector.play_at(&"block", projectile_position)
	GameJuice.shake(GameSettings.PLAYER_BLOCK_FEEDBACK_SHAKE_STRENGTH * 2.0, GameSettings.PLAYER_BLOCK_FEEDBACK_SHAKE_TIME)
	GameJuice.kick(-block_direction, 3.0)
	_record_world_stat(player_slot, "blocks", 1.0)
	_body_punch_scale = Vector2(0.9, 1.08)


func apply_remote_block_state(active: bool, direction_variant: Variant = Vector2.ZERO, cooldown_ratio_variant: Variant = GameSettings.PLAYER_BLOCK_REMOTE_COOLDOWN_RATIO) -> void:
	var was_active: bool = _block_active
	if direction_variant is Vector2:
		var remote_block_direction: Vector2 = direction_variant
		if remote_block_direction.length_squared() > GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
			_block_direction = remote_block_direction.normalized()

	_block_active = active
	if _block_active:
		if not was_active:
			_block_timer = block_duration
			_healing_field_has_position = false
		_block_cooldown_timer = 0.0
	else:
		_block_timer = 0.0

	if cooldown_ratio_variant is float or cooldown_ratio_variant is int:
		var cooldown_ratio: float = clampf(float(cooldown_ratio_variant), 0.0, 1.0)
		var current_ratio: float = get_block_cooldown_ratio()
		var accepts_initial_state: bool = not _remote_block_state_initialized
		var accepts_transition: bool = was_active and not active
		var accepts_progress: bool = not active and cooldown_ratio >= current_ratio
		if accepts_initial_state or accepts_transition or accepts_progress:
			_block_cooldown_timer = (1.0 - cooldown_ratio) * block_cooldown
	_remote_block_state_initialized = true


func get_aim_world_position() -> Vector2:
	if control_mode == GameSettings.CONTROL_REMOTE:
		return _network_aim_world_position
	if control_mode == GameSettings.CONTROL_AI and ai_brain != null:
		return ai_brain.aim_position
	if InputDevice.using_gamepad and player_slot == GameSettings.PLAYER_ONE_SLOT:
		return global_position + InputDevice.aim_direction * GameSettings.GAMEPAD_AIM_DISTANCE
	var camera: GameCamera = get_viewport().get_camera_2d() as GameCamera
	if camera != null:
		return camera.stable_mouse_world_position()
	return get_global_mouse_position()


func _apply_control_mode() -> void:
	if _state_machine == null:
		return

	if control_mode == GameSettings.CONTROL_REMOTE:
		_state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		_state_machine.process_mode = Node.PROCESS_MODE_INHERIT


func _physics_process_remote(delta: float) -> void:
	if _is_eliminated:
		return
	if not _has_network_target:
		return

	# A mirrored dash covers ~150 px in a few snapshots; chase it harder so it reads as a burst, not a glide.
	var chase: float = 2.5 if _dash_timer > 0.0 else 1.0
	var interpolation_weight: float = clampf(delta * remote_interpolation_speed * chase, 0.0, 1.0)
	var distance_to_target_squared: float = global_position.distance_squared_to(_network_target_position)
	var snap_distance: float = GameSettings.PLAYER_REMOTE_SNAP_DISTANCE
	if distance_to_target_squared > snap_distance * snap_distance:
		global_position = _network_target_position
	else:
		global_position = global_position.lerp(_network_target_position, interpolation_weight)
	velocity = _network_target_velocity
	if absf(velocity.x) > GameSettings.PLAYER_REMOTE_FACING_SPEED_THRESHOLD:
		last_dir = signf(velocity.x)
	update_visual_movement(delta)


func is_grounded() -> bool:
	if is_on_floor():
		return true
	if velocity.y < 0.0:
		return false
	return _is_floor_ray(_ray_l) or _is_floor_ray(_ray_r)


func can_jump() -> bool:
	return _coyote_timer > 0.0


func has_buffered_jump() -> bool:
	return _jump_buffer_timer > 0.0


func consume_jump_buffer() -> void:
	_jump_buffer_timer = 0.0


func update_wall_coyote(delta: float) -> void:
	if is_on_wall():
		_wall_coyote_timer = wall_coyote_time
		_air_jumps_used = 0
		var wall_x: float = get_wall_normal().x
		_wall_coyote_dir = signf(wall_x) if absf(wall_x) > 0.0 else -last_dir
	else:
		_wall_coyote_timer = maxf(_wall_coyote_timer - delta, 0.0)
		_wall_cling_timer = 0.0


func can_wall_jump() -> bool:
	return _wall_coyote_timer > 0.0 and has_buffered_jump() and has_wall_jump_left()


## One wall jump per airtime without the research; Wall Jumps raises the limit (see ResearchManager).
func has_wall_jump_left() -> bool:
	var limit: int = ResearchManager.get_wall_jump_limit(player_slot)
	return limit < 0 or _wall_jumps_used < limit


func get_wall_jumps_used() -> int:
	return _wall_jumps_used


func wall_jump() -> void:
	var dir: float = _wall_coyote_dir
	if dir == 0.0:
		dir = -last_dir
	var input_dir: float = get_move_direction()
	if input_dir != 0.0:
		dir = -signf(input_dir)
	var strength: Vector2 = ResearchManager.get_wall_jump_strength(player_slot)
	velocity.x = -dir * wall_jump_velocity.x * strength.x
	velocity.y = wall_jump_velocity.y * strength.y
	_wall_coyote_timer = 0.0
	_wall_jumps_used += 1
	_wall_jump_count += 1
	_wall_cling_used = false
	_wall_cling_timer = 0.0
	consume_jump_buffer()
	_coyote_timer = 0.0
	_emit_jump_feedback(Vector2(dir, 0.35))


## Wall Jumps Mk III, run by the wall state: holding into the wall once the rise is over hangs there for
## PLAYER_WALL_CLING_TIME (once per wall contact), then the slide takes over. True while clinging.
func update_wall_cling(delta: float) -> bool:
	if _wall_cling_timer > 0.0:
		_wall_cling_timer = maxf(_wall_cling_timer - delta, 0.0) if _is_holding_into_wall() else 0.0
		return _wall_cling_timer > 0.0
	if _wall_cling_used or velocity.y < 0.0 or not ResearchManager.has_wall_cling(player_slot) or not _is_holding_into_wall():
		return false
	_wall_cling_used = true
	_wall_cling_timer = GameSettings.PLAYER_WALL_CLING_TIME
	_play_wall_cling_feedback(get_wall_normal().x)
	return true


func is_wall_clinging() -> bool:
	return _wall_cling_timer > 0.0 if control_mode != GameSettings.CONTROL_REMOTE else _remote_clinging


func _is_holding_into_wall() -> bool:
	if not is_on_wall():
		return false
	var direction: float = get_move_direction()
	return direction != 0.0 and signf(direction) == -signf(get_wall_normal().x)


func _play_wall_cling_feedback(wall_x: float) -> void:
	var normal: Vector2 = Vector2(signf(wall_x), 0.0)
	GameJuice.spawn_burst(&"wall_dust", global_position - normal * 14.0 + Vector2(0.0, 4.0), normal, Color.WHITE)
	AudioDirector.play_at(&"wall_slide", global_position, 4.0, 0.8)
	_body_punch_scale = Vector2(0.86, 1.1)


## The wall this player touches (its normal's x), or 0: from physics on the owner, from snapshots elsewhere.
func get_wall_contact_x() -> float:
	if control_mode == GameSettings.CONTROL_REMOTE:
		return _remote_wall_x
	return get_wall_normal().x if is_on_wall() else 0.0


func jump() -> void:
	velocity.y = -jump_velocity
	if _slam_spring_timer > 0.0:
		# Ground Slam Mk III: a jump right out of the landing springs off it.
		velocity.y *= float(ResearchManager.get_ground_slam_profile(player_slot).get("spring", 1.0))
		_slam_spring_timer = 0.0
		GameJuice.spawn_burst(&"dash_shockwave", global_position + Vector2(0.0, hover_dist - 2.0), Vector2.UP, get_visual_tint(), 0.6)
	_coyote_timer = 0.0
	consume_jump_buffer()
	_emit_jump_feedback(Vector2.DOWN)


# --- Air Jump (Movement research) --------------------------------------------------------------------

## A fresh jump press in the air, with an air jump left (see ResearchManager.get_air_jump_limit). The jump
## and fall states ask this after the ground and wall jumps had their turn.
func can_air_jump() -> bool:
	if not _jump_pressed_now or not movement_enabled or _is_eliminated or _stun_timer > 0.0:
		return false
	if can_jump() or is_grounded() or is_in_water():
		return false
	if _air_jumps_used >= ResearchManager.get_air_jump_limit(player_slot):
		return false
	# Falling onto a floor just below: leave the press to the jump buffer, so it becomes the full ground
	# jump on landing instead of spending the air jump.
	return not (velocity.y > 0.0 and _is_floor_close(GameSettings.PLAYER_AIR_JUMP_FLOOR_MARGIN))


func _is_floor_close(margin: float) -> bool:
	var from: Vector2 = global_position
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, hover_dist + margin), 1, [get_rid()])
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## Jumps again from mid-air: 70% of a ground jump at Mk I, full height from Mk II, where it also turns the
## run straight to the held direction.
func air_jump() -> void:
	velocity.y = -jump_velocity * ResearchManager.get_air_jump_height(player_slot)
	if ResearchManager.air_jump_turns(player_slot):
		var input: float = get_move_direction()
		if input != 0.0:
			velocity.x = signf(input) * maxf(speed, absf(velocity.x))
			last_dir = signf(input)
	_air_jumps_used += 1
	_air_jump_count += 1
	_jump_pressed_now = false
	consume_jump_buffer()
	_play_air_jump_feedback()


func _play_air_jump_feedback() -> void:
	_body_punch_scale = Vector2(0.74, 1.26)
	if control_mode == GameSettings.CONTROL_LOCAL:
		ResearchQuestManager.record_local_action(ResearchQuestManager.EVENT_JUMP)
	var feet: Vector2 = global_position + Vector2(0.0, hover_dist - 4.0)
	GameJuice.spawn_burst(&"air_jump", feet, Vector2.DOWN, get_visual_tint())
	AudioDirector.play_at(&"jump", global_position, 2.0, 1.25)


# --- Ground Slam (Movement research) -----------------------------------------------------------------

## Air jumps left before the next floor or wall (bots weigh rescuing a short jump with one).
func get_air_jumps_left() -> int:
	return maxi(ResearchManager.get_air_jump_limit(player_slot) - _air_jumps_used, 0)


func is_slamming() -> bool:
	return _slamming


## Kill cam puppet only: takes one recorded pose (see KillCamRecorder.sample_fighter). The body is placed
## outright like a remote copy; feet, lean, face and arms follow on this copy's own processing. snap drops
## the visual history (the first pose of a replay).
func pose_replay(pose: Dictionary, snap: bool) -> void:
	var flags: int = int(pose["flags"])
	global_position = pose["position"]
	velocity = pose["velocity"]
	_network_target_position = global_position
	_network_target_velocity = velocity
	_network_aim_world_position = pose["aim"]
	var aim_vector: Vector2 = _network_aim_world_position - global_position
	if aim_vector.length_squared() > GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		_gun.set_aim_direction(aim_vector.normalized())
	last_dir = -1.0 if (flags & KillCamRecorder.FLAG_FACING_LEFT) != 0 else 1.0
	_remote_wall_x = 1.0 if (flags & KillCamRecorder.FLAG_WALL_LEFT) != 0 else (-1.0 if (flags & KillCamRecorder.FLAG_WALL_RIGHT) != 0 else 0.0)
	_remote_clinging = (flags & KillCamRecorder.FLAG_CLING) != 0
	var sliding: bool = (flags & KillCamRecorder.FLAG_SLIDE) != 0
	if sliding and not _remote_sliding:
		_slide_direction = signf(velocity.x) if absf(velocity.x) > 1.0 else last_dir
	_remote_sliding = sliding
	_slamming = (flags & KillCamRecorder.FLAG_SLAM) != 0
	_dash_timer = 0.05 if (flags & KillCamRecorder.FLAG_DASH) != 0 else 0.0
	_block_active = (flags & KillCamRecorder.FLAG_BLOCK) != 0
	time_scale = float(pose["scale"])
	if snap:
		rotation = 0.0
		_initialize_feet()
		_was_visual_grounded = false
		_body_punch_scale = Vector2.ONE
		_hit_flash_timer = 0.0


## Kill cam puppet only: a recorded hit lands again (flash, squash, the hurt face, the burst; no damage,
## decals or numbers).
func replay_hit(source_position: Vector2, damage: int) -> void:
	var heavy: bool = damage >= 40
	_hit_flash_timer = GameSettings.PLAYER_HIT_FLASH_TIME
	var away: Vector2 = global_position - source_position
	if away.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		away = Vector2(-last_dir, -0.25)
	_last_hit_direction = away.normalized()
	_last_hit_damage = damage
	_take_hit_pose(_last_hit_direction, heavy)
	GameJuice.spawn_burst(&"hit_heavy" if heavy else &"hit", global_position, away.normalized(), get_visual_tint())


## Kill cam puppet only: the recorded knockout plays again (the burst and screen kick, no decals).
func replay_death() -> void:
	var tint: Color = get_visual_tint()
	GameJuice.spawn_burst(&"death", global_position, _last_hit_direction, tint)
	_throw_wreck(velocity, false)
	GameJuice.shockwave(global_position, 1.0, 0.5)
	GameJuice.flash(Color(1.0, 0.97, 0.9, 1.0), 0.14, 0.12)
	GameJuice.shake(GameSettings.PLAYER_DEATH_SHAKE_STRENGTH * 0.7, GameSettings.PLAYER_DEATH_SHAKE_TIME)


## Down pressed in the air (rising or falling) with the research: the jump and fall states hand over to the
## slam. Not under water, and not while stunned.
func can_slam() -> bool:
	if _slamming or not movement_enabled or _is_eliminated or _stun_timer > 0.0:
		return false
	if is_grounded() or is_in_water():
		return false
	return not ResearchManager.get_ground_slam_profile(player_slot).is_empty()


func _update_slam_input() -> void:
	if _state_machine == null or _state_machine.current_state == null:
		return
	if not (_state_machine.current_state.name in [&"JumpState", &"FallState"]):
		return
	if is_down_pressed() and can_slam():
		_state_machine.change_state("SlamState")


## SlamState.enter: a beat of hang in the air, then the dive.
func begin_slam() -> void:
	_slamming = true
	_slam_hang_timer = GameSettings.PLAYER_SLAM_HANG_TIME
	_carried_speed = 0.0
	velocity = Vector2.ZERO
	_body_punch_scale = Vector2(1.2, 0.82)
	AudioDirector.play_at(&"dash", global_position, -2.0, 0.7)


## One step of the slam (SlamState): hang, then straight down at PLAYER_SLAM_SPEED with the sideways speed
## bled off.
func update_slam(delta: float) -> void:
	if _slam_hang_timer > 0.0:
		_slam_hang_timer = maxf(_slam_hang_timer - delta, 0.0)
		velocity = Vector2.ZERO
		return
	velocity.x = move_toward(velocity.x, 0.0, GameSettings.PLAYER_SLAM_SPEED * 4.0 * delta)
	velocity.y = GameSettings.PLAYER_SLAM_SPEED


## SlamState, on touching the floor: the landing thump and, from Mk II, the throw (resolved like the dash
## shockwave: offline right here, online by the host). Mk III opens the spring window.
func land_slam() -> void:
	if not _slamming:
		return
	_slamming = false
	var profile: Dictionary = ResearchManager.get_ground_slam_profile(player_slot)
	var origin: Vector2 = global_position + Vector2(0.0, hover_dist - 2.0)
	if float(profile.get("spring", 1.0)) > 1.0:
		_slam_spring_timer = GameSettings.PLAYER_SLAM_SPRING_WINDOW
	if float(profile.get("radius", 0.0)) <= 0.0:
		if _is_local_view_player():
			GameJuice.shake(2.0, 0.08)
		return
	play_dash_shockwave_feedback(origin, 0.0, true)
	var world: Node = get_tree().get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	if world != null and world.has_method(&"request_dash_shockwave"):
		world.request_dash_shockwave(self, origin, 0.0, true)


## SlamState.exit (landed, or a dash / the water took over).
func end_slam() -> void:
	_slamming = false
	_slam_hang_timer = 0.0


# --- Dash (Movement research) ------------------------------------------------------------------------

func has_dash() -> bool:
	return ResearchManager.has_dash(player_slot)


func is_dashing() -> bool:
	return _dashing or _dash_timer > 0.0


func is_dash_protected() -> bool:
	return _dash_protection_timer > 0.0


func get_dash_direction() -> float:
	return _dash_direction


## 1.0 when the dash is ready, filling up while it recharges.
func get_dash_cooldown_ratio() -> float:
	var cooldown: float = ResearchManager.get_dash_cooldown(player_slot)
	if _dash_cooldown_timer <= 0.0 or cooldown <= 0.0:
		return 1.0
	return clampf(1.0 - _dash_cooldown_timer / cooldown, 0.0, 1.0)


func can_dash() -> bool:
	return has_dash() and movement_enabled and not _is_eliminated and _stun_timer <= 0.0 and _dash_cooldown_timer <= 0.0 and not _dashing \
		and (not _sliding or has_headroom())


## A press is remembered briefly, so tapping dash a moment before the cooldown ends still dashes.
func _update_dash_input(delta: float) -> void:
	if is_dash_pressed():
		_dash_buffer_timer = GameSettings.PLAYER_DASH_BUFFER_TIME
	else:
		_dash_buffer_timer = maxf(_dash_buffer_timer - delta, 0.0)
	if _dash_buffer_timer > 0.0 and can_dash() and _state_machine != null:
		_dash_buffer_timer = 0.0
		_state_machine.change_state("DashState")


func _update_dash_timers(delta: float) -> void:
	_dash_cooldown_timer = maxf(_dash_cooldown_timer - delta, 0.0)
	_dash_protection_timer = maxf(_dash_protection_timer - delta, 0.0)
	if control_mode == GameSettings.CONTROL_REMOTE and _dash_timer > 0.0:
		_dash_timer = maxf(_dash_timer - delta, 0.0)
		if _dash_timer <= 0.0 and _dash_fx != null:
			_dash_fx.stop_trail()


## Starts the burst (DashState.enter): along the stick, else the way the player faces. Cooldown, protection
## and the shockwave come from this player's Dashing marks.
func begin_dash() -> void:
	var direction: float = signf(get_move_direction())
	if direction == 0.0:
		direction = signf(last_dir) if last_dir != 0.0 else 1.0
	# Off a wall slide the stick still points into the wall: dash away from it instead of into it.
	if is_on_wall() and signf(get_wall_normal().x) == -direction:
		direction = -direction
	var protected: bool = ResearchManager.has_dash_protection(player_slot)
	_dash_direction = direction
	last_dir = direction
	_dashing = true
	_dash_timer = GameSettings.PLAYER_DASH_TIME
	_dash_cooldown_timer = ResearchManager.get_dash_cooldown(player_slot)
	_dash_shockwave_armed = ResearchManager.has_dash_shockwave(player_slot)
	if protected:
		_dash_protection_timer = GameSettings.PLAYER_DASH_TIME + GameSettings.PLAYER_DASH_PROTECTION_GRACE
	_external_launch = false
	velocity = Vector2(direction * GameSettings.PLAYER_DASH_SPEED, 0.0)
	_play_dash_feedback(direction, protected)
	_notify_dash(direction, protected, _dash_shockwave_armed)


## Lifts the dash over a low lip it ran into (up to PLAYER_DASH_STEP_HEIGHT), when the body fits above it
## and is clear going on. True when it stepped.
func try_dash_step_up() -> bool:
	var rise: Vector2 = Vector2(0.0, -GameSettings.PLAYER_DASH_STEP_HEIGHT)
	var ahead: Vector2 = Vector2(_dash_direction * 6.0, 0.0)
	if test_move(global_transform, rise) or test_move(global_transform.translated(rise), ahead):
		return false
	global_position += rise
	return true


## One physics step of the burst; true once it has run its course.
func advance_dash(delta: float) -> bool:
	_dash_timer = maxf(_dash_timer - delta, 0.0)
	return _dash_timer <= 0.0


## Leaves the burst (DashState.exit, or a jump out of it): carries on at a little over run speed (stops
## against a wall) and releases the shockwave. Safe to call twice.
func end_dash() -> void:
	if not _dashing:
		return
	_dashing = false
	_dash_timer = 0.0
	if _dash_fx != null:
		_dash_fx.stop_trail()
	velocity.x = 0.0 if is_on_wall() else _dash_direction * speed * GameSettings.PLAYER_DASH_EXIT_SPEED_RATIO
	velocity.y = 0.0
	_body_punch_scale = Vector2(0.9, 1.08)
	if _dash_shockwave_armed:
		_dash_shockwave_armed = false
		_release_dash_shockwave()


## Stops a dash without its exit: a knockback or an elimination took over.
func _cancel_dash() -> void:
	_dashing = false
	_dash_timer = 0.0
	_dash_shockwave_armed = false
	if _dash_fx != null:
		_dash_fx.stop_trail()


func _release_dash_shockwave() -> void:
	var origin: Vector2 = global_position
	play_dash_shockwave_feedback(origin, _dash_direction)
	var world: Node = get_tree().get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	if world != null and world.has_method(&"request_dash_shockwave"):
		world.request_dash_shockwave(self, origin, _dash_direction)


## Who a dash shockwave released at origin throws, and how: every enemy in reach that is not itself inside a
## protected dash, sent away from the blast (along the dash when straight above it). Offline and on the host.
func get_dash_shockwave_hits(origin: Vector2, direction: float, slam: bool = false) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var knockback: Vector2 = GameSettings.PLAYER_DASH_SHOCKWAVE_KNOCKBACK
	var radius: float = GameSettings.PLAYER_DASH_SHOCKWAVE_RADIUS
	if slam:
		# A Ground Slam landing (Mk II+): its reach and push come from this player's marks.
		var profile: Dictionary = ResearchManager.get_ground_slam_profile(player_slot)
		radius = float(profile.get("radius", 0.0))
		knockback = profile.get("knockback", Vector2.ZERO)
		if radius <= 0.0:
			return hits
	for target in _get_players_in_radius_from(origin, radius, false):
		if target.player_slot == player_slot or target.is_dash_protected():
			continue
		var side: float = signf(target.global_position.x - origin.x)
		if absf(target.global_position.x - origin.x) < 4.0:
			side = direction if direction != 0.0 else 1.0
		hits.append({"target": target, "velocity": Vector2(side * knockback.x, knockback.y)})
	return hits


## A weapon part's trait just took hold on this fighter (see GameJuice.spawn_callout).
func show_trait_callout(text: String, color: Color) -> void:
	GameJuice.spawn_callout(global_position, text, color, get_instance_id())


## Shocking Rounds MK II: while their shock lasts, no shield goes up (and a raised one drops).
func is_guard_broken() -> bool:
	return status_effect_manager != null and status_effect_manager.has_flag(&"breaks_guard")


## Poison Rounds MK II: while their poison lasts, nothing heals this player.
func is_healing_blocked() -> bool:
	return status_effect_manager != null and status_effect_manager.has_flag(&"no_heal")


## Shoved by a hit (the impact trait, a blast's throw): a throw like the dash shockwave's, without its stun.
func receive_hit_knockback(knockback: Vector2) -> void:
	if knockback.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED or is_dash_protected():
		return
	KillLog.note_shove(self, 0, &"impact")
	receive_knockback(knockback, global_position - knockback.normalized() * 32.0, 0.0)


## Thrown by a dash shockwave. Only the side that moves this player applies the throw (with a short stun so
## it is not steered straight back); everywhere else this is just the feedback.
func receive_knockback(knockback: Vector2, _source_position: Vector2, stun: float = GameSettings.PLAYER_DASH_SHOCKWAVE_STUN) -> void:
	var away: Vector2 = Vector2(signf(knockback.x), -0.35).normalized()
	GameJuice.spawn_burst(&"knockback", global_position, away, Color.WHITE)
	_body_punch_scale = Vector2(1.22, 0.8)
	if _face != null:
		_face.set_expression(PlayerFace.Mood.SHOCKED, 0.4)
	if _is_local_view_player():
		GameJuice.shake(2.4, 0.1)
		GameJuice.kick(away, 4.0)
	if control_mode == GameSettings.CONTROL_REMOTE or _is_eliminated:
		return
	_cancel_dash()
	velocity = knockback
	_external_launch = true
	_stun_timer = maxf(_stun_timer, stun)
	if _state_machine != null:
		_state_machine.change_state("JumpState" if knockback.y < 0.0 else "FallState")


## Mirrors a dash the other side started (dash packet): the trail and sound, the cooldown for the HUD and,
## on the host, the protection window this player's hits are judged by.
func apply_remote_dash(direction: float, protected: bool) -> void:
	if direction != 0.0:
		_dash_direction = signf(direction)
	last_dir = _dash_direction
	_dash_timer = GameSettings.PLAYER_DASH_TIME
	_dash_cooldown_timer = ResearchManager.get_dash_cooldown(player_slot)
	if protected:
		_dash_protection_timer = GameSettings.PLAYER_DASH_TIME + GameSettings.PLAYER_DASH_PROTECTION_GRACE
	_play_dash_feedback(_dash_direction, protected)


func _play_dash_feedback(direction: float, protected: bool) -> void:
	GameJuice.spawn_burst(&"dash", global_position + Vector2(-direction * 10.0, hover_dist * 0.5), Vector2(direction, 0.0), get_visual_tint())
	AudioDirector.play_at(&"dash", global_position)
	if protected:
		AudioDirector.play_at(&"dash_dodge", global_position)
	_body_punch_scale = Vector2(1.32, 0.74)
	if _dash_fx != null:
		_dash_fx.start_trail()
	if _face != null:
		_face.set_expression(PlayerFace.Mood.FOCUS, GameSettings.PLAYER_DASH_TIME + 0.1)
	if _is_local_view_player():
		GameJuice.kick(Vector2(direction, 0.0), 2.5)


func play_dash_shockwave_feedback(origin: Vector2, direction: float, slam: bool = false) -> void:
	KillLog.note_event(&"shockwave", origin, {"direction": direction, "slam": slam, "slot": player_slot})
	if slam:
		# The slam's ring spreads both ways along the floor, wider than the dash's.
		var reach: float = float(ResearchManager.get_ground_slam_profile(player_slot).get("radius", 120.0)) / 120.0
		GameJuice.spawn_burst(&"dash_shockwave", origin, Vector2.LEFT, get_visual_tint(), reach)
		GameJuice.spawn_burst(&"dash_shockwave", origin, Vector2.RIGHT, get_visual_tint(), reach)
		GameJuice.spawn_burst(&"land", origin, Vector2.UP, Color(0.78, 0.70, 0.54, 0.8), 1.4)
		AudioDirector.play_at(&"dash_shockwave", origin, 2.0, 0.75)
		GameJuice.shockwave(origin, 0.6 * reach, 0.45)
		if _is_local_view_player():
			GameJuice.shake(3.2, 0.12)
		return
	GameJuice.spawn_burst(&"dash_shockwave", origin, Vector2(direction, 0.0), get_visual_tint())
	AudioDirector.play_at(&"dash_shockwave", origin)
	GameJuice.shockwave(origin, 0.45, 0.35)
	if _is_local_view_player():
		GameJuice.shake(1.8, 0.08)


## A hit the dash's protection let through: a quick whiff instead of damage.
func play_dash_dodge_feedback() -> void:
	AudioDirector.play_at(&"dash_dodge", global_position)


func _notify_dash(direction: float, protected: bool, shockwave: bool) -> void:
	var world: Node = get_tree().get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	if world != null and world.has_method(&"request_dash"):
		world.request_dash(self, direction, protected, shockwave)


# --- Slide (Movement research) -----------------------------------------------------------------------

func is_down_pressed() -> bool:
	return _is_action_available(down_action, movement_enabled, true)


func is_sliding() -> bool:
	return _sliding if control_mode != GameSettings.CONTROL_REMOTE else _remote_sliding


func can_slide() -> bool:
	return not _sliding and _slide_lockout <= 0.0 and movement_enabled and not _is_eliminated and _stun_timer <= 0.0 \
		and is_grounded() and get_move_direction() != 0.0 and not ResearchManager.get_slide_profile(player_slot).is_empty()


## Down while running (a direction held on the ground) starts a slide; a press is remembered briefly.
func _update_slide_input(delta: float) -> void:
	_slide_lockout = maxf(_slide_lockout - delta, 0.0)
	if is_down_pressed():
		_slide_buffer_timer = GameSettings.PLAYER_SLIDE_BUFFER_TIME
	else:
		_slide_buffer_timer = maxf(_slide_buffer_timer - delta, 0.0)
	if _slide_buffer_timer > 0.0 and can_slide() and _state_machine != null and _state_machine.current_state.name == &"RunState":
		_slide_buffer_timer = 0.0
		_state_machine.change_state("SlideState")


## SlideState.enter: drops low along the held direction at the mark's speed (or the running speed, if faster).
func begin_slide() -> void:
	var profile: Dictionary = ResearchManager.get_slide_profile(player_slot)
	var direction: float = signf(get_move_direction())
	if direction == 0.0:
		direction = signf(last_dir) if last_dir != 0.0 else 1.0
	_sliding = true
	_slide_direction = direction
	last_dir = direction
	_slide_steer = bool(profile.get("steer", false))
	_slide_carry = bool(profile.get("carry", false))
	_slide_time_total = float(profile.get("time", 0.4))
	_slide_timer = _slide_time_total
	_slide_start_speed = maxf(float(profile.get("speed", speed)), absf(velocity.x))
	velocity.x = direction * _slide_start_speed
	_set_low_profile(true)
	_play_slide_feedback(direction)


## One step of the slide (SlideState). The speed eases from the start speed down to a jog over the slide's
## time; Mk III steers it. Once the time is up it ends where there is room to stand, otherwise it becomes a
## crawl (stick or the slide's way, turning at walls) until there is. True when the slide is over.
func update_slide(delta: float) -> bool:
	_slide_timer = maxf(_slide_timer - delta, 0.0)
	var input: float = get_move_direction()
	if _slide_timer > 0.0:
		var progress: float = 1.0 - _slide_timer / maxf(_slide_time_total, 0.01)
		var slide_speed: float = lerpf(_slide_start_speed, speed * 0.75, progress * progress)
		if _slide_steer and input != 0.0:
			velocity.x = move_toward(velocity.x, signf(input) * slide_speed, GameSettings.PLAYER_SLIDE_STEER_ACCELERATION * delta)
			if absf(velocity.x) > 1.0:
				_slide_direction = signf(velocity.x)
		else:
			velocity.x = _slide_direction * slide_speed
		last_dir = _slide_direction
		_slide_dust_timer -= delta
		if _slide_dust_timer <= 0.0:
			_slide_dust_timer = 0.05
			GameJuice.spawn_burst(&"run_dust", global_position + Vector2(_slide_direction * 12.0, GameSettings.PLAYER_SLIDE_HOVER - 2.0), Vector2(_slide_direction, 0.0), Color(0.76, 0.68, 0.50, 0.55))
		return false
	if has_headroom():
		return true
	if is_on_wall() and signf(get_wall_normal().x) == -_slide_direction:
		_slide_direction = -_slide_direction
	if input != 0.0:
		_slide_direction = signf(input)
	velocity.x = _slide_direction * GameSettings.PLAYER_SLIDE_CRAWL_SPEED
	last_dir = _slide_direction
	return false


## SlideState.exit: back on the feet (the caller made sure there is room), with a short lockout.
func end_slide() -> void:
	if not _sliding:
		return
	_sliding = false
	_slide_timer = 0.0
	_slide_lockout = GameSettings.PLAYER_SLIDE_LOCKOUT
	# Straight back to standing height, so the round body is not switched on inside the floor.
	if is_grounded():
		global_position.y = minf(global_position.y, _floor_y_below() - hover_dist)
	_set_low_profile(false)


## Mk III: jumping out of the slide keeps its speed in the air (it fades, see apply_horizontal_movement).
func jump_out_of_slide() -> void:
	var carried: float = absf(velocity.x)
	end_slide()
	jump()
	if _slide_carry:
		_carried_speed = carried


## Room to stand up here: the standing body (a ~15 px circle at standing height) touches no level geometry.
func has_headroom() -> bool:
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 14.5
	query.shape = circle
	query.transform = Transform2D(0.0, Vector2(global_position.x, _floor_y_below() - hover_dist - 1.0))
	query.collision_mask = 1
	query.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## The floor under the feet (the higher of the two foot rays), or where it would be at standing hover.
func _floor_y_below() -> float:
	var floor_y: float = global_position.y + hover_dist
	if _is_floor_ray(_ray_l):
		floor_y = minf(floor_y, _ray_l.get_collision_point().y)
	if _is_floor_ray(_ray_r):
		floor_y = minf(floor_y, _ray_r.get_collision_point().y)
	return floor_y


func _current_hover() -> float:
	return GameSettings.PLAYER_SLIDE_HOVER if is_sliding() else hover_dist


## Swaps the round standing body for the flat slide capsule (and back). Used by the owner and by remote
## copies, whose hitbox is what the host judges shots against.
func _set_low_profile(low: bool) -> void:
	if _standing_shape == null or _slide_shape == null:
		return
	_standing_shape.set_deferred(&"disabled", low)
	_slide_shape.set_deferred(&"disabled", not low)


func _play_slide_feedback(direction: float) -> void:
	GameJuice.spawn_burst(&"slide", global_position + Vector2(direction * 10.0, GameSettings.PLAYER_SLIDE_HOVER - 2.0), Vector2(direction, 0.0), Color.WHITE)
	AudioDirector.play_at(&"slide", global_position)
	_body_punch_scale = Vector2(1.2, 0.8)
	_slide_dust_timer = 0.05
	if _face != null:
		_face.set_expression(PlayerFace.Mood.FOCUS, 0.5)


## The other side's slide (player snapshot): the low hitbox the host judges shots against, the pose, the sound.
func _apply_remote_slide_state(snapshot: Dictionary) -> void:
	var sliding: bool = snapshot.get("slide", false) == true
	if sliding == _remote_sliding:
		return
	_remote_sliding = sliding
	_set_low_profile(sliding)
	if sliding:
		_slide_direction = signf(last_dir) if last_dir != 0.0 else 1.0
		_play_slide_feedback(_slide_direction)


## While sliding the feet stay planted on the floor: the leading one stretched out, the other tucked under.
func _update_slide_feet(floor_y: float) -> void:
	var direction: float = _slide_direction
	_set_feet(
		Vector2(global_position.x + direction * 17.0, floor_y) if direction < 0.0 else Vector2(global_position.x - 5.0, floor_y - 2.0),
		Vector2(global_position.x + direction * 17.0, floor_y) if direction > 0.0 else Vector2(global_position.x + 5.0, floor_y - 2.0)
	)


func apply_horizontal_movement(delta: float, max_speed: float, acceleration: float, friction: float) -> float:
	var direction: float = get_move_direction()
	var slow: float = get_status_speed_multiplier()
	var armor_speed_bonus: float = _get_dynamic_armor_speed_bonus(direction)
	max_speed += armor_speed_bonus
	max_speed *= slow
	acceleration *= slow
	friction *= slow
	var drift: float = get_wind_drift_speed()
	if _carried_speed > 0.0:
		max_speed = maxf(max_speed, _carried_speed)
	if direction != 0.0:
		last_dir = signf(direction)
		velocity.x = move_toward(velocity.x, direction * max_speed + drift, acceleration * delta)
	else:
		velocity.x = move_toward(velocity.x, drift, friction * delta)
	return direction


## Sideways speed the wind adds right now: running with a storm is faster, against it slower, and standing
## still lets it shove you. Airborne players catch far more of it than grounded ones.
func get_wind_drift_speed() -> float:
	if not WorldConditions.has_wind():
		return 0.0
	var grounded: bool = is_grounded()
	var share: float = WIND_GROUND_SHARE if grounded else WIND_AIR_SHARE
	var drift: float = WorldConditions.wind.x * _wind_exposure * share
	# Someone standing still digs in at a ledge: the storm alone never shoves a player off a cliff.
	if grounded and get_move_direction() == 0.0 and not _has_ground_ahead(signf(drift)):
		return 0.0
	return drift


func _has_ground_ahead(side: float) -> bool:
	if side == 0.0:
		return true
	var from: Vector2 = global_position + Vector2(side * 22.0, 0.0)
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, hover_dist + 40.0), 1)
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func get_wind_exposure() -> float:
	return _wind_exposure if WorldConditions.has_wind() else 0.0


## Players brace into a storm (lean upwind) and get buffeted by its gusts; sheltered players stand still.
func _wind_lean() -> float:
	if not WorldConditions.has_wind():
		return 0.0
	var strength: float = clampf(absf(WorldConditions.wind.x) / 250.0, 0.0, 1.0) * _wind_exposure
	var buffet: float = sin(_step_clock * 23.0) * sin(_step_clock * 7.3) * 0.05 * WorldConditions.storm
	return (-signf(WorldConditions.wind.x) * 0.14 + buffet) * strength


## Braced against a slide on ice: leaning back from the way the body skates.
func _slide_lean() -> float:
	return -signf(velocity.x) * 0.12 if _ice_sliding else 0.0


func _update_wind_exposure(delta: float) -> void:
	if not WorldConditions.has_wind():
		_wind_exposure = 1.0
		return
	var exclude: Array[RID] = [get_rid()]
	var target: float = WorldConditions.wind_exposure_at(get_world_2d().direct_space_state, global_position, exclude)
	_wind_exposure = move_toward(_wind_exposure, target, delta * 3.5)


func _get_dynamic_armor_speed_bonus(direction: float) -> float:
	var bonus: float = 0.0
	if health_component != null:
		var health_ratio: float = float(health_component.health) / float(health_component.max_health)
		var missing_ratio: float = clampf(1.0 - health_ratio, 0.0, 1.0)
		bonus += _get_armor_attribute(&"escape_speed_bonus") * missing_ratio

	if direction != 0.0 and _is_moving_towards_opponent(direction):
		bonus += _get_armor_attribute(&"chase_speed_bonus")

	if _adrenaline_timer > 0.0:
		bonus += _get_armor_attribute(&"adrenaline_speed_bonus")

	return bonus


func _is_moving_towards_opponent(direction: float) -> bool:
	var opponent: Player = _get_nearest_opponent()
	if opponent == null:
		return false
	var to_opponent: float = opponent.global_position.x - global_position.x
	return absf(to_opponent) > 2.0 and signf(to_opponent) == signf(direction)


func _get_nearest_opponent() -> Player:
	for node in get_tree().get_nodes_in_group(GameSettings.PLAYERS_GROUP):
		var other: Player = node as Player
		if other == null or other == self or other.is_eliminated():
			continue
		if other.player_slot == player_slot:
			continue
		return other
	return null


func get_status_speed_multiplier() -> float:
	if status_effect_manager == null:
		return 1.0
	return status_effect_manager.get_slow_multiplier()


## move_and_slide on this player's own clock. Velocity stays in units per second of their time, so a slowed
## player keeps the same arcs (jumps reach the same height) and just plays them out slower.
func move_and_slide_scaled() -> void:
	if time_scale >= 0.999:
		move_and_slide()
		return
	if time_scale <= 0.001:
		return
	velocity *= time_scale
	move_and_slide()
	velocity /= time_scale


func apply_gravity(delta: float, multiplier: float = 1.0) -> void:
	velocity.y = minf(velocity.y + gravity * multiplier * WorldConditions.gravity_scale * delta, max_fall_speed)


## Throws the player (geysers and other launchers): the short-hop gravity cut is skipped until the apex,
## so the throw reaches its full height whether or not jump is held.
func launch(launch_velocity: Vector2) -> void:
	velocity = launch_velocity
	_external_launch = true


func apply_better_jump_gravity(delta: float) -> void:
	var multiplier: float = 1.0
	if velocity.y >= 0.0:
		_external_launch = false
	if velocity.y > 0.0:
		multiplier = fall_gravity_multiplier
	elif velocity.y < 0.0 and not is_jump_held() and not _external_launch:
		multiplier = low_jump_gravity_multiplier
	apply_gravity(delta, multiplier)


func maintain_hover_height(delta: float) -> void:
	if not is_grounded():
		return

	var floor_y: float = _floor_y_below()
	var target_y: float = floor_y - _current_hover()
	global_position.y = lerpf(global_position.y, target_y, clampf(delta * hover_snap_speed, 0.0, 1.0))
	if velocity.y > 0.0:
		velocity.y = 0.0


func update_visual_movement(delta: float) -> void:
	var speed_ratio: float = clampf(absf(velocity.x) / maxf(speed, 1.0), 0.0, 1.0)
	var grounded: bool = is_grounded()
	_update_surface_feedback(delta, grounded, speed_ratio)
	if grounded:
		var look: float = velocity.x * look_ahead
		var floor_y: float = global_position.y + hover_dist
		if _is_floor_ray(_ray_l):
			floor_y = minf(floor_y, _ray_l.get_collision_point().y)
		if _is_floor_ray(_ray_r):
			floor_y = minf(floor_y, _ray_r.get_collision_point().y)

		if is_sliding():
			_update_slide_feet(floor_y)
			_was_visual_grounded = true
			_step_t_l = 1.0
			_step_t_r = 1.0
		else:
			var ideal_l: Vector2 = Vector2(global_position.x - foot_spread + look, floor_y)
			var ideal_r: Vector2 = Vector2(global_position.x + foot_spread + look, floor_y)
			var floor_l: bool = _is_floor_ray(_ray_l)
			var floor_r: bool = _is_floor_ray(_ray_r)
			if floor_l != floor_r:
				var edge_gap: float = foot_spread * GameSettings.PLAYER_EDGE_GAP_MULTIPLIER
				if floor_l:
					ideal_l.x = minf(ideal_l.x, _ray_l.get_collision_point().x)
					ideal_r.x = minf(ideal_r.x, ideal_l.x + edge_gap)
				else:
					ideal_r.x = maxf(ideal_r.x, _ray_r.get_collision_point().x)
					ideal_l.x = maxf(ideal_l.x, ideal_r.x - edge_gap)
			var move_dir: float = _get_visual_move_direction()
			var changed_direction: bool = (
				move_dir != 0.0
				and _last_visual_move_dir != 0.0
				and move_dir != _last_visual_move_dir
			)

			if not _was_visual_grounded:
				_set_feet(ideal_l, ideal_r)

			if _step_t_l < 1.0:
				_step_t_l = minf(_step_t_l + delta / step_duration, 1.0)
				foot_pos_l = _arc(_step_from_l, _step_to_l, _step_t_l, step_arc_h)
			if _step_t_r < 1.0:
				_step_t_r = minf(_step_t_r + delta / step_duration, 1.0)
				foot_pos_r = _arc(_step_from_r, _step_to_r, _step_t_r, step_arc_h)

			if _ice_sliding:
				# Gliding on ice: the feet stay planted and skate along under the body.
				_set_feet(ideal_l, ideal_r)
			elif changed_direction:
				_set_feet(ideal_l, ideal_r)
			elif _step_t_l >= 1.0 and _step_t_r >= 1.0:
				var dl: float = foot_pos_l.distance_to(ideal_l)
				var dr: float = foot_pos_r.distance_to(ideal_r)
				var l_ready: bool = (_step_clock - _last_step_time_l) >= stride_min_interval
				var r_ready: bool = (_step_clock - _last_step_time_r) >= stride_min_interval

				var prefer_left: bool = _last_stepped == 1
				if prefer_left:
					if dl > step_trigger and l_ready:
						_begin_step(true, ideal_l)
					elif dr > step_trigger and r_ready:
						_begin_step(false, ideal_r)
				else:
					if dr > step_trigger and r_ready:
						_begin_step(false, ideal_r)
					elif dl > step_trigger and l_ready:
						_begin_step(true, ideal_l)

			bounce_t += delta * GameSettings.PLAYER_BOUNCE_SPEED * speed_ratio
			_was_visual_grounded = true
			if move_dir != 0.0:
				_last_visual_move_dir = move_dir
	else:
		_was_visual_grounded = false
		_last_visual_move_dir = 0.0
		_step_t_l = 1.0
		_step_t_r = 1.0
		var hip: Vector2 = global_position + Vector2(0.0, hip_y_offset).rotated(rotation)
		var tuck_y: float = hover_dist * GameSettings.PLAYER_AIR_FOOT_HOVER_MULTIPLIER - air_foot_tuck_y
		var carry: Vector2 = global_position - _feet_carried_from
		if carry.length_squared() > AIR_CARRY_MAX * AIR_CARRY_MAX:
			carry = Vector2.ZERO
		foot_pos_l += carry
		foot_pos_r += carry
		# Pushing off the legs stretch and close, falling the knees come up and the feet part for the landing.
		var moving: Vector2 = carry / maxf(delta, 0.001)
		var rise: float = clampf(-moving.y / AIR_POSE_SPEED, 0.0, 1.0)
		var fall: float = clampf(moving.y / AIR_POSE_SPEED, 0.0, 1.0)
		var spread: float = air_foot_tuck_x * (1.0 - 0.35 * rise + 0.3 * fall)
		var trail: float = -clampf(moving.x / AIR_POSE_SPEED, -1.0, 1.0) * 5.0
		var target_l: Vector2 = hip + Vector2(trail - spread, tuck_y + 7.0 * rise - 2.0 * fall)
		var target_r: Vector2 = hip + Vector2(trail + spread, tuck_y + 3.5 * rise - 2.0 * fall)
		# Sliding down or clinging to a wall: both feet braced flat against it, one above the other.
		var wall_x: float = get_wall_contact_x()
		if wall_x != 0.0 and (velocity.y >= 0.0 or is_wall_clinging()):
			var wall_side: float = -signf(wall_x)
			var brace_y: float = -2.0 if is_wall_clinging() else 2.0
			target_l = global_position + Vector2(wall_side * 15.0, brace_y + 4.0)
			target_r = global_position + Vector2(wall_side * 14.0, brace_y + 15.0)
		foot_pos_l = foot_pos_l.lerp(target_l, delta * GameSettings.PLAYER_AIR_FOOT_LERP_SPEED)
		foot_pos_r = foot_pos_r.lerp(target_r, delta * GameSettings.PLAYER_AIR_FOOT_LERP_SPEED)
		bounce_t = lerp(bounce_t, 0.0, delta * GameSettings.PLAYER_BOUNCE_SPEED)
	_feet_carried_from = global_position

	var visual_direction: float = get_move_direction()
	if control_mode == GameSettings.CONTROL_REMOTE:
		visual_direction = clampf(velocity.x / maxf(speed, 1.0), -1.0, 1.0)
	# Sliding leans back against the run, feet first.
	var lean: float = -_slide_direction * 0.2 if is_sliding() else visual_direction * GameSettings.PLAYER_VISUAL_ROTATION_SCALE
	rotation = lerp_angle(
		rotation,
		lean + _wind_lean() + _slide_lean(),
		delta * GameSettings.PLAYER_VISUAL_ROTATION_LERP_SPEED
	)
	_update_body_sprite_direction()
	_update_wall_slide_feedback(delta, grounded)


func _update_wall_slide_feedback(delta: float, grounded: bool) -> void:
	var wall_x: float = get_wall_contact_x()
	if grounded or wall_x == 0.0 or velocity.y < 30.0:
		_wall_slide_timer = 0.0
		return
	_wall_slide_timer -= delta
	if _wall_slide_timer > 0.0:
		return
	_wall_slide_timer = WALL_SLIDE_FEEDBACK_INTERVAL
	var wall_normal: Vector2 = Vector2(signf(wall_x), 0.0)
	var contact: Vector2 = global_position - wall_normal * 14.0 + Vector2(0.0, 6.0)
	GameJuice.spawn_burst(&"wall_dust", contact, wall_normal, Color.WHITE)
	AudioDirector.play_at(&"wall_slide", contact)


func _update_face() -> void:
	if _face == null:
		return
	var look: Vector2 = Vector2(signf(last_dir) if last_dir != 0.0 else 1.0, 0.0) * 0.6
	var aim: Vector2 = get_aim_world_position() - global_position
	if aim.length_squared() > 16.0:
		look = aim / maxf(aim.length(), 1.0) * clampf(aim.length() / 140.0, 0.45, 1.0)
	if _block_active:
		look = get_block_direction()
	_face.look_target = look
	var health_ratio: float = 1.0
	if health_component != null:
		health_ratio = float(health_component.health) / maxf(float(health_component.max_health), 1.0)
	_face.set_sweating(health_ratio <= LOW_HEALTH_RATIO)


func _is_local_view_player() -> bool:
	if control_mode != GameSettings.CONTROL_LOCAL:
		return false
	if NetworkSession.is_steam_match_active():
		return player_slot == NetworkSession.local_player_slot
	return is_in_group(GameSettings.LOCAL_PLAYERS_GROUP)


func apply_hit_feedback(source_position: Vector2, damage: int = GameSettings.PROJECTILE_DAMAGE) -> void:
	var away_from_source: Vector2 = global_position - source_position
	if away_from_source.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		away_from_source = Vector2(-last_dir, -0.25)
	_hit_flash_timer = GameSettings.PLAYER_HIT_FLASH_TIME
	_hit_feedback_guard_timer = 0.09
	if _pending_hit_count == 0:
		_flush_hit_feedback.call_deferred()
	_pending_hit_count += 1
	_pending_hit_damage += maxi(damage, 0)
	_pending_hit_direction += away_from_source.normalized() * float(maxi(damage, 1))


## A round reports how it flew when it strikes, so the hit is shown along its path: where on the round body
## it touched says little about where the shot came from.
func note_round_strike(direction: Vector2) -> void:
	_round_direction = direction.normalized()
	_round_direction_until = Time.get_ticks_msec() + 120


func _shown_hit_direction(pushed: Vector2) -> Vector2:
	return _round_direction if Time.get_ticks_msec() < _round_direction_until else pushed


func _flush_hit_feedback() -> void:
	var damage: int = _pending_hit_damage
	var hits: int = _pending_hit_count
	var hit_direction: Vector2 = _pending_hit_direction.normalized() if _pending_hit_direction.length_squared() > 0.0001 else Vector2(-last_dir, -0.25).normalized()
	_pending_hit_damage = 0
	_pending_hit_count = 0
	_pending_hit_direction = Vector2.ZERO
	if hits <= 0 or not is_inside_tree():
		return
	var shown_direction: Vector2 = _shown_hit_direction(hit_direction)
	_last_hit_direction = shown_direction
	_last_hit_damage = damage
	var tint: Color = GameSettings.player_color_value(_get_effective_color_id())
	# Several pellets at once may shove harder than a single bullet, but stay controllable.
	var max_ratio: float = 1.8 if hits == 1 else 2.4
	var damage_ratio: float = clampf(float(damage) / maxf(float(GameSettings.PROJECTILE_DAMAGE), 1.0), 0.75, max_ratio)

	var heavy: bool = damage >= 40
	_take_hit_pose(shown_direction, heavy)

	if control_mode != GameSettings.CONTROL_REMOTE and movement_enabled:
		var ice_shove: float = ICE_KNOCKBACK_SCALE if is_on_ice() else 1.0
		velocity.x += hit_direction.x * GameSettings.PLAYER_HIT_KNOCKBACK_X * damage_ratio * ice_shove
		velocity.y -= GameSettings.PLAYER_HIT_KNOCKBACK_Y * damage_ratio

	GameJuice.spawn_burst(&"hit_heavy" if heavy else &"hit", global_position, shown_direction, tint, 1.0 + 0.12 * float(hits - 1))
	AudioDirector.play_at(&"hit_heavy" if heavy else &"hit", global_position)
	GameJuice.shake(GameSettings.PLAYER_HIT_SHAKE_STRENGTH * damage_ratio, GameSettings.PLAYER_HIT_SHAKE_TIME)
	GameJuice.kick(shown_direction, 6.0 * damage_ratio)
	GameJuice.spawn_damage_number(global_position, damage, tint, get_instance_id())
	ImpactDecals.splatter_around(global_position, tint, 1 if not heavy else 2, 70.0)
	# The world holds its breath for a hit; burns and other small ticks pass without it.
	if damage >= HITSTOP_MIN_DAMAGE:
		GameJuice.hitstop(0.075 if heavy else 0.05, 0.04)
	if _is_local_view_player():
		AudioDirector.play(&"hurt")
		GameJuice.flash(Color(0.9, 0.05, 0.08, 1.0), 0.16 * damage_ratio, 0.22)
		GameJuice.aberration(0.6 * damage_ratio, 0.22)


## The body gives way to a hit: it squashes, tips over backwards and the cloth is thrown back.
func _take_hit_pose(hit_direction: Vector2, heavy: bool) -> void:
	_body_punch_scale = Vector2(1.24, 0.78) if heavy else Vector2(1.18, 0.84)
	_body_sprite.rotation += hit_direction.x * (0.7 if heavy else 0.45)
	if _headband != null:
		_headband.push(hit_direction * (900.0 if heavy else 600.0))
	if _face != null:
		_face.set_expression(PlayerFace.Mood.HURT, 0.38)


## The knocked-out body flies on without the fighter. Runs at the end of the frame, once every hit of the
## volley that did it has been counted.
func _throw_wreck(carried: Vector2, leaves_paint: bool) -> void:
	if not is_inside_tree():
		return
	var direction: Vector2 = _shown_hit_direction(_pending_hit_direction if _pending_hit_count > 0 else _last_hit_direction)
	var damage: int = maxi(_pending_hit_damage, _last_hit_damage)
	var light: Vector2 = Vector2(-_light_direction.x, _light_direction.y) if _body_sprite.flip_h else _light_direction
	var wreck: FighterWreck = FighterWreck.new()
	wreck.setup(_body_sprite, get_node_or_null(^"Gun/VisualRoot/ExtensionVisuals") as WeaponExtensionVisuals, get_visual_tint(), signf(last_dir) if last_dir != 0.0 else 1.0, light.rotated(_body_sprite.global_rotation))
	wreck.wear(ArmorInventory.get_loadout_for_player(_get_effective_armor_player_slot()), global_position + Vector2(-signf(last_dir) * 14.0, 2.0))
	var world: Node = get_tree().get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	wreck.position = global_position
	(world if world != null else get_parent()).add_child(wreck)
	wreck.launch(direction, clampf(float(damage - 15) / 60.0, 0.0, 1.0), carried, leaves_paint)


func apply_stun(duration: float) -> void:
	_stun_timer = maxf(_stun_timer, duration)
	_spawn_status_feedback(&"shock", global_position, Vector2.UP)


func _on_status_effect_added(effect_name: StringName) -> void:
	_spawn_status_feedback(effect_name, global_position, Vector2.UP)


func _update_status_effect_feedback(delta: float) -> void:
	if status_effect_manager == null or status_effect_manager.get_active_count() <= 0:
		_status_fx_timer = 0.0
		return

	_status_fx_phase += delta * 11.0
	_status_fx_timer -= delta
	if _status_fx_timer > 0.0:
		return

	_status_fx_timer = 0.16
	var active_names: Array[StringName] = status_effect_manager.get_active_effect_names()
	for effect_name in active_names:
		var offset: Vector2 = Vector2(cos(_status_fx_phase), sin(_status_fx_phase * 1.37)) * 18.0
		_spawn_status_feedback(effect_name, global_position + offset, offset.normalized())


func _spawn_status_feedback(effect_name: StringName, world_position: Vector2, direction: Vector2) -> void:
	match effect_name:
		&"freeze":
			GameJuice.spawn_burst(&"freeze", world_position, direction, Color(0.35, 0.78, 1.0, 0.86))
			AudioDirector.play_at(&"freeze", world_position)
		&"shock":
			GameJuice.spawn_burst(&"shock", world_position, direction, Color(1.0, 0.9, 0.22, 0.9))
			AudioDirector.play_at(&"shock", world_position)
		&"poison":
			GameJuice.spawn_burst(&"poison", world_position, direction, Color(0.42, 1.0, 0.42, 0.72))
			AudioDirector.play_at(&"poison", world_position)
		&"stagger":
			GameJuice.spawn_burst(&"knockback", world_position, direction, Color.WHITE)
		&"burn":
			GameJuice.spawn_burst(&"hit", world_position, direction, Color(1.0, 0.5, 0.18, 0.9), 0.8)
		&"frozen":
			GameJuice.spawn_burst(&"freeze", world_position, direction, Color(0.7, 0.92, 1.0, 1.0), 1.4)
			AudioDirector.play_at(&"freeze", world_position, 3.0, 0.8)


func _update_movement_timers(delta: float) -> void:
	_jump_pressed_now = is_jump_pressed()
	_slam_spring_timer = maxf(_slam_spring_timer - delta, 0.0)
	if _jump_pressed_now:
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)

	if _carried_speed > 0.0:
		_carried_speed = maxf(_carried_speed - GameSettings.PLAYER_SLIDE_CARRY_DECAY * delta, 0.0)
		if is_on_floor() and velocity.y >= 0.0:
			_carried_speed = 0.0
	if is_grounded():
		_coyote_timer = coyote_time
		_wall_jumps_used = 0
		_air_jumps_used = 0
		_wall_cling_used = false
		_wall_cling_timer = 0.0
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)


func _update_block_input() -> void:
	if _block_active:
		if is_guard_broken():
			_end_block()
			return
		_refresh_block_direction()
		return
	if is_guard_broken():
		return

	if is_block_pressed():
		_block_buffer_timer = GameSettings.PLAYER_BLOCK_BUFFER_TIME
	if _block_buffer_timer > 0.0 and _block_cooldown_timer <= 0.0:
		_block_buffer_timer = 0.0
		_begin_block()


func _update_block_timers(delta: float) -> void:
	if _block_active:
		if control_mode == GameSettings.CONTROL_REMOTE:
			return
		_refresh_block_direction()
		_block_timer = maxf(_block_timer - delta, 0.0)
		if _block_timer <= 0.0:
			_end_block()
	else:
		_block_cooldown_timer = maxf(_block_cooldown_timer - delta, 0.0)
	_block_buffer_timer = maxf(_block_buffer_timer - delta, 0.0)


func _begin_block() -> void:
	_refresh_block_direction()
	_block_active = true
	_block_timer = block_duration
	_block_cooldown_timer = 0.0
	_healing_field_has_position = false
	if control_mode == GameSettings.CONTROL_LOCAL:
		ResearchQuestManager.record_local_action(ResearchQuestManager.EVENT_BLOCK_ATTEMPT)
	AudioDirector.play_at(&"block_raise", global_position)
	if _face != null:
		_face.set_expression(PlayerFace.Mood.FOCUS, block_duration)
	_apply_block_start_armor_effects()
	_notify_block_state(true)


func _end_block() -> void:
	if not _block_active:
		return
	_block_active = false
	_block_timer = 0.0
	_block_cooldown_timer = block_cooldown
	if control_mode == GameSettings.CONTROL_LOCAL:
		_notify_block_state(false)


func _refresh_block_direction() -> void:
	var aim_vector: Vector2 = get_aim_world_position() - global_position
	if aim_vector.length_squared() <= GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED:
		var fallback_dir: float = signf(last_dir)
		if fallback_dir == 0.0:
			fallback_dir = 1.0
		aim_vector = Vector2(fallback_dir, 0.0)
	_block_direction = aim_vector.normalized()


func _apply_block_start_armor_effects() -> void:
	if _get_armor_attribute(&"instant_reload_on_block") <= 0.0:
		return
	_gun.instant_reload()


func _update_block_armor_effects(delta: float) -> void:
	var healing_radius: float = _get_armor_attribute(&"healing_radius")
	var healing_rate: float = _get_armor_attribute(&"healing_rate")

	if _block_active and healing_radius > 0.0 and healing_rate > 0.0:
		if not _healing_field_has_position:
			_healing_field_position = global_position
			_healing_field_has_position = true
		_healing_field_timer = GameSettings.PLAYER_HEALING_FIELD_DURATION
		_healing_field_radius = healing_radius
		_healing_field_rate = healing_rate
	elif _healing_field_timer > 0.0:
		_healing_field_timer = maxf(_healing_field_timer - delta, 0.0)
	else:
		_healing_field_progress = 0.0
		_healing_field_has_position = false

	var field_active: bool = _healing_field_timer > 0.0
	_update_healing_area_visual(_healing_field_radius if field_active else 0.0, delta)
	if field_active:
		_update_healing_shield(delta, _healing_field_radius, _healing_field_rate)

	if not _block_active:
		_frosty_aura_timer = 0.0
		return

	_update_frosty_shield(delta)
	_update_pull_shield(delta)


func _update_frosty_shield(delta: float) -> void:
	var radius: float = _get_armor_attribute(&"frosty_radius")
	if radius <= 0.0:
		return
	_frosty_aura_timer -= delta
	if _frosty_aura_timer > 0.0:
		return
	_frosty_aura_timer = 0.18

	var slow_multiplier: float = clampf(_get_armor_attribute(&"frosty_speed_multiplier"), 0.05, 1.0)
	var duration: float = maxf(_get_armor_attribute(&"frosty_duration"), 0.05)
	for target in _get_players_in_radius(radius, false):
		if target.status_effect_manager == null:
			continue
		target.status_effect_manager.apply_effect(&"freeze", {
			"duration": duration,
			"speed_multiplier": slow_multiplier,
			"tint_color": Color(0.36, 0.82, 1.0, 0.55),
		})


func _update_healing_shield(delta: float, radius: float, heal_rate: float) -> void:
	if radius <= 0.0 or heal_rate <= 0.0:
		_healing_field_progress = 0.0
		return

	_healing_field_progress += heal_rate * delta
	var heal_amount: int = int(floor(_healing_field_progress))
	if heal_amount <= 0:
		return
	_healing_field_progress -= float(heal_amount)

	for target in _get_players_in_radius_from(_healing_field_position, radius, true):
		if target.health_component != null:
			target.health_component.heal(heal_amount)


func _update_healing_area_visual(radius: float, delta: float) -> void:
	if _healing_area == null or _healing_area_fill == null or _healing_area_ring == null:
		return

	if radius <= 0.0:
		_healing_area.hide()
		_healing_area_visual_radius = 0.0
		return

	_healing_area.show()
	_healing_area.global_position = _healing_field_position if _healing_field_has_position else global_position
	_healing_area.global_rotation = 0.0
	_healing_area.global_scale = Vector2.ONE
	_healing_area_visual_phase += delta * 1.4

	if not is_equal_approx(_healing_area_visual_radius, radius):
		_healing_area_visual_radius = radius
		_healing_area_fill.polygon = _build_circle_points(radius)
		var ring_points: PackedVector2Array = _build_circle_points(radius)
		ring_points.append(ring_points[0])
		_healing_area_ring.points = ring_points

	var pulse: float = 0.5 + sin(_healing_area_visual_phase) * 0.5
	_healing_area_fill.color = Color(
		HEALING_AREA_FILL_COLOR.r,
		HEALING_AREA_FILL_COLOR.g,
		HEALING_AREA_FILL_COLOR.b,
		lerpf(0.18, 0.26, pulse)
	)
	_healing_area_ring.default_color = Color(
		HEALING_AREA_RING_COLOR.r,
		HEALING_AREA_RING_COLOR.g,
		HEALING_AREA_RING_COLOR.b,
		lerpf(0.78, 1.0, pulse)
	)
	_healing_area_ring.width = lerpf(3.6, 4.8, pulse)


func _build_circle_points(radius: float) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for point_index in range(HEALING_AREA_SEGMENTS):
		var angle: float = TAU * float(point_index) / float(HEALING_AREA_SEGMENTS)
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	return points


func _update_pull_shield(delta: float) -> void:
	var radius: float = _get_armor_attribute(&"pull_radius")
	var strength: float = _get_armor_attribute(&"pull_strength")
	if radius <= 0.0 or strength <= 0.0:
		return

	for target in _get_players_in_radius(radius, false):
		var to_center: Vector2 = global_position - target.global_position
		var distance: float = to_center.length()
		if distance <= 1.0:
			continue
		var falloff: float = 1.0 - clampf(distance / radius, 0.0, 1.0)
		target.velocity += to_center.normalized() * strength * falloff * delta


func _get_players_in_radius(radius: float, include_self: bool) -> Array[Player]:
	return _get_players_in_radius_from(global_position, radius, include_self)


func _get_players_in_radius_from(center: Vector2, radius: float, include_self: bool) -> Array[Player]:
	var result: Array[Player] = []
	var radius_sq: float = radius * radius
	for node in get_tree().get_nodes_in_group(GameSettings.PLAYERS_GROUP):
		var player_node: Player = node as Player
		if player_node == null or player_node.is_eliminated():
			continue
		if player_node == self and not include_self:
			continue
		if center.distance_squared_to(player_node.global_position) <= radius_sq:
			result.append(player_node)
	return result


func _notify_block_state(active: bool) -> void:
	var world: Variant = get_tree().get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	if world == null:
		return
	world.request_block_state(self, active, get_block_direction(), get_block_cooldown_ratio())


# --- Time Control ---------------------------------------------------------------------------------------

func is_time_control_pressed() -> bool:
	if control_mode == GameSettings.CONTROL_LOCAL and not InputMap.has_action(time_control_action):
		return false
	return _is_action_available(time_control_action, movement_enabled, true)


func has_time_control() -> bool:
	return not ResearchManager.get_time_control_profile(player_slot).is_empty()


## Nobody casts from inside slowed time: the slowed player has to wait it out.
func can_cast_time_control() -> bool:
	return (
		movement_enabled
		and not _is_eliminated
		and _time_control_cooldown <= 0.0
		and _time_slow_timer <= 0.0
		and has_time_control()
	)


func is_time_slowed() -> bool:
	return _time_slow_timer > 0.0


func is_time_frozen() -> bool:
	return _time_freeze_timer > 0.0


## Seconds left of the current phase: the freeze while frozen, else the slow.
func get_time_slow_left() -> float:
	return _time_freeze_timer if _time_freeze_timer > 0.0 else _time_slow_timer


## 1 when Time Control is ready, rising from 0 while it recharges.
func get_time_control_charge() -> float:
	if _time_control_cooldown <= 0.0:
		return 1.0
	return clampf(1.0 - _time_control_cooldown / _time_control_cooldown_total, 0.0, 1.0)


func get_time_control_cooldown_left() -> float:
	return _time_control_cooldown


## Share of this player's own cast still holding the opponent slowed (1 just cast, 0 over).
func get_time_control_active_ratio() -> float:
	if _time_control_active_timer <= 0.0:
		return 0.0
	return clampf(_time_control_active_timer / _time_control_active_total, 0.0, 1.0)


## The world decides whether a cast goes through (round state, cooldown, targets); a refused press only
## answers with a sound when the player owns the ability.
func _update_time_control_input() -> void:
	if not is_time_control_pressed():
		return
	var world: Node = get_tree().get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	var cast: bool = world != null and world.has_method(&"request_time_control") and world.request_time_control(self)
	if not cast and control_mode == GameSettings.CONTROL_LOCAL and has_time_control():
		AudioDirector.play(&"time_denied")


## Starts the wait after this player's own cast; active_seconds is how long the opponent stays slowed.
func begin_time_control_cooldown(cooldown: float, active_seconds: float) -> void:
	_time_control_cooldown = cooldown
	_time_control_cooldown_total = maxf(cooldown, 0.01)
	_time_control_active_timer = active_seconds
	_time_control_active_total = maxf(active_seconds, 0.01)
	_body_punch_scale = Vector2(0.86, 1.14)
	if _face != null:
		_face.set_expression(PlayerFace.Mood.FOCUS, 0.6)
	GameJuice.spawn_burst(&"time_cast", global_position, Vector2.UP, TimeFlow.COLOR)
	AudioDirector.play_at(&"time_cast", global_position)


## Runs this player's clock at `scale` for `duration` seconds (a Time Control cast on them), after a full
## stop of `freeze_seconds` (Mk III). While frozen they lose at most a share of their maximum health and
## never their last point, so the freeze sets up a comeback instead of a free kill.
func apply_time_slow(scale: float, duration: float, freeze_seconds: float = 0.0) -> void:
	var was_slowed: bool = _time_slow_timer > 0.0
	_time_slow_scale = clampf(scale, 0.0, 1.0)
	_time_slow_timer = maxf(_time_slow_timer, duration + freeze_seconds)
	_time_slow_duration = maxf(_time_slow_timer, 0.01)
	if freeze_seconds > 0.0:
		_time_freeze_timer = maxf(_time_freeze_timer, freeze_seconds)
		if health_component != null:
			var allowed: int = int(ceil(float(health_component.max_health) * ResearchManager.TIME_FREEZE_DAMAGE_SHARE))
			health_component.damage_floor = maxi(1, health_component.health - allowed)
	if was_slowed:
		return
	if _face != null:
		_face.set_expression(PlayerFace.Mood.SHOCKED, 0.5)
	GameJuice.spawn_burst(&"time_slow", global_position, Vector2.UP, TimeFlow.COLOR)
	AudioDirector.play_at(&"time_freeze_start" if freeze_seconds > 0.0 else &"time_slow_start", global_position)
	AudioDirector.duck_music(-8.0, duration + freeze_seconds, 0.6)
	GameJuice.shockwave(global_position, 1.5, 0.9)
	GameJuice.flash(TimeFlow.COLOR, 0.22, 0.4)
	GameJuice.aberration(1.4, 0.55)
	GameJuice.zoom_punch(0.035)


func _update_time_control(delta: float) -> void:
	_time_control_cooldown = maxf(_time_control_cooldown - delta, 0.0)
	_time_control_active_timer = maxf(_time_control_active_timer - delta, 0.0)
	if _time_freeze_timer > 0.0:
		_time_freeze_timer = maxf(_time_freeze_timer - delta, 0.0)
		if _time_freeze_timer <= 0.0:
			_end_time_freeze()
	if _time_slow_timer > 0.0:
		_time_slow_timer = maxf(_time_slow_timer - delta, 0.0)
		if _time_slow_timer <= 0.0:
			_play_time_slow_end()
	var previous: float = time_scale
	var target: float = 1.0
	if _time_freeze_timer > 0.0:
		target = 0.0
	elif _time_slow_timer > 0.0:
		target = _time_slow_scale
	if time_scale != target:
		time_scale = move_toward(time_scale, target, delta / TIME_RAMP_SECONDS)
	if previous < 1.0 or time_scale < 1.0:
		TimeFlow.set_scale(player_slot, time_scale, global_position)


func _play_time_slow_end() -> void:
	GameJuice.spawn_burst(&"time_release", global_position, Vector2.UP, TimeFlow.COLOR)
	AudioDirector.play_at(&"time_slow_end", global_position)
	GameJuice.shockwave(global_position, 0.7, 0.5)
	if _is_local_view_player():
		GameJuice.aberration(0.6, 0.3)


func _end_time_freeze() -> void:
	if health_component != null:
		health_component.damage_floor = 0
	GameJuice.spawn_burst(&"time_release", global_position, Vector2.UP, TimeFlow.COLOR)
	AudioDirector.play_at(&"time_thaw", global_position)


## Velocity in world units per real second (the remote side extrapolates with it); `velocity` itself is
## in units per second of this player's own, possibly slowed, clock.
func get_world_velocity() -> Vector2:
	return velocity * time_scale


## Online: this player's Time Control as the host sees it, for the world snapshot ({} when idle).
func get_time_state() -> Dictionary:
	if _time_slow_timer <= 0.0 and _time_control_cooldown <= 0.0:
		return {}
	return {
		"slow": _time_slow_timer,
		"freeze": _time_freeze_timer,
		"scale": _time_slow_scale,
		"cooldown": _time_control_cooldown,
		"cooldown_total": _time_control_cooldown_total,
	}


## Online (client): lines Time Control up with the host's snapshot. A cast packet arrives a little after the
## host played it and may be lost or overtaken by a round reset, so timers further off than the tolerance
## are moved; closer ones are left alone so nothing visibly snaps. An ending slow is left to its own last
## frame, which plays the release.
func sync_time_state(state: Dictionary) -> void:
	var slow: float = float(state.get("slow", 0.0))
	var freeze: float = float(state.get("freeze", 0.0))
	if absf(slow - _time_slow_timer) > TIME_SYNC_TOLERANCE:
		if slow <= 0.0:
			_time_slow_timer = minf(_time_slow_timer, 0.001)
		else:
			_time_slow_timer = slow
			_time_slow_scale = clampf(float(state.get("scale", _time_slow_scale)), 0.0, 1.0)
			_time_slow_duration = maxf(_time_slow_duration, slow)
	if absf(freeze - _time_freeze_timer) > TIME_SYNC_TOLERANCE:
		_time_freeze_timer = minf(_time_freeze_timer, 0.001) if freeze <= 0.0 else freeze
	var cooldown: float = float(state.get("cooldown", 0.0))
	if absf(cooldown - _time_control_cooldown) > TIME_SYNC_TOLERANCE * 2.0:
		_time_control_cooldown = cooldown
		_time_control_cooldown_total = maxf(float(state.get("cooldown_total", _time_control_cooldown_total)), maxf(cooldown, 0.01))


## Ends any slow on this player at once (between rounds); the cooldown is kept.
func reset_time_control_state() -> void:
	_time_control_active_timer = 0.0
	_clear_time_slow()


func _clear_time_slow() -> void:
	_time_slow_timer = 0.0
	_time_freeze_timer = 0.0
	if health_component != null:
		health_component.damage_floor = 0
	if time_scale < 1.0:
		time_scale = 1.0
		TimeFlow.set_scale(player_slot, 1.0, global_position)


func _initialize_feet() -> void:
	_set_feet(
		global_position + Vector2(-foot_spread, hover_dist),
		global_position + Vector2(foot_spread, hover_dist)
	)


func _update_ground_rays() -> void:
	var target_len: float = maxf(hover_dist, GameSettings.PLAYER_FLOOR_RAY_MIN_LENGTH)
	_ray_l.target_position.y = target_len
	_ray_r.target_position.y = target_len


func _is_floor_ray(ray: RayCast2D) -> bool:
	if not ray.is_colliding():
		return false
	return ray.get_collision_normal().y <= GameSettings.PLAYER_FLOOR_NORMAL_Y_THRESHOLD


func _get_visual_move_direction() -> float:
	var input_direction: float = get_move_direction()
	if input_direction != 0.0:
		return signf(input_direction)
	if absf(velocity.x) > GameSettings.PLAYER_VISUAL_SPEED_THRESHOLD:
		return signf(velocity.x)
	return 0.0


func _set_feet(left: Vector2, right: Vector2) -> void:
	foot_pos_l = left
	foot_pos_r = right
	_step_from_l = foot_pos_l
	_step_to_l = foot_pos_l
	_step_from_r = foot_pos_r
	_step_to_r = foot_pos_r
	_step_t_l = 1.0
	_step_t_r = 1.0


func _arc(a: Vector2, b: Vector2, t: float, h: float) -> Vector2:
	var p: Vector2 = a.lerp(b, t)
	p.y -= sin(t * PI) * h
	return p


func _apply_player_palette() -> void:
	var effective_color_id: StringName = _get_effective_color_id()
	var limb_color: Color = GameSettings.player_color_value(effective_color_id)
	if _leg_renderer != null:
		_leg_renderer.col_leg = limb_color
	if _arm_renderer != null:
		_arm_renderer.col_arm = limb_color
	if _face != null:
		_face.skin_color = limb_color
	if _headband != null:
		_headband.set_team_color(limb_color)
	if _shield != null:
		_shield.self_modulate = limb_color
	if _halo != null:
		_halo.modulate = Color(limb_color.r, limb_color.g, limb_color.b, 0.2)
	if _armor_visual_root != null:
		_armor_visual_root.set_team_color(limb_color)
	var gun_visuals: WeaponExtensionVisuals = get_node_or_null(^"Gun/VisualRoot/ExtensionVisuals") as WeaponExtensionVisuals
	if gun_visuals != null:
		gun_visuals.set_accent(limb_color)
	_update_body_sprite_direction()


func _update_body_sprite_direction() -> void:
	if _body_sprite == null:
		return
	var facing_dir: float = signf(last_dir)
	if facing_dir == 0.0:
		facing_dir = 1.0
	_refresh_body_color()
	_body_sprite.flip_h = facing_dir < 0.0
	if _headband != null:
		_headband.facing = facing_dir


func _refresh_body_color() -> void:
	var color_id: StringName = _get_effective_color_id()
	if color_id == _body_color_id:
		return
	_body_color_id = color_id
	_body_sprite.texture = _get_body_texture(color_id)
	_body_sprite.modulate = _get_body_sprite_base_modulate(color_id)


## Towards the world's light, for the body's shading (WorldLight sets it every frame). The first call joins
## the body to that light.
func set_light_direction(direction: Vector2) -> void:
	if _body_material == null:
		return
	if not _in_world_light:
		_in_world_light = true
		var light: WorldLight = WorldLight.current(get_tree())
		if light != null:
			light.light_body(_body_material)
	var local: Vector2 = direction.rotated(-_body_sprite.global_rotation)
	if _body_sprite.flip_h:
		local.x = -local.x
	if local.distance_squared_to(_light_direction) > 0.0004:
		_light_direction = local
		_body_material.set_shader_parameter(&"light_dir", local)


func _setup_visual_extras() -> void:
	_body_material = ShaderMaterial.new()
	_body_material.shader = BODY_SHADER
	_body_sprite.material = _body_material
	_face = PlayerFace.new()
	_face.name = "Face"
	_face.body_sprite = _body_sprite
	_face.z_index = 3
	_headband = FighterHeadband.new()
	_headband.name = "Headband"
	_headband.body_sprite = _body_sprite
	add_child(_headband)
	add_child(_face)
	var shadow: GroundShadow = GroundShadow.new()
	shadow.name = "GroundShadow"
	add_child(shadow)
	_halo = Sprite2D.new()
	_halo.name = "TeamHalo"
	_halo.texture = FxLib.TEX_GLOW
	_halo.material = FxLib.additive_material()
	_halo.scale = Vector2(0.62, 0.62)
	_halo.z_index = -1
	_halo.show_behind_parent = true
	add_child(_halo)
	_dash_fx = DashFx.new()
	_dash_fx.name = "DashFx"
	add_child(_dash_fx)
	var capsule: CapsuleShape2D = CapsuleShape2D.new()
	capsule.radius = GameSettings.PLAYER_SLIDE_RADIUS
	capsule.height = 30.0
	_slide_shape = CollisionShape2D.new()
	_slide_shape.name = "SlideShape"
	_slide_shape.shape = capsule
	_slide_shape.rotation = PI * 0.5
	_slide_shape.disabled = true
	add_child(_slide_shape)
	var block_fx: BlockShieldFx = BlockShieldFx.new()
	block_fx.name = "BlockShieldFx"
	add_child(block_fx)
	var time_fx: TimeFieldFx = TimeFieldFx.new()
	time_fx.name = "TimeFieldFx"
	add_child(time_fx)


## Paint on the body, by its place in CareerText.PATTERNS (see player_body.gdshader).
func set_body_pattern(index: int) -> void:
	_body_material.set_shader_parameter(&"pattern", index)


func get_face() -> PlayerFace:
	return _face


func _get_effective_color_id() -> StringName:
	if GameSettings.is_valid_player_color(player_color_id):
		return player_color_id
	if player_slot == GameSettings.PLAYER_TWO_SLOT:
		return GameSettings.ONLINE_DEFAULT_REMOTE_COLOR
	return GameSettings.ONLINE_DEFAULT_LOCAL_COLOR


func _get_body_texture(color_id: StringName) -> Texture2D:
	var texture_path: String = _get_body_texture_path(color_id)
	if _has_body_texture_path(texture_path):
		if not _body_texture_cache.has(texture_path):
			_body_texture_cache[texture_path] = load(texture_path)
		var texture: Texture2D = _body_texture_cache[texture_path] as Texture2D
		if texture != null:
			return texture
	return DEFAULT_BODY_TEXTURE


func _has_body_texture(color_id: StringName) -> bool:
	return _has_body_texture_path(_get_body_texture_path(color_id))


func _has_body_texture_path(texture_path: String) -> bool:
	if not _body_texture_exists_cache.has(texture_path):
		_body_texture_exists_cache[texture_path] = ResourceLoader.exists(texture_path)
	return bool(_body_texture_exists_cache[texture_path])


func _get_body_texture_path(color_id: StringName) -> String:
	return BODY_TEXTURE_PATH % str(color_id)


func _get_body_sprite_base_modulate(color_id: StringName) -> Color:
	return Color.WHITE if _has_body_texture(color_id) else GameSettings.player_color_value(color_id)


func _begin_step(is_left: bool, target: Vector2) -> void:
	if absf(velocity.x) > GameSettings.PLAYER_VISUAL_SPEED_THRESHOLD:
		AudioDirector.play_at(&"step_ice" if is_on_ice() else WorldConditions.footstep, target)
	if is_left:
		_step_from_l = foot_pos_l
		_step_to_l = target
		_step_t_l = 0.0
		_last_stepped = 0
		_last_step_time_l = _step_clock
	else:
		_step_from_r = foot_pos_r
		_step_to_r = target
		_step_t_r = 0.0
		_last_stepped = 1
		_last_step_time_r = _step_clock


func _emit_jump_feedback(direction: Vector2) -> void:
	var dust_position: Vector2 = global_position + Vector2(0.0, hover_dist - 4.0)
	_body_punch_scale = Vector2(0.78, 1.22)
	if control_mode == GameSettings.CONTROL_LOCAL:
		ResearchQuestManager.record_local_action(ResearchQuestManager.EVENT_JUMP)
	GameJuice.spawn_burst(&"jump", dust_position, direction, Color(0.86, 0.78, 0.56, 0.65))
	AudioDirector.play_at(&"jump", global_position)


func _update_surface_feedback(delta: float, grounded: bool, speed_ratio: float) -> void:
	_update_ice_slide(delta, grounded)
	_update_water_feedback(delta)
	if grounded and not _last_feedback_grounded:
		var land_speed: float = maxf(_last_feedback_velocity_y, 0.0)
		if land_speed >= GameSettings.PLAYER_LAND_EFFECT_MIN_SPEED:
			var land_ratio: float = clampf(
				land_speed / GameSettings.PLAYER_HEAVY_LAND_EFFECT_SPEED,
				0.35,
				1.35
			)
			_body_punch_scale = Vector2(1.16 + land_ratio * 0.1, 0.86 - land_ratio * 0.08)
			GameJuice.spawn_burst(&"land", global_position + Vector2(0.0, hover_dist - 3.0), Vector2.UP, Color(0.78, 0.70, 0.54, 0.7), land_ratio)
			AudioDirector.play_at(&"land_heavy" if land_ratio > 1.0 else &"land", global_position)
			# The thud is the same everywhere; what gives under the feet is the world's own ground.
			var ground_event: StringName = &"step_ice" if is_on_ice() else WorldConditions.footstep
			if ground_event != &"step":
				AudioDirector.play_at(ground_event, global_position, 2.0 + 3.0 * land_ratio, 0.82)
			if _is_local_view_player():
				GameJuice.shake(1.1 * land_ratio, 0.07)

	if grounded and speed_ratio > 0.34 and absf(velocity.x) > GameSettings.PLAYER_VISUAL_SPEED_THRESHOLD:
		_run_dust_timer -= delta
		_step_sound_timer -= delta
		if _run_dust_timer <= 0.0:
			var move_direction: Vector2 = Vector2(signf(velocity.x), 0.0)
			# Ice kicks up no dust and water has its own ripples.
			if not is_on_ice() and not is_in_water():
				GameJuice.spawn_burst(&"run_dust", global_position + Vector2(0.0, hover_dist - 2.0), move_direction, Color(0.76, 0.68, 0.50, 0.5))
			_run_dust_timer = GameSettings.PLAYER_RUN_DUST_INTERVAL
	else:
		_run_dust_timer = minf(_run_dust_timer, GameSettings.PLAYER_RUN_DUST_INTERVAL)
		_step_sound_timer = minf(_step_sound_timer, GameSettings.PLAYER_STEP_SOUND_INTERVAL)

	_last_feedback_grounded = grounded
	_last_feedback_velocity_y = velocity.y


## Skidding on ice: braking or turning while the body keeps gliding throws up a spray of ice and scrapes.
func _update_ice_slide(delta: float, grounded: bool) -> void:
	var ground_speed: float = absf(velocity.x)
	var braking: bool = ground_speed < _last_ground_speed - 0.5
	_last_ground_speed = ground_speed
	var input: float = get_move_direction() if control_mode != GameSettings.CONTROL_REMOTE else 0.0
	var opposing: bool = input != 0.0 and signf(input) != signf(velocity.x)
	var was_sliding: bool = _ice_sliding
	_ice_sliding = grounded and is_on_ice() and ground_speed > ICE_SLIDE_MIN_SPEED and (opposing or (braking and input == 0.0))
	if not _ice_sliding:
		_ice_spray_timer = 0.0
		return
	var feet: Vector2 = global_position + Vector2(0.0, hover_dist - 2.0)
	if not was_sliding:
		AudioDirector.play_at(&"ice_skid", feet)
	_ice_spray_timer -= delta
	if _ice_spray_timer <= 0.0:
		_ice_spray_timer = ICE_SPRAY_INTERVAL
		GameJuice.spawn_burst(&"ice_spray", feet, Vector2(signf(velocity.x), 0.0), Color.WHITE, clampf(ground_speed / 250.0, 0.5, 1.3))


## Splashes where the body breaks the surface, ripples and strokes while wading or swimming.
func _update_water_feedback(delta: float) -> void:
	var depth: float = get_water_depth()
	if depth == -INF:
		return
	var surface: Vector2 = Vector2(global_position.x, WorldConditions.water_level)
	if _last_water_depth != -INF:
		if _last_water_depth <= 0.0 and depth > 0.0 and velocity.y > 120.0:
			GameJuice.spawn_burst(&"splash", surface, Vector2.UP, Color.WHITE, clampf(velocity.y / 500.0, 0.5, 1.6))
			AudioDirector.play_at(&"splash", surface)
		elif _last_water_depth > 0.0 and depth <= 0.0 and velocity.y < -200.0:
			GameJuice.spawn_burst(&"splash", surface, Vector2.UP, Color.WHITE, 0.6)
	_last_water_depth = depth
	if depth > -hover_dist and absf(velocity.x) > 40.0:
		_ripple_timer -= delta
		if _ripple_timer <= 0.0:
			_ripple_timer = SWIM_RIPPLE_INTERVAL
			GameJuice.spawn_burst(&"ripple", surface, Vector2(signf(velocity.x), 0.0), Color.WHITE)
			if depth > SWIM_ENTER_DEPTH * 0.5:
				AudioDirector.play_at(&"swim", global_position, -6.0)


func _update_feedback_visuals(delta: float) -> void:
	if _body_sprite == null:
		return

	_hit_flash_timer = maxf(_hit_flash_timer - delta, 0.0)
	_hit_feedback_guard_timer = maxf(_hit_feedback_guard_timer - delta, 0.0)

	var horizontal_ratio: float = clampf(absf(velocity.x) / maxf(speed, 1.0), 0.0, 1.0)
	var target_scale: Vector2 = Vector2(1.0 + horizontal_ratio * 0.05, 1.0 - horizontal_ratio * 0.035)
	if is_sliding():
		# Flattened low over the ground (the body sits PLAYER_SLIDE_HOVER up, so it must not sink in).
		target_scale = Vector2(1.22, 0.68)
	elif _last_feedback_grounded and horizontal_ratio < 0.08:
		_idle_visual_time += delta
		var idle_pulse: float = sin(_idle_visual_time * 2.4) * 0.012
		target_scale = Vector2(1.0 + idle_pulse, 1.0 - idle_pulse)
	elif not _last_feedback_grounded:
		var vertical_ratio: float = clampf(absf(velocity.y) / maxf(max_fall_speed, 1.0), 0.0, 1.0)
		target_scale = Vector2(1.0 - vertical_ratio * 0.11, 1.0 + vertical_ratio * 0.16)
	else:
		_idle_visual_time = 0.0

	_body_motion_scale = _body_motion_scale.lerp(target_scale, clampf(delta * GameSettings.PLAYER_BODY_SCALE_LERP_SPEED, 0.0, 1.0))
	_body_punch_scale = _body_punch_scale.lerp(Vector2.ONE, clampf(delta * GameSettings.PLAYER_BODY_PUNCH_RETURN_SPEED, 0.0, 1.0))

	var combined_scale: Vector2 = Vector2(
		_body_motion_scale.x * _body_punch_scale.x,
		_body_motion_scale.y * _body_punch_scale.y
	)
	_body_sprite.scale = Vector2(
		_body_base_scale.x * combined_scale.x,
		_body_base_scale.y * combined_scale.y
	)

	# Leaning into the run and bobbing with the steps is only drawn; the hitbox stays as it is.
	var lean: float = clampf(velocity.x / maxf(speed, 1.0), -1.4, 1.4) * GameSettings.PLAYER_BODY_LEAN
	if is_sliding():
		lean = 0.0
	_body_sprite.rotation = lerp_angle(_body_sprite.rotation, lean, 1.0 - exp(-12.0 * delta))
	var bob: float = -absf(sin(bounce_t)) * 2.2 * horizontal_ratio if _last_feedback_grounded else 0.0
	_body_sprite.position.y = lerpf(_body_sprite.position.y, bob, 1.0 - exp(-24.0 * delta))
	if _armor_visual_root != null:
		_armor_visual_root.follow_body(_body_sprite)

	_refresh_body_color()
	if _body_material != null:
		var hit_ratio: float = clampf(_hit_flash_timer / GameSettings.PLAYER_HIT_FLASH_TIME, 0.0, 1.0)
		if hit_ratio * hit_ratio != _shader_flash:
			_shader_flash = hit_ratio * hit_ratio
			_body_material.set_shader_parameter(&"flash", _shader_flash)
		var status_amount: float = 0.0
		var chrono: float = TimeFlow.strength_of(time_scale)
		if chrono > 0.0:
			# Slowed time wins over other status tints: it is the one the fight now turns on.
			status_amount = chrono * (0.5 + sin(Time.get_ticks_msec() * 0.003) * 0.08)
			_body_material.set_shader_parameter(&"status_tint", TimeFlow.COLOR)
		elif status_effect_manager != null and status_effect_manager.get_active_count() > 0:
			var tint: Color = status_effect_manager.get_tint_color()
			if tint != Color.WHITE:
				status_amount = 0.38 + sin(Time.get_ticks_msec() * 0.008) * 0.12
				_body_material.set_shader_parameter(&"status_tint", tint)
		if status_amount != _shader_status:
			_shader_status = status_amount
			_body_material.set_shader_parameter(&"status_amount", status_amount)
	_update_face()


func _on_health_changed(old_health: int, new_health: int) -> void:
	if new_health >= old_health or _hit_feedback_guard_timer > 0.0:
		return
	var fallback_source: Vector2 = global_position - Vector2(last_dir * 64.0, 0.0)
	apply_hit_feedback(fallback_source, old_health - new_health)


func _on_health_depleted() -> void:
	if _is_eliminated:
		return
	if ResearchManager.has_phoenix(player_slot) and not _phoenix_used:
		_phoenix_used = true
		health_component.health = maxi(1, int(roundf(float(health_component.max_health) * 0.4)))
		_hit_flash_timer = GameSettings.PLAYER_HIT_FLASH_TIME
		_body_punch_scale = Vector2(1.22, 0.78)
		GameJuice.spawn_burst(&"spawn", global_position, Vector2.UP, Color(1.0, 0.55, 0.12, 0.95))
		GameJuice.spawn_burst(&"explosion", global_position, Vector2.UP, Color(1.0, 0.55, 0.12, 0.95), 0.7)
		AudioDirector.play_at(&"phoenix", global_position)
		GameJuice.shake(3.4, 0.14)
		GameJuice.flash(Color(1.0, 0.6, 0.2, 1.0), 0.25, 0.3)
		if _face != null:
			_face.set_expression(PlayerFace.Mood.SHOCKED, 0.6)
		return
	var tint: Color = GameSettings.player_color_value(_get_effective_color_id())
	_hit_flash_timer = GameSettings.PLAYER_HIT_FLASH_TIME
	_body_punch_scale = Vector2(1.28, 0.72)
	GameJuice.spawn_burst(&"death", global_position, _shown_hit_direction(_pending_hit_direction if _pending_hit_count > 0 else _last_hit_direction), tint)
	_throw_wreck.call_deferred(velocity, true)
	AudioDirector.play_at(&"death", global_position)
	GameJuice.shake(GameSettings.PLAYER_DEATH_SHAKE_STRENGTH, GameSettings.PLAYER_DEATH_SHAKE_TIME)
	GameJuice.add_trauma(0.55)
	GameJuice.zoom_punch(0.06)
	GameJuice.flash(Color(1.0, 0.97, 0.9, 1.0), 0.18, 0.12)
	GameJuice.shockwave(global_position, 1.0, 0.5)
	GameJuice.aberration(1.4, 0.45)
	GameJuice.hitstop(0.12, 0.03)
	AudioDirector.duck_music(-10.0, 0.5, 1.4)
	ImpactDecals.splatter_around(global_position, tint, 7, 150.0)
	set_eliminated(true)


func _update_research_healing(delta: float) -> void:
	if NetworkSession.is_steam_match_active() and NetworkSession.mode != GameSettings.NETWORK_MODE_HOST:
		return
	var healing_cap_ratio: float = ResearchManager.get_passive_healing_cap(player_slot)
	var healing_rate: float = ResearchManager.get_passive_healing_rate(player_slot)
	if healing_cap_ratio <= 0.0 or healing_rate <= 0.0:
		_passive_heal_progress = 0.0
		return
	var target_health: int = int(floor(float(health_component.max_health) * healing_cap_ratio))
	var is_standing: bool = is_grounded() and absf(velocity.x) < 8.0 and absf(velocity.y) < 8.0
	if not is_standing or health_component.health >= target_health:
		_passive_heal_progress = 0.0
		return
	_passive_heal_progress += healing_rate * delta
	var heal_amount: int = int(floor(_passive_heal_progress))
	if heal_amount <= 0:
		return
	_passive_heal_progress -= float(heal_amount)
	health_component.health = mini(health_component.health + heal_amount, target_health)


func _run_delayed_damage(amount: int, duration: float, source_slot: int, source_position: Vector2) -> void:
	var tick_count: int = maxi(1, int(ceil(duration)))
	var tick_interval: float = duration / float(tick_count)
	var remaining_damage: int = amount
	for tick_index in range(tick_count):
		if not is_inside_tree() or _is_eliminated:
			return
		var ticks_left: int = tick_count - tick_index
		var tick_damage: int = maxi(1, int(roundf(float(remaining_damage) / float(ticks_left))))
		remaining_damage -= tick_damage
		var applied_damage: int = apply_resolved_damage(tick_damage, source_position)
		if tick_index == 0:
			_record_world_stat(source_slot, "hits", 1.0)
		_record_world_stat(source_slot, "damage", float(applied_damage))
		if source_slot > 0 and applied_damage > 0:
			ResearchManager.apply_local_life_steal(source_slot, applied_damage)
			_notify_player_damage_dealt(source_slot)
		if tick_index < tick_count - 1:
			await get_tree().create_timer(tick_interval, false).timeout


func _get_armor_attribute(attribute_name: StringName) -> float:
	return float(_armor_attributes.get(attribute_name, 0.0))


func _is_stationary_for_armor() -> bool:
	return is_grounded() and absf(velocity.x) < 8.0 and absf(velocity.y) < 8.0


func _notify_player_damage_dealt(source_slot: int) -> void:
	for node in get_tree().get_nodes_in_group(GameSettings.PLAYERS_GROUP):
		var player_node: Player = node as Player
		if player_node.player_slot == source_slot:
			player_node.note_damage_dealt()
			return
