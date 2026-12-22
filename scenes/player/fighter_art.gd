class_name FighterArt
extends RefCounted

## How a fighter's limbs look, wherever one is drawn (match, title screen, loadout): tapered arms and legs
## in the team colour, light gloves and boots that carry the motion. `unit` is the size of one match pixel
## in the canvas (1 in a match, 4 for the large figures in menus).

const OUTLINE: float = 1.25
const ARM_WIDTH: Vector2 = Vector2(4.6, 3.3)
const LEG_WIDTH: Vector2 = Vector2(5.2, 3.7)
const GLOVE_RADIUS: float = 3.5
const CLOTH: Color = Color(0.94, 0.91, 0.85)

## A boot seen from the side, toes to the right, the ankle at the origin and the sole 3.1 below it.
const BOOT: PackedVector2Array = [
	Vector2(-3.4, -3.4), Vector2(-0.4, -4.0), Vector2(2.2, -3.2), Vector2(2.9, -1.2), Vector2(5.6, -0.4),
	Vector2(7.2, 1.2), Vector2(7.1, 3.1), Vector2(-3.7, 3.1), Vector2(-4.0, 0.4),
]


static func outline_color(team: Color) -> Color:
	return Color(team.r * 0.17, team.g * 0.17, team.b * 0.2 + 0.02, 1.0)


static func limb_color(team: Color) -> Color:
	return team.darkened(0.14)


## Gloves and boots: light cloth with a breath of the team colour.
static func trim_color(team: Color) -> Color:
	return CLOTH.lerp(team, 0.16)


## Quadratic curve through a joint, as points.
static func curve(from: Vector2, joint: Vector2, to: Vector2, steps: int = 10) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	points.resize(steps + 1)
	for index in range(steps + 1):
		var t: float = float(index) / float(steps)
		var mt: float = 1.0 - t
		points[index] = mt * mt * from + 2.0 * mt * t * joint + t * t * to
	return points


## A limb that narrows from widths.x to widths.y. `grow` widens it all round (for the outline pass).
static func draw_limb(canvas: CanvasItem, points: PackedVector2Array, widths: Vector2, color: Color, grow: float = 0.0) -> void:
	var count: int = points.size()
	if count < 2:
		return
	var left: PackedVector2Array = PackedVector2Array()
	var right: PackedVector2Array = PackedVector2Array()
	for index in range(count):
		var along: Vector2 = points[mini(index + 1, count - 1)] - points[maxi(index - 1, 0)]
		if along.length_squared() < 0.0001:
			along = Vector2.DOWN
		var half: float = lerpf(widths.x, widths.y, float(index) / float(count - 1)) * 0.5 + grow
		var side: Vector2 = along.normalized().orthogonal() * half
		left.append(points[index] + side)
		right.append(points[index] - side)
	draw_strip(canvas, left, right, color)
	canvas.draw_circle(points[0], widths.x * 0.5 + grow, color, true, -1.0, true)
	canvas.draw_circle(points[count - 1], widths.y * 0.5 + grow, color, true, -1.0, true)


## Fills the band between two edges and softens them. One triangle list, because a sharply bent band folds
## over itself, which a polygon cannot.
static func draw_strip(canvas: CanvasItem, left: PackedVector2Array, right: PackedVector2Array, color: Color) -> void:
	var count: int = left.size()
	var points: PackedVector2Array = left.duplicate()
	points.append_array(right)
	var indices: PackedInt32Array = PackedInt32Array()
	for index in range(count - 1):
		indices.append_array([index, index + 1, count + index + 1, index, count + index + 1, count + index])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), indices, points, PackedColorArray([color]))
	var edge: float = left[0].distance_to(right[0]) * 0.12
	canvas.draw_polyline(left, color, edge, true)
	canvas.draw_polyline(right, color, edge, true)


static func draw_glove(canvas: CanvasItem, at: Vector2, wrist: Vector2, team: Color, unit: float = 1.0) -> void:
	draw_glove_cloth(canvas, at, wrist, team, unit)
	draw_glove_shine(canvas, at, team, unit)


static func draw_glove_cloth(canvas: CanvasItem, at: Vector2, wrist: Vector2, team: Color, unit: float = 1.0) -> void:
	var trim: Color = trim_color(team)
	var line: Color = outline_color(team)
	var back: Vector2 = (wrist - at).normalized() if wrist.distance_squared_to(at) > 0.0001 else Vector2.UP
	var cuff: Vector2 = at + back * 3.3 * unit
	var side: Vector2 = back.orthogonal()
	canvas.draw_circle(at, (GLOVE_RADIUS + OUTLINE) * unit, line, true, -1.0, true)
	canvas.draw_line(cuff - side * 3.9 * unit, cuff + side * 3.9 * unit, line, 4.4 * unit, true)
	canvas.draw_circle(at, GLOVE_RADIUS * unit, trim, true, -1.0, true)
	canvas.draw_line(cuff - side * 2.8 * unit, cuff + side * 2.8 * unit, team.darkened(0.3), 2.0 * unit, true)


## The lit spot stays on the upper left, however the hand turns.
static func draw_glove_shine(canvas: CanvasItem, at: Vector2, team: Color, unit: float = 1.0) -> void:
	canvas.draw_circle(at + Vector2(-0.8, -1.1) * unit, GLOVE_RADIUS * 0.42 * unit, trim_color(team).lightened(0.55), true, -1.0, true)


## `pitch` turns the boot around the ankle (toes down is positive); `facing` is the side its toes point to.
static func draw_boot(canvas: CanvasItem, ankle: Vector2, facing: float, pitch: float, team: Color, unit: float = 1.0) -> void:
	var trim: Color = trim_color(team)
	var line: Color = outline_color(team)
	var place: Transform2D = Transform2D(pitch * facing, Vector2(unit * facing, unit), 0.0, ankle)
	var shape: PackedVector2Array = place * BOOT
	var closed: PackedVector2Array = shape.duplicate()
	closed.append(shape[0])
	canvas.draw_polyline(closed, line, OUTLINE * 2.0 * unit, true)
	for corner in shape:
		canvas.draw_circle(corner, OUTLINE * unit, line, true, -1.0, true)
	canvas.draw_colored_polygon(shape, trim)
	canvas.draw_colored_polygon(place * PackedVector2Array([Vector2(-3.4, -3.4), Vector2(-0.4, -4.0), Vector2(2.2, -3.2), Vector2(2.5, -1.9), Vector2(-3.7, -1.6)]), team.darkened(0.3))
	canvas.draw_colored_polygon(place * PackedVector2Array([Vector2(-3.8, 1.7), Vector2(7.2, 1.7), Vector2(7.1, 3.1), Vector2(-3.7, 3.1)]), trim.darkened(0.42))
