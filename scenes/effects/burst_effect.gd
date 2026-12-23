extends Node2D

## One-shot composite effect. Built from FxLib emitters, glow flashes, rings and light flashes;
## frees itself once every child has finished.

const SPARK_COLOR: Color = Color(1.0, 0.78, 0.36, 1.0)
const SHIELD_COLOR: Color = Color(0.55, 0.95, 1.0, 1.0)

var _kind: StringName = &"run_dust"
var _direction: Vector2 = Vector2.UP
var _tint: Color = Color.WHITE
var _power: float = 1.0
var _life: float = 0.5
## Clock the effect plays on: below 1 when it spawned near a player in slowed time (set by GameJuice).
var time_scale: float = 1.0


func configure(kind: StringName, direction: Vector2, tint: Color = Color.WHITE, power: float = 1.0) -> void:
	_kind = kind
	_direction = direction.normalized() if direction.length_squared() > GameSettings.PLAYER_MIN_VECTOR_LENGTH_SQUARED else Vector2.UP
	_tint = tint
	_power = maxf(power, 0.1)


func _ready() -> void:
	FxLib.spawn_time_scale = time_scale
	_build()
	FxLib.spawn_time_scale = 1.0
	var timer: SceneTreeTimer = get_tree().create_timer(_life / maxf(time_scale, 0.05) + 0.35, false)
	timer.timeout.connect(queue_free)


func _track(lifetime: float) -> void:
	_life = maxf(_life, lifetime)


func _emit(params: Dictionary) -> void:
	_track(float(params.get("lifetime", 0.4)) * (1.0 + float(params.get("lifetime_randomness", 0.35))))
	FxLib.emit(self, params)


