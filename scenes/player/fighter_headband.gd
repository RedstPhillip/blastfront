class_name FighterHeadband
extends Node2D

## The band around a fighter's head and its two cloth tails, which hang, stream and whip with the motion.
## The tails are simulated in world space, so everything that moves the fighter moves them.

const CLOTH_SHADER: Shader = preload("res://scenes/player/fighter_cloth.gdshader")
## fighter_cloth.gdshader takes this many.
const TAIL_POINTS: int = 7
const SEGMENT: float = 4.0
const DRAG: float = 7.0
const GRAVITY: float = 520.0
const WIND_FLUTTER: float = 210.0
const TAIL_WIDTH: Vector2 = Vector2(2.4, 5.0)
## Where the knot sits and how far down the brow the band runs, in match pixels from the body's centre.
const KNOT: Vector2 = Vector2(-13.2, -7.2)
const BAND_TOP: float = -11.6
const BAND_BOTTOM: float = -7.4
const BODY_RADIUS: float = 15.2
## A jump this far in one frame is a respawn: the cloth starts over instead of being dragged across the map.
const SNAP_DISTANCE: float = 90.0

var body_sprite: Sprite2D = null
var team_color: Color = Color.WHITE
var facing: float = 1.0
var unit: float = 1.0
## Body scale at rest; the band follows the body's squash and stretch relative to it.
var rest_scale: float = 0.0625

var _tails: Array[PackedVector2Array] = []
var _previous: Array[PackedVector2Array] = []
var _knot_world: Vector2 = Vector2.INF
var _time: float = 0.0
var _band: Node2D = null

static var _cloth_mesh: ArrayMesh = null

var _ribbons: Array[Node2D] = []
var _looks: Array[ShaderMaterial] = []


func _ready() -> void:
	_time = randf() * 10.0
	_build_tails()
	_band = Node2D.new()
	_band.draw.connect(_draw_band)
	add_child(_band)


func set_team_color(color: Color) -> void:
	team_color = color
	if _band != null:
		_band.queue_redraw()
		_paint_tails()


## The tails lie under the band, the second one behind the first.
func _build_tails() -> void:
	if _cloth_mesh == null:
		_cloth_mesh = FighterLimb.build_ribbon((TAIL_POINTS - 1) * 2, false)
	for tail in range(2):
		var look: ShaderMaterial = ShaderMaterial.new()
		look.shader = CLOTH_SHADER
		look.set_shader_parameter(&"widths", TAIL_WIDTH * unit)
		look.set_shader_parameter(&"outline", FighterArt.OUTLINE * 0.8 * unit)
		_looks.append(look)
		var ribbon: Node2D = Node2D.new()
		ribbon.material = look
		ribbon.visible = false
		ribbon.draw.connect(func() -> void: ribbon.draw_mesh(_cloth_mesh, null))
		RenderingServer.canvas_item_set_custom_rect(ribbon.get_canvas_item(), true, Rect2(-60.0, -60.0, 120.0, 120.0).grow(60.0 * (unit - 1.0)))
		_ribbons.append(ribbon)
	add_child(_ribbons[1])
	add_child(_ribbons[0])
	_paint_tails()


func _paint_tails() -> void:
	for tail in range(2):
		_looks[tail].set_shader_parameter(&"line_color", FighterArt.outline_color(team_color))
		_looks[tail].set_shader_parameter(&"fill_color", _cloth().darkened(0.24 * tail))


## Hands the cloth a shove, e.g. from a hit or a blast (world pixels per second).
func push(impulse: Vector2) -> void:
	for tail in range(_previous.size()):
		var points: PackedVector2Array = _previous[tail]
		for index in range(1, points.size()):
			points[index] -= impulse * (float(index) / float(TAIL_POINTS)) / 60.0
		_previous[tail] = points


func _process(delta: float) -> void:
	if body_sprite == null or not is_visible_in_tree():
		_knot_world = Vector2.INF
		return
	_time += delta
	var squash: Vector2 = body_sprite.scale / rest_scale
	var place: Vector2 = body_sprite.position + (Vector2(KNOT.x * facing, KNOT.y) * unit * squash).rotated(body_sprite.rotation)
	_band.position = body_sprite.position
	_band.rotation = body_sprite.rotation
	if _band.scale != Vector2(squash.x * facing, squash.y):
		_band.scale = Vector2(squash.x * facing, squash.y)
	var knot: Vector2 = to_global(place)
	var size: float = unit * absf(global_scale.y)
	if _knot_world == Vector2.INF or knot.distance_to(_knot_world) > SNAP_DISTANCE * size:
		_reset(knot, size)
	_knot_world = knot
	_simulate(minf(delta, 0.034), knot, size, body_sprite.global_position)
	_pose_tails()
	for ribbon in _ribbons:
		ribbon.visible = true


