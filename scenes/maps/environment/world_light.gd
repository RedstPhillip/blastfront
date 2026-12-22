class_name WorldLight
extends Node2D

## One light for the whole picture. Each world has a sun or moon hanging in its far parallax layer; this
## node (added by Game) carries it into everything in front of it: shafts of light through the arena
## (ScreenFx), a lit bevel on the terrain edges that face it and shade on those that do not, the shading of
## the fighters' bodies, and the world's own colour grade. Knows the worlds by id; an unknown one gets a
## neutral light and no shafts.

const GROUP: StringName = &"world_light"
const EDGE_SHADER: Shader = preload("res://scenes/maps/environment/edge_light.gdshader")
const NOISE_TEXTURE: Texture2D = preload("res://assets/fx/noise_fbm.png")
## How far the lit bevel reaches into the rock (px).
const BEVEL: float = 15.0

## layer / sun: where the light hangs (far-layer coordinates). color: the light. ambient: what shade is
## filled with. shafts: strength of the light shafts. edge / shade: bevel strength towards and away from the
## light. The rest is ScreenFx's grade.
const WORLDS: Dictionary = {
	&"verdant": {"layer": ^"ArenaEnvironment/FarLayer", "sun": Vector2(150.0, -78.0), "color": Color(1.0, 0.8, 0.5), "ambient": Color(0.3, 0.47, 0.44),
		"shafts": 0.5, "edge": 0.6, "shade": 0.42, "shadow_tint": Color(0.0, 0.028, 0.045), "highlight_tint": Color(1.06, 1.0, 0.9), "saturation": 1.12, "contrast": 1.09},
	&"mars": {"layer": ^"Environment/FarLayer", "sun": Vector2(272.0, -148.0), "color": Color(1.0, 0.86, 0.72), "ambient": Color(0.5, 0.27, 0.22),
		"shafts": 0.3, "edge": 0.55, "shade": 0.45, "shadow_tint": Color(0.035, 0.0, 0.03), "highlight_tint": Color(1.05, 1.0, 0.94), "saturation": 1.08, "contrast": 1.12},
	&"tidewater": {"layer": ^"Environment/FarLayer", "sun": Vector2(-430.0, -215.0), "color": Color(0.74, 0.94, 1.0), "ambient": Color(0.13, 0.31, 0.38),
		"shafts": 0.34, "edge": 0.5, "shade": 0.42, "shadow_tint": Color(0.0, 0.03, 0.055), "highlight_tint": Color(0.98, 1.02, 1.03), "saturation": 1.12, "contrast": 1.1},
	&"rimefall": {"layer": ^"Environment/FarLayer", "sun": Vector2(380.0, -235.0), "color": Color(0.8, 0.9, 1.0), "ambient": Color(0.24, 0.3, 0.52),
		"shafts": 0.26, "edge": 0.5, "shade": 0.4, "shadow_tint": Color(0.012, 0.01, 0.06), "highlight_tint": Color(0.99, 1.0, 1.05), "saturation": 1.1, "contrast": 1.09},
}

var _profile: Dictionary = {}
var _layer: Node2D = null
var _arena: Node2D = null
var _screen_fx: ScreenFx = null



static func current(tree: SceneTree) -> WorldLight:
	return tree.get_first_node_in_group(GROUP) as WorldLight


func setup(arena: Node2D, world_id: StringName, screen_fx: ScreenFx) -> void:
	add_to_group(GROUP)
	_arena = arena
	_screen_fx = screen_fx
	_profile = WORLDS.get(world_id, {})
	if _profile.is_empty() or arena == null:
		set_process(false)
		return
	_layer = arena.get_node_or_null(_profile["layer"] as NodePath) as Node2D
	if screen_fx != null:
		screen_fx.set_world_grade(_profile)
	z_index = 1
	_build_edge_light()


## Where the light stands behind the arena right now, in world coordinates.
func sun_position() -> Vector2:
	if _layer == null:
		return Vector2(1140.0, -400.0)
	return _layer.global_transform * (_profile["sun"] as Vector2)


## A fighter's body material joins the world's light (see player_body.gdshader).
func light_body(material: ShaderMaterial) -> void:
	if _profile.is_empty() or material == null:
		return
	material.set_shader_parameter(&"key_color", _profile["color"])
	material.set_shader_parameter(&"ambient_color", _profile["ambient"])
	material.set_shader_parameter(&"lit", 1.0)