func _build() -> void:
	match _kind:
		&"run_dust":
			_emit({"amount": 3, "lifetime": 0.42, "direction": Vector2(-_direction.x, -0.35), "spread": 25.0,
				"speed": Vector2(20.0, 60.0), "gravity": Vector2(0, -18), "size": Vector2(0.18, 0.3), "curve": &"puff",
				"color": WorldConditions.dust_color, "damping": Vector2(40, 90)})
		&"wall_dust":
			_emit({"amount": 2, "lifetime": 0.35, "direction": Vector2(_direction.x, -0.6), "spread": 30.0,
				"speed": Vector2(20.0, 50.0), "gravity": Vector2(0, 30), "size": Vector2(0.12, 0.22), "curve": &"puff",
				"color": WorldConditions.dust_color})
			_emit({"texture": FxLib.TEX_DOT, "amount": 2, "lifetime": 0.3, "direction": Vector2(_direction.x, -0.4),
				"spread": 35.0, "speed": Vector2(40.0, 90.0), "gravity": Vector2(0, 500), "size": Vector2(0.07, 0.12),
				"color": WorldConditions.debris_color.lightened(0.3)})
		&"jump":
			# Dust rolls off to both sides along the ground and a few crumbs of it fly after the boots.
			for side in [-1.0, 1.0]:
				_emit({"texture": FxLib.TEX_SMOKE, "amount": 4, "lifetime": 0.5, "direction": Vector2(side, -0.12), "spread": 16.0,
					"speed": Vector2(50.0, 150.0), "gravity": Vector2(0, -24), "size": Vector2(0.09, 0.17), "curve": &"puff",
					"color": WorldConditions.dust_color, "damping": Vector2(160, 260), "spin": Vector2(-90, 90)})
			_emit({"texture": FxLib.TEX_DEBRIS, "amount": 4, "lifetime": 0.4, "direction": Vector2.UP, "spread": 42.0,
				"speed": Vector2(70.0, 170.0), "gravity": Vector2(0, 800), "size": Vector2(0.07, 0.14),
				"color": WorldConditions.debris_color.lightened(0.12), "spin": Vector2(-400, 400)})
		&"air_jump":
			# A kick off thin air: a flat puff pressed downwards and a few streaks in the fighter's colour.
			_emit({"amount": 5, "lifetime": 0.32, "direction": Vector2.DOWN, "spread": 70.0,
				"speed": Vector2(60.0, 150.0), "gravity": Vector2(0, -30), "size": Vector2(0.16, 0.3), "curve": &"puff",
				"color": Color(1.0, 1.0, 1.0, 0.4), "damping": Vector2(160, 260)})
			_emit({"texture": FxLib.TEX_SPARK, "amount": 5, "lifetime": 0.18, "direction": Vector2.DOWN, "spread": 32.0,
				"speed": Vector2(180.0, 320.0), "size": Vector2(0.24, 0.42), "align": true,
				"color": Color(_tint.lerp(Color.WHITE, 0.5), 0.8), "additive": true})
			_track(0.3)
		&"land":
			var strength: float = clampf(_power, 0.4, 1.6)
			_emit({"amount": int(8 * strength), "lifetime": 0.5, "direction": Vector2.RIGHT, "spread": 180.0,
				"speed": Vector2(60.0, 170.0) * strength, "gravity": Vector2(0, -20), "size": Vector2(0.22, 0.42) * strength,
				"curve": &"puff", "color": WorldConditions.dust_color, "damping": Vector2(180, 300), "radius": 6.0})
			_emit({"texture": FxLib.TEX_DEBRIS, "amount": int(5 * strength), "lifetime": 0.45, "direction": Vector2.UP,
				"spread": 70.0, "speed": Vector2(90.0, 200.0) * strength, "gravity": Vector2(0, 900), "size": Vector2(0.12, 0.24),
				"color": WorldConditions.debris_color.lightened(0.1), "spin": Vector2(-400, 400)})
		&"dash":
			# Kicked-up dust behind the dasher and a thin air wake ahead of the burst.
			_emit({"amount": 6, "lifetime": 0.4, "direction": Vector2(-_direction.x, -0.25), "spread": 30.0,
				"speed": Vector2(60.0, 160.0), "gravity": Vector2(0, -25), "size": Vector2(0.2, 0.34), "curve": &"puff",
				"color": WorldConditions.dust_color, "damping": Vector2(160, 260)})
			_emit({"texture": FxLib.TEX_SPARK, "amount": 5, "lifetime": 0.18, "direction": Vector2(-_direction.x, 0.0),
				"spread": 12.0, "speed": Vector2(260.0, 420.0), "size": Vector2(0.25, 0.45), "align": true,
				"color": Color(_tint.lerp(Color.WHITE, 0.6), 0.75), "additive": true})
			_track(0.4)
		&"dash_shockwave":
			FxLib.ring(self, Color(_tint.lerp(Color.WHITE, 0.55), 0.85), 16.0, GameSettings.PLAYER_DASH_SHOCKWAVE_RADIUS * 2.0, 0.3)
			FxLib.ring(self, Color(1, 1, 1, 0.35), 8.0, GameSettings.PLAYER_DASH_SHOCKWAVE_RADIUS * 1.4, 0.22, false)
			_emit({"amount": 10, "lifetime": 0.45, "direction": Vector2.RIGHT, "spread": 180.0,
				"speed": Vector2(90.0, 220.0), "gravity": Vector2(0, -20), "size": Vector2(0.22, 0.4), "curve": &"puff",
				"color": WorldConditions.dust_color, "damping": Vector2(220, 340), "radius": 8.0})
			_emit({"texture": FxLib.TEX_SPARK, "amount": 10, "lifetime": 0.24, "direction": Vector2(_direction.x, -0.2),
				"spread": 60.0, "speed": Vector2(200.0, 380.0), "gravity": Vector2(0, 300), "size": Vector2(0.3, 0.5),
				"align": true, "color": Color(_tint.lerp(Color.WHITE, 0.5), 0.9), "additive": true})
			FxLib.glow_flash(self, Color(_tint.lerp(Color.WHITE, 0.5), 0.45), GameSettings.PLAYER_DASH_SHOCKWAVE_RADIUS * 2.2, 0.2)
			_track(0.5)
		&"slide":
			# Grit sprayed ahead of the sliding feet and a low dust wash behind.
			_emit({"texture": FxLib.TEX_DEBRIS, "amount": 5, "lifetime": 0.35, "direction": Vector2(_direction.x, -0.6),
				"spread": 25.0, "speed": Vector2(80.0, 170.0), "gravity": Vector2(0, 700), "size": Vector2(0.08, 0.16),
				"color": WorldConditions.debris_color.lightened(0.18), "spin": Vector2(-400, 400)})
			_emit({"amount": 5, "lifetime": 0.45, "direction": Vector2(-_direction.x, -0.2), "spread": 30.0,
				"speed": Vector2(40.0, 110.0), "gravity": Vector2(0, -20), "size": Vector2(0.2, 0.34), "curve": &"puff",
				"color": WorldConditions.dust_color, "damping": Vector2(120, 220)})
			_track(0.45)
		&"knockback":
			_emit({"texture": FxLib.TEX_SPARK, "amount": 7, "lifetime": 0.22, "direction": _direction, "spread": 35.0,
				"speed": Vector2(160.0, 300.0), "gravity": Vector2(0, 400), "size": Vector2(0.25, 0.45), "align": true,
				"color": Color(1, 1, 1, 0.9), "additive": true})
			_emit({"amount": 4, "lifetime": 0.35, "direction": -_direction, "spread": 40.0, "speed": Vector2(30.0, 90.0),
				"gravity": Vector2(0, -20), "size": Vector2(0.18, 0.3), "curve": &"puff", "color": WorldConditions.dust_color})
			_track(0.35)
		&"ice_spray":
			# Shaved ice thrown off a skidding boot: glittering chips low along the ice and a frost puff.
			_emit({"texture": FxLib.TEX_DOT, "amount": int(8 * _power), "lifetime": 0.38, "direction": Vector2(_direction.x, -0.5),
				"spread": 24.0, "speed": Vector2(90.0, 210.0) * _power, "gravity": Vector2(0, 700), "size": Vector2(0.09, 0.17),
				"curve": &"shrink", "color": Color(0.9, 0.98, 1.0, 1.0)})
			_emit({"amount": 3, "lifetime": 0.45, "direction": Vector2(_direction.x, -0.25), "spread": 20.0,
				"speed": Vector2(40.0, 90.0), "gravity": Vector2(0, -10), "size": Vector2(0.2, 0.34), "curve": &"puff",
				"color": Color(0.88, 0.96, 1.0, 0.6), "damping": Vector2(60, 120)})
		&"ice_chip":
			# A round biting into ice: bright shards off the surface, a frost puff, a cold glint.
			_emit({"texture": FxLib.TEX_SPARK, "amount": 8, "lifetime": 0.3, "direction": _direction, "spread": 58.0,
				"speed": Vector2(150.0, 340.0), "gravity": Vector2(0, 760), "size": Vector2(0.2, 0.4), "align": true,
				"color": Color(0.86, 0.96, 1.0, 1.0), "additive": true})
			_emit({"texture": FxLib.TEX_DOT, "amount": 6, "lifetime": 0.5, "direction": _direction, "spread": 70.0,
				"speed": Vector2(60.0, 170.0), "gravity": Vector2(0, 800), "size": Vector2(0.08, 0.15), "curve": &"shrink",
				"color": Color(0.92, 0.98, 1.0, 1.0)})
			_emit({"amount": 3, "lifetime": 0.5, "direction": _direction, "spread": 35.0, "speed": Vector2(20.0, 60.0),
				"gravity": Vector2(0, -12), "size": Vector2(0.2, 0.34), "curve": &"puff", "color": Color(0.88, 0.96, 1.0, 0.5),
				"damping": Vector2(40, 90)})
			FxLib.glow_flash(self, Color(0.7, 0.9, 1.0, 0.45), 40.0, 0.12)
			_track(0.6)
		&"splash":
			var strength: float = clampf(_power, 0.4, 1.8)
			_emit({"texture": FxLib.TEX_DOT, "amount": int(14 * strength), "lifetime": 0.6, "direction": Vector2.UP, "spread": 38.0,
				"speed": Vector2(120.0, 330.0) * strength, "gravity": Vector2(0, 980), "size": Vector2(0.08, 0.18),
				"curve": &"shrink", "color": Color(0.82, 1.0, 0.97, 0.9)})
			_emit({"amount": int(5 * strength), "lifetime": 0.5, "direction": Vector2.UP, "spread": 70.0,
				"speed": Vector2(30.0, 90.0) * strength, "gravity": Vector2(0, 60), "size": Vector2(0.2, 0.36) * strength,
				"curve": &"puff", "color": Color(0.85, 1.0, 0.97, 0.45), "damping": Vector2(80, 160)})
			FxLib.ring(self, Color(0.8, 1.0, 0.96, 0.45), 10.0, 70.0 * strength, 0.4, false)
			_track(0.6)
		&"ripple":
			FxLib.ring(self, Color(0.8, 1.0, 0.96, 0.32), 6.0, 46.0, 0.5, false)
			_emit({"texture": FxLib.TEX_DOT, "amount": 3, "lifetime": 0.35, "direction": Vector2(-_direction.x, -1.0), "spread": 30.0,
				"speed": Vector2(40.0, 90.0), "gravity": Vector2(0, 600), "size": Vector2(0.05, 0.1), "curve": &"shrink",
				"color": Color(0.82, 1.0, 0.97, 0.85)})
			_track(0.5)
		&"hit":
			_build_hit(clampf(_power, 1.0, 1.5))
		&"hit_heavy":
			_build_hit(1.6 * clampf(_power, 1.0, 1.35))
		&"impact":
			_build_impact()
		&"block":
			_build_block(SHIELD_COLOR)
		&"reflect":
			_build_block(Color(1.0, 0.92, 0.55, 1.0))
		&"freeze":
			_emit({"texture": FxLib.TEX_SPARK, "amount": 8, "lifetime": 0.4, "direction": _direction, "spread": 180.0,
				"speed": Vector2(40.0, 120.0), "gravity": Vector2(0, 160), "size": Vector2(0.25, 0.45), "align": true,
				"color": Color(0.7, 0.95, 1.0, 0.95), "additive": true})
			_emit({"texture": FxLib.TEX_DOT, "amount": 8, "lifetime": 0.6, "direction": Vector2.UP, "spread": 180.0,
				"speed": Vector2(10.0, 50.0), "gravity": Vector2(0, -20), "size": Vector2(0.08, 0.16), "curve": &"pop",
				"color": Color(0.9, 0.98, 1.0, 0.9)})
			FxLib.ring(self, Color(0.55, 0.88, 1.0, 0.4), 6.0, 40.0, 0.3)
			_spawn_iceflakes(4)
			_track(0.6)
		&"shock":
			_emit({"texture": FxLib.TEX_SPARK, "amount": 10, "lifetime": 0.22, "direction": _direction, "spread": 180.0,
				"speed": Vector2(120.0, 280.0), "gravity": Vector2(0, 200), "size": Vector2(0.3, 0.55), "align": true,
				"color": Color(1.0, 0.95, 0.4, 1.0), "additive": true})
			FxLib.glow_flash(self, Color(1.0, 0.9, 0.3, 0.5), 60.0, 0.18)
			_spawn_electric_arcs(4)
			_track(0.3)
		&"poison":
			_emit({"amount": 5, "lifetime": 0.7, "direction": Vector2.UP, "spread": 50.0, "speed": Vector2(15.0, 45.0),
				"gravity": Vector2(0, -60), "size": Vector2(0.1, 0.22), "curve": &"pop", "color": Color(0.45, 1.0, 0.35, 0.75),
				"radius": 10.0})
		&"spawn":
			_build_spawn()
		&"death":
			_build_death()
		&"explosion":
			_build_explosion()
		&"capture":
			_emit({"texture": FxLib.TEX_SPARK, "amount": 26, "lifetime": 0.8, "direction": Vector2.UP, "spread": 70.0,
				"speed": Vector2(160.0, 380.0), "gravity": Vector2(0, 420), "size": Vector2(0.3, 0.6), "align": true,
				"color": Color(1.0, 0.82, 0.35, 1.0), "additive": true, "fade": &"late"})
			FxLib.ring(self, Color(1.0, 0.8, 0.35, 0.8), 20.0, 220.0, 0.6)
			FxLib.glow_flash(self, Color(1.0, 0.82, 0.4, 0.8), 220.0, 0.5)
			FxLib.light_flash(self, Color(1.0, 0.8, 0.45), 1.6, 260.0, 0.6)
			_track(0.9)
		&"border":
			_emit({"texture": FxLib.TEX_SPARK, "amount": 22, "lifetime": 0.35, "direction": _direction, "spread": 70.0,
				"speed": Vector2(200.0, 460.0), "gravity": Vector2(0, 400), "size": Vector2(0.35, 0.7), "align": true,
				"color": Color(_tint, 1.0), "additive": true})
			FxLib.ring(self, Color(_tint, 0.75), 8.0, 120.0, 0.35)
			FxLib.glow_flash(self, Color(_tint, 0.6), 140.0, 0.3)
			_track(0.4)
		&"time_cast":
			_emit({"texture": FxLib.TEX_SPARK, "amount": 18, "lifetime": 0.5, "direction": Vector2.UP, "spread": 180.0,
				"speed": Vector2(160.0, 360.0), "gravity": Vector2.ZERO, "size": Vector2(0.25, 0.5), "align": true,
				"color": Color(_tint, 1.0), "additive": true, "damping": Vector2(300, 500)})
			FxLib.ring(self, Color(_tint, 0.9), 20.0, 180.0, 0.45)
			FxLib.glow_flash(self, Color(_tint, 0.8), 160.0, 0.35)
			FxLib.light_flash(self, _tint, 1.6, 220.0, 0.45)
			_track(0.6)
		&"time_slow":
			# Rings close in on the slowed player and motes hang in the air around them.
			FxLib.ring(self, Color(_tint, 0.8), 190.0, 60.0, 0.4)
			_emit({"texture": FxLib.TEX_DOT, "amount": 16, "lifetime": 1.4, "direction": Vector2.UP, "spread": 180.0,
				"speed": Vector2(10.0, 40.0), "gravity": Vector2(0, -8), "size": Vector2(0.08, 0.16), "curve": &"pop",
				"color": Color(_tint.lightened(0.4), 0.9), "additive": true, "radius": 60.0, "damping": Vector2(5, 15)})
			FxLib.glow_flash(self, Color(_tint, 0.7), 220.0, 0.6)
			FxLib.light_flash(self, _tint, 1.8, 260.0, 0.6)
			_track(1.5)
		&"time_release":
			FxLib.ring(self, Color(_tint, 0.6), 50.0, 150.0, 0.32)
			_emit({"texture": FxLib.TEX_SPARK, "amount": 12, "lifetime": 0.3, "direction": Vector2.UP, "spread": 180.0,
				"speed": Vector2(200.0, 420.0), "gravity": Vector2.ZERO, "size": Vector2(0.2, 0.4), "align": true,
				"color": Color(_tint.lightened(0.3), 1.0), "additive": true, "damping": Vector2(200, 400)})
			_track(0.5)
		_:
			_emit({"amount": 10, "lifetime": 0.35, "direction": _direction, "spread": 60.0, "speed": Vector2(60.0, 150.0),
				"size": Vector2(0.2, 0.4), "color": _tint})


