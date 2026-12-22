class_name CareerStrip
extends Control

## Rank and experience on one line with a bar under it, and the marks a match brought. On the results screen
## the bar fills from where the match started; a rank reached on the way is called out.

const BAR_Y: float = 28.0
const BAR_HEIGHT: float = 5.0
const FILL_SECONDS: float = 1.5

var _from: int = 0
var _shown_xp: float = 0.0
var _to: int = 0
var _marks: Array = []
var _start_rank: int = 0


func _init() -> void:
	custom_minimum_size = Vector2(520.0, 74.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The career as it stands, without a match behind it (the dossier).
func show_current() -> void:
	_from = Career.count("xp")
	_to = _from
	_shown_xp = float(_from)
	_start_rank = Career.rank()
	_marks = []
	queue_redraw()


## Plays a match's report (CareerTracker.report) after `delay` seconds.
func play(report: Dictionary, delay: float) -> void:
	_from = int(report["xp_before"])
	_to = int(report["xp_after"])
	_marks = report["marks"]
	_shown_xp = float(_from)
	_start_rank = Career.rank_for(_from)
	queue_redraw()
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.tween_interval(delay)
	tween.tween_method(_set_shown, float(_from), float(_to), FILL_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _set_shown(xp: float) -> void:
	var before: int = Career.rank_for(int(_shown_xp))
	_shown_xp = xp
	if Career.rank_for(int(xp)) > before:
		AudioDirector.play(&"reward")
	queue_redraw()


func _draw() -> void:
	var xp: int = int(_shown_xp)
	var rank: int = Career.rank_for(xp)
	var last: bool = rank >= Career.RANK_XP.size() - 1
	draw_string(UiStyle.FONT_DISPLAY, Vector2(0.0, 20.0), Career.rank_name(rank).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiStyle.TEXT)
	if not last:
		draw_string(UiStyle.FONT_BOLD, Vector2(0.0, 19.0), "%d / %d" % [xp, Career.RANK_XP[rank + 1]], HORIZONTAL_ALIGNMENT_RIGHT, size.x, 14, UiStyle.TEXT_DIM)
	draw_rect(Rect2(0.0, BAR_Y, size.x, BAR_HEIGHT), Color(1.0, 1.0, 1.0, 0.14))
	var filled: float = Career.rank_progress(xp) * size.x
	var old: float = Career.rank_progress(_from) * size.x if rank == _start_rank else 0.0
	draw_rect(Rect2(0.0, BAR_Y, filled, BAR_HEIGHT), UiStyle.ACCENT)
	if old > 0.0 and _to > _from:
		draw_rect(Rect2(0.0, BAR_Y, minf(old, filled), BAR_HEIGHT), UiStyle.TEXT)
	if _to <= _from:
		return
	var y: float = BAR_Y + 30.0
	var x: float = 0.0
	if rank > _start_rank:
		x = _note(CareerText.RANK_UP, Career.rank_name(rank), x, y)
		for index in range(Career.PATTERN_RANK.size()):
			if Career.PATTERN_RANK[index] > _start_rank and Career.PATTERN_RANK[index] <= rank:
				x = _note(CareerText.PATTERN_UNLOCKED, str(CareerText.PATTERNS.values()[index]), x, y)
				break
	for id in _marks:
		if x > size.x - 140.0:
			break
		MarkGlyph.draw(self, id, Vector2(x + 9.0, y - 5.0), 9.0, UiStyle.ACCENT)
		x = _note("", str(CareerText.MARKS[id][0]), x + 25.0, y)
	draw_string(UiStyle.FONT_BOLD, Vector2(0.0, y), "+%d" % (xp - _from), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 14, UiStyle.ACCENT)


func _note(caption: String, text: String, x: float, y: float) -> float:
	if caption != "":
		draw_string(UiStyle.FONT_BOLD, Vector2(x, y), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiStyle.ACCENT)
		x += UiStyle.FONT_BOLD.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 7.0
	draw_string(UiStyle.FONT_UI, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiStyle.TEXT)
	return x + UiStyle.FONT_UI.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 20.0
