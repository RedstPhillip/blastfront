extends Control
class_name MainMenu

## Title screen: the chosen world with the two fighters in it (MenuBackdrop), wordmark, menu column,
## versus-bot setup panel and a footer with version and Steam status.

signal sandbox_requested
signal online_requested
signal bot_requested(difficulty: int)
signal exit_requested

const DIFFICULTY_NAMES: Array[String] = ["EASY", "NORMAL", "HARD"]
const SHOP_NAMES: Array[String] = ["OFF", "ON"]
const DOSSIER_SCRIPT_PATH: String = "res://scenes/career/dossier_page.gd"
const BOT_PANEL_X: float = 470.0
const BOT_LABEL_WIDTH: float = 112.0
const BOT_PANEL_Y: float = 192.0
const OPTION_HEIGHT: float = 44.0
const WORLD_TILE_SIZE: Vector2 = Vector2(0.0, 68.0)

@onready var _menu_root: Control = $MenuRoot

var _buttons: Array[Button] = []
var _bot_panel: PanelContainer = null
var _difficulty_buttons: Array[Button] = []
var _selected_difficulty: int = 1
var _online_button: Button = null
var _bot_start_button: Button = null
var _bot_caption: Label = null
var _steam_label: Label = null
var _steam_dot: ColorRect = null
var _backdrop: MenuBackdrop = null
var _settings_instance: Control = null
var _settings_button: Button = null
var _dossier_button: Button = null
var _dossier: Control = null
var _hero_fire_timer: float = 5.0
var _logo: Label = null
var _busy: bool = false
var _bot_panel_tween: Tween = null


func _ready() -> void:
	_selected_difficulty = clampi(UserSettings.get_int(UserSettings.BOT_DIFFICULTY), 0, DIFFICULTY_NAMES.size() - 1)
	_backdrop = MenuBackdrop.new()
	add_child(_backdrop)
	move_child(_backdrop, 0)
	_backdrop.show_world(WorldCatalog.bot_world_id())
	_backdrop.heroes[0].set_pattern(Career.pattern())
	_build_menu()
	_build_bot_panel()
	_build_footer()
	GameJuice.attach_button_feedback(self)
	SteamService.status_changed.connect(_refresh_steam)
	_refresh_steam("")
	SteamService.set_presence("Menu")
	_play_intro()


func _exit_tree() -> void:
	if SteamService.status_changed.is_connected(_refresh_steam):
		SteamService.status_changed.disconnect(_refresh_steam)


func _process(delta: float) -> void:
	_hero_fire_timer -= delta
	if _hero_fire_timer <= 0.0:
		_hero_fire_timer = randf_range(5.0, 9.0)
		_backdrop.heroes.pick_random().fire()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _bot_panel.visible:
		get_viewport().set_input_as_handled()
		_close_bot_panel()


## With START MATCH focused, left/right step the difficulty so keyboard and gamepad players never
## have to leave the button they are about to press.
func _input(event: InputEvent) -> void:
	if not _bot_panel.visible or not _bot_start_button.has_focus():
		return
	var step: int = 0
	if event.is_action_pressed(&"ui_left"):
		step = -1
	elif event.is_action_pressed(&"ui_right"):
		step = 1
	if step == 0:
		return
	get_viewport().set_input_as_handled()
	var next: int = clampi(_selected_difficulty + step, 0, _difficulty_buttons.size() - 1)
	if next != _selected_difficulty:
		_difficulty_buttons[next].button_pressed = true
		AudioDirector.play(&"ui_toggle")


# --- Build -----------------------------------------------------------------------------

func _build_menu() -> void:
	_menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.position = Vector2(96.0, 92.0)
	column.add_theme_constant_override("separation", 0)
	_menu_root.add_child(column)

	var logo_holder: Control = Control.new()
	logo_holder.custom_minimum_size = Vector2(620.0, 112.0)
	column.add_child(logo_holder)
	# Plain, heavy wordmark: solid off-white with a tight drop shadow (no metal gradient, no shine).
	var logo_shadow: Label = Label.new()
	UiStyle.style_label(logo_shadow, UiStyle.FONT_DISPLAY, 84, Color(0.0, 0.0, 0.0, 0.55))
	logo_shadow.text = "BLASTFRONT"
	logo_shadow.position = Vector2(3.0, 4.0)
	logo_holder.add_child(logo_shadow)
	_logo = Label.new()
	UiStyle.style_label(_logo, UiStyle.FONT_DISPLAY, 84, UiStyle.TEXT)
	_logo.text = "BLASTFRONT"
	logo_holder.add_child(_logo)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 52.0)
	column.add_child(spacer)

	var buttons: VBoxContainer = VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	_add_menu_button(buttons, "VERSUS BOT", _open_bot_panel)
	_online_button = _add_menu_button(buttons, "ONLINE DUEL", _on_online_pressed)
	_add_menu_button(buttons, "SANDBOX", _on_sandbox_pressed)
	_dossier_button = _add_menu_button(buttons, CareerText.MENU, _on_dossier_pressed)
	_settings_button = _add_menu_button(buttons, "SETTINGS", _on_settings_pressed)
	_add_menu_button(buttons, "QUIT", _on_exit_pressed)