func _build_hit(intensity: float) -> void:
	var paint: Color = Color(_tint.r, _tint.g, _tint.b, 1.0)
	_emit({"texture": FxLib.TEX_DOT, "amount": int(12 * intensity), "lifetime": 0.55, "direction": _direction, "spread": 48.0,
		"speed": Vector2(140.0, 360.0) * intensity, "gravity": Vector2(0, 980), "size": Vector2(0.14, 0.32), "curve": &"shrink",
		"color": paint, "damping": Vector2(10, 40), "fade": &"late"})
	_emit({"texture": FxLib.TEX_SPARK, "amount": int(7 * intensity), "lifetime": 0.2, "direction": _direction, "spread": 38.0,
		"speed": Vector2(260.0, 520.0), "gravity": Vector2(0, 300), "size": Vector2(0.3, 0.55), "align": true,
		"color": Color(1.0, 0.96, 0.85, 1.0), "additive": true})
	FxLib.glow_flash(self, Color(1.0, 0.98, 0.92, 0.7), 78.0 * intensity, 0.1)
	_add_strike(intensity)
	_track(0.65)


## The hit itself, for two or three frames: a white star, stretched along the shot, that says exactly where.
func _add_strike(intensity: float) -> void:
	var star: Polygon2D = Polygon2D.new()
	var points: PackedVector2Array = PackedVector2Array()
	var spikes: int = 7
	for index in range(spikes * 2):
		var angle: float = PI * float(index) / float(spikes)
		var reach: float = randf_range(20.0, 32.0) if index % 2 == 0 else 7.0
		points.append(Vector2.from_angle(angle) * reach * Vector2(1.5, 0.8))
	star.polygon = points
	star.color = Color(1.0, 0.99, 0.94)
	star.material = FxLib.additive_material()
	star.rotation = _direction.angle()
	star.z_index = 5
	star.scale = Vector2.ONE * 0.7 * intensity
	add_child(star)
	var tween: Tween = star.create_tween().set_speed_scale(time_scale)
	tween.tween_property(star, "scale", Vector2.ONE * 1.15 * intensity, 0.04)
	tween.tween_property(star, "scale", Vector2(1.5, 0.0) * intensity, 0.07)
	tween.tween_callback(star.queue_free)


