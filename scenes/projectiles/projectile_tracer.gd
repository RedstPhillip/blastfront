class_name ProjectileTracer
extends Line2D

## The light a round draws behind it: a white-hot core in the round's colour, tapering off along the way it
## flew. Follows the projectile in world space and burns out on its own once the round is gone.

const MAX_POINTS: int = 24

var max_length: float = 90.0
var _target: Node2D = null
var _detached: bool = false

static var _width_curve: Curve = null
static var _ramp: Gradient = null
static var _sections: Dictionary = {}


func setup(target: Node2D, color: Color, width_px: float, length: float) -> void:
	_target = target
	max_length = length
	width = width_px
	top_level = true
	z_index = 1
	material = FxLib.additive_material()
	joint_mode = Line2D.LINE_JOINT_ROUND
	begin_cap_mode = Line2D.LINE_CAP_NONE
	end_cap_mode = Line2D.LINE_CAP_ROUND
	antialiased = true
	width_curve = _get_width_curve()
	gradient = _get_ramp()
	texture = _get_section(color)
	texture_mode = Line2D.LINE_TEXTURE_STRETCH


func _physics_process(delta: float) -> void:
	if _detached:
		width = maxf(width - delta * 45.0, 0.0)
		modulate.a = maxf(modulate.a - delta * 5.0, 0.0)
		if modulate.a <= 0.0 or width <= 0.0:
			queue_free()
		return
	if _target == null or not is_instance_valid(_target):
		detach()
		return
	# A round standing still (frozen in time) keeps its streak instead of collapsing it into one point.
	if get_point_count() > 0 and get_point_position(get_point_count() - 1).is_equal_approx(_target.global_position):
		return
	add_point(_target.global_position)
	while get_point_count() > MAX_POINTS:
		remove_point(0)
	_trim_to_length()


## Leaves the trail behind in the world so it can fade naturally when the projectile despawns.
func detach() -> void:
	if _detached:
		return
	_detached = true
	_target = null
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var world: Node = tree.get_first_node_in_group(GameSettings.GAME_WORLD_GROUP)
	if world != null and get_parent() != world:
		var keep_points: PackedVector2Array = points
		get_parent().remove_child(self)
		world.add_child(self)
		points = keep_points


func _trim_to_length() -> void:
	var total: float = 0.0
	var index: int = get_point_count() - 1
	while index > 0:
		total += get_point_position(index).distance_to(get_point_position(index - 1))
		if total > max_length:
			for _remove in range(index - 1):
				remove_point(0)
			return
		index -= 1


## How bright the streak is from its tail to the round.
static func _get_ramp() -> Gradient:
	if _ramp == null:
		_ramp = Gradient.new()
		_ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		_ramp.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.4), Color.WHITE])
	return _ramp


## The streak across its width: colour at the edges, white in the middle. One texture per colour, shared by
## every round that flies in it.
static func _get_section(color: Color) -> GradientTexture2D:
	var key: int = color.to_rgba32()
	var section: GradientTexture2D = _sections.get(key) as GradientTexture2D
	if section == null:
		var across: Gradient = Gradient.new()
		var hot: Color = color.lerp(Color(1.0, 0.99, 0.94), 0.85)
		across.offsets = PackedFloat32Array([0.0, 0.3, 0.44, 0.56, 0.7, 1.0])
		across.colors = PackedColorArray([Color(color, 0.0), Color(color, 0.55), hot, hot, Color(color, 0.55), Color(color, 0.0)])
		section = GradientTexture2D.new()
		section.gradient = across
		section.width = 4
		section.height = 32
		section.fill_from = Vector2(0.0, 0.0)
		section.fill_to = Vector2(0.0, 1.0)
		_sections[key] = section
	return section


static func _get_width_curve() -> Curve:
	if _width_curve == null:
		_width_curve = Curve.new()
		_width_curve.add_point(Vector2(0.0, 0.0))
		_width_curve.add_point(Vector2(0.75, 0.7))
		_width_curve.add_point(Vector2(1.0, 1.0))
	return _width_curve
