class_name DossierPage
extends Control

## The career on one page (from the title screen): rank and the fighter in the pattern they wear on the left,
## the sixteen marks on the right, the lifetime record below. A mark not earned yet shows how it is meant,
## not how to get there.

signal back_pressed

const PAGE_SIZE: Vector2 = Vector2(1120.0, 0.0)
const LEFT_WIDTH: float = 330.0
const MARK_TILE: Vector2 = Vector2(172.0, 97.0)
const PATTERN_TILE: Vector2 = Vector2(76.0, 62.0)
const BODY: Texture2D = preload("res://assets/player/body/blue.png")
const BODY_SHADER: Shader = preload("res://scenes/player/player_body.gdshader")

var _hero: MenuHero = null
var _pattern_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = PAGE_SIZE
	panel.add_theme_stylebox_override("panel", UiStyle.with_shadow(UiStyle.with_margins(UiStyle.panel(UiStyle.PANEL_SOLID), 30, 24), 26, Vector2(0, 12)))
	center.add_child(panel)
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 34)
	panel.add_child(columns)
	columns.add_child(_build_fighter_column())
	columns.add_child(_build_marks_column())
	GameJuice.attach_button_feedback(self)
	_pattern_buttons[Career.pattern()].grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		back_pressed.emit()


# --- Left: rank, fighter, patterns -----------------------------------------------------------------------

func _build_fighter_column() -> Control:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(LEFT_WIDTH, 0.0)
	column.add_theme_constant_override("separation", 10)
	var title: Label = Label.new()
	UiStyle.style_label(title, UiStyle.FONT_DISPLAY, 34, UiStyle.TEXT)
	title.text = CareerText.MENU
	column.add_child(title)
	var strip: CareerStrip = CareerStrip.new()
	strip.custom_minimum_size = Vector2(LEFT_WIDTH, 40.0)
	strip.show_current()
	column.add_child(strip)

	var stage: Control = Control.new()
	stage.custom_minimum_size = Vector2(LEFT_WIDTH, 226.0)
	stage.clip_contents = true
	stage.draw.connect(_draw_stage.bind(stage))
	column.add_child(stage)
	_hero = MenuHero.new()
	_hero.scale = Vector2.ONE * 0.92
	_hero.position = Vector2(LEFT_WIDTH * 0.42, 104.0)
	stage.add_child(_hero)
	var look: Dictionary = MenuBackdrop.LOOKS[WorldCatalog.bot_world_id()]
	_hero.set_light(look["key"], look["ambient"], Vector2(0.55, -0.83))
	_hero.set_pattern(Career.pattern())

	column.add_child(_heading(CareerText.PATTERN_HEADING))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	var group: ButtonGroup = ButtonGroup.new()
	for index in range(CareerText.PATTERNS.size()):
		var tile: Button = _pattern_tile(index)
		tile.button_group = group
		grid.add_child(tile)
		_pattern_buttons.append(tile)
	return column


## The fighter stands in front of the world the title screen shows.
func _draw_stage(stage: Control) -> void:
	var picture: Texture2D = WorldPlates.back(WorldCatalog.bot_world_id())
	var source: Vector2 = picture.get_size()
	var part: Vector2 = Vector2(source.y * stage.size.x / stage.size.y, source.y) * 0.8
	stage.draw_texture_rect_region(picture, Rect2(Vector2.ZERO, stage.size), Rect2(Vector2(source.x * 0.28, source.y * 0.1), part))
	var ledge: Texture2D = WorldPlates.ledge(WorldCatalog.bot_world_id())
	var ledge_part: Rect2 = Rect2(ledge.get_width() * 0.12, ledge.get_height() * 0.32, 495.0, 100.0)
	stage.draw_texture_rect_region(ledge, Rect2(0.0, stage.size.y - 41.0, stage.size.x, 66.0), ledge_part)


func _pattern_tile(index: int) -> Button:
	var open: bool = Career.pattern_unlocked(index)
	var tile: Button = Button.new()
	tile.custom_minimum_size = PATTERN_TILE
	tile.toggle_mode = true
	tile.disabled = not open
	tile.focus_mode = Control.FOCUS_ALL if open else Control.FOCUS_NONE
	tile.set_pressed_no_signal(index == Career.pattern())
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var ball: Sprite2D = Sprite2D.new()
	ball.texture = BODY
	ball.scale = Vector2.ONE * 34.0 / BODY.get_width()
	ball.position = Vector2(PATTERN_TILE.x * 0.5, 22.0)
	var ball_material: ShaderMaterial = ShaderMaterial.new()
	ball_material.shader = BODY_SHADER
	ball_material.set_shader_parameter(&"pattern", index)
	ball.material = ball_material
	ball.modulate = Color.WHITE if open else Color(0.4, 0.4, 0.4, 0.55)
	ball.show_behind_parent = true
	tile.add_child(ball)
	tile.draw.connect(_draw_pattern_tile.bind(tile, index, open))
	for changed in [tile.mouse_entered, tile.mouse_exited, tile.focus_entered, tile.focus_exited]:
		(changed as Signal).connect(tile.queue_redraw)
	tile.toggled.connect(func(on: bool) -> void:
		tile.queue_redraw()
		if on:
			Career.wear_pattern(index)
			_hero.set_pattern(index)
			AudioDirector.play(&"ui_toggle"))
	return tile


