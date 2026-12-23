class_name HudRoundBanner
extends Control

## Centre-screen announcer: round intros with a 3-2-1-FIGHT countdown and the word on a point won or lost. Type
## only, no band and no lines: the letters roll in and out (HudRevealText).

const GROUP: StringName = &"round_banner"
const POINT_HOLD: float = 1.7
const FIGHT_HOLD: float = 0.6

var _title: HudRevealText = null
var _subtitle: HudRevealText = null
var _count: HudRevealText = null
var _flash: ColorRect = null
var _sequence: Tween = null
var _flash_tween: Tween = null


func _ready() -> void:
	add_to_group(GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)
	_title = HudRevealText.create(UiStyle.FONT_DISPLAY, 78, 12)
	_subtitle = HudRevealText.create(UiStyle.FONT_BOLD, 22, 6)
	_count = HudRevealText.create(UiStyle.FONT_DISPLAY, 120, 14)
	for line in [_title, _subtitle, _count]:
		add_child(line)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var middle: float = size.y * 0.5
	for entry in [[_title, middle - 60.0], [_subtitle, middle + 8.0], [_count, middle + 92.0]]:
		var line: HudRevealText = entry[0]
		line.size = Vector2(size.x, line.line_height())
		line.position = Vector2(0.0, float(entry[1]) - line.size.y * 0.5)


## Round intro: title, optional subtitle and a countdown ending in FIGHT exactly at `duration`.
func play_intro(round_number: int, duration: float, subtitle: String, title_override: String = "") -> void:
	hide_banner()
	_title.show_text(title_override if title_override != "" else "ROUND %d" % round_number, UiStyle.TEXT)
	if subtitle != "":
		_subtitle.show_text(subtitle, UiStyle.TEXT, 0.14)
	AudioDirector.play(&"ui_whoosh")
	_sequence = create_tween().set_ignore_time_scale(true)
	_sequence.set_parallel(true)
	var digits: Array[String] = ["3", "2", "1"]
	if duration >= 1.45:
		for index in range(digits.size()):
			var at: float = duration - 0.45 * float(digits.size() - index)
			_sequence.tween_callback(_show_digit.bind(digits[index])).set_delay(maxf(at, 0.05))
	_sequence.tween_callback(_title.leave).set_delay(maxf(duration - 0.12, 0.0))
	_sequence.tween_callback(_subtitle.leave).set_delay(maxf(duration - 0.12, 0.0))
	_sequence.tween_callback(_show_fight).set_delay(duration)
	_sequence.tween_callback(_count.leave).set_delay(duration + FIGHT_HOLD)


func _show_digit(digit: String) -> void:
	_count.show_text(digit, UiStyle.TEXT)
	AudioDirector.play(&"count_tick", 0.0, 1.0 + (0.12 if digit == "1" else 0.0))


func _show_fight() -> void:
	_count.show_text("FIGHT!", UiStyle.ACCENT)
	AudioDirector.play(&"count_go")
	_flash.color = Color(1.0, 0.85, 0.55, 0.1)
	_flash_tween = create_tween().set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash, "color:a", 0.0, 0.35)
	GameJuice.shake(4.0, 0.2)


## A point won or lost, in the scorer's colour. The kill cam calls leave() when its replay starts, so the
## replay of the knockout is never covered.
func play_point(color: Color, title: String, subtitle: String, big: bool = false) -> void:
	hide_banner()
	_title.show_text(title, color.lightened(0.35))
	_subtitle.show_text(subtitle, UiStyle.TEXT, 0.14)
	AudioDirector.play(&"round_win_big" if big else &"round_win")
	AudioDirector.play(&"ui_whoosh")
	_sequence = create_tween().set_ignore_time_scale(true)
	_sequence.tween_interval(POINT_HOLD)
	_sequence.tween_callback(leave)


func leave() -> void:
	_stop()
	for line in [_title, _subtitle, _count]:
		line.leave()


func hide_banner() -> void:
	_stop()
	_flash.color.a = 0.0
	for line in [_title, _subtitle, _count]:
		line.clear()


func _stop() -> void:
	for tween in [_sequence, _flash_tween]:
		if tween != null and tween.is_valid():
			tween.kill()
