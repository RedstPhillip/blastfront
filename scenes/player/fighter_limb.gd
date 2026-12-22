class_name FighterLimb
extends Node2D

## One arm or leg of a fighter in a match, glove or boot included. The limb is a fixed mesh that a shader
## bends, and what sits on its end is drawn once and then only moved, so a new pose costs next to nothing.
## Looks like FighterArt.draw_limb, which the large figures in the menus use.

enum End { GLOVE, BOOT }

const SHADER: Shader = preload("res://scenes/player/fighter_limb.gdshader")
const STEPS: int = 10
const CAP_STEPS: int = 14
## Limbs reach further than their mesh's own bounds; this keeps them from being culled at the screen edge.
const BOUNDS: Rect2 = Rect2(-80.0, -80.0, 160.0, 160.0)

static var _mesh: ArrayMesh = null
static var _flat_material: CanvasItemMaterial = null

var _end: End = End.GLOVE
var _team: Color = Color(0.0, 0.0, 0.0, 0.0)
var _shade: float = -1.0
var _look: ShaderMaterial = null
var _tip: Node2D = null
var _shine: Node2D = null


static func create(end: End) -> FighterLimb:
	var limb: FighterLimb = FighterLimb.new()
	limb._end = end
	limb._build()
	return limb


func _build() -> void:
	if _mesh == null:
		_mesh = build_ribbon(STEPS, true)
		_flat_material = CanvasItemMaterial.new()
		_flat_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	_look.set_shader_parameter(&"widths", FighterArt.LEG_WIDTH if _end == End.BOOT else FighterArt.ARM_WIDTH)
	_look.set_shader_parameter(&"outline", FighterArt.OUTLINE)
	material = _look
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, BOUNDS)
	_tip = _add_part(_draw_tip)
	if _end == End.GLOVE:
		_shine = _add_part(_draw_shine)


## `shade` darkens the limb on the far side of the body.
func set_look(team: Color, shade: float) -> void:
	if team == _team and is_equal_approx(shade, _shade):
		return
	if team != _team:
		_team = team
		_look.set_shader_parameter(&"line_color", FighterArt.outline_color(team))
		_tip.queue_redraw()
		if _shine != null:
			_shine.queue_redraw()
	_shade = shade
	_look.set_shader_parameter(&"fill_color", FighterArt.limb_color(team).darkened(shade))


func pose(from: Vector2, joint: Vector2, to: Vector2) -> void:
	_look.set_shader_parameter(&"start_point", from)
	_look.set_shader_parameter(&"joint_point", joint)
	_look.set_shader_parameter(&"end_point", to)
	if _end == End.GLOVE:
		var back: Vector2 = from * 0.04 + joint * 0.32 + to * 0.64 - to
		_tip.position = to
		_tip.rotation = back.angle() + PI * 0.5 if back.length_squared() > 0.0001 else 0.0
		_shine.position = to


## Where the boot's ankle is, the side its toes point to and how far they point down.
func pose_boot(ankle: Vector2, facing: float, pitch: float) -> void:
	_tip.transform = Transform2D(pitch * facing, Vector2(facing, 1.0), 0.0, ankle)


func show_tip(shown: bool) -> void:
	_tip.visible = shown


func _draw() -> void:
	draw_mesh(_mesh, null)


func _add_part(draw_part: Callable) -> Node2D:
	var part: Node2D = Node2D.new()
	part.material = _flat_material
	part.draw.connect(draw_part.bind(part))
	add_child(part)
	return part


func _draw_tip(part: Node2D) -> void:
	if _end == End.GLOVE:
		FighterArt.draw_glove_cloth(part, Vector2.ZERO, Vector2.UP, _team)
	else:
		FighterArt.draw_boot(part, Vector2.ZERO, 1.0, 0.0, _team)


func _draw_shine(part: Node2D) -> void:
	FighterArt.draw_glove_shine(part, Vector2.ZERO, _team)


## The mesh behind fighter_limb.gdshader and fighter_cloth.gdshader: a band in `steps` pieces with a soft rim
## on both sides, once for the outline and once more on top for the fill, and round ends if asked for.
static func build_ribbon(steps: int, round_ends: bool) -> ArrayMesh:
	var points: PackedVector2Array = PackedVector2Array()
	var places: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var solid: Color = Color.WHITE
	var rim: Color = Color(1.0, 1.0, 1.0, 0.0)
	for layer in range(2):
		var first: int = points.size()
		for step in range(steps + 1):
			points.append_array([Vector2.LEFT, Vector2.LEFT, Vector2.RIGHT, Vector2.RIGHT])
			colors.append_array([rim, solid, solid, rim])
			for _column in range(4):
				places.append(Vector2(float(step) / float(steps), layer))
		for step in range(steps):
			for column in range(3):
				var corner: int = first + step * 4 + column
				indices.append_array([corner, corner + 1, corner + 5, corner, corner + 5, corner + 4])
		if not round_ends:
			continue
		for end in range(2):
			var centre: int = points.size()
			points.append(Vector2.ZERO)
			colors.append(solid)
			places.append(Vector2(end, layer))
			for step in range(CAP_STEPS):
				var out: Vector2 = Vector2.from_angle(TAU * float(step) / float(CAP_STEPS))
				points.append_array([out, out])
				colors.append_array([solid, rim])
				places.append_array([Vector2(end, layer), Vector2(end, layer)])
				var here: int = centre + 1 + step * 2
				var next: int = centre + 1 + (step + 1) % CAP_STEPS * 2
				indices.append_array([centre, here, next, here, here + 1, next + 1, here, next + 1, next])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
