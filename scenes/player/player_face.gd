class_name PlayerFace
extends Node2D

## Procedural eyes for the ball characters. Drawn in body-texture space (512 px ≈ one body) and
## scaled with the body sprite so squash and stretch carry over.

enum Mood { NORMAL, HURT, FOCUS, HAPPY, SHOCKED, KNOCKED_OUT }

const BODY_TEXTURE_SIZE: float = 512.0
const EYE_HALF_SIZE: Vector2 = Vector2(50.0, 68.0)
const EYE_SPACING: float = 138.0
const EYE_BASE_Y: float = -6.0
const LOOK_RANGE: Vector2 = Vector2(74.0, 34.0)
const EYE_COLOR: Color = Color(0.02, 0.025, 0.03, 1.0)
const WHITE_COLOR: Color = Color(0.97, 0.96, 0.93, 1.0)
const DOT_TEXTURE: Texture2D = preload("res://assets/fx/dot.png")

var body_sprite: Sprite2D = null
## The body's colour, for the eyelids.
var skin_color: Color = Color(0.2, 0.4, 0.95)
var look_target: Vector2 = Vector2.RIGHT

var _look: Vector2 = Vector2.RIGHT * 0.6
var _blink: float = 0.0
var _blink_timer: float = 2.0
var _double_blink: bool = false
var _expression: Mood = Mood.NORMAL
var _expression_timer: float = 0.0
var _sweat: bool = false
var _sweat_phase: float = 0.0
var _pupil_pulse: float = 0.0
var _drawn_look: Vector2 = Vector2(INF, INF)
var _drawn_expression: Mood = Mood.NORMAL
var _was_animating: bool = true


func _ready() -> void:
	_blink_timer = randf_range(1.2, 3.5)


func set_expression(expression: Mood, duration: float) -> void:
	_expression = expression
	_expression_timer = duration
	if expression == Mood.SHOCKED:
		_pupil_pulse = 1.0


func set_sweating(enabled: bool) -> void:
	_sweat = enabled


func _process(delta: float) -> void:
	if body_sprite != null:
		scale = body_sprite.scale
		position = body_sprite.position
		rotation = body_sprite.rotation
	_look = _look.lerp(look_target.limit_length(1.0), 1.0 - exp(-14.0 * delta))
	_update_blink(delta)
	if _expression_timer > 0.0:
		_expression_timer -= delta
		if _expression_timer <= 0.0:
			_expression = Mood.NORMAL
	_pupil_pulse = maxf(_pupil_pulse - delta * 3.0, 0.0)
	_sweat_phase += delta
	var animating: bool = _blink > 0.0 or _pupil_pulse > 0.0 or _sweat
	if animating or _look.distance_squared_to(_drawn_look) > 0.00002 or _expression != _drawn_expression or _was_animating:
		_drawn_look = _look
		_drawn_expression = _expression
		queue_redraw()
	_was_animating = animating


func _update_blink(delta: float) -> void:
	_blink_timer -= delta
	if _blink_timer <= 0.0 and _blink <= 0.0:
		_blink = 1.0
		_blink_timer = 0.12 if _double_blink else randf_range(2.2, 5.5)
		_double_blink = not _double_blink and randf() < 0.22
	if _blink > 0.0:
		_blink = maxf(_blink - delta / 0.14, 0.0)


func _draw() -> void:
	var pair_center: Vector2 = Vector2(_look.x * LOOK_RANGE.x, EYE_BASE_Y + _look.y * LOOK_RANGE.y)
	var spacing: float = EYE_SPACING * (1.0 - absf(_look.x) * 0.1)
	for side in [-1.0, 1.0]:
		var center: Vector2 = pair_center + Vector2(side * spacing * 0.5, 0.0)
		var edge_ratio: float = clampf(absf(center.x) / 245.0, 0.0, 0.92)
		var squeeze: float = lerpf(1.0, sqrt(1.0 - edge_ratio * edge_ratio), 0.8)
		match _expression:
			Mood.HURT:
				_draw_chevron(center, side, squeeze)
			Mood.HAPPY:
				_draw_arc_eye(center, squeeze)
			Mood.KNOCKED_OUT:
				_draw_cross_eye(center, squeeze)
			_:
				_draw_eye(center, squeeze, side)
	if _sweat:
		_draw_sweat_drop(pair_center)