func _build_impact() -> void:
	var normal: Vector2 = _direction
	# Sparks take on the round's colour (poison green, frost blue...), keeping a hot core.
	var spark: Color = SPARK_COLOR.lerp(Color(_tint.r, _tint.g, _tint.b, 1.0), 0.55)
	_emit({"texture": FxLib.TEX_SPARK, "amount": 9, "lifetime": 0.22, "direction": normal, "spread": 62.0,
		"speed": Vector2(180.0, 420.0), "gravity": Vector2(0, 820), "size": Vector2(0.22, 0.42), "align": true,
		"color": spark, "additive": true, "damping": Vector2(0, 40)})
	_emit({"amount": 3, "lifetime": 0.55, "direction": normal, "spread": 40.0, "speed": Vector2(25.0, 70.0),
		"gravity": Vector2(0, -25), "size": Vector2(0.22, 0.38), "curve": &"puff", "color": WorldConditions.dust_color,
		"damping": Vector2(40, 90)})
	_emit({"texture": FxLib.TEX_DEBRIS, "amount": 4, "lifetime": 0.5, "direction": normal, "spread": 55.0,
		"speed": Vector2(90.0, 220.0), "gravity": Vector2(0, 980), "size": Vector2(0.1, 0.2), "spin": Vector2(-600, 600),
		"color": WorldConditions.debris_color.darkened(0.12), "fade": &"late"})
	FxLib.glow_flash(self, Color(spark.r, spark.g * 0.9, spark.b * 0.8, 0.5), 46.0, 0.12)
	_track(0.6)


