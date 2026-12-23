class_name HudRevealText
extends Control

## A line of big type whose letters rise one after another from behind an edge and leave the same way,
## upwards. A new text while one is up rolls the old one out as the new one comes in.

const STAGGER: float = 0.026
const RISE: float = 0.36
const FALL: float = 0.2

var _font: Font = null
var _font_size: int = 0
var _outline: int = 0
var _line: Dictionary = {}
var _leaving: Dictionary = {}
var _enter: float = 0.0
var _leave: float = 0.0
var _enter_tween: Tween = null
var _leave_tween: Tween = null


static func create(font: Font, font_size: int, outline: int) -> HudRevealText:
	var line: HudRevealText = HudRevealText.new()
	line._font = font
	line._font_size = font_size
	line._outline = outline
	line.clip_contents = true
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## The line's height: what the letters rise out of, with room for the outline.
func line_height() -> float:
	return float(_font_size) * 0.86 + float(_outline) * 2.0


func show_text(text: String, color: Color, delay: float = 0.0) -> void:
	leave()
	_line = _measure(text, color)
	_enter = -delay
	if _enter_tween != null:
		_enter_tween.kill()
	var end: float = RISE + STAGGER * float(text.length())
	_enter_tween = create_tween().set_ignore_time_scale(true)
	_enter_tween.tween_method(_set_enter, -delay, end, end + delay)


## Rolls the text out; does nothing when none is up.
func leave() -> void:
	if _line.is_empty():
		return
	if _enter_tween != null:
		_enter_tween.kill()
	_leaving = _line
	_line = {}
	if _enter < RISE * 0.3:
		# It had hardly come in: nothing to roll out.
		_leaving = {}
	_leave = 0.0
	if _leave_tween != null:
		_leave_tween.kill()
	var end: float = FALL + STAGGER * 0.5 * float((_leaving.get("text", "") as String).length())
	_leave_tween = create_tween().set_ignore_time_scale(true)
	_leave_tween.tween_method(_set_leave, 0.0, end, end)
	_leave_tween.tween_callback(func() -> void:
		_leaving = {}
		queue_redraw())
	queue_redraw()


func clear() -> void:
	for tween in [_enter_tween, _leave_tween]:
		if tween != null:
			tween.kill()
	_line = {}
	_leaving = {}
	queue_redraw()


func _set_enter(time: float) -> void:
	_enter = time
	queue_redraw()


func _set_leave(time: float) -> void:
	_leave = time
	queue_redraw()


func _measure(text: String, color: Color) -> Dictionary:
	var starts: PackedFloat32Array = PackedFloat32Array()
	for index in range(text.length() + 1):
		starts.append(_font.get_string_size(text.substr(0, index), HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x)
	return {"text": text, "color": color, "starts": starts}


func _draw() -> void:
	if not _leaving.is_empty():
		_draw_line(_leaving, func(index: int) -> float:
			var t: float = clampf((_leave - STAGGER * 0.5 * float(index)) / FALL, 0.0, 1.0)
			return -t * t * t)
	if not _line.is_empty():
		_draw_line(_line, func(index: int) -> float:
			var t: float = clampf((_enter - STAGGER * float(index)) / RISE, 0.0, 1.0)
			return pow(1.0 - t, 4.0))


## `place` gives each letter's height: 0 in line, 1 still below the edge, -1 gone above it.
func _draw_line(line: Dictionary, place: Callable) -> void:
	var text: String = line["text"]
	var starts: PackedFloat32Array = line["starts"]
	var color: Color = line["color"]
	var left: float = (size.x - starts[text.length()]) * 0.5
	var baseline: float = size.y * 0.5 + float(_font_size) * 0.36
	# Outlines first, so no letter's outline lies on its neighbour.
	for pass_index in range(2):
		for index in range(text.length()):
			var offset: float = place.call(index)
			if absf(offset) >= 1.0:
				continue
			var at: Vector2 = Vector2(left + starts[index], baseline + offset * size.y)
			if pass_index == 0:
				draw_string_outline(_font, at, text[index], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, _outline, Color(0.0, 0.0, 0.0, 0.75))
			else:
				draw_string(_font, at, text[index], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, color)