## White, pupil and a lid. The lid's height and slant are the expression: level and low is focus, slanting
## inwards is resolve, slanting outwards is worry, none at all is shock.
func _draw_eye(center: Vector2, squeeze: float, side: float) -> void:
	var half: Vector2 = EYE_HALF_SIZE * Vector2(squeeze, 1.0)
	var lid: float = 0.2
	var slant: float = 0.3
	var pupil: float = 0.54
	match _expression:
		Mood.FOCUS:
			lid = 0.4
			slant = 0.42
			pupil = 0.5
		Mood.SHOCKED:
			lid = 0.0
			half *= 1.08 + _pupil_pulse * 0.16
			pupil = 0.34
		_:
			if _sweat:
				lid = 0.24
				slant = -0.32
	if _blink > 0.0:
		lid = lerpf(lid, 1.0, 1.0 - absf(_blink * 2.0 - 1.0))
	_draw_ellipse(center, half + Vector2(13.0, 13.0), EYE_COLOR)
	if lid > 0.93:
		_draw_ellipse(center, half + Vector2(1.0, 1.0), skin_color.darkened(0.16))
		draw_line(center + Vector2(-half.x, half.y * 0.25), center + Vector2(half.x, half.y * 0.25), EYE_COLOR, 13.0, true)
		return
	_draw_ellipse(center, half, WHITE_COLOR)
	var pupil_half: Vector2 = Vector2(half.x, half.x * 1.12) * pupil
	var room: Vector2 = (half - pupil_half) * 0.86
	var gaze: Vector2 = center + Vector2(_look.x * room.x, _look.y * room.y + lid * half.y * 0.3)
	_draw_ellipse(gaze, pupil_half, EYE_COLOR)
	_draw_ellipse(gaze + pupil_half * Vector2(-0.34, -0.38), pupil_half * 0.34, Color.WHITE)
	if lid > 0.02:
		_draw_lid(center, half, lid, -slant * side)


## The part of the eye above a slanted line, in skin colour, with the line drawn heavy as the brow.
func _draw_lid(center: Vector2, half: Vector2, lid: float, slant: float) -> void:
	var grown: Vector2 = half + Vector2(3.0, 3.0)
	var level: float = -grown.y + 2.0 * grown.y * lid
	var shape: PackedVector2Array = PackedVector2Array()
	var ends: PackedVector2Array = PackedVector2Array()
	var steps: int = 28
	var was_above: bool = false
	for index in range(steps + 1):
		var angle: float = PI * 0.5 + TAU * float(index) / float(steps)
		var point: Vector2 = Vector2(cos(angle), sin(angle)) * grown
		var above: bool = point.y < level + point.x * slant
		if above:
			shape.append(center + point)
			if not was_above:
				ends.append(center + point)
		elif was_above:
			ends.append(shape[shape.size() - 1])
		was_above = above
	if shape.size() < 3:
		return
	draw_colored_polygon(shape, skin_color.darkened(0.16))
	if ends.size() == 2:
		var reach: Vector2 = (ends[1] - ends[0]) * 0.08
		draw_line(ends[0] - reach, ends[1] + reach, EYE_COLOR, 15.0, true)


func _draw_chevron(center: Vector2, side: float, squeeze: float) -> void:
	var w: float = EYE_HALF_SIZE.x * 1.05 * squeeze
	var h: float = EYE_HALF_SIZE.y * 0.62
	var tip: Vector2 = center + Vector2(side * -w * 0.5, 0.0)
	var points: PackedVector2Array = PackedVector2Array([
		center + Vector2(side * w * 0.7, -h),
		tip,
		center + Vector2(side * w * 0.7, h),
	])
	draw_polyline(points, EYE_COLOR, 26.0, true)


func _draw_cross_eye(center: Vector2, squeeze: float) -> void:
	var reach: Vector2 = EYE_HALF_SIZE * Vector2(0.8 * squeeze, 0.62)
	for side in [-1.0, 1.0]:
		draw_line(center + reach * Vector2(-1.0, -side), center + reach * Vector2(1.0, side), EYE_COLOR, 27.0, true)


func _draw_arc_eye(center: Vector2, squeeze: float) -> void:
	var w: float = EYE_HALF_SIZE.x * 1.0 * squeeze
	var points: PackedVector2Array = PackedVector2Array()
	for index in range(9):
		var t: float = float(index) / 8.0
		points.append(center + Vector2(lerpf(-w, w, t), -sin(t * PI) * EYE_HALF_SIZE.y * 0.55 + 8.0))
	draw_polyline(points, EYE_COLOR, 24.0, true)


func _draw_sweat_drop(pair_center: Vector2) -> void:
	var drip: float = fmod(_sweat_phase * 0.6, 1.0)
	var base: Vector2 = Vector2(pair_center.x + EYE_SPACING * 0.78, -120.0 + drip * 60.0)
	var alpha: float = 1.0 - drip
	var color: Color = Color(0.72, 0.9, 1.0, 0.9 * alpha)
	_draw_ellipse(base, Vector2(18.0, 24.0), color)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-15.0, -8.0), base + Vector2(0.0, -46.0), base + Vector2(15.0, -8.0)]), color)


func _draw_ellipse(center: Vector2, half: Vector2, color: Color) -> void:
	# Texture-based ellipse gets smooth, mipmapped edges at the tiny on-screen size.
	draw_texture_rect(DOT_TEXTURE, Rect2(center - half * 1.06, half * 2.12), false, color)