func _build_block(color: Color) -> void:
	_emit({"texture": FxLib.TEX_SPARK, "amount": 16, "lifetime": 0.3, "direction": _direction, "spread": 75.0,
		"speed": Vector2(220.0, 480.0), "gravity": Vector2(0, 520), "size": Vector2(0.3, 0.6), "align": true,
		"color": color, "additive": true})
	_emit({"texture": FxLib.TEX_DOT, "amount": 8, "lifetime": 0.4, "direction": _direction, "spread": 90.0,
		"speed": Vector2(60.0, 180.0), "gravity": Vector2(0, 200), "size": Vector2(0.06, 0.12), "curve": &"pop",
		"color": Color(1, 1, 1, 0.95), "additive": true})
	FxLib.ring(self, Color(color.r, color.g, color.b, 0.85), 10.0, 92.0, 0.26)
	FxLib.glow_flash(self, Color(color.r, color.g, color.b, 0.75), 120.0, 0.2)
	FxLib.light_flash(self, color, 1.2, 140.0, 0.22)
	_track(0.45)


func _build_spawn() -> void:
	var spawn_color: Color = _tint.lerp(Color(0.75, 0.95, 1.0, 1.0), 0.35)
	_emit({"texture": FxLib.TEX_SPARK, "amount": 20, "lifetime": 0.7, "direction": Vector2.UP, "spread": 18.0,
		"speed": Vector2(120.0, 320.0), "gravity": Vector2(0, -60), "size": Vector2(0.25, 0.5), "align": true,
		"color": spawn_color, "additive": true, "radius": 14.0, "fade": &"late"})
	_emit({"amount": 10, "lifetime": 0.6, "direction": Vector2.RIGHT, "spread": 180.0, "speed": Vector2(60.0, 160.0),
		"gravity": Vector2(0, -20), "size": Vector2(0.2, 0.4), "curve": &"puff", "color": Color(spawn_color.r, spawn_color.g, spawn_color.b, 0.35),
		"damping": Vector2(160, 260)})
	FxLib.ring(self, Color(spawn_color.r, spawn_color.g, spawn_color.b, 0.9), 12.0, 150.0, 0.45)
	FxLib.glow_flash(self, Color(spawn_color.r, spawn_color.g, spawn_color.b, 0.9), 160.0, 0.45)
	FxLib.light_flash(self, spawn_color, 1.4, 220.0, 0.5)
	_spawn_light_column(spawn_color)
	_track(0.8)