func _draw_pattern_tile(tile: Button, index: int, open: bool) -> void:
	var area: Rect2 = Rect2(Vector2.ZERO, tile.size)
	var active: bool = tile.is_hovered() or tile.has_focus()
	tile.draw_rect(area, UiStyle.FILL_HOVER if active and open else UiStyle.FILL_IDLE)
	var text: String = str(CareerText.PATTERNS.values()[index]) if open else Career.rank_name(Career.PATTERN_RANK[index])
	var color: Color = UiStyle.TEXT if tile.button_pressed else (UiStyle.TEXT_DIM if open else UiStyle.TEXT_MUTED)
	tile.draw_string(UiStyle.FONT_UI, Vector2(2.0, area.size.y - 7.0), text, HORIZONTAL_ALIGNMENT_CENTER, area.size.x - 4.0, 11, color)
	if tile.button_pressed:
		tile.draw_rect(Rect2(0.0, area.size.y - 3.0, area.size.x, 3.0), UiStyle.ACCENT)
	if tile.has_focus():
		tile.draw_rect(area.grow(-1.0), UiStyle.ACCENT, false, 2.0)


# --- Right: marks, record --------------------------------------------------------------------------------

func _build_marks_column() -> Control:
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	column.add_child(_heading("%s  %d / %d" % [CareerText.MARKS_HEADING, Career.mark_count(), CareerText.MARKS.size()]))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	for id in CareerText.MARKS.keys():
		var tile: Control = Control.new()
		tile.custom_minimum_size = MARK_TILE
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.draw.connect(_draw_mark.bind(tile, id, Career.has_mark(id)))
		grid.add_child(tile)
	column.add_child(_heading(CareerText.RECORD_HEADING))
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	var shots: int = Career.count("shots")
	var record: Dictionary = {
		&"matches": str(Career.count("matches")), &"wins": str(Career.count("wins")), &"rounds": str(Career.count("rounds")),
		&"accuracy": "%d%%" % int(roundf(100.0 * Career.count("hits") / shots)) if shots > 0 else "0%",
		&"blocks": str(Career.count("blocks")), &"streak": str(Career.count("best_streak")),
	}
	for key in CareerText.STATS.keys():
		var cell: VBoxContainer = VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		var value: Label = Label.new()
		UiStyle.style_label(value, UiStyle.FONT_DISPLAY, 24, UiStyle.TEXT)
		value.text = record[key]
		cell.add_child(value)
		var caption: Label = Label.new()
		UiStyle.style_label(caption, UiStyle.FONT_BOLD, 11, UiStyle.TEXT_DIM)
		caption.text = CareerText.STATS[key]
		cell.add_child(caption)
		row.add_child(cell)
	var back: Button = Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(130.0, 46.0)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiStyle.style_button(back, false, 18)
	back.pressed.connect(func() -> void: back_pressed.emit())
	row.add_child(back)
	return column


func _draw_mark(tile: Control, id: StringName, earned: bool) -> void:
	tile.draw_rect(Rect2(Vector2.ZERO, tile.size), UiStyle.FILL_HOVER if earned else UiStyle.FILL_IDLE)
	MarkGlyph.draw(tile, id, Vector2(26.0, 27.0), 13.0, UiStyle.ACCENT if earned else UiStyle.TEXT_MUTED)
	var words: Array = CareerText.MARKS[id]
	tile.draw_string(UiStyle.FONT_BOLD, Vector2(50.0, 32.0), str(words[0]), HORIZONTAL_ALIGNMENT_LEFT, tile.size.x - 56.0, 14, UiStyle.TEXT if earned else UiStyle.TEXT_DIM)
	tile.draw_multiline_string(UiStyle.FONT_UI, Vector2(13.0, 62.0), str(words[1]), HORIZONTAL_ALIGNMENT_LEFT, tile.size.x - 22.0, 13, 2, UiStyle.TEXT_DIM)


func _heading(text: String) -> Label:
	var label: Label = Label.new()
	UiStyle.style_label(label, UiStyle.FONT_BOLD, 13, UiStyle.ACCENT)
	label.text = text
	return label
