class_name MarkGlyph
extends RefCounted

## Line icons for the career's marks, drawn on any canvas so they stay sharp at every size.

static func draw(canvas: CanvasItem, id: StringName, center: Vector2, radius: float, color: Color) -> void:
	var r: float = radius
	var w: float = maxf(r * 0.13, 1.5)
	match id:
		&"ricochet":
			_line(canvas, center, r, color, w, [-0.9, -0.55, -0.1, 0.55, 0.75, -0.5])
			_arrow(canvas, center + Vector2(0.75, -0.5) * r, Vector2(0.62, -0.78), r, color, w)
			_line(canvas, center, r, color, w, [-0.8, 0.8, 0.8, 0.8])
		&"wallbang":
			canvas.draw_rect(Rect2(center + Vector2(-0.2, -0.9) * r, Vector2(0.4, 0.6) * r), color)
			canvas.draw_rect(Rect2(center + Vector2(-0.2, 0.3) * r, Vector2(0.4, 0.6) * r), color)
			_line(canvas, center, r, color, w, [-0.95, 0.0, 0.8, 0.0])
			_arrow(canvas, center + Vector2(0.9, 0.0) * r, Vector2.RIGHT, r, color, w)
		&"longshot":
			canvas.draw_arc(center, r * 0.68, 0.0, TAU, 40, color, w, true)
			for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				canvas.draw_line(center + direction * r * 0.4, center + direction * r, color, w, true)
			canvas.draw_circle(center, w * 0.8, color, true, -1.0, true)
		&"blast":
			for index in range(8):
				var ray: Vector2 = Vector2.from_angle(TAU * index / 8.0 + 0.2)
				canvas.draw_line(center + ray * r * 0.5, center + ray * r * (0.95 if index % 2 == 0 else 0.74), color, w, true)
			canvas.draw_circle(center, r * 0.28, color, true, -1.0, true)
		&"slam":
			_line(canvas, center, r, color, w, [0.0, -0.9, 0.0, 0.25])
			_arrow(canvas, center + Vector2(0.0, 0.35) * r, Vector2.DOWN, r, color, w)
			_line(canvas, center, r, color, w, [-0.9, 0.75, 0.9, 0.75])
			_line(canvas, center, r, color, w, [-0.85, 0.45, -0.5, 0.2])
			_line(canvas, center, r, color, w, [0.85, 0.45, 0.5, 0.2])
		&"edge":
			_line(canvas, center, r, color, w, [-0.95, -0.1, 0.0, -0.1, 0.0, 0.9])
			canvas.draw_circle(center + Vector2(0.55, 0.05) * r, r * 0.2, color, true, -1.0, true)
			_line(canvas, center, r, color, w, [0.55, 0.45, 0.55, 0.9])
			_line(canvas, center, r, color, w, [0.05, -0.6, 0.45, -0.35])
		&"inferno":
			_line(canvas, center, r, color, w, [0.05, -0.95, 0.55, -0.15, 0.6, 0.4, 0.3, 0.8, -0.3, 0.8, -0.62, 0.35, -0.45, -0.2, -0.15, 0.05, 0.05, -0.95])
			_line(canvas, center, r, color, w, [0.05, 0.2, 0.2, 0.55, 0.0, 0.75, -0.2, 0.55, 0.05, 0.2])
		&"shark":
			_line(canvas, center, r, color, w, [-0.6, 0.35, -0.25, -0.35, 0.35, -0.8, 0.25, -0.2, 0.55, 0.35])
			_wave(canvas, center, r, 0.6, color, w)
		&"slowtime":
			_line(canvas, center, r, color, w, [-0.55, -0.85, 0.55, -0.85, -0.55, 0.85, 0.55, 0.85, -0.55, -0.85])
			canvas.draw_circle(center + Vector2(0.0, 0.62) * r, r * 0.13, color, true, -1.0, true)
		&"perfect":
			canvas.draw_arc(center, r * 0.85, 0.0, TAU, 40, color, w, true)
			_line(canvas, center, r, color, w, [-0.4, 0.02, -0.1, 0.32, 0.42, -0.3])
		&"clutch":
			_line(canvas, center, r, color, w, [-0.95, 0.0, -0.45, 0.0, -0.2, -0.65, 0.12, 0.6, 0.35, 0.0, 0.95, 0.0])
		&"comeback":
			canvas.draw_arc(center, r * 0.7, -PI * 0.35, PI * 1.15, 32, color, w, true)
			_arrow(canvas, center + Vector2.from_angle(-PI * 0.35) * r * 0.7, Vector2(-0.88, -0.48), r, color, w)
		&"guard":
			_line(canvas, center, r, color, w, [0.0, -0.9, 0.7, -0.6, 0.7, 0.1, 0.0, 0.9, -0.7, 0.1, -0.7, -0.6, 0.0, -0.9])
		&"supply":
			canvas.draw_arc(center + Vector2(0.0, -0.15) * r, r * 0.72, PI, TAU, 24, color, w, true)
			_line(canvas, center, r, color, w, [-0.72, -0.15, -0.2, 0.35])
			_line(canvas, center, r, color, w, [0.72, -0.15, 0.2, 0.35])
			canvas.draw_rect(Rect2(center + Vector2(-0.28, 0.35) * r, Vector2(0.56, 0.5) * r), color)
		&"hardline":
			for row in range(3):
				var y: float = -0.55 + row * 0.5
				_line(canvas, center, r, color, w, [-0.6, y + 0.25, 0.0, y - 0.15, 0.6, y + 0.25])
		&"tourist":
			for index in range(4):
				var corner: Vector2 = Vector2(-0.8 if index % 2 == 0 else 0.1, -0.8 if index < 2 else 0.1)
				canvas.draw_rect(Rect2(center + corner * r, Vector2(0.7, 0.7) * r), color, index == 3, -1.0 if index == 3 else w)


static func _line(canvas: CanvasItem, center: Vector2, r: float, color: Color, width: float, numbers: Array) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for index in range(0, numbers.size(), 2):
		points.append(center + Vector2(float(numbers[index]), float(numbers[index + 1])) * r)
	canvas.draw_polyline(points, color, width, true)


static func _arrow(canvas: CanvasItem, tip: Vector2, direction: Vector2, r: float, color: Color, width: float) -> void:
	var back: Vector2 = -direction.normalized() * r * 0.42
	canvas.draw_polyline(PackedVector2Array([tip + back.rotated(0.65), tip, tip + back.rotated(-0.65)]), color, width, true)


static func _wave(canvas: CanvasItem, center: Vector2, r: float, y: float, color: Color, width: float) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for index in range(17):
		var t: float = index / 16.0
		points.append(center + Vector2(-0.95 + t * 1.9, y + sin(t * TAU * 1.5) * 0.12) * r)
	canvas.draw_polyline(points, color, width, true)