func _build_death() -> void:
	var paint: Color = Color(_tint.r, _tint.g, _tint.b, 1.0)
	# Paint sprays out behind the shot, some of it all round; the body itself flies on (FighterWreck).
	_emit({"texture": FxLib.TEX_DOT, "amount": 26, "lifetime": 0.8, "direction": _direction, "spread": 32.0,
		"speed": Vector2(260.0, 820.0), "gravity": Vector2(0, 1000), "size": Vector2(0.16, 0.44), "color": paint,
		"damping": Vector2(0, 30), "fade": &"late"})
	_emit({"texture": FxLib.TEX_DOT, "amount": 16, "lifetime": 0.8, "direction": Vector2.UP, "spread": 180.0,
		"speed": Vector2(120.0, 420.0), "gravity": Vector2(0, 1100), "size": Vector2(0.14, 0.32), "color": paint.darkened(0.12),
		"damping": Vector2(0, 30), "fade": &"late"})
	_emit({"texture": FxLib.TEX_SPARK, "amount": 20, "lifetime": 0.3, "direction": _direction, "spread": 70.0,
		"speed": Vector2(300.0, 760.0), "gravity": Vector2(0, 300), "size": Vector2(0.35, 0.7), "align": true,
		"color": Color(1.0, 0.95, 0.85, 1.0), "additive": true})
	_emit({"texture": FxLib.TEX_SMOKE, "amount": 5, "lifetime": 0.9, "direction": Vector2.UP, "spread": 180.0,
		"speed": Vector2(30.0, 110.0), "gravity": Vector2(0, -40), "size": Vector2(0.4, 0.75), "curve": &"puff",
		"color": Color(paint.lerp(Color(0.62, 0.6, 0.57), 0.6), 0.4), "fade": &"smoke", "spin": Vector2(-60, 60),
		"damping": Vector2(60, 120)})
	FxLib.glow_flash(self, Color(1.0, 0.95, 0.85, 0.9), 150.0, 0.12)
	FxLib.light_flash(self, paint.lightened(0.3), 2.2, 320.0, 0.4)
	_add_strike(1.7)
	_track(1.4)