## Menu entries are plain text; the highlight (solid accent) follows focus, and the mouse moves focus, so
## exactly one entry is ever highlighted.
func _add_menu_button(parent: Container, text: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(340.0, 52.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiStyle.style_button(button, false, 22)
	var idle: StyleBoxFlat = UiStyle.with_margins(UiStyle.panel(Color(0, 0, 0, 0)), 26, 10)
	var lit: StyleBoxFlat = UiStyle.with_margins(UiStyle.panel(UiStyle.ACCENT), 26, 10)
	var pressed: StyleBoxFlat = UiStyle.with_margins(UiStyle.panel(UiStyle.ACCENT_DEEP), 26, 10)
	button.add_theme_stylebox_override("normal", idle)
	button.add_theme_stylebox_override("hover", lit)
	button.add_theme_stylebox_override("focus", lit)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", idle)
	for color_name in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color_name, UiStyle.INK)
	button.pressed.connect(callback)
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			button.grab_focus())
	button.focus_entered.connect(_slide_button.bind(button, true))
	button.focus_exited.connect(_slide_button.bind(button, false))
	parent.add_child(button)
	_buttons.append(button)
	return button


## A row of the bot panel: the label column, level with the first line of whatever goes beside it.
func _add_labelled_row(box: VBoxContainer, label_text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var label: Label = Label.new()
	UiStyle.style_label(label, UiStyle.FONT_BOLD, 14, UiStyle.TEXT_DIM)
	label.text = label_text
	label.custom_minimum_size = Vector2(BOT_LABEL_WIDTH, OPTION_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(label)
	return row


## One labelled row of toggle options in the bot panel. Every row shares the label column and the right
## edge, the options split the rest evenly.
func _add_option_row(box: VBoxContainer, label_text: String, names: Array[String], selected: int, on_toggled: Callable) -> Array[Button]:
	var row: HBoxContainer = _add_labelled_row(box, label_text)
	var group: ButtonGroup = ButtonGroup.new()
	var buttons: Array[Button] = []
	for index in range(names.size()):
		var option: Button = Button.new()
		option.text = names[index]
		option.toggle_mode = true
		option.button_group = group
		option.custom_minimum_size = Vector2(0.0, OPTION_HEIGHT)
		UiStyle.style_option(option, 16)
		option.set_pressed_no_signal(index == selected)
		option.toggled.connect(on_toggled.bind(index))
		buttons.append(option)
	row.add_child(UiStyle.option_grid(buttons))
	return buttons


func _add_world_row(box: VBoxContainer) -> void:
	var row: HBoxContainer = _add_labelled_row(box, "WORLD")
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(grid)
	var group: ButtonGroup = ButtonGroup.new()
	var ids: Array[StringName] = WorldCatalog.ids()
	for index in range(ids.size()):
		var tile: WorldTile = WorldTile.create(ids[index], WORLD_TILE_SIZE)
		tile.button_group = group
		tile.set_pressed_no_signal(ids[index] == WorldCatalog.bot_world_id())
		tile.toggled.connect(_on_world_toggled.bind(index))
		grid.add_child(tile)


func _on_world_toggled(pressed: bool, index: int) -> void:
	if pressed:
		UserSettings.set_value(UserSettings.BOT_WORLD, str(WorldCatalog.ids()[index]))
		_backdrop.show_world(WorldCatalog.ids()[index])


func _on_shop_toggled(pressed: bool, index: int) -> void:
	if not pressed:
		return
	var enabled: bool = index == 1
	UserSettings.set_value(UserSettings.BOT_PHASE_SHOP, enabled)
	_update_caption(enabled)


func _update_caption(shop: bool) -> void:
	if shop:
		_bot_caption.text = "SETS OF %d KILLS  ·  FIRST TO %d SETS" % [GameSettings.ONLINE_SET_KILLS_TO_WIN, GameSettings.ONLINE_MATCH_SET_WINS_TO_WIN]
	else:
		_bot_caption.text = "FIRST TO %d ROUNDS" % GameSettings.BOT_MATCH_WINS_NEEDED


func _slide_button(button: Button, hovered: bool) -> void:
	var target: float = 26.0 + (16.0 if hovered and not button.disabled else 0.0)
	var tween: Tween = button.create_tween().set_parallel(true)
	for state in [&"normal", &"hover", &"pressed", &"disabled"]:
		var style: StyleBox = button.get_theme_stylebox(state)
		if style is StyleBoxFlat:
			tween.tween_property(style, "content_margin_left", target, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _build_bot_panel() -> void:
	_bot_panel = PanelContainer.new()
	_bot_panel.add_theme_stylebox_override("panel", UiStyle.with_shadow(UiStyle.with_margins(UiStyle.panel(UiStyle.PANEL_SOLID), 28, 24), 18, Vector2(0, 8), Color(0, 0, 0, 0.35)))
	_bot_panel.position = Vector2(BOT_PANEL_X, BOT_PANEL_Y)
	_bot_panel.custom_minimum_size = Vector2(470.0, 0.0)
	_bot_panel.visible = false
	_bot_panel.z_index = 2
	_menu_root.add_child(_bot_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_bot_panel.add_child(box)
	var title: Label = Label.new()
	UiStyle.style_label(title, UiStyle.FONT_DISPLAY, 28, UiStyle.TEXT)
	title.text = "VERSUS BOT"
	box.add_child(title)
	_bot_caption = Label.new()
	UiStyle.style_label(_bot_caption, UiStyle.FONT_BOLD, 13, UiStyle.ACCENT)
	box.add_child(_bot_caption)
	var gap: Control = Control.new()
	gap.custom_minimum_size = Vector2(0.0, 4.0)
	box.add_child(gap)

	_difficulty_buttons = _add_option_row(box, "DIFFICULTY", DIFFICULTY_NAMES, _selected_difficulty, _on_difficulty_toggled)
	_add_world_row(box)
	var shop: bool = UserSettings.get_bool(UserSettings.BOT_PHASE_SHOP)
	_add_option_row(box, "SHOP", SHOP_NAMES, 1 if shop else 0, _on_shop_toggled)
	_update_caption(shop)

	var divider: ColorRect = ColorRect.new()
	divider.color = UiStyle.LINE
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	box.add_child(divider)
	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	_bot_start_button = Button.new()
	_bot_start_button.text = "START MATCH"
	_bot_start_button.custom_minimum_size = Vector2(0.0, 52.0)
	_bot_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiStyle.style_button(_bot_start_button, true, 20)
	_bot_start_button.pressed.connect(_on_bot_start_pressed)
	actions.add_child(_bot_start_button)
	var back: Button = Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(130.0, 52.0)
	UiStyle.style_button(back, false, 18)
	back.pressed.connect(_close_bot_panel)
	actions.add_child(back)


func _build_footer() -> void:
	var footer: HBoxContainer = HBoxContainer.new()
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_left = 96.0
	footer.offset_right = -40.0
	footer.offset_top = -46.0
	footer.offset_bottom = -18.0
	footer.add_theme_constant_override("separation", 10)
	add_child(footer)
	var version: Label = Label.new()
	UiStyle.style_label(version, UiStyle.FONT_UI, 14, UiStyle.TEXT_MUTED)
	version.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	footer.add_child(version)
	var filler: Control = Control.new()
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(filler)
	_steam_dot = ColorRect.new()
	_steam_dot.custom_minimum_size = Vector2(9.0, 9.0)
	_steam_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(_steam_dot)
	_steam_label = Label.new()
	UiStyle.style_label(_steam_label, UiStyle.FONT_BOLD, 14, UiStyle.TEXT_DIM)
	footer.add_child(_steam_label)


# --- Behaviour ---------------------------------------------------------------------------

func _play_intro() -> void:
	_logo.get_parent().modulate.a = 0.0
	var holder: Control = _logo.get_parent() as Control
	holder.pivot_offset = Vector2(0.0, 56.0)
	holder.scale = Vector2(1.25, 1.25)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(holder, "modulate:a", 1.0, 0.35).set_delay(0.1)
	tween.tween_property(holder, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.1)
	for index in range(_buttons.size()):
		var button: Button = _buttons[index]
		button.modulate.a = 0.0
		var delay: float = 0.35 + index * 0.06
		tween.tween_property(button, "modulate:a", 1.0, 0.25).set_delay(delay)
	for index in range(_backdrop.heroes.size()):
		var hero: MenuHero = _backdrop.heroes[index]
		var target_y: float = hero.position.y
		hero.position.y -= 520.0
		tween.tween_property(hero, "position:y", target_y, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.45 + index * 0.18)
		tween.tween_callback(_on_hero_landed.bind(hero)).set_delay(0.95 + index * 0.18)
	if not _buttons.is_empty():
		_preferred_button().grab_focus.call_deferred()


## The mode the player picked last time gets focus, so "Enter" repeats the usual choice.
func _preferred_button() -> Button:
	var index: int = clampi(UserSettings.get_int(UserSettings.MENU_LAST_CHOICE), 0, _buttons.size() - 1)
	var button: Button = _buttons[index]
	return _buttons[0] if button.disabled else button


func _remember_choice(index: int) -> void:
	UserSettings.set_value(UserSettings.MENU_LAST_CHOICE, index)


func _on_hero_landed(hero: MenuHero) -> void:
	hero.land()
	GameJuice.spawn_burst(&"land", Vector2(hero.global_position.x, _backdrop.ground_y()), Vector2.UP, Color.WHITE, 1.6)
	AudioDirector.play(&"land_heavy" if randf() > 0.5 else &"land", -4.0)


func _refresh_steam(_message: String) -> void:
	var enabled: bool = SteamService.steam_enabled
	_online_button.disabled = not enabled
	# A disabled entry is skipped by pad and keyboard navigation instead of swallowing a press.
	_online_button.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	_online_button.tooltip_text = "" if enabled else "Steam offline"
	_steam_dot.color = UiStyle.SUCCESS if enabled else UiStyle.TEXT_MUTED
	_steam_label.text = ("STEAM ONLINE  ·  %s" % SteamService.steam_name.to_upper()) if enabled else "STEAM OFFLINE"


func _open_bot_panel() -> void:
	_kill_bot_panel_tween()
	_bot_panel.visible = true
	_bot_panel.modulate.a = 0.0
	_bot_panel.position.x = BOT_PANEL_X - 30.0
	AudioDirector.play(&"ui_open")
	_bot_panel_tween = create_tween().set_parallel(true)
	_bot_panel_tween.tween_property(_bot_panel, "modulate:a", 1.0, 0.18)
	_bot_panel_tween.tween_property(_bot_panel, "position:x", BOT_PANEL_X, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_bot_start_button.grab_focus()


func _close_bot_panel() -> void:
	if not _bot_panel.visible:
		return
	_kill_bot_panel_tween()
	AudioDirector.play(&"ui_close")
	_bot_panel_tween = create_tween()
	_bot_panel_tween.tween_property(_bot_panel, "modulate:a", 0.0, 0.12)
	_bot_panel_tween.tween_callback(_bot_panel.hide)
	_buttons[0].grab_focus()


## Opening right after closing must not let the old fade-out hide the panel again.
func _kill_bot_panel_tween() -> void:
	if _bot_panel_tween != null and _bot_panel_tween.is_valid():
		_bot_panel_tween.kill()


func _on_difficulty_toggled(pressed: bool, index: int) -> void:
	if not pressed:
		return
	_selected_difficulty = index


func _on_bot_start_pressed() -> void:
	if _busy:
		return
	_busy = true
	_remember_choice(0)
	AudioDirector.play(&"ui_confirm")
	bot_requested.emit(_selected_difficulty)


func _on_sandbox_pressed() -> void:
	if _busy:
		return
	_busy = true
	_remember_choice(2)
	AudioDirector.play(&"ui_confirm")
	sandbox_requested.emit()


func _on_online_pressed() -> void:
	if _busy:
		return
	_busy = true
	_remember_choice(1)
	AudioDirector.play(&"ui_confirm")
	online_requested.emit()


func _on_exit_pressed() -> void:
	if _busy:
		return
	_busy = true
	exit_requested.emit()


func _on_dossier_pressed() -> void:
	_close_bot_panel()
	AudioDirector.play(&"ui_open")
	_menu_root.hide()
	# Loaded when opened: the title screen does not wait for it to compile.
	_dossier = (load(DOSSIER_SCRIPT_PATH) as GDScript).new() as Control
	_dossier.z_index = 3
	add_child(_dossier)
	_dossier.connect(&"back_pressed", _on_dossier_back)


func _on_dossier_back() -> void:
	_dossier.queue_free()
	_dossier = null
	_backdrop.heroes[0].set_pattern(Career.pattern())
	AudioDirector.play(&"ui_back")
	_menu_root.show()
	_dossier_button.grab_focus()


func _on_settings_pressed() -> void:
	_close_bot_panel()
	AudioDirector.play(&"ui_open")
	_menu_root.hide()
	_settings_instance = Main.get_scene(Main.SETTINGS_MENU_SCENE_PATH).instantiate() as Control
	if _settings_instance == null:
		_menu_root.show()
		return
	_settings_instance.z_index = 3
	add_child(_settings_instance)
	_settings_instance.connect(&"back_pressed", _on_settings_back)


func _on_settings_back() -> void:
	if _settings_instance != null and is_instance_valid(_settings_instance):
		_settings_instance.queue_free()
		_settings_instance = null
	AudioDirector.play(&"ui_back")
	_menu_root.show()
	_settings_button.grab_focus()
