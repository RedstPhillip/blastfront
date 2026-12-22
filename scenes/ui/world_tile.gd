class_name WorldTile
extends Button

## A world to pick, shown by its own landscape with the name on it. The picked one is in full light with an
## accent line under it, the others sit in shade; focus draws the usual accent frame.

const NAME_SIZE: int = 14

var world_id: StringName = &""


static func create(id: StringName, tile_size: Vector2) -> WorldTile:
	var tile: WorldTile = WorldTile.new()
	tile.world_id = id
	tile.toggle_mode = true
	tile.custom_minimum_size = tile_size
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	return tile


func _ready() -> void:
	for changed in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		(changed as Signal).connect(queue_redraw)
	toggled.connect(func(_on: bool) -> void: queue_redraw())


func _draw() -> void:
	var area: Rect2 = Rect2(Vector2.ZERO, size)
	var picture: Texture2D = WorldPlates.back(world_id)
	var source: Vector2 = picture.get_size()
	var part: Vector2 = Vector2(source.x, source.x * size.y / maxf(size.x, 1.0))
	draw_texture_rect_region(picture, area, Rect2(Vector2(0.0, (source.y - part.y) * 0.4), part))
	var shade: float = 0.0 if button_pressed else (0.3 if is_hovered() or has_focus() else 0.55)
	draw_rect(area, Color(0.03, 0.03, 0.03, shade))
	draw_rect(Rect2(0.0, size.y - 24.0, size.x, 24.0), Color(0.03, 0.03, 0.03, 0.62))
	var color: Color = UiStyle.TEXT if button_pressed or is_hovered() or has_focus() else UiStyle.TEXT_DIM
	draw_string(UiStyle.FONT_BOLD, Vector2(9.0, size.y - 7.0), WorldCatalog.display_name(world_id).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, size.x - 18.0, NAME_SIZE, color)
	if button_pressed:
		draw_rect(Rect2(0.0, size.y - 3.0, size.x, 3.0), UiStyle.ACCENT)
	if has_focus():
		draw_rect(area.grow(-1.0), UiStyle.ACCENT, false, 2.0)