func _build_explosion() -> void:
	var p: float = _power
	FxLib.fireball(self, 290.0 * p, 0.6)
	_emit({"texture": FxLib.TEX_SMOKE, "amount": 12, "lifetime": 1.3, "direction": Vector2.UP, "spread": 180.0,
		"speed": Vector2(40.0, 160.0) * p, "gravity": Vector2(0, -70), "size": Vector2(0.45, 0.95) * p, "curve": &"puff",
		"color": Color(0.16, 0.15, 0.15, 0.9), "fade": &"smoke", "spin": Vector2(-50, 50), "damping": Vector2(80, 160),
		"radius": 14.0 * p})
	_emit({"texture": FxLib.TEX_SPARK, "amount": 30, "lifetime": 0.55, "direction": Vector2.UP, "spread": 180.0,
		"speed": Vector2(280.0, 760.0) * p, "gravity": Vector2(0, 900), "size": Vector2(0.35, 0.75), "align": true,
		"color": Color(1.0, 0.75, 0.3, 1.0), "additive": true, "damping": Vector2(0, 30)})
	_emit({"texture": FxLib.TEX_DEBRIS, "amount": 12, "lifetime": 0.9, "direction": Vector2.UP, "spread": 120.0,
		"speed": Vector2(200.0, 520.0) * p, "gravity": Vector2(0, 1300), "size": Vector2(0.15, 0.35), "spin": Vector2(-720, 720),
		"color": WorldConditions.debris_color.lerp(Color(0.12, 0.13, 0.12, 1.0), 0.45), "fade": &"late"})
	FxLib.ring(self, Color(1.0, 0.8, 0.55, 0.42), 20.0, 270.0 * p, 0.36)
	FxLib.glow_flash(self, Color(1.0, 0.62, 0.28, 0.6), 380.0 * p, 0.26)
	FxLib.light_flash(self, Color(1.0, 0.6, 0.28), 1.9, 400.0 * p, 0.7)
	_track(1.7)