func _process(_delta: float) -> void:
	var sun: Vector2 = sun_position()
	if _screen_fx != null:
		var dim: float = clampf(WorldConditions.visibility, 0.0, 1.0) * (1.0 - 0.75 * clampf(WorldConditions.storm, 0.0, 1.0))
		_screen_fx.set_sun(sun, dim)
	for player_node in get_tree().get_nodes_in_group(GameSettings.PLAYERS_GROUP):
		var player: Player = player_node as Player
		if player != null:
			player.set_light_direction((sun - player.global_position).normalized())


# --- Terrain edges ------------------------------------------------------------------------------------------

## A band just inside every terrain outline: lit where the edge faces the light, in shade where it turns
## away. One mesh for the whole arena.
func _build_edge_light() -> void:
	var light: PointLight2D = null
	for path in [^"ArenaEnvironment/MoonLight", ^"Environment/SunLight", ^"Environment/MoonLight"]:
		if light == null:
			light = _arena.get_node_or_null(path) as PointLight2D
	var source: Vector2 = light.global_position if light != null else sun_position()
	var verts: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var key: Color = _profile["color"]
	for body in _arena.find_children("*", "StaticBody2D", true, false):
		for child in body.get_children():
			var polygon: Polygon2D = child as Polygon2D
			if polygon != null and polygon.polygon.size() >= 3:
				_bevel(polygon.global_transform * polygon.polygon, source, key, verts, colors)
	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance: MeshInstance2D = MeshInstance2D.new()
	instance.name = "EdgeLight"
	instance.mesh = mesh
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = EDGE_SHADER
	material.set_shader_parameter(&"noise_tex", NOISE_TEXTURE)
	instance.material = material
	add_child(instance)


func _bevel(points: PackedVector2Array, source: Vector2, key: Color, verts: PackedVector2Array, colors: PackedColorArray) -> void:
	var count: int = points.size()
	var bounds: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	var reach: float = minf(BEVEL, minf(bounds.size.x, bounds.size.y) * 0.3)
	# Which side of the outline is outside: tried on the longest edge, then the same for all.
	var longest: int = 0
	for index in range(count):
		if points[index].distance_squared_to(points[(index + 1) % count]) > points[longest].distance_squared_to(points[(longest + 1) % count]):
			longest = index
	var along: Vector2 = (points[(longest + 1) % count] - points[longest]).normalized()
	var probe: Vector2 = (points[longest] + points[(longest + 1) % count]) * 0.5 + Vector2(along.y, -along.x) * 1.5
	var outward: float = -1.0 if Geometry2D.is_point_in_polygon(probe, points) else 1.0
	var normals: PackedVector2Array = PackedVector2Array()
	for index in range(count):
		var tangent: Vector2 = (points[(index + 1) % count] - points[index]).normalized()
		normals.append(Vector2(tangent.y, -tangent.x) * outward)
	for index in range(count):
		var a: Vector2 = points[index]
		var b: Vector2 = points[(index + 1) % count]
		var normal: Vector2 = normals[index]
		if a.distance_squared_to(b) < 0.25:
			continue
		# Mitre with the neighbours so the band is closed at the corners.
		var a_in: Vector2 = a - _mitre(normals[(index + count - 1) % count], normal) * reach
		var b_in: Vector2 = b - _mitre(normal, normals[(index + 1) % count]) * reach
		var ca: Color = _edge_color(a, normal, source, key)
		var cb: Color = _edge_color(b, normal, source, key)
		var clear_a: Color = Color(ca.r, ca.g, ca.b, 0.0)
		var clear_b: Color = Color(cb.r, cb.g, cb.b, 0.0)
		verts.append_array(PackedVector2Array([a, b, b_in, a, b_in, a_in]))
		colors.append_array(PackedColorArray([ca, cb, clear_b, ca, clear_b, clear_a]))


func _mitre(before: Vector2, after: Vector2) -> Vector2:
	var middle: Vector2 = before + after
	if middle.length_squared() < 0.05:
		return after
	middle = middle.normalized()
	return middle * minf(1.0 / maxf(middle.dot(after), 0.4), 1.8)


func _edge_color(point: Vector2, normal: Vector2, source: Vector2, key: Color) -> Color:
	var facing: float = normal.dot((source - point).normalized())
	if facing > 0.0:
		# Walkable tops carry their own turf and rim lines; the bevel is for the faces beside them.
		var strength: float = facing * float(_profile["edge"]) * (0.35 if normal.y < -0.8 else 1.0)
		return Color(key.r, key.g, key.b, strength)
	return Color(0.0, 0.0, 0.0, minf(-facing * 1.3, 1.0) * float(_profile["shade"]))