func _reset(knot: Vector2, size: float) -> void:
	_tails.clear()
	for tail in range(2):
		var points: PackedVector2Array = PackedVector2Array()
		for index in range(TAIL_POINTS):
			points.append(knot + Vector2(-facing * 0.75, 0.5 + 0.3 * tail) * SEGMENT * size * index)
		_tails.append(points)
	_previous = [_tails[0].duplicate(), _tails[1].duplicate()]


## The cloth hangs off the back of the head: it slides around the body and never falls across the face.
func _simulate(delta: float, knot: Vector2, size: float, body: Vector2) -> void:
	if delta <= 0.0:
		return
	var keep: float = exp(-DRAG * delta)
	var reach: float = (BODY_RADIUS + 0.8) * size
	var wind: Vector2 = WorldConditions.wind if unit <= 1.0 else Vector2.ZERO
	for tail in range(2):
		var points: PackedVector2Array = _tails[tail]
		var before: PackedVector2Array = _previous[tail]
		var length: float = SEGMENT * size * (1.0 if tail == 0 else 0.8)
		for index in range(1, TAIL_POINTS):
			var velocity: Vector2 = (points[index] - before[index]) * keep
			var flutter: float = sin(_time * 7.0 + index * 0.9 + tail * 2.1) * WIND_FLUTTER
			var force: Vector2 = Vector2(-facing * 170.0 + flutter * 0.35, GRAVITY * (0.55 + 0.3 * tail) + flutter) * size + wind * 1.6
			before[index] = points[index]
			points[index] += velocity + force * delta * delta
		points[0] = knot
		for iteration in range(3):
			for index in range(1, TAIL_POINTS):
				var link: Vector2 = points[index] - points[index - 1]
				var stretch: float = link.length()
				if stretch > 0.001:
					var fix: Vector2 = link * ((stretch - length) / stretch)
					points[index] -= fix if index == 1 else fix * 0.6
					if index > 1:
						points[index - 1] += fix * 0.4
				var from_body: Vector2 = points[index] - body
				if from_body.length_squared() < reach * reach:
					points[index] = body + from_body.normalized() * reach
			points[0] = knot
		_tails[tail] = points
		_previous[tail] = before


func _pose_tails() -> void:
	var inverse: Transform2D = get_global_transform().affine_inverse()
	for tail in range(2):
		_looks[tail].set_shader_parameter(&"spine", inverse * _tails[tail])


func _cloth() -> Color:
	return team_color.lerp(FighterArt.CLOTH, 0.38)


## The band itself: a strip that bends with the ball, drawn for a fighter looking right (scaled for left).
func _draw_band() -> void:
	var top: PackedVector2Array = PackedVector2Array()
	var bottom: PackedVector2Array = PackedVector2Array()
	for index in range(13):
		var t: float = float(index) / 12.0 * 2.0 - 1.0
		var sag: float = (1.0 - t * t) * 1.9
		top.append(Vector2(t * _half_width(BAND_TOP), BAND_TOP + sag) * unit)
		bottom.append(Vector2(t * _half_width(BAND_BOTTOM), BAND_BOTTOM + sag) * unit)
	var line: Color = FighterArt.outline_color(team_color)
	var strip: PackedVector2Array = top.duplicate()
	for index in range(bottom.size() - 1, -1, -1):
		strip.append(bottom[index])
	_band.draw_colored_polygon(strip, _cloth())
	_band.draw_polyline(top, line, 0.9 * unit, true)
	_band.draw_polyline(bottom, line, 0.9 * unit, true)
	# Shade towards the far side, and the knot the tails come out of.
	_band.draw_colored_polygon(PackedVector2Array([top[0], top[1], top[2], top[3], bottom[3], bottom[2], bottom[1], bottom[0]]), Color(line, 0.28))
	var knot: Vector2 = KNOT * unit
	_band.draw_circle(knot, 3.4 * unit, line, true, -1.0, true)
	_band.draw_circle(knot, 2.3 * unit, _cloth(), true, -1.0, true)


func _half_width(y: float) -> float:
	return sqrt(maxf(BODY_RADIUS * BODY_RADIUS - y * y, 1.0))