func _spawn_light_column(color: Color) -> void:
	var beam: Sprite2D = Sprite2D.new()
	beam.texture = FxLib.TEX_GLOW
	beam.material = FxLib.additive_material()
	beam.modulate = Color(color.r, color.g, color.b, 0.75)
	beam.scale = Vector2(0.18, 2.4)
	beam.position = Vector2(0, -90)
	beam.z_index = 1
	add_child(beam)
	var tween: Tween = beam.create_tween().set_parallel(true).set_speed_scale(time_scale)
	tween.tween_property(beam, "scale:x", 0.02, 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_property(beam, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _spawn_iceflakes(count: int) -> void:
	if GameJuice.particles_multiplier <= 0.0:
		return
	var flakes: FlakeBurst = FlakeBurst.new()
	flakes.kind = FlakeBurst.Kind.FLAKES
	flakes.count = maxi(1, int(roundf(float(count) * GameJuice.particles_multiplier)))
	flakes.duration = 0.5
	add_child(flakes)


func _spawn_electric_arcs(count: int) -> void:
	if GameJuice.particles_multiplier <= 0.0:
		return
	var arcs: FlakeBurst = FlakeBurst.new()
	arcs.kind = FlakeBurst.Kind.ARCS
	arcs.count = maxi(1, int(roundf(float(count) * GameJuice.particles_multiplier)))
	arcs.duration = 0.18
	add_child(arcs)
