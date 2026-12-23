extends SceneTree

## Scenario-driven test harness. Instantiates res://scenes/app/main.tscn inside a SubViewport, then plays a
## timed script of actions (mouse moves, input actions, direct calls into game code) and screenshots.
##
## Usage (see tools/testing/README.md; run_capture.sh / run_headless.sh wrap this):
##   godot --path <project copy> --audio-driver Dummy --fixed-fps 60 -s <this file> -- scenario=<name> out=<dir>
## Headless runs skip screenshots and are used for error checks (regress.sh greps the output).
## Environment knobs: BF_FULLHD / BF_SMALL (viewport size), BF_ONSCREEN (park the 1px window at the screen
## corner instead of off-screen; off-screen windows get throttled), BF_OPAQUE, BF_WORLD (verdant|mars),
## BF_STRESS_SECONDS, BF_UNCAPPED, BF_NOHITCH, BF_SIZE (e.g. 1280x800).
## Each scenario is a case in _build_script(); _at(time_seconds, kind, arg) queues an action.

var _scenario: String = "menu"
var _out_dir: String = ""
var _frame: int = 0
var _time: float = 0.0
var _main: Node = null
var _shots: Array = []
var _actions: Array = []
var _done: bool = false
var _viewport: SubViewport = null
var _flags: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	Engine.set_meta(&"prof", {})
	for arg in OS.get_cmdline_user_args():
		var parts: PackedStringArray = arg.split("=", true, 1)
		if parts.size() == 2:
			if parts[0] == "scenario":
				_scenario = parts[1]
			elif parts[0] == "out":
				_out_dir = parts[1]
			elif parts[0] == "flags":
				_flags = parts[1].split(",")
			elif parts[0] == "seed":
				seed(int(parts[1]))
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_hide_os_window()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1920, 1080) if OS.has_environment("BF_FULLHD") else (Vector2i(640, 360) if OS.has_environment("BF_SMALL") else Vector2i(1280, 720))
	if OS.has_environment("BF_SMALL"):
		_viewport.size_2d_override = Vector2i(1280, 720)
		_viewport.size_2d_override_stretch = true
	if OS.has_environment("BF_FULLHD"):
		_viewport.size_2d_override = Vector2i(1280, 720)
		_viewport.size_2d_override_stretch = true
	# BF_SIZE=1280x800 renders the logical size the game gets on other aspect ratios (16:10 with the
	# "expand" stretch aspect, e.g. Steam Deck).
	if OS.has_environment("BF_SIZE"):
		var parts: PackedStringArray = OS.get_environment("BF_SIZE").split("x")
		_viewport.size = Vector2i(int(parts[0]), int(parts[1]))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.handle_input_locally = true
	root.add_child(_viewport)
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)
	var main_scene: PackedScene = load("res://scenes/app/main.tscn")
	_main = main_scene.instantiate()
	_main.name = "Main"
	_viewport.add_child(_main)
	_build_script()
	_actions.sort_custom(func(a, b): return a["t"] < b["t"])


func _hide_os_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	if not OS.has_environment("BF_OPAQUE"):
		root.transparent_bg = true
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true)
	if OS.has_environment("BF_BIGWIN"):
		DisplayServer.window_set_size(Vector2i(1280, 720))
	else:
		DisplayServer.window_set_min_size(Vector2i(1, 1))
		DisplayServer.window_set_size(Vector2i(1, 1))
	if OS.has_environment("BF_ONSCREEN"):
		var screen: int = DisplayServer.get_primary_screen()
		DisplayServer.window_set_position(DisplayServer.screen_get_position(screen) + DisplayServer.screen_get_size(screen) - Vector2i(1, 1))
	else:
		DisplayServer.window_set_position(Vector2i(-32000, -32000))


func _build_script() -> void:
	match _scenario:
		"menu":
			_at(0.2, "mouse", Vector2(900, 300))
			_at(0.4, "shot", "menu_0")
			_at(1.8, "shot", "menu_1")
			_at(2.0, "call", func(): _main.get_node("SceneRoot").get_child(0)._open_bot_panel())
			_at(2.5, "shot", "menu_bot")
			_at(2.6, "call", func(): _main.get_node("SceneRoot").get_child(0)._close_bot_panel())
			_at(2.8, "call", func(): _main.get_node("SceneRoot").get_child(0)._on_settings_pressed())
			_at(3.4, "shot", "menu_settings")
			_at(3.6, "quit")
		"dossier":
			# The dossier with an empty career, then with a full one, then a results screen that ranks up.
			_at(0.6, "call", func():
				_career_fill(false)
				_main.get_node("SceneRoot").get_child(0)._on_dossier_pressed())
			_at(1.2, "shot", "dossier_empty")
			_at(1.3, "call", func(): _main.get_node("SceneRoot").get_child(0)._on_dossier_back())
			_at(1.5, "call", func():
				_career_fill(true)
				_main.get_node("SceneRoot").get_child(0)._on_dossier_pressed())
			_at(2.1, "shot", "dossier_full")
			_at(2.2, "call", func(): _main._on_bot_requested(1))
			_at(6.5, "call", func():
				var game = _stress_game()
				game._career.round_ended(true, {"tags": [&"ricochet"]}, 1.0, false)
				game._career.round_ended(false, {"note": &"ricochet"}, 0.0, false))
			_at(8.0, "shot", "dossier_toasts")
			_at(8.1, "call", func():
				var game = _stress_game()
				game._offline_score[1] = 5
				game._offline_match_over = true
				game._report_match_result(1)
				game.match_finished.emit(1))
			_at(12.8, "shot", "dossier_results")
			_at(12.9, "quit")
		"career_flow":
			# A whole first-to-5 bot duel (a Hard bot plays P1 against an Easy one) counted for the career, then the
			# file read back, then a damaged file. Prints CAREER PASS/FAIL lines.
			_at(0.3, "call", func():
				_career_fill(false)
				root.get_node("UserSettings").set_value(&"gameplay_bot_difficulty", 0)
				_main._on_bot_requested(0))
			_at(1.0, "call", func(): _stress_game().get_player_by_slot(1).configure_ai_control(1, 2))
			for i in range(100):
				_at(4.0 + i * 3.0, "call", func(): _career_flow_tick())
			_at(305.0, "call", func(): print("CAREER FAIL match never ended"))
			_at(305.1, "quit")
		"menu_worlds":
			# The title screen in every world, then the sandbox pause menu with its world tiles.
			_at(0.2, "mouse", Vector2(900, 300))
			for i in range(4):
				_at(1.4 + i * 0.8, "call", func():
					var plates: Array = ["mars", "tidewater", "rimefall", "verdant"]
					_main.get_node("SceneRoot").get_child(0)._backdrop.show_world(StringName(plates[i])))
				_at(2.1 + i * 0.8, "shot", "menu_world_%d" % i)
			_at(4.6, "call", func(): _main._on_sandbox_requested())
			_at(6.2, "action", "pause")
			_at(6.8, "shot", "menu_world_pause")
			_at(6.9, "quit")
		"sandbox":
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(820, 400))
			_at(1.2, "shot", "sandbox_0")
			_at(1.3, "press", "p1_move_right")
			_at(1.9, "shot", "sandbox_run")
			_at(2.0, "release", "p1_move_right")
			_at(2.05, "press", "p1_jump")
			_at(2.25, "shot", "sandbox_jump")
			_at(2.3, "release", "p1_jump")
			_at(2.8, "press", "p1_shoot")
			_at(2.82, "shot", "sandbox_shoot0")
			_at(2.86, "shot", "sandbox_shoot1")
			_at(2.9, "release", "p1_shoot")
			_at(2.95, "shot", "sandbox_shoot2")
			_at(3.1, "shot", "sandbox_shoot3")
			_at(3.4, "press", "p1_block")
			_at(3.45, "shot", "sandbox_block")
			_at(3.5, "release", "p1_block")
			_at(3.6, "action", "pause")
			_at(3.9, "shot", "sandbox_pause")
			_at(4.0, "quit")
		"bot":
			_at(0.3, "call", func(): root.get_node("NetworkSession").start_bot_duel(); _main.start_game())
			_at(0.5, "mouse", Vector2(900, 380))
			for i in range(12):
				_at(1.0 + i * 1.0, "shot", "bot_%02d" % i)
			_at(1.0, "call", func(): _log_state())
			for i in range(90):
				_at(1.0 + i * 0.5, "call", func(): _log_state())
			_at(46.2, "quit")
		"online_pages":
			_at(0.3, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(1.5, "shot", "inter_status")
			_at(1.6, "call", func(): _main.get_node("SceneRoot").get_child(-1)._set_page(-1))
			_at(2.4, "shot", "inter_loadout")
			_at(2.5, "call", func(): _main.get_node("SceneRoot").get_child(-1)._set_page(1))
			_at(3.3, "shot", "inter_research")
			_at(3.4, "quit")
		"ui_quests":
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "shot", "hint_sandbox")
			_at(2.2, "call", func():
				var tracker = get_first_node_in_group(&"game_world").find_child("@Control*", true, false)
				for n in get_first_node_in_group(&"game_world").get_node("HUD").find_children("*", "", true, false):
					if n.get_script() != null and n.get_script().get_global_name() == "HudQuestTracker":
						_tracker = n
				_tracker.visible = true
				var qm = root.get_node("ResearchQuestManager")
				qm._assignments_by_slot[1] = [
					{"id": "jump_5", "title": "Jump 5 times", "tier": "easy", "event": "jump", "target": 5.0, "reward": 1, "progress": 2.0, "completed": false, "failed": false},
					{"id": "hit_4", "title": "Hit the opponent 4 times", "tier": "medium", "event": "hits", "target": 4.0, "reward": 2, "progress": 3.0, "completed": false, "failed": false},
					{"id": "no_hit", "title": "Win the set without being hit", "tier": "hard", "event": "no_hit", "target": 1.0, "reward": 4, "progress": 0.0, "completed": false, "failed": false},
				]
				qm.quests_changed.emit())
			_at(2.8, "shot", "quests_a")
			_at(3.0, "call", func():
				var qm = root.get_node("ResearchQuestManager")
				qm._assignments_by_slot[1][0]["progress"] = 3.0
				qm._assignments_by_slot[1][1]["progress"] = 4.0
				qm._assignments_by_slot[1][1]["completed"] = true
				qm.quests_changed.emit())
			_at(3.15, "shot", "quests_b")
			_at(3.6, "shot", "quests_c")
			_at(3.7, "call", func(): get_first_node_in_group(&"hud_toasts").push("PERFECT ROUND", "Won without taking a single hit", Color(1.0, 0.84, 0.5), &"reward"))
			_at(4.3, "shot", "quests_d")
			_at(4.4, "quit")
		"look":
			_at(0.3, "call", func(): root.get_node("NetworkSession").start_bot_duel(); _main.start_game())
			_at(0.6, "call", func(): get_first_node_in_group(&"game_world").get_player_by_slot(1).configure_ai_control(1, 1))
			_at(6.0, "shot", "look_a")
			_at(9.0, "shot", "look_b")
			_at(9.1, "quit")
		"jump_look":
			# One jump up close, frame by frame: the push-off, an air jump and the landing.
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(4.00, "call", func():
				var p = get_first_node_in_group(&"game_world").get_player_by_slot(1)
				_freeze_camera_keep_players(p.global_position + Vector2(20, -60), 2.6)
				Input.action_press(p.jump_action))
			for i in range(5):
				_at(4.04 + i * 0.05, "shot", "jump_%02d" % i)
			_at(4.30, "call", func():
				var p = get_first_node_in_group(&"game_world").get_player_by_slot(1)
				Input.action_release(p.jump_action)
				p._play_air_jump_feedback())
			for i in range(4):
				_at(4.33 + i * 0.05, "shot", "jump_%02d" % (5 + i))
			for i in range(9):
				_at(4.55 + i * 0.06, "shot", "jump_%02d" % (9 + i))
			_at(5.5, "call", func():
				var p = get_first_node_in_group(&"game_world").get_player_by_slot(1)
				p.play_dash_shockwave_feedback(p.global_position + Vector2(0.0, p.hover_dist - 2.0), 1.0))
			for i in range(3):
				_at(5.54 + i * 0.07, "shot", "wave_%02d" % i)
			_at(5.8, "quit")
		"banner_look":
			# The announcer's letters: the first round's intro and countdown, then a point won, frame by frame.
			_at(0.3, "call", func(): root.get_node("NetworkSession").start_bot_duel(); _main.start_game())
			_at(0.6, "call", func():
				var banner = get_nodes_in_group(&"round_banner")[0]
				banner.play_intro(1, 2.6, "FIRST TO 5"))
			for i in range(14):
				_at(0.65 + i * 0.05 if i < 8 else 1.9 + (i - 8) * 0.35, "shot", "intro_%02d" % i)
			_at(4.4, "call", func():
				get_first_node_in_group(&"game_world").point_awarded.emit(1))
			for i in range(5):
				_at([4.5, 4.6, 4.9, 6.15, 6.25][i], "shot", "point_%02d" % i)
			_at(6.5, "quit")
		"victory":
			_at(0.3, "call", func(): root.get_node("NetworkSession").start_bot_duel(); _main.start_game())
			_at(3.5, "call", func():
				var g = get_first_node_in_group(&"game_world")
				g._offline_score[1] = 5
				g._offline_score[2] = 3
				g.point_awarded.emit(1)
				g._offline_match_over = true
				g.match_finished.emit(1))
			_at(4.0, "shot", "victory_banner")
			_at(6.2, "shot", "victory_a")
			_at(6.3, "call", func(): _log_focus("victory"))
			_at(7.5, "shot", "victory_b")
			_at(7.6, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu").pause_game())
			_at(8.2, "shot", "pause_restart")
			_at(8.3, "quit")
		"gamepad":
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func():
				for axis_value in [[2, 0.9], [3, -0.35]]:
					var m: InputEventJoypadMotion = InputEventJoypadMotion.new()
					m.device = 0
					m.axis = axis_value[0]
					m.axis_value = axis_value[1]
					Input.parse_input_event(m))
			_at(2.6, "call", func():
				var p1 = get_first_node_in_group(&"game_world").get_player_by_slot(1)
				print("PAD using=", root.get_node("InputDevice").using_gamepad, " aimdir=", root.get_node("InputDevice").aim_direction, " aim=", p1.get_aim_world_position() - p1.global_position, " ammo=", p1.get_gun().get_current_ammo()))
			_at(2.7, "call", func():
				var t: InputEventJoypadMotion = InputEventJoypadMotion.new()
				t.device = 0
				t.axis = 5
				t.axis_value = 1.0
				Input.parse_input_event(t))
			_at(3.0, "call", func():
				var p1 = get_first_node_in_group(&"game_world").get_player_by_slot(1)
				print("PAD after trigger ammo=", p1.get_gun().get_current_ammo()))
			_at(3.1, "call", func():
				var r: InputEventJoypadButton = InputEventJoypadButton.new()
				r.device = 0
				r.button_index = 2
				r.pressed = true
				Input.parse_input_event(r))
			_at(3.3, "call", func():
				var p1 = get_first_node_in_group(&"game_world").get_player_by_slot(1)
				print("PAD after X reloading=", p1.get_gun().is_reloading()))
			_at(3.4, "call", func():
				var mm: InputEventMouseMotion = InputEventMouseMotion.new()
				mm.relative = Vector2(20, 5)
				mm.position = Vector2(500, 300)
				Input.parse_input_event(mm))
			_at(3.6, "call", func(): print("PAD after mouse using=", root.get_node("InputDevice").using_gamepad))
			_at(3.7, "quit")
		"controls_tab":
			_at(1.5, "call", func(): _main.get_node("SceneRoot").get_child(0)._on_settings_pressed())
			_at(2.0, "call", func():
				var sm = _main.get_node("SceneRoot").get_child(0).find_children("*", "TabContainer", true, false)
				if sm.size() > 0:
					sm[0].current_tab = 3)
			_at(2.6, "shot", "controls_tab")
			for tab in [1, 2]:
				_at(2.7 + tab * 0.4, "call", func():
					var tabs = _main.get_node("SceneRoot").get_child(0).find_children("*", "TabContainer", true, false)
					if tabs.size() > 0:
						tabs[0].current_tab = tab)
				_at(2.9 + tab * 0.4, "shot", "settings_tab_%d" % tab)
			_at(3.8, "quit")
		"rebind":
			# Every chip is a live view of the InputMap, so the whole feature is checked by reading
			# InputMap + InputDevice back, not by looking at the screenshot.
			_at(1.5, "call", func(): _main.get_node("SceneRoot").get_child(0)._on_settings_pressed())
			_at(2.0, "call", func():
				var menu = _main.get_node("SceneRoot").get_child(0)
				menu._settings_instance._tabs.current_tab = 3)
			_at(2.4, "call", func(): _print_bindings("default"))
			_at(2.6, "shot", "rebind_default")
			# Rebind Dash (keyboard) to V.
			_at(2.8, "call", func():
				var menu = _main.get_node("SceneRoot").get_child(0)._settings_instance
				menu._on_chip_pressed(&"p1_dash", &"keyboard"))
			_at(2.9, "call", func():
				var menu = _main.get_node("SceneRoot").get_child(0)._settings_instance
				_print_chip(menu, &"p1_dash", &"keyboard"))
			_at(3.1, "raw_key", KEY_V)
			_at(3.4, "call", func():
				_print_bindings("after V")
				_check("dash rebound to V", _input_device().prompt(&"p1_dash") == "V", _input_device().prompt(&"p1_dash"))
				_check("dash map is V", _input_map_has(&"p1_dash", _input_device().KEYBOARD, "V"), _input_device().describe_event(_input_device().binding_for(&"p1_dash", _input_device().KEYBOARD)))
				_check("pad dash untouched", _input_device().prompt_for(&"p1_dash", _input_device().GAMEPAD) == "B", _input_device().prompt_for(&"p1_dash", _input_device().GAMEPAD))
				_check("marked modified", _input_device().is_modified(&"p1_dash"), "modified=%s" % _input_device().is_modified(&"p1_dash"))
				_check("other actions kept", _input_device().prompt(&"p1_jump") == "SPACE" or _input_device().using_gamepad, _input_device().prompt(&"p1_jump")))
			_at(3.6, "shot", "rebind_dash_v")
			# A key that another action already owns must be flagged, not silently accepted.
			_at(3.8, "call", func():
				var menu = _main.get_node("SceneRoot").get_child(0)._settings_instance
				menu._on_chip_pressed(&"p1_reload", &"keyboard"))
			_at(3.9, "raw_key", KEY_V)
			_at(4.1, "call", func():
				var shared: bool = _input_device().conflicts_with(&"p1_reload", _input_device().binding_for(&"p1_reload", _input_device().KEYBOARD))
				_check("duplicate flagged", shared, "conflicts=%s" % shared))
			# ESC must cancel a capture instead of taking the binding.
			_at(4.3, "call", func():
				var menu = _main.get_node("SceneRoot").get_child(0)._settings_instance
				menu._on_chip_pressed(&"p1_reload", &"keyboard"))
			_at(4.4, "raw_key", KEY_ESCAPE)
			_at(4.6, "call", func():
				_check("esc cancels capture", _input_device().prompt(&"p1_reload") == "V", _input_device().prompt(&"p1_reload")))
			# UNDO puts the row back.
			_at(4.8, "call", func():
				var menu = _main.get_node("SceneRoot").get_child(0)._settings_instance
				for button in menu._row_reset:
					if button.visible:
						button.pressed.emit()
						break)
			_at(5.0, "call", func():
				_check("undo restores row", _input_device().prompt(&"p1_reload") == "R" and not _input_device().is_modified(&"p1_reload"), _input_device().prompt(&"p1_reload")))
			# RESET DEFAULTS clears every override and the InputMap.
			_at(5.2, "call", func():
				var menu = _main.get_node("SceneRoot").get_child(0)._settings_instance
				menu._on_reset_pressed())
			_at(5.5, "call", func():
				_print_bindings("after reset")
				_check("reset restores dash", _input_device().prompt(&"p1_dash") == "SHIFT", _input_device().prompt(&"p1_dash"))
				_check("reset clears overrides", _user_settings().get_value(_user_settings().INPUT_BINDINGS).is_empty(), str(_user_settings().get_value(_user_settings().INPUT_BINDINGS))))
			_at(5.7, "shot", "rebind_reset")
			_at(5.9, "quit")
		"settings_reset":
			_at(1.5, "call", func(): _main.get_node("SceneRoot").get_child(0)._on_settings_pressed())
			_at(2.0, "call", func():
				var settings = _main.get_node("SceneRoot").get_child(0)._settings_instance
				settings._tabs.current_tab = 3
				settings._on_reset_pressed())
			_at(2.4, "call", func():
				var tabs: TabContainer = _main.get_node("SceneRoot").get_child(0)._settings_instance._tabs
				var titles: PackedStringArray = PackedStringArray()
				for i in range(tabs.get_tab_count()):
					titles.append(tabs.get_tab_title(i))
				print("TABS ", ",".join(titles), " current=", tabs.current_tab))
			_at(2.6, "shot", "settings_after_reset")
			_at(2.7, "quit")
		"pad_nav":
			# Menus driven only by ui_* actions (d-pad / stick + A / B): prints the focused control after each step.
			var steps: Array = [
				"ui_down", "ui_down", "ui_up", "ui_up", "ui_accept",
				"ui_up", "ui_up", "ui_right", "ui_up", "ui_down", "ui_down", "ui_down", "ui_cancel",
				"ui_down", "ui_down", "ui_down", "ui_accept", "ui_up", "ui_up", "ui_up", "ui_up", "ui_right",
				"ui_up", "ui_up", "ui_up", "ui_up", "ui_up", "ui_right", "ui_down", "ui_cancel",
			]
			_at(1.2, "call", func(): _log_focus("start"))
			for i in range(steps.size()):
				var step: String = steps[i]
				_at(1.4 + i * 0.35, "action", step)
				_at(1.55 + i * 0.35, "call", func(): _log_focus(step))
				_at(1.6 + i * 0.35, "shot", "pad_%02d" % i)
			_at(1.6 + steps.size() * 0.35, "shot", "pad_nav_end")
			_at(1.8 + steps.size() * 0.35, "quit")
		"pad_nav_game":
			# Pause menu and the sandbox loadout driven only by ui_* actions.
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.8, "call", func(): root.get_node("InputDevice")._set_gamepad(true))
			_at(2.0, "action", "pause")
			var game_steps: Array = [
				"ui_down", "ui_down", "ui_accept", "ui_down", "ui_right", "ui_right", "ui_down", "ui_accept",
				"ui_left", "ui_up", "ui_up", "ui_up", "ui_cancel", "ui_down", "ui_down", "ui_right", "ui_cancel",
			]
			_at(2.4, "call", func(): _log_focus("paused"))
			for i in range(game_steps.size()):
				var game_step: String = game_steps[i]
				_at(2.6 + i * 0.35, "action", game_step)
				_at(2.75 + i * 0.35, "call", func(): _log_focus(game_step))
				_at(2.8 + i * 0.35, "shot", "padg_%02d" % i)
			_at(3.0 + game_steps.size() * 0.35, "quit")
		"pad_nav_inter":
			# Between sets as a pad user: LB / RB switch pages, the d-pad moves inside each page, B goes back.
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				_main._on_bot_requested(1))
			_at(2.0, "call", func():
				root.get_node("InputDevice")._set_gamepad(true)
				root.get_node("OnlineMatch").coin_balances[1] = 40
				root.get_node("OnlineMatch").match_points[1] = 1
				_main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			var inter_steps: Array = [
				"start", "LB", "ui_down", "ui_right", "RB", "RB", "ui_down", "ui_right", "ui_up", "ui_cancel",
				"ui_down", "LB", "ui_up", "ui_cancel",
			]
			for i in range(inter_steps.size()):
				var inter_step: String = inter_steps[i]
				_at(4.0 + i * 0.4, "call", func():
					if inter_step == "LB" or inter_step == "RB":
						_push_pad_button(JOY_BUTTON_LEFT_SHOULDER if inter_step == "LB" else JOY_BUTTON_RIGHT_SHOULDER)
					elif inter_step != "start":
						_push_action(inter_step))
				_at(4.2 + i * 0.4, "call", func():
					var menu = _main.get_node("SceneRoot").get_child(-1)
					_log_focus("%s p%d" % [inter_step, menu._page_index if "_page_index" in menu else 99]))
				_at(4.25 + i * 0.4, "shot", "padi_%02d" % i)
			_at(4.5 + inter_steps.size() * 0.4, "quit")
		"botshop":
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				root.get_node("OnlineMatch").phase_changed.connect(func(ph): print("PHASE t=%.1f %s sets=%s kills=%s coins=%s" % [_time, ph, root.get_node("OnlineMatch").match_points, root.get_node("OnlineMatch").set_kills, root.get_node("OnlineMatch").coin_balances]))
				_main._on_bot_requested(1))
			for i in range(60):
				_at(2.0 + i * 3.0, "call", func(): _botshop_tick())
			_at(182.0, "quit")
		"shoptour":
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				_main._on_bot_requested(1))
			_at(1.0, "call", func(): get_first_node_in_group(&"game_world").get_player_by_slot(1).configure_ai_control(1, 2))
			_at(2.4, "shot", "tour_set_intro")
			_at(8.0, "shot", "tour_fight")
			for i in range(60):
				_at(10.0 + i * 1.5, "call", func(): _tour_tick())
			_at(100.0, "quit")
		"locker_esc":
			_at(0.5, "call", func(): _main._show_locker_room())
			_at(1.5, "call", func(): print("SCENE before=", _main.get_node("SceneRoot").get_child(-1).name))
			_at(1.6, "call", func(): _push_action("ui_cancel"))
			_at(1.8, "call", func(): print("SCENE after1=", _main.get_node("SceneRoot").get_child(-1).name))
			_at(1.9, "call", func(): _push_action("ui_cancel"))
			_at(3.0, "call", func(): print("SCENE after2=", _main.get_node("SceneRoot").get_child(-1).name, " mouse=", Input.mouse_mode))
			_at(3.1, "quit")
		"stress":
			var total: float = float(OS.get_environment("BF_STRESS_SECONDS")) if OS.has_environment("BF_STRESS_SECONDS") else 240.0
			_at(0.3, "call", func(): _stress_start())
			var t: float = 2.0
			while t < total:
				_at(t, "call", func(): _stress_tick())
				t += 1.0
			_at(3.0, "call", func():
				if OS.has_environment("BF_UNCAPPED"):
					DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
					Engine.max_fps = 0
				_stress_recording = true)
			_at(total - 0.05, "call", func(): _stress_recording = false; _stress_frame_report())
			_at(total, "call", func():
				print("STRESS done rounds=%d shots=%d loadouts=%d" % [_stress_rounds, _stress_shots, _stress_loadouts])
				for line in _stress_deaths:
					print("  DEATH ", line))
			_at(total + 0.1, "quit")
		"stress_sandbox":
			var total2: float = float(OS.get_environment("BF_STRESS_SECONDS")) if OS.has_environment("BF_STRESS_SECONDS") else 180.0
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant"))
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "call", func(): _stress_hook())
			_at(1.5, "press", "p1_shoot")
			var t2: float = 1.6
			while t2 < total2:
				_at(t2, "call", func(): _stress_sandbox_tick())
				t2 += 0.1
			_at(3.0, "call", func():
				if OS.has_environment("BF_UNCAPPED"):
					DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
					Engine.max_fps = 0
				_stress_recording = true)
			_at(total2 - 0.05, "call", func(): _stress_recording = false; _stress_frame_report())
			_at(total2, "call", func(): print("STRESS done loadouts=%d maxproj=%d stats=%s" % [_stress_loadouts, _stress_shots, _stress_game().get_match_stats(1)]))
			_at(total2 + 0.1, "quit")
		"mars_storm":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "mars"))
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "mouse", Vector2(900, 330))
			_at(1.8, "shot", "calm")
			_at(2.0, "call", func(): _weather().skip_to_storm(false, 1.0, true))
			_at(3.0, "shot", "buildup_early")
			_at(6.2, "shot", "buildup_late")
			# Exposed on the left mesa top, idle: how far does the storm shove the player?
			_at(8.5, "call", func(): _place_p1(Vector2(150, 380)))
			_at(9.0, "call", func(): _probe_mark("idle_exposed"))
			_at(10.0, "call", func(): _probe_report("idle_exposed"))
			_at(10.05, "shot", "storm_mesa")
			# Running against and with the wind on the mesa top.
			_at(10.1, "call", func(): _place_p1(Vector2(230, 380)); Input.action_press("p1_move_left"))
			_at(10.35, "call", func(): _probe_mark("run_against"))
			_at(10.65, "call", func(): _probe_report("run_against"); Input.action_release("p1_move_left"))
			_at(10.7, "call", func(): _place_p1(Vector2(-40, 380)); Input.action_press("p1_move_right"))
			_at(10.95, "call", func(): _probe_mark("run_with"))
			_at(11.25, "call", func(): _probe_report("run_with"); Input.action_release("p1_move_right"))
			# Airborne drift: a jump from the mesa top without input.
			_at(11.3, "call", func(): _place_p1(Vector2(120, 380)))
			_at(11.5, "press", "p1_jump")
			_at(11.52, "call", func(): _probe_mark("jump_idle"))
			_at(11.9, "release", "p1_jump")
			_at(12.2, "call", func(): _probe_report("jump_idle"))
			# Sheltered in the crater behind the left slope / behind the spire.
			_at(12.3, "call", func(): _place_p1(Vector2(905, 640)))
			_at(12.8, "call", func(): _probe_mark("idle_crater"))
			_at(13.8, "call", func(): _probe_report("idle_crater"))
			_at(13.85, "shot", "storm_crater")
			_at(13.9, "call", func(): _place_p1(Vector2(1200, 650)))
			_at(14.4, "call", func(): _probe_mark("idle_lee_spire"))
			_at(15.4, "call", func(): _probe_report("idle_lee_spire"))
			# Shots: aimed fire from the mesa, watch the drift.
			_at(15.5, "call", func(): _place_p1(Vector2(150, 380)))
			_at(15.8, "mouse", Vector2(1100, 300))
			_at(15.9, "press", "p1_shoot")
			_at(15.95, "release", "p1_shoot")
			_at(16.2, "shot", "storm_shot")
			_at(17.0, "call", func(): _weather().skip_to_storm(true, -1.0, false))
			_at(23.0, "call", func(): _place_p1(Vector2(1300, 650)))
			_at(23.5, "shot", "severe_1")
			_at(25.0, "call", func(): _place_p1(Vector2(640, 520)))
			_at(25.5, "shot", "severe_2")
			_at(25.6, "call", func(): print("SEVERE wind=%.0f vis=%.2f storm=%.2f" % [WorldConditions.wind.x, WorldConditions.visibility, WorldConditions.storm]))
			_at(26.0, "quit")
		"shelter_probe":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "mars"))
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func(): _weather().skip_to_storm(false, 1.0, false))
			_at(4.0, "call", func(): _place_p1(Vector2(950, 650)))
			_at(5.0, "call", func():
				var g = _stress_game()
				var p1 = g.get_player_by_slot(1)
				var space = p1.get_world_2d().direct_space_state
				print("P1 at ", p1.global_position, " wind ", WorldConditions.wind)
				for y in [0.0, -18.0]:
					var from: Vector2 = p1.global_position + Vector2(0, y)
					var q := PhysicsRayQueryParameters2D.create(from, from + Vector2(-170, 0), 1)
					q.exclude = [p1.get_rid()]
					print("  ray y=", from.y, " hit=", space.intersect_ray(q))
				print("  exposure fn=", WorldConditions.wind_exposure_at(space, p1.global_position, [p1.get_rid()])))
			_at(5.2, "quit")
		"dash_probe":
			# Dashing per mark on flat Verdant ground: burst distance, cooldown (dash spammed every 0.1 s, the
			# DASH start lines show when it actually fires), an air dash, Mk IV protection against a real round
			# (with a control shot outside the dash) and the Mk III shockwave against a parked dummy (with a
			# Mk II control). Shots only in render runs.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func():
				_dash_spot = _build_test_floor(Vector2(300.0, 100.0), 800.0)
				_freeze_camera_keep_players(Vector2(700.0, 120.0), 1.25)
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.set_controls_enabled(false)
				dummy.global_position = Vector2(_dash_spot.x + 1400.0, _dash_spot.y - 60.0)
				_set_dash_mark(1)
				_hooks.append(_watch_dashes))
			# Mk I: one dash from standstill (facing right), then spammed; cooldown 2.4 s.
			_at(2.0, "call", func(): _dash_reset_p1())
			_at(2.2, "call", func(): print("PROBE mk1 ratio_before=%.2f" % _p1().get_dash_cooldown_ratio()))
			for i in range(28):
				_at(2.2 + i * 0.1, "press", "p1_dash")
				_at(2.25 + i * 0.1, "release", "p1_dash")
			_at(2.3, "crop", ["dash_mid", Rect2(120, 200, 420, 180), 2.5])
			_at(2.36, "crop", ["dash_mid2", Rect2(120, 200, 420, 180), 2.5])
			_at(2.42, "crop", ["dash_end", Rect2(120, 200, 420, 180), 2.5])
			_at(2.9, "call", func(): print("PROBE mk1 t=2.9 ratio=%.2f x_after_glide=%.0f" % [_p1().get_dash_cooldown_ratio(), _p1().global_position.x - _dash_spot.x]); _dash_reset_p1())
			_at(2.95, "crop", ["dash_hud", Rect2(0, 630, 340, 90), 3.0])
			_at(2.15, "crop", ["dash_hud_ready", Rect2(0, 630, 340, 90), 3.0])
			_at(4.75, "crop", ["dash_hud_pop", Rect2(0, 630, 340, 90), 3.0])
			_at(4.45, "call", func(): _dash_reset_p1())
			# Mk II: cooldown 1.4 s.
			_at(5.2, "call", func(): _set_dash_mark(2); _dash_reset_p1())
			# The Mk I cooldown from the 4.6 s dash runs out at 7.0 s: spam from there.
			for i in range(19):
				_at(7.0 + i * 0.1, "press", "p1_dash")
				_at(7.05 + i * 0.1, "release", "p1_dash")
			_at(8.4, "call", func(): _dash_reset_p1())
			# Air dash: jump, then dash at the apex region; the burst should be flat.
			_at(9.6, "call", func(): _dash_reset_p1())
			_at(10.15, "press", "p1_jump")
			_at(10.4, "press", "p1_dash")
			_at(10.45, "release", "p1_dash")
			_at(10.5, "release", "p1_jump")
			_at(10.5, "crop", ["dash_air", Rect2(120, 120, 420, 260), 2.0])
			# Mk IV protection: a round fired into the dash flies through; the same round later hits.
			_at(11, "call", func(): _set_dash_mark(4); _dash_reset_p1(); _p1().health_component.health = 100)
			_at(12, "press", "p1_dash")
			_at(12.05, "release", "p1_dash")
			_at(12.02, "call", func(): _fire_at_p1(110.0))
			_at(12.06, "crop", ["dash_protected", Rect2(120, 200, 420, 180), 2.5])
			_at(12.5, "call", func(): print("PROBE protected hp=%d (100 = no damage) round_alive=%s" % [_p1().health_component.health, is_instance_valid(_probe_round) and _probe_round.is_inside_tree()]))
			_at(12.8, "call", func(): _dash_reset_p1(); _p1().health_component.health = 100)
			_at(13, "call", func(): _fire_at_p1(110.0))
			_at(13.4, "call", func(): print("PROBE control hp=%d (round fired while standing)" % _p1().health_component.health); _p1().health_component.health = 100)
			_at(13.5, "call", func():
				var hp_before: int = _p1().health_component.health
				var applied: int = _p1().apply_incoming_damage(25, 2, _p1().global_position)
				print("PROBE direct_damage_outside_dash applied=%d hp %d->%d" % [applied, hp_before, _p1().health_component.health])
				_p1().health_component.health = 100)
			# Mk III shockwave: dummy parked 130 px ahead on the same floor.
			_at(14.5, "call", func(): _set_dash_mark(3); _dash_reset_p1(); _park_dummy(130.0))
			_at(15, "press", "p1_dash")
			_at(15.05, "release", "p1_dash")
			_at(15.12, "crop", ["dash_shockwave", Rect2(120, 160, 520, 220), 2.0])
			_at(15.2, "crop", ["dash_shockwave2", Rect2(120, 160, 520, 220), 2.0])
			_at(15.6, "call", func(): _report_dummy("shockwave_mk3"))
			# Mk II control: same setup, no shockwave.
			_at(16.5, "call", func(): _set_dash_mark(2); _dash_reset_p1(); _park_dummy(130.0))
			_at(17, "press", "p1_dash")
			_at(17.05, "release", "p1_dash")
			_at(17.6, "call", func(): _report_dummy("no_shockwave_mk2"))
			# Wall: dash into the dummy without a shockwave stops at the body.
			_at(18, "call", func(): print("PROBE done dashes=%d" % _dash_count))
			_at(18.2, "quit")
		"dash_online":
			# The dash's online path without Steam (sends are no-ops): the sandbox is flipped into a hosted
			# set with P2 as the remote client, and the movement module gets the packets a peer would send.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func():
				_dash_spot = _build_test_floor(Vector2(300.0, 100.0), 800.0)
				var g = _stress_game()
				var session = root.get_node("NetworkSession")
				session.mode = &"host"
				session._match_active = true
				session.local_player_slot = 1
				root.get_node("OnlineMatch")._reset_current_set_stats()
				root.get_node("OnlineMatch").phase = &"playing_set"
				g.get_player_by_slot(2).configure_remote_control(2)
				root.get_node("ResearchManager")._remote_marks_by_player[2] = {"dashing": 4}
				g._game_sync.setup(g)
				_hooks.append(_watch_dashes)
				_dash_reset_p1()
				_park_dummy(200.0)
				g.get_player_by_slot(2).reset_network_state_to_current_transform())
			# Host gets the client's dash: protection window on the host's copy, cooldown for the HUD.
			_at(2.0, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				_movement_packet(&"dash", 2, {"slot": 2, "direction": -1.0, "protected": true, "shockwave": true})
				print("ONLINE host got dash: protected=%s cooldown_ratio=%.2f trail=%s" % [p2.is_dash_protected(), p2.get_dash_cooldown_ratio(), p2.is_dashing()])
				var combat = _stress_game()._game_sync.get_module(&"combat")
				combat.apply_hit(2, 1, 0, 25)
				print("ONLINE hit during client's protected dash: hp=%d (100 = dodged)" % p2.health_component.health))
			_at(2.6, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				_stress_game()._game_sync.get_module(&"combat").apply_hit(2, 1, 0, 25)
				print("ONLINE hit after the window: protected=%s hp=%d (75 = landed)" % [p2.is_dash_protected(), p2.health_component.health])
				p2.health_component.health = 100)
			# The client's shockwave goes off next to the host's player: the host throws its own player.
			_at(3.0, "call", func():
				var p1 = _p1()
				_dash_reset_p1()
				_movement_packet(&"dash_shockwave", 2, {"slot": 2, "origin": p1.global_position + Vector2(40.0, 0.0), "direction": -1.0})
				print("ONLINE client's shockwave threw host player: velocity=%s stunned=%s" % [p1.velocity.round(), p1._stun_timer > 0.0]))
			# A spoofed slot: the client claims to be slot 1; the host still applies it to slot 2.
			_at(3.6, "call", func():
				_dash_reset_p1()
				_movement_packet(&"dash", 2, {"slot": 1, "direction": 1.0, "protected": true, "shockwave": false})
				print("ONLINE spoofed dash: host player protected=%s (false = ignored)" % _p1().is_dash_protected()))
			# The host's own dash with a shockwave next to the remote player: only feedback on the host's copy.
			_at(4.0, "call", func():
				_set_dash_mark(3)
				_dash_reset_p1()
				_park_dummy(130.0)
				_stress_game().get_player_by_slot(2).reset_network_state_to_current_transform())
			_at(4.2, "press", "p1_dash")
			_at(4.25, "release", "p1_dash")
			_at(4.6, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				print("ONLINE host's shockwave on the client's copy: moved dx=%+.0f (0 = the client moves it)" % (p2.global_position.x - _dummy_start.x)))
			# Client side: the host's knockback packet throws the local player.
			_at(5.0, "call", func():
				root.get_node("NetworkSession").mode = &"client"
				_dash_reset_p1()
				_movement_packet(&"knockback", 2, {"target_slot": 1, "velocity": Vector2(470.0, -290.0), "origin": _p1().global_position})
				print("ONLINE client got knockback: velocity=%s" % _p1().velocity.round()))
			# Wall moves ride on the player snapshot: the remote copy shows the wall contact, the cling and kicks.
			_at(5.2, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				var snapshot: Dictionary = {"slot": 2, "position": p2.global_position, "velocity": Vector2(0.0, 40.0), "wall": -1.0, "cling": true, "wall_jumps": 3}
				p2.apply_remote_snapshot(snapshot)
				print("ONLINE remote wall state: wall_x=%.0f clinging=%s wall_jumps_seen=%d" % [p2.get_wall_contact_x(), p2.is_wall_clinging(), p2._wall_jump_count]))
			# A remote slide switches the host's copy to the low hitbox (what the host judges rounds against).
			_at(5.3, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				p2.apply_remote_snapshot({"slot": 2, "position": p2.global_position, "velocity": Vector2(400.0, 0.0), "slide": true}))
			_at(5.35, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				print("ONLINE remote slide: sliding=%s low_hitbox=%s standing_hitbox_off=%s" % [p2.is_sliding(), not p2._slide_shape.disabled, p2._standing_shape.disabled])
				p2.apply_remote_snapshot({"slot": 2, "position": p2.global_position, "velocity": Vector2.ZERO, "slide": false}))
			_at(5.4, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				print("ONLINE remote slide over: sliding=%s standing_hitbox_on=%s" % [p2.is_sliding(), not p2._standing_shape.disabled]))
			_at(5.5, "call", func():
				var session = root.get_node("NetworkSession")
				session.mode = &"training"
				session._match_active = false
				root.get_node("OnlineMatch").phase = &"locker"
				print("ONLINE done"))
			_at(5.7, "quit")
		"wall_probe":
			# Wall Jumps per mark on a private rig (the arena's own collision is switched off): a 400 px wall
			# climbed by holding into it and holding jump 0.2 s of every 0.25 s; the climb height, wall jumps and
			# cling time are printed per mark. Then the stuck checks: over the wall top, under a platform lip,
			# and a cling that must end in a slide.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func():
				_build_wall_rig()
				_freeze_camera_keep_players(Vector2(760.0, 440.0), 1.0)
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.set_controls_enabled(false)
				dummy.global_position = Vector2(300.0, 600.0)
				_hooks.append(_watch_wall))
			var marks: Array = [0, 1, 2, 3]
			for i in range(marks.size()):
				var mark: int = marks[i]
				var t0: float = 2.0 + i * 4.0
				_at(t0, "call", func(): _set_wall_mark(mark); _wall_reset(Vector2(770.0, 616.0)))
				_at(t0 + 0.2, "press", "p1_move_right")
				for k in range(12):
					_at(t0 + 0.3 + k * 0.25, "press", "p1_jump")
					_at(t0 + 0.5 + k * 0.25, "release", "p1_jump")
				_at(t0 + 0.9, "crop", ["wall_mk%d_a" % mark, Rect2(440, 60, 520, 600), 1.0])
				_at(t0 + 1.6, "crop", ["wall_mk%d_b" % mark, Rect2(440, 60, 520, 600), 1.0])
				_at(t0 + 3.4, "call", func(): _report_wall("mk%d" % mark))
				_at(t0 + 3.45, "release", "p1_move_right")
			# Over the top: from Mk II, keep holding into the wall until standing on top of it.
			_at(18.0, "call", func(): _set_wall_mark(2); _wall_reset(Vector2(770.0, 616.0)))
			_at(18.2, "press", "p1_move_right")
			for k in range(16):
				_at(18.3 + k * 0.25, "press", "p1_jump")
				_at(18.5 + k * 0.25, "release", "p1_jump")
			_at(22.5, "call", func(): _report_wall("over_top"))
			_at(22.55, "release", "p1_move_right")
			# Under a platform lip: jump into the underside corner while holding towards it, for 2 s.
			_at(23.0, "call", func(): _set_wall_mark(3); _wall_reset(Vector2(330.0, 616.0)))
			_at(23.2, "press", "p1_move_right")
			for k in range(30):
				_at(23.3 + k * 0.06, "press", "p1_jump")
				_at(23.32 + k * 0.06, "release", "p1_jump")
			_at(25.4, "release", "p1_move_right")
			_at(26.2, "call", func(): _report_wall("platform_lip"); print("WALL platform_lip end grounded=%s state=%s" % [_p1().is_grounded(), _p1()._state_machine.current_state.name]))
			# A cling ends in a slide: jump onto the wall once, hold into it, never press again.
			_at(27.0, "call", func(): _set_wall_mark(3); _wall_reset(Vector2(770.0, 616.0)))
			_at(27.2, "press", "p1_move_right")
			_at(27.3, "press", "p1_jump")
			_at(27.6, "release", "p1_jump")
			_at(27.75, "crop", ["wall_cling", Rect2(600, 300, 200, 300), 2.5])
			_at(28.6, "crop", ["wall_slide", Rect2(600, 300, 200, 300), 2.5])
			_at(29.6, "call", func(): _report_wall("cling_only"); print("WALL cling_only end grounded=%s state=%s" % [_p1().is_grounded(), _p1()._state_machine.current_state.name]))
			_at(29.65, "release", "p1_move_right")
			_at(30.0, "quit")
		"bot_climb":
			# A bot (BF_BOT_LEVEL 0-2, default hard) sent up a 160 px step, then a 400 px wall, on the climb rig.
			# Hard (Wall Jumps Mk III) climbs both, normal (Mk I) only the step, easy (none) neither.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func():
				_build_climb_rig()
				_freeze_camera_keep_players(Vector2(760.0, 440.0), 1.0)
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.set_controls_enabled(false)
				dummy.global_position = Vector2(160.0, 600.0)
				var level: int = int(OS.get_environment("BF_BOT_LEVEL")) if OS.has_environment("BF_BOT_LEVEL") else 2
				_p1().configure_ai_control(1, level)
				_wall_reset(Vector2(300.0, 616.0))
				_hooks.append(_hold_bot_goals)
				_hooks.append(_watch_wall))
			_at(2.0, "call", func(): _bot_goal(_p1(), Vector2(560.0, 480.0)))
			_at(4.0, "crop", ["climb_step", Rect2(140, 60, 1000, 640), 1.0])
			_at(8.0, "call", func():
				var p1 = _p1()
				print("CLIMB step: on_top=%s at %s most_wall_jumps=%d longest_stuck=%.2f s" % [p1.is_grounded() and p1.global_position.y < 470.0, p1.global_position.round(), int(_wall_stats.get("used_max", 0)), float(_wall_stats["stuck_max"])])
				_wall_reset(Vector2(800.0, 616.0)))
			_at(8.5, "call", func(): _bot_goal(_p1(), Vector2(1030.0, 240.0)))
			_at(10.0, "crop", ["climb_wall", Rect2(140, 60, 1000, 640), 1.0])
			_at(16.0, "call", func():
				var p1 = _p1()
				print("CLIMB wall: on_top=%s at %s most_wall_jumps=%d longest_stuck=%.2f s" % [p1.is_grounded() and p1.global_position.y < 230.0, p1.global_position.round(), int(_wall_stats.get("used_max", 0)), float(_wall_stats["stuck_max"])]))
			_at(16.2, "quit")
		"air_probe":
			# Air Jump and Ground Slam on the slide rig (floor top 640). Prints the jump peak with one press and
			# with air jumps per mark, the Mk II turn, then the slam per mark: dive time, how far it throws a
			# dummy parked next to the landing, and the Mk III spring.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func():
				_build_slide_rig()
				_freeze_camera_keep_players(Vector2(650.0, 480.0), 1.0)
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.set_controls_enabled(false)
				dummy.global_position = Vector2(1300.0, 600.0)
				_hooks.append(_watch_air))
			# A plain jump for comparison (air jump research at Mk I, but only one press).
			_at(2.0, "call", func(): _set_air_marks(1, 0); _air_reset(Vector2(300.0, 616.0)))
			_at(2.1, "press", "p1_jump")
			_at(2.4, "release", "p1_jump")
			_at(3.4, "call", func(): _report_air("single_jump"))
			for mark in [1, 2, 3]:
				var t0: float = 4.0 + float(mark - 1) * 2.0
				_at(t0, "call", func(): _set_air_marks(mark, 0); _air_reset(Vector2(300.0, 616.0)))
				_at(t0 + 0.1, "press", "p1_jump")
				_at(t0 + 0.4, "release", "p1_jump")
				_at(t0 + 0.45, "press", "p1_jump")
				_at(t0 + 0.7, "release", "p1_jump")
				_at(t0 + 0.75, "press", "p1_jump")
				_at(t0 + 1.0, "release", "p1_jump")
				_at(t0 + 0.6, "crop", ["air_mk%d" % mark, Rect2(140, 60, 520, 640), 1.0])
				_at(t0 + 1.9, "call", func(): _report_air("air_mk%d" % mark))
			# Mk II turns: running right, air jump while holding left.
			_at(10.0, "call", func(): _set_air_marks(2, 0); _air_reset(Vector2(300.0, 616.0)))
			_at(10.05, "press", "p1_move_right")
			_at(10.3, "press", "p1_jump")
			_at(10.45, "release", "p1_jump")
			_at(10.5, "release", "p1_move_right")
			_at(10.52, "press", "p1_move_left")
			_at(10.6, "press", "p1_jump")
			_at(10.62, "call", func(): print("AIR turn vx_after=%.0f (negative = turned)" % _p1().velocity.x))
			_at(10.7, "release", "p1_jump")
			_at(10.9, "release", "p1_move_left")
			# A press just before landing is still the ground jump (no air jump wasted).
			_at(11.5, "call", func(): _set_air_marks(1, 0); _air_reset(Vector2(300.0, 500.0)))
			_at(11.5, "call", func(): _hooks.append(_press_jump_near_floor))
			_at(12.2, "call", func(): print("AIR buffered_near_floor peak_after=%.0f px air_jumps_spent=%d (0 = it became the ground jump)" % [616.0 - float(_air_stats["min_y"]), _p1()._air_jump_count - int(_air_stats.get("count_at_press", 0))]))
			# Ground Slam per mark: dive from 380 px up, a dummy parked 70 px beside the landing spot.
			for mark in [1, 2, 3]:
				var t1: float = 12.5 + float(mark - 1) * 2.5
				_at(t1, "call", func():
					_set_air_marks(0, mark)
					_air_reset(Vector2(500.0, 236.0))
					var dummy = _stress_game().get_player_by_slot(2)
					dummy.global_position = Vector2(570.0, 616.0)
					dummy.velocity = Vector2.ZERO
					_dummy_start = dummy.global_position)
				_at(t1 + 0.2, "press", "p1_move_down")
				_at(t1 + 0.25, "release", "p1_move_down")
				_at(t1 + 0.21, "call", func(): _air_stats["slam_t"] = _time; print("SLAM mk%d state=%s" % [mark, _p1()._state_machine.current_state.name]))
				_at(t1 + 0.36, "crop", ["slam_mk%d" % mark, Rect2(300, 180, 520, 520), 1.0])
				_at(t1 + 0.9, "call", func():
					var dummy = _stress_game().get_player_by_slot(2)
					print("SLAM mk%d landed_after=%.2f s grounded=%s dummy_dx=%+.0f dummy_dy=%+.0f" % [mark, float(_air_stats.get("landed_t", 0.0)) - float(_air_stats.get("slam_t", 0.0)), _p1().is_grounded(), dummy.global_position.x - _dummy_start.x, float(_air_stats.get("dummy_min_y", 616.0)) - _dummy_start.y]))
			# Mk III spring: jump buffered during the dive springs off the landing.
			_at(20.5, "call", func(): _set_air_marks(0, 3); _air_reset(Vector2(300.0, 236.0)); _stress_game().get_player_by_slot(2).global_position = Vector2(1300.0, 600.0))
			_at(20.7, "press", "p1_move_down")
			_at(20.75, "release", "p1_move_down")
			_at(21.0, "press", "p1_jump")
			_at(21.06, "call", func(): _air_stats["min_y"] = 616.0; _air_stats["start_y"] = 616.0)
			_at(21.3, "release", "p1_jump")
			_at(22.3, "call", func(): _report_air("slam_spring_mk3"))
			_at(22.5, "quit")
		"ext_traits":
			# Every weapon part per mark: the tags and effect keys MK I-III build and the trait texts. Then the
			# hit traits on the sandbox dummy with hand-made rounds from P1 (offline path).
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			# Hitstop runs on wall-clock time, which a --fixed-fps run outpaces: off, so shoves show up.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_hitstop", false))
			_at(1.4, "call", func(): _print_extension_marks())
			_at(1.6, "call", func():
				_build_slide_rig()
				_freeze_camera_keep_players(Vector2(650.0, 560.0), 1.0)
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.set_controls_enabled(false)
				_air_reset(Vector2(200.0, 616.0)))
			var trials: Array = [
				["plain", {}, []],
				["impact", {"impact": {"knockback": 380.0, "stagger": 0.25}}, []],
				["range_bonus_far", {"range_bonus": {"max_bonus": 0.4, "full_distance": 400.0}}, []],
				["guard_chip_blocked", {"guard_chip": {"share": 0.5}}, []],
				["blocked_plain", {}, []],
				["drill_through_shield", {"drill": {"wall_passes": 1.0, "through_shield": 1.0}}, ["drill"]],
				["freeze_root_second_hit", {"freeze": {"duration": 3.0, "speed_multiplier": 0.3, "root_if_slowed": 0.5}}, ["freeze"]],
				["poison_no_heal", {"poison": {"damage_per_tick": 2, "duration": 3.0, "tick_count": 3, "tick_interval": 1.0, "no_heal": 1.0}}, ["poison"]],
				["shock_breaks_guard", {"shock": {"duration": 1.3, "tick_count": 4, "tick_interval": 0.33, "stun_duration": 0.1, "breaks_guard": 1.0}}, ["shock"]],
			]
			for i in range(trials.size()):
				var trial: Array = trials[i]
				var t0: float = 2.0 + float(i) * 1.6
				var label: String = trial[0]
				_at(t0, "call", func(): _trait_setup(label))
				_at(t0 + 0.1, "call", func(): _trait_fire(trial[1], trial[2], 400.0 if label == "range_bonus_far" else 120.0))
				if label == "freeze_root_second_hit":
					_at(t0 + 0.45, "call", func(): _trait_fire(trial[1], trial[2], 120.0))
				if label == "shock_breaks_guard":
					_at(t0 + 0.45, "call", func(): _block_dummy(); _trait_fire({}, [], 120.0))
				if label == "impact":
					_at(t0 + 0.3, "call", func(): print("TRAIT impact_early dx=%+.0f stunned=%s vel=%s state=%s" % [_stress_game().get_player_by_slot(2).global_position.x - _dummy_start.x, _stress_game().get_player_by_slot(2)._stun_timer > 0.0, _stress_game().get_player_by_slot(2).velocity, _stress_game().get_player_by_slot(2)._state_machine.current_state.name]))
				_at(t0 + 0.9, "call", func(): _trait_report(label))
			# Growth: a bouncy round off a wall behind the dummy's back (the far wall at x 1100).
			_at(17.0, "call", func(): _trait_setup("growth"))
			_at(17.1, "call", func():
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.global_position = Vector2(900.0, 616.0)
				_dummy_start = dummy.global_position
				var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
				shot.configure_from_data(0, 1, Vector2.RIGHT, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": ["bouncy"], "extension_effects": {"bouncy": {"bounces": 1.0}, "growth": {"bounce": 0.4}}})
				_stress_game().spawn_projectile(shot, Vector2(1000.0, 626.0)))
			_at(17.9, "call", func(): _trait_report("growth_after_bounce"))
			# Bouncy MK III: a round's speed before and after one bounce off the far wall.
			_at(18.2, "call", func():
				var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
				shot.configure_from_data(0, 1, Vector2.RIGHT, {"muzzle_speed": 600.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": ["bouncy"], "extension_effects": {"bouncy": {"bounces": 1.0, "speed_gain": 0.2}}})
				_stress_game().spawn_projectile(shot, Vector2(1000.0, 626.0))
				_air_stats["bounce_shot"] = shot)
			_at(18.5, "call", func():
				var shot = _air_stats.get("bounce_shot")
				print("TRAIT bounce_speed after=%.0f (600 before; 720 = +20%%) bounced=%s" % [shot.velocity.length() if is_instance_valid(shot) else -1.0, shot.has_bounced() if is_instance_valid(shot) else false]))
			# Sniper Barrel MK III: the second of two marked hits deals +30%.
			_at(18.7, "call", func(): _trait_setup("mark"))
			_at(18.8, "call", func(): _trait_fire({"mark": {"duration": 3.0, "bonus": 0.3}}, [], 120.0))
			_at(19.0, "call", func(): print("TRAIT mark first hit damage=%d marked=%s" % [60 - _stress_game().get_player_by_slot(2).health_component.health, _stress_game().get_player_by_slot(2).status_effect_manager.has_effect(&"marked")]))
			_at(19.05, "call", func(): _trait_fire({"mark": {"duration": 3.0, "bonus": 0.3}}, [], 120.0))
			_at(19.25, "call", func(): print("TRAIT mark second hit total=%d (20 + 26 = 46)" % (60 - _stress_game().get_player_by_slot(2).health_component.health)))
			_at(19.35, "call", func(): print("TRAIT callouts=%s" % str(root.get_node("GameJuice")._callout_times.keys())))
			_at(19.5, "quit")
		"research_movement2":
			# The Movement lane with the two new projects: Air Jump and Ground Slam selected in turn.
			_at(0.5, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(2.0, "call", func(): _main.get_node("SceneRoot").get_child(-1)._set_page(1))
			_at(2.2, "call", func():
				var research = root.get_node("ResearchManager")
				research.research_points = 40
				research._local_marks["dashing"] = 2
				research._local_marks["wall_jumps"] = 1
				research._local_marks["sliding"] = 1
				research.research_changed.emit()
				research.research_points_changed.emit(40))
			_at(2.4, "call", func(): _main.get_node("SceneRoot").get_child(-1).get("_research_page")._select(&"air_jump"))
			_at(3.0, "shot", "research_air_jump")
			_at(3.1, "call", func(): _main.get_node("SceneRoot").get_child(-1).get("_research_page")._select(&"ground_slam"))
			_at(3.7, "shot", "research_ground_slam")
			_at(3.9, "quit")
		"loadout_traits":
			# The loadout inspector on weapon parts at MK I, II and III (trait lines under the description).
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "action", "pause")
			_at(2.4, "call", func(): _open_sandbox_loadout())
			_at(3.2, "call", func(): _inspect_part("bouncy_bullets_mk1", 1))
			_at(3.6, "shot", "traits_mk1")
			_at(3.7, "call", func(): _inspect_part("bouncy_bullets_mk1", 2))
			_at(4.1, "shot", "traits_mk2")
			_at(4.2, "call", func(): _inspect_part("heavy_barrel_mk1", 3))
			_at(4.6, "shot", "traits_mk3")
			_at(4.7, "call", func(): _inspect_part("ground_hover_mk1", 3))
			_at(5.1, "shot", "traits_mk3_long")
			_at(5.2, "call", func(): _inspect_part("freeze_rounds_mk1", 1))
			_at(5.6, "shot", "traits_mk1_freeze")
			# The build overview lists the installed parts' perks.
			_at(5.7, "call", func():
				for item in root.get_node("ExtensionInventory").get_inventory_for_player(1):
					if str(item.get_definition_id()) == "freeze_rounds_mk1":
						item.mark = 3
				_equip(["freeze_rounds_mk1", "heavy_barrel_mk1", "ground_hover_mk1"])
				_lo_mouse_to(Vector2(640.0, 700.0))
				_loadout_page()._show_overview())
			_at(6.2, "shot", "overview_perks")
			# The merge band names the perk the new mark unlocks.
			_at(6.3, "call", func():
				var inv = root.get_node("ExtensionInventory")
				var first = null
				for item in inv.get_inventory_for_player(1):
					if str(item.get_definition_id()) == "shocking_rounds_mk1":
						first = item
				first.mark = 1
				var twin = WeaponExtensionItem.create(first.definition, 70.0, 1)
				inv.add_item_for_player(1, twin)
				root.get_node("OnlineMatch").coin_balances[1] = 99
				_loadout_page()._on_merge_requested(first, twin))
			_at(6.9, "shot", "merge_perk")
			_at(7.1, "quit")
		"traits_online":
			# The host's side of the mark traits without Steam: a faked hosted set, P2 the remote client. Rounds
			# from P2 (owner 2) are spawned through the projectile module at the host's own player (P1).
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_hitstop", false))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func():
				_build_slide_rig()
				var g = _stress_game()
				var session = root.get_node("NetworkSession")
				session.mode = &"host"
				session._match_active = true
				session.local_player_slot = 1
				root.get_node("OnlineMatch")._reset_current_set_stats()
				root.get_node("OnlineMatch").phase = &"playing_set"
				g.get_player_by_slot(2).configure_remote_control(2)
				g._game_sync.setup(g)
				g.get_player_by_slot(2).global_position = Vector2(1300.0, 600.0)
				g.get_player_by_slot(2).reset_network_state_to_current_transform())
			var online_trials: Array = [
				["impact", {"impact": {"knockback": 380.0, "stagger": 0.25}}, []],
				["guard_chip", {"guard_chip": {"share": 0.5}}, []],
				["explosive_aftershock", {"explosive": {"radius": 130.0, "splash_damage": 20, "knockback": 400.0, "aftershock": 0.5}}, ["explosive"]],
				["grenade_stun", {"grenade": {"delay": 0.2, "radius": 130.0, "damage_per_hit": 20, "knockback": 400.0, "stun": 0.35}}, ["grenade"]],
				["mark", {"mark": {"duration": 3.0, "bonus": 0.3}}, []],
				["pierce", {"pierce": {"armor": 0.75, "no_delay": 1.0}}, ["pierce"]],
				["fire", {"fire": {"width": 90.0, "duration": 3.0, "damage": 3.0, "tick": 0.4, "afterburn": 1.5}}, ["fire"]],
			]
			for i in range(online_trials.size()):
				var trial: Array = online_trials[i]
				var t0: float = 2.0 + float(i) * 1.5
				var label: String = trial[0]
				_at(t0, "call", func():
					var p1 = _p1()
					_air_reset(Vector2(400.0, 616.0))
					p1.health_component.health = 100
					p1._stun_timer = 0.0
					p1.status_effect_manager.clear_all()
					p1._armor_attributes = {&"damage_reduction": 8.0} if label == "pierce" else {}
					_dummy_start = p1.global_position
					pass)
				_at(t0 + 0.1, "call", func():
					var sync = _stress_game()._game_sync.get_module(&"projectile")
					var data: Dictionary = {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": trial[2], "extension_effects": trial[1]}
					if label == "fire":
						sync._spawn_projectile(9000 + i, 2, _p1().global_position + Vector2(30.0, -60.0), Vector2.DOWN, data, true)
						return
					if label == "guard_chip":
						# The host's own shield follows the (absent) mouse here, so hand the module a blocked round.
						var shot = sync._spawn_projectile(9000 + i, 2, _p1().global_position + Vector2(400.0, -200.0), Vector2.LEFT, data, true)
						sync._on_projectile_despawn_requested(shot, &"blocked", _p1(), 9000 + i)
						shot.queue_free()
						return
					sync._spawn_projectile(9000 + i, 2, _p1().global_position + Vector2(120.0, -6.0), Vector2.LEFT, data, true))
				_at(t0 + 0.32, "call", func(): print("ONLINE_TRAIT %s early hp=%d dx=%+.0f stunned=%s" % [label, _p1().health_component.health, _p1().global_position.x - _dummy_start.x, _p1()._stun_timer > 0.0]))
				if label == "mark":
					_at(t0 + 0.5, "call", func():
						var sync = _stress_game()._game_sync.get_module(&"projectile")
						var data: Dictionary = {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": [], "extension_effects": trial[1]}
						sync._spawn_projectile(9100, 2, _p1().global_position + Vector2(120.0, -6.0), Vector2.LEFT, data, true))
				_at(t0 + 1.2, "call", func(): print("ONLINE_TRAIT %s late hp=%d dx=%+.0f" % [label, _p1().health_component.health, _p1().global_position.x - _dummy_start.x]))
			_at(12.6, "call", func():
				var session = root.get_node("NetworkSession")
				session.mode = &"training"
				session._match_active = false
				root.get_node("OnlineMatch").phase = &"locker")
			_at(12.8, "quit")
		"new_parts":
			# Armor Piercing, Fire Rounds and Homing on the sandbox dummy (offline): damage through 8 armor per
			# mark, a fire patch burning the dummy and the MK II afterburn after it steps out, and homing rounds
			# fired past the dummy (with and without the MK II no-drop).
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_hitstop", false))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func():
				_build_slide_rig()
				_freeze_camera_keep_players(Vector2(650.0, 560.0), 1.0)
				_stress_game().get_player_by_slot(2).set_controls_enabled(false)
				_air_reset(Vector2(200.0, 616.0)))
			var pierce_trials: Array = [["no_pierce", {}], ["pierce_mk1", {"pierce": {"armor": 0.25}}], ["pierce_mk2", {"pierce": {"armor": 0.5, "no_reflect": 1.0}}], ["pierce_mk3", {"pierce": {"armor": 0.75, "no_reflect": 1.0, "no_delay": 1.0}}]]
			for i in range(pierce_trials.size()):
				var trial: Array = pierce_trials[i]
				var t0: float = 2.0 + float(i) * 0.8
				_at(t0, "call", func():
					_trait_setup(trial[0])
					_stress_game().get_player_by_slot(2)._armor_attributes = {&"damage_reduction": 8.0})
				_at(t0 + 0.1, "call", func(): _trait_fire(trial[1], ["pierce"] if not (trial[1] as Dictionary).is_empty() else [], 120.0))
				_at(t0 + 0.5, "call", func(): print("PARTS %s damage=%d (20 round, 8 armor)" % [trial[0], 60 - _stress_game().get_player_by_slot(2).health_component.health]))
			# Reflective armor can't turn MK II rounds.
			_at(5.4, "call", func():
				_trait_setup("reflect")
				_stress_game().get_player_by_slot(2)._armor_attributes = {&"reflect_chance": 0.95})
			_at(5.5, "call", func(): _trait_fire({"pierce": {"armor": 0.5, "no_reflect": 1.0}}, ["pierce"], 120.0))
			_at(5.9, "call", func(): print("PARTS no_reflect damage=%d (20 = not reflected)" % (60 - _stress_game().get_player_by_slot(2).health_component.health)))
			# Fire: a round into the floor beside the dummy; after 1.2 s the dummy steps out of the patch.
			_at(6.2, "call", func():
				_trait_setup("fire")
				_stress_game().get_player_by_slot(2)._armor_attributes = {}
				var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
				shot.configure_from_data(0, 1, Vector2.DOWN, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": ["fire"], "extension_effects": {"fire": {"width": 90.0, "duration": 3.0, "damage": 3.0, "tick": 0.4, "afterburn": 1.5}}})
				_stress_game().spawn_projectile(shot, Vector2(640.0 + 30.0, 560.0)))
			_at(7.4, "call", func():
				var dummy = _stress_game().get_player_by_slot(2)
				print("PARTS fire in_patch damage=%d patches=%d burning=%s" % [60 - dummy.health_component.health, get_nodes_in_group(&"fire_patches").size(), dummy.status_effect_manager.has_effect(&"burn")])
				_air_stats["hp_out"] = dummy.health_component.health
				dummy.global_position = Vector2(400.0, 616.0))
			_at(8.9, "call", func():
				var dummy = _stress_game().get_player_by_slot(2)
				print("PARTS fire afterburn damage_after_leaving=%d" % (int(_air_stats["hp_out"]) - dummy.health_component.health)))
			# Stepping in burns at once: the dummy walks into a fresh patch and is checked a frame later.
			_at(9.0, "call", func():
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.global_position = Vector2(640.0, 616.0)
				_air_stats["hp_step"] = dummy.health_component.health)
			_at(9.04, "call", func(): print("PARTS fire step_in damage_within_2_frames=%d (3 = burned at once)" % (int(_air_stats["hp_step"]) - _stress_game().get_player_by_slot(2).health_component.health)))
			# Shotgun-style: five fire rounds at one spot make one patch.
			_at(9.2, "call", func():
				for k in range(5):
					var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
					shot.configure_from_data(0, 1, Vector2.DOWN, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": ["fire"], "extension_effects": {"fire": {"width": 90.0, "duration": 3.0, "damage": 3.0, "tick": 0.4}}})
					_stress_game().spawn_projectile(shot, Vector2(300.0 + float(k) * 8.0, 560.0)))
			_at(9.6, "call", func(): print("PARTS fire volley patches=%d (old one still burning + 1 new)" % get_nodes_in_group(&"fire_patches").size()))
			# Homing: a round flying 70 px above the dummy, with and without seek.
			var homing_trials: Array = [["no_seek", {}, []], ["seek_mk1", {"seek": {"turn_rate": 70.0, "range": 320.0}}, ["seek"]], ["seek_mk3", {"seek": {"turn_rate": 110.0, "range": 440.0, "no_drop": 1.0, "lock_boost": 0.3}}, ["seek"]]]
			for i in range(homing_trials.size()):
				var trial: Array = homing_trials[i]
				var t0: float = 10.0 + float(i) * 1.0
				_at(t0, "call", func():
					_trait_setup(trial[0])
					var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
					shot.configure_from_data(0, 1, Vector2.RIGHT, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": trial[2], "extension_effects": trial[1]})
					var dummy = _stress_game().get_player_by_slot(2)
					_stress_game().spawn_projectile(shot, dummy.global_position + Vector2(-300.0, -70.0)))
				_at(t0 + 0.8, "call", func(): print("PARTS homing %s damage=%d (20 = curved into the dummy)" % [trial[0], 60 - _stress_game().get_player_by_slot(2).health_component.health]))
			_at(13.4, "call", func(): print("PARTS callouts=%s" % str(root.get_node("GameJuice")._callout_times.keys())))
			_at(13.6, "quit")
		"parts_look":
			# The three newest parts in the loadout (MK II), the gun with all three, and a fire patch in play.
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "action", "pause")
			_at(2.4, "call", func(): _open_sandbox_loadout())
			_at(3.2, "call", func(): _inspect_part("armor_piercing_mk1", 2))
			_at(3.6, "shot", "part_armor_piercing")
			_at(3.7, "call", func(): _inspect_part("fire_rounds_mk1", 3))
			_at(4.1, "shot", "part_fire_rounds")
			_at(4.2, "call", func(): _inspect_part("homing_mk1", 2))
			_at(4.6, "shot", "part_homing")
			_at(4.7, "call", func():
				_equip(["homing_mk1", "fire_rounds_mk1"])
				_lo_mouse_to(Vector2(640.0, 700.0))
				_loadout_page()._show_overview())
			_at(5.2, "shot", "parts_build")
			_at(5.3, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu").resume_game())
			_at(5.8, "call", func(): print("PAUSED=%s" % paused))
			_at(5.9, "call", func():
				var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
				shot.configure_from_data(0, 2, Vector2.DOWN, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": ["fire"], "extension_effects": {"fire": {"width": 130.0, "duration": 4.0, "damage": 4.0, "tick": 0.4}}, "source_extensions": ["fire_rounds_mk1"]})
				_stress_game().spawn_projectile(shot, _p1().global_position + Vector2(140.0, -80.0)))
			_at(6.6, "shot", "fire_patch")
			_at(6.8, "quit")
		"bot_loops":
			# Two bots (BF_BOT_LEVEL, default hard) on BF_WORLD for BF_SECONDS (default 120): a detector flags a
			# bot that keeps moving without getting anywhere (a small box, many turns or jumps) for 6 s and prints
			# what its brain was doing (LOOP lines), plus a summary (LOOPS lines) at the end.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_hitstop", false))
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(0.8, "call", func():
				var level: int = int(OS.get_environment("BF_BOT_LEVEL")) if OS.has_environment("BF_BOT_LEVEL") else 2
				_stress_game().get_player_by_slot(1).configure_ai_control(1, level)
				_stress_game().get_player_by_slot(2).configure_ai_control(2, level)
				_hooks.append(_watch_loops))
			var seconds: float = float(OS.get_environment("BF_SECONDS")) if OS.has_environment("BF_SECONDS") else 120.0
			if OS.has_environment("BF_TRACE_AT"):
				var trace_at: float = float(OS.get_environment("BF_TRACE_AT"))
				var trace_slot: int = int(OS.get_environment("BF_TRACE_SLOT")) if OS.has_environment("BF_TRACE_SLOT") else 1
				for k in range(30):
					_at(trace_at + float(k) * 0.1, "call", func():
						var p = _stress_game().get_player_by_slot(trace_slot)
						var b = p.ai_brain
						var moves: PackedStringArray = PackedStringArray()
						for idx in range(b._path.size() - 1):
							moves.append("%d>%d:%d" % [b._path[idx], b._path[idx + 1], int(b._nav.get_move(int(b._path[idx]), int(b._path[idx + 1]))["move"])])
						var cur: Vector2 = b._nav.points[int(b._path[b._path_index])] if b._path_index < b._path.size() else Vector2.INF
						print("TRACE t=%.1f pos=%s v=%s st=%s dir=%.1f jump=%s path=%s idx=%d cur=%s goal=%d air=%d>%d air_x=%.0f stuck=%.2f events=%d" % [_time, p.global_position.round(), p.velocity.round(), p._state_machine.current_state.name, b.move_direction, b.jump_held, ",".join(moves), b._path_index, cur, b._goal_point, b._air_move_from, b._air_move_to, b._air_target_x, b._stuck_timer, b._memory.stuck_count()]))
			_at(seconds, "call", func(): _report_loops())
			_at(seconds + 0.2, "quit")
		"bot_hazards":
			# Two bots (BF_BOT_LEVEL, default hard) on BF_WORLD for BF_SECONDS with weapon parts that make hazards
			# and conditions: BF_P1_PARTS / BF_P2_PARTS ("id:mark,id:mark", default fire rounds MK III and
			# sniper barrel MK III for P1, shocking rounds MK II for P2). Prints HAZ lines per bot: seconds stood
			# in enemy fire (and while it existed near them), burn damage, seconds marked with the average
			# distance and the share of it in the marker's line of fire, seconds with a broken guard with the
			# block presses and dodges in it.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_hitstop", false))
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(0.8, "call", func():
				var level: int = int(OS.get_environment("BF_BOT_LEVEL")) if OS.has_environment("BF_BOT_LEVEL") else 2
				_stress_game().get_player_by_slot(1).configure_ai_control(1, level)
				_stress_game().get_player_by_slot(2).configure_ai_control(2, level)
				_give_parts(1, OS.get_environment("BF_P1_PARTS") if OS.has_environment("BF_P1_PARTS") else "fire_rounds_mk1:3,sniper_barrel_mk1:3")
				_give_parts(2, OS.get_environment("BF_P2_PARTS") if OS.has_environment("BF_P2_PARTS") else "shocking_rounds_mk1:2")
				_hooks.append(_watch_hazard_play))
			var haz_seconds: float = float(OS.get_environment("BF_SECONDS")) if OS.has_environment("BF_SECONDS") else 120.0
			_at(haz_seconds, "call", func(): _report_hazard_play())
			_at(haz_seconds + 0.2, "quit")
		"bot_fire_escape":
			# A hard bot (P2) in a bot duel gets a 130 px fire patch lit under its feet every 4 s (P1 frozen out of
			# the way); prints how long it stood in it each time (FIRE lines) and the average (FIRES).
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_hitstop", false))
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(0.8, "call", func(): _stress_game().get_player_by_slot(2).configure_ai_control(2, 2))
			for k in range(8):
				_at(4.0 + float(k) * 4.0, "call", func():
					var p2 = _stress_game().get_player_by_slot(2)
					if not p2.is_grounded():
						print("FIRE skip (airborne)")
						return
					load("res://scenes/weapons/extensions/effects/fire_patch.gd").ignite(_stress_game(), p2.global_position, 1, {"width": 130.0, "duration": 3.5, "damage": 3.0, "tick": 0.4})
					_fire_trial = {"start": _time, "out": -1.0})
			_hooks.append(_watch_fire_escape)
			_at(36.5, "call", func(): print("FIRES avg_in=%.2fs over %d" % [_fire_total / maxf(float(_fire_count), 1.0), _fire_count]))
			_at(36.7, "quit")
		"slide_probe":
			# Sliding on a private rig (arena terrain removed): floor top 640, a low tunnel at x 700-900 (its
			# ceiling 30 px above the floor: too low to stand, high enough to slide) and a dead-end pocket at
			# x 960-1100 closed by a wall. Prints slide length and speed per mark, standing-height rounds fired
			# at a slide (with standing and low-round controls), the tunnel and pocket exits, Mk III steering
			# and the speed a Mk III jump out of a slide carries.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func():
				_build_slide_rig()
				_freeze_camera_keep_players(Vector2(650.0, 560.0), 1.3)
				var dummy = _stress_game().get_player_by_slot(2)
				dummy.set_controls_enabled(false)
				dummy.global_position = Vector2(1300.0, 600.0)
				_hooks.append(_watch_slide))
			for i in range(3):
				var mark: int = i + 1
				var t0: float = 2.0 + i * 1.6
				_at(t0, "call", func(): _set_slide_mark(mark); _wall_reset(Vector2(200.0, 616.0)))
				_at(t0 + 0.1, "press", "p1_move_right")
				_at(t0 + 0.4, "press", "p1_move_down")
				_at(t0 + 0.45, "release", "p1_move_down")
				_at(t0 + 0.5, "crop", ["slide_mk%d" % mark, Rect2(40, 360, 640, 180), 1.6])
				_at(t0 + 1.3, "release", "p1_move_right")
				_at(t0 + 1.4, "call", func(): _report_slide("mk%d" % mark))
			# A round at standing height flies over a slide; the same round hits a standing player; a low
			# round still hits the slide (the hitbox is there, only lower).
			_at(7.0, "call", func(): _set_slide_mark(1); _wall_reset(Vector2(200.0, 616.0)); _p1().health_component.health = 100)
			_at(7.1, "press", "p1_move_right")
			_at(7.3, "press", "p1_move_down")
			_at(7.35, "release", "p1_move_down")
			_at(7.38, "call", func():
				var p1 = _p1()
				if OS.has_environment("BF_SLIDE_TRACE"):
					print("TRACE fire t=%.2f y=%.1f state=%s standing_disabled=%s slide_disabled=%s" % [_time, p1.global_position.y, p1._state_machine.current_state.name, p1._standing_shape.disabled, p1._slide_shape.disabled])
				_fire_at_height(616.0, 160.0))
			_at(7.44, "crop", ["slide_under_round", Rect2(40, 360, 640, 180), 1.6])
			_at(7.8, "call", func(): print("SLIDE round_at_standing_height_vs_slide hp=%d (100 = flew over)" % _p1().health_component.health))
			_at(7.85, "release", "p1_move_right")
			_at(8.2, "call", func(): _wall_reset(Vector2(200.0, 616.0)); _p1().health_component.health = 100)
			_at(8.3, "call", func(): _fire_at_height(616.0, 160.0))
			_at(8.7, "call", func(): print("SLIDE round_at_standing_height_vs_standing hp=%d (75 = hit)" % _p1().health_component.health))
			_at(9.0, "call", func(): _wall_reset(Vector2(200.0, 616.0)); _p1().health_component.health = 100)
			_at(9.1, "press", "p1_move_right")
			_at(9.3, "press", "p1_move_down")
			_at(9.35, "release", "p1_move_down")
			_at(9.4, "call", func(): _fire_at_height(631.0, 160.0))
			_at(9.8, "call", func(): print("SLIDE low_round_vs_slide hp=%d (75 = hit)" % _p1().health_component.health))
			_at(9.85, "release", "p1_move_right")
			# Into the low tunnel: the slide runs out under the ceiling, crawls on and stands up past it.
			_at(10.5, "call", func(): _set_slide_mark(1); _wall_reset(Vector2(600.0, 616.0)))
			_at(10.6, "press", "p1_move_right")
			_at(10.8, "press", "p1_move_down")
			_at(10.85, "release", "p1_move_down")
			_at(11.0, "release", "p1_move_right")
			_at(11.3, "press", "p1_jump")
			_at(11.5, "release", "p1_jump")
			_at(11.6, "crop", ["slide_tunnel", Rect2(560, 360, 640, 180), 1.6])
			_at(14.0, "call", func(): _report_slide("tunnel"))
			# Into the dead-end pocket: the crawl turns at the wall and comes back out.
			_at(14.5, "call", func(): _set_slide_mark(2); _wall_reset(Vector2(880.0, 616.0)))
			_at(14.6, "press", "p1_move_right")
			_at(14.8, "press", "p1_move_down")
			_at(14.85, "release", "p1_move_down")
			_at(15.0, "release", "p1_move_right")
			_at(19.5, "call", func(): _report_slide("pocket"))
			# Mk III: steer back mid-slide; then jump out and compare the carried speed with Mk I.
			_at(20.0, "call", func(): _set_slide_mark(3); _wall_reset(Vector2(300.0, 616.0)))
			_at(20.1, "press", "p1_move_right")
			_at(20.3, "press", "p1_move_down")
			_at(20.35, "release", "p1_move_down")
			_at(20.42, "release", "p1_move_right")
			_at(20.42, "press", "p1_move_left")
			_at(20.7, "call", func(): print("SLIDE mk3_steer velocity_x=%.0f (negative = steered back) state=%s" % [_p1().velocity.x, _p1()._state_machine.current_state.name]))
			_at(20.75, "release", "p1_move_left")
			for k in range(2):
				var mark: int = 1 if k == 0 else 3
				var t1: float = 21.5 + k * 1.6
				_at(t1, "call", func(): _set_slide_mark(mark); _wall_reset(Vector2(200.0, 616.0)))
				_at(t1 + 0.1, "press", "p1_move_right")
				_at(t1 + 0.3, "press", "p1_move_down")
				_at(t1 + 0.35, "release", "p1_move_down")
				_at(t1 + 0.42, "press", "p1_jump")
				_at(t1 + 0.42, "call", func(): _slide_stats["jump_x"] = _p1().global_position.x)
				_at(t1 + 0.7, "release", "p1_jump")
				_at(t1 + 0.6, "call", func(): print("SLIDE jump_out_mk%d airborne_speed=%.0f" % [mark, absf(_p1().velocity.x)]))
				_at(t1 + 1.3, "release", "p1_move_right")
				_at(t1 + 1.4, "call", func(): print("SLIDE jump_out_mk%d distance=%.0f" % [mark, _p1().global_position.x - float(_slide_stats["jump_x"])]))
			# A hard bot under fire from flat rounds at body height: it should slide under some of them.
			_at(25.0, "call", func():
				var bot = _stress_game().get_player_by_slot(2)
				bot.configure_ai_control(2, 2)
				bot.set_controls_enabled(true)
				bot.global_position = Vector2(450.0, 616.0)
				bot.velocity = Vector2.ZERO
				_p1().global_position = Vector2(1300.0, 600.0)
				_hooks.append(_watch_dashes))
			for k in range(12):
				_at(25.6 + k * 0.5, "call", func():
					var bot = _stress_game().get_player_by_slot(2)
					var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
					shot.configure_from_data(0, 1, Vector2.LEFT, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 1, "max_distance": 900.0})
					_stress_game().spawn_projectile(shot, Vector2(bot.global_position.x + 260.0, 616.0)))
			_at(31.8, "call", func(): print("SLIDE bot_under_fire slides=%d (of 12 rounds)" % _slide_count))
			_at(32.0, "quit")
		"bot_dash":
			# Two bots (BF_BOT_LEVEL, default hard: Dashing Mk IV) fight on BF_WORLD; every dash is logged.
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_difficulty", int(OS.get_environment("BF_BOT_LEVEL")) if OS.has_environment("BF_BOT_LEVEL") else 2)
				root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(0.8, "call", func():
				_stress_game().get_player_by_slot(1).configure_ai_control(1, int(OS.get_environment("BF_BOT_LEVEL")) if OS.has_environment("BF_BOT_LEVEL") else 2)
				_hooks.append(_watch_dashes))
			for i in range(30):
				_at(2.0 + i * 2.0, "call", func():
					var g = _stress_game()
					var parts: PackedStringArray = PackedStringArray()
					for slot in [1, 2]:
						var p = g.get_player_by_slot(slot)
						parts.append("P%d %s hp=%d" % [slot, p.global_position.round(), p.health_component.health])
					print("t=%.1f %s | score %d-%d dashes=%d" % [_time, " | ".join(parts), g.get_score_for_slot(1), g.get_score_for_slot(2), _dash_count]))
			_at(3.0, "call", func():
				var research = root.get_node("ResearchManager")
				for slot in [1, 2]:
					var p = _stress_game().get_player_by_slot(slot)
					print("BOTDASH slot=%d mark=%d can_dash=%s grounded=%s local_slot=%d" % [slot, research.get_mark(&"dashing", slot), p.can_dash(), p.is_grounded(), root.get_node("NetworkSession").local_player_slot]))
			_at(62.0, "call", func(): print("BOTDASH total dashes=%d slides=%d" % [_dash_count, _slide_count]))
			_at(62.2, "quit")
		"bot_watch":
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(0.8, "call", func(): _stress_game().get_player_by_slot(1).configure_ai_control(1, 2))
			for i in range(60):
				_at(2.0 + i * 1.5, "call", func():
					var g = _stress_game()
					var parts: PackedStringArray = PackedStringArray()
					for slot in [1, 2]:
						var p = g.get_player_by_slot(slot)
						var b = p.ai_brain
						parts.append("P%d %s hp=%d tgt=%s goal=%s vis=%.1f clear=%s" % [slot, p.global_position.round(), p.health_component.health, b._target != null, str(b._goal_point), b._visible_time, b._solution_direction != Vector2.ZERO])
					print("t=%.1f wind=%.0f vis=%.2f | %s | score %d-%d" % [_time, WorldConditions.wind.x, WorldConditions.visibility, " | ".join(parts), g.get_score_for_slot(1), g.get_score_for_slot(2)]))
			_at(92.0, "quit")
		"bot_spawn_look":
			# Two hard bots; the camera stays on the left spawn, where bot 1 used to bounce for seconds.
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"progress_bot_world", "verdant")
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(0.8, "call", func(): _stress_game().get_player_by_slot(1).configure_ai_control(1, 2))
			_at(1.0, "call", func(): _freeze_camera_keep_players(Vector2(330, 470), 1.6))
			for i in range(80):
				_at(1.5 + i * 0.5, "shot", "spawn_%02d" % i)
				_at(1.5 + i * 0.5, "call", func():
					var p = _stress_game().get_player_by_slot(1)
					print("t=%.1f P1 %s v=%s floor=%s goal=%s" % [_time, p.global_position.round(), p.velocity.round(), p.is_on_floor(), str(p.ai_brain._goal_point)]))
			_at(41.5, "quit")
		"gunfeel":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func(): _equip(["shotgun_mk1"]))
			_at(1.6, "mouse", Vector2(900, 470))
			_at(2.0, "press", "p1_shoot")
			_at(2.02, "release", "p1_shoot")
			for i in range(6):
				_at(2.03 + i * 0.05, "shot", "sg_%02d" % i)
			_at(1.9, "call", func():
				var gun = _stress_game().get_player_by_slot(1).get_gun()
				print("ATTR ", gun._extension_stats.attributes)
				print("DIRS ", gun._build_shot_directions(Vector2.RIGHT))
				_stress_game().get_projectiles_root().child_entered_tree.connect(func(n):
					n.despawn_requested.connect(func(pr, reason, col): print("DESPAWN t=%.3f %s at %s collider=%s" % [_time, reason, pr.global_position.round(), col]))))
			_at(2.08, "call", func():
				var pr = _stress_game().get_projectiles_root()
				var desc: PackedStringArray = PackedStringArray()
				for c in pr.get_children():
					desc.append(str(c.global_position.round()))
				print("PELLETS ", pr.get_child_count(), " ", " ".join(desc)))
			_at(3.0, "call", func(): _equip(["sniper_barrel_mk1"]))
			_at(3.5, "press", "p1_shoot")
			_at(3.52, "release", "p1_shoot")
			for i in range(4):
				_at(3.53 + i * 0.05, "shot", "sn_%02d" % i)
			_at(4.5, "quit")
		"mars_duel_look":
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"progress_bot_world", "mars")
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(0.8, "call", func(): _stress_game().get_player_by_slot(1).configure_ai_control(1, 2))
			_at(5.0, "call", func(): _weather().skip_to_storm(false, -1.0, true))
			_at(26.0, "call", func(): _weather().skip_to_storm(true, 1.0, false))
			for i in range(22):
				_at(4.0 + i * 1.6, "shot", "d_%02d" % i)
			_at(40.0, "quit")
		"mars_close":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "mars"))
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func(): _weather().skip_to_storm(false, 1.0, false))
			_at(5.0, "call", func(): _place_p1(Vector2(180, 380)))
			_at(5.5, "call", func(): _freeze_camera_keep_players(Vector2(240, 360), 2.0))
			_at(5.6, "call", func(): Input.action_press("p1_move_left"))
			_at(6.2, "shot", "close_against")
			_at(6.3, "call", func(): Input.action_release("p1_move_left"))
			_at(6.9, "shot", "close_idle")
			_at(7.0, "call", func(): _place_p1(Vector2(905, 640)); _freeze_camera_keep_players(Vector2(905, 600), 2.0))
			_at(7.8, "shot", "close_shelter")
			_at(8.0, "call", func(): _freeze_camera_keep_players(Vector2(560, 540), 2.4))
			_at(8.4, "shot", "close_pennant")
			_at(8.5, "quit")
		"ledge_test":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "mars"))
			_at(0.3, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func(): _weather().skip_to_storm(true, 1.0, false))
			_at(4.0, "call", func(): _place_p1(Vector2(400, 480)))
			for i in range(8):
				_at(4.5 + i * 0.6, "call", func():
					var p1 = _stress_game().get_player_by_slot(1)
					print("LEDGE t=%.1f x=%.0f y=%.0f wind=%.0f grounded=%s hp=%d" % [_time, p1.global_position.x, p1.global_position.y, WorldConditions.wind.x, p1.is_grounded(), p1.health_component.health]))
			_at(9.5, "quit")
		"airdrop_look":
			_at(0.1, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
				_main._on_bot_requested(0))
			_at(3.0, "call", func():
				var g = _stress_game()
				for slot in [1, 2]:
					g.get_player_by_slot(slot).set_controls_enabled(false)
				var m = g.get_node("Arena/AirdropManager")
				m._target_position = m._choose_target_position()
				print("AIRDROP target ", m._target_position, " marker ", m._choose_marker_position())
				m._descent_progress = 0.0
				m._set_phase(&"warning")
				m._send_state(true))
			for i in range(6):
				_at(5.5 + i * 0.9, "shot", "drop_%02d" % i)
			_at(5.5 + 6 * 0.9, "call", func():
				var g = _stress_game()
				var m = g.get_node("Arena/AirdropManager")
				var c = m._airdrop
				print("CRATE phase ", m._phase, " pos ", c.global_position if c != null else null))
			_at(11.5, "quit")
		"summary_look":
			# With a build on both sides, as after a few sets.
			_at(0.4, "call", func():
				_give_parts(1, "shotgun_mk1:2,fire_rounds_mk1:1")
				_give_parts(2, "sniper_barrel_mk1:1,laser_scope_mk1:2,freeze_rounds_mk1:3")
				var armor = root.get_node("ArmorInventory")
				var pieces: Array = armor.get_reward_definitions()
				armor.equip_item(pieces[0].duplicate(true))
				armor.equip_for_player(2, pieces[pieces.size() - 1].duplicate(true)))
			_at(0.5, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(2.0, "call", func(): _main.get_node("SceneRoot").get_child(-1)._set_page(0))
			_at(3.0, "shot", "summary")
			_at(3.2, "quit")
		"research_look":
			_at(0.5, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(2.0, "call", func(): _main.get_node("SceneRoot").get_child(-1)._set_page(1))
			_at(3.0, "shot", "research")
			_at(3.05, "call", func(): _viewport.find_children("*", "ResearchPage", true, false)[0]._select(&"time_control"))
			_at(3.15, "shot", "research_time_control")
			_at(3.2, "call", func(): _main.get_node("SceneRoot").get_child(-1)._set_page(-1))
			_at(4.2, "shot", "inter_loadout")
			_at(4.5, "quit")
		"research_movement":
			# The research page's Movement lane: Dashing selected fresh (four marks in the dock), then at Mk II.
			_at(0.5, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(2.0, "call", func(): _main.get_node("SceneRoot").get_child(-1)._set_page(1))
			_at(2.3, "call", func(): _main.get_node("SceneRoot").get_child(-1).get("_research_page")._select(&"dashing"))
			_at(3.0, "shot", "research_dash")
			_at(3.1, "call", func():
				var research = root.get_node("ResearchManager")
				research.research_points = 30
				research._local_marks["dashing"] = 2
				research.research_changed.emit()
				research.research_points_changed.emit(30)
				_main.get_node("SceneRoot").get_child(-1).get("_research_page")._select(&"dashing"))
			_at(3.8, "shot", "research_dash_mk2")
			_at(3.9, "call", func(): _main.get_node("SceneRoot").get_child(-1).get("_research_page")._select(&"wall_jumps"))
			_at(4.4, "shot", "research_wall_jumps")
			_at(4.5, "call", func(): _main.get_node("SceneRoot").get_child(-1).get("_research_page")._select(&"sliding"))
			_at(5.0, "shot", "research_sliding")
			_at(5.2, "quit")
		"aim_stability":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func(): _equip(["shotgun_mk1"]))
			_at(2.0, "mouse", Vector2(1000, 300))
			_at(2.5, "call", func(): _aim_samples.clear(); _aim_sampling = true)
			for i in range(4):
				_at(2.6 + i * 0.8, "press", "p1_shoot")
				_at(2.62 + i * 0.8, "release", "p1_shoot")
			_at(5.8, "call", func():
				_aim_sampling = false
				var lo: Vector2 = Vector2(INF, INF)
				var hi: Vector2 = Vector2(-INF, -INF)
				for v in _aim_samples:
					lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
					hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
				print("AIM samples=%d spread x=%.1f y=%.1f" % [_aim_samples.size(), hi.x - lo.x, hi.y - lo.y]))
			_at(6.0, "quit")
		"sell_test":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true); root.get_node("UserSettings").set_value(&"progress_bot_world", "verdant"))
			_at(0.3, "call", func(): _main._on_bot_requested(1))
			_at(2.0, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(3.0, "call", func():
				root.get_node("ExtensionInventory").add_all_definitions_for_local()
				root.get_node("ArmorInventory").add_all_definitions_for_local()
				root.get_node("RoundRewardInventory").prepare_for_round(7)
				_main.get_node("SceneRoot").get_child(-1)._set_page(-1)
				_sell_log("start"))
			_at(3.6, "call", func(): _lo_mouse_to_tile("heavy_barrel_mk1", Vector2.ZERO))
			_at(3.8, "call", func(): _lo_press(true))
			_at(3.85, "call", func(): _lo_mouse_to_tile("heavy_barrel_mk1", Vector2(14, 10)))
			_at(3.9, "call", func(): _lo_mouse_to(_recycler_center() + Vector2(-60, -40)))
			_at(4.1, "shot", "sell_drag_near")
			_at(4.15, "call", func(): _lo_mouse_to(_recycler_center()))
			_at(4.35, "shot", "sell_drag_over")
			_at(4.4, "call", func(): _lo_press(false))
			_at(4.6, "call", func(): _sell_log("after selling heavy barrel"))
			_at(4.65, "shot", "sell_done")
			_at(4.8, "call", func(): _lo_mouse_to(_offer_center()))
			_at(5.0, "call", func(): _lo_press(true))
			_at(5.05, "call", func(): _lo_mouse_to(_offer_center() + Vector2(10, 10)))
			_at(5.1, "call", func(): _lo_mouse_to(_recycler_center()))
			_at(5.3, "shot", "offer_drag_blocked")
			_at(5.35, "call", func(): _lo_press(false))
			_at(5.5, "call", func(): _sell_log("after offer without research"))
			_at(5.6, "call", func(): root.get_node("ResearchManager")._local_marks[&"recycling"] = 1; _sell_log("research set"))
			_at(5.7, "call", func(): _lo_mouse_to(_offer_center()))
			_at(5.9, "call", func(): _lo_press(true))
			_at(5.95, "call", func(): _lo_mouse_to(_offer_center() + Vector2(10, 10)))
			_at(6.0, "call", func(): _lo_mouse_to(_recycler_center()))
			_at(6.2, "shot", "offer_drag_ok")
			_at(6.25, "call", func(): _lo_press(false))
			_at(6.45, "call", func(): _sell_log("after offer with research"))
			_at(6.6, "quit")
		"sell_equipped":
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true))
			_at(0.3, "call", func(): _main._on_bot_requested(1))
			_at(2.0, "call", func():
				var inv = root.get_node("ExtensionInventory")
				var rri = root.get_node("RoundRewardInventory")
				var arm = root.get_node("ArmorInventory")
				inv.add_all_definitions_for_local()
				arm.add_all_definitions_for_local()
				var item = null
				for it in inv.get_inventory_for_local():
					if str(it.get_definition_id()) == "sniper_barrel_mk1":
						item = it
				inv.equip_item_for_local(item)
				print("EQ before: ", inv.get_equipped_item_for_local(&"front") != null, " coins=", root.get_node("OnlineMatch").get_local_coin_balance(), " inv=", inv.get_inventory_for_local().size())
				var refund: int = rri.sell_item(item)
				print("EQ after: refund=", refund, " equipped=", inv.get_equipped_item_for_local(&"front"), " coins=", root.get_node("OnlineMatch").get_local_coin_balance(), " inv=", inv.get_inventory_for_local().size(), " still_owned=", inv.get_inventory_for_local().has(item))
				var armor = arm.inventory[0]
				arm.equip_item(armor)
				var cat = armor.category
				var r2: int = rri.sell_item(armor)
				print("ARMOR sold refund=", r2, " equipped=", arm.get_equipped_item(cat), " owned=", arm.inventory.has(armor)))
			_at(2.5, "quit")
		"explosive":
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func(): _equip(["explosive_bullet_mk1"]))
			_at(1.6, "mouse", Vector2(470, 470))
			_at(2.0, "press", "p1_shoot")
			_at(2.05, "release", "p1_shoot")
			for i in range(8):
				_at(2.15 + i * 0.05, "shot", "explo_%02d" % i)
			_at(3.0, "call", func(): _equip(["grenades_mk1"]))
			_at(3.6, "press", "p1_shoot")
			_at(3.65, "release", "p1_shoot")
			for i in range(10):
				_at(3.8 + i * 0.1, "shot", "gren_%02d" % i)
			_at(5.0, "quit")
		"time_probe":
			# Time Control Mk I in a bot duel: P2 is driven by the p2 keys so its run speed can be measured, P1
			# casts with the real key. Measures run and projectile speed before, during and after the slow,
			# and checks the refusals (round intro, cooldown). Prints TIME_PROBE lines and PASS/FAIL checks.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant"))
			_at(0.3, "call", func():
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(1.0, "call", func():
				root.get_node("ResearchManager")._local_marks["time_control"] = 1
				var g = _stress_game()
				var p2 = g.get_player_by_slot(2)
				p2.configure_local_control(2, &"p2_move_left", &"p2_move_right", &"p2_jump", &"p2_shoot", &"p2_block", false)
				p2.time_control_action = &"")
			_at(1.2, "key_down", "p1_time_control")
			_at(1.3, "key_up", "p1_time_control")
			_at(1.4, "call", func(): _tp_check("cast refused during intro", not TimeFlow.active and _stress_game().get_player_by_slot(1).get_time_control_cooldown_left() == 0.0))
			# Baseline (t 4-5), slowed (t 6.2-7), restored (t 9.8-10.6).
			for phase in [["normal", 4.0], ["slowed", 6.2], ["after", 9.8]]:
				var tag: String = phase[0]
				var t0: float = phase[1]
				_at(t0, "call", func(): _tp_reset_positions())
				_at(t0 + 0.1, "press", "p2_move_left")
				_at(t0 + 0.1, "press", "p1_move_right")
				_at(t0 + 0.1, "call", func():
					_tp_spawn_round(2, Vector2(-200, -140), tag + "_p2round")
					_tp_spawn_round(1, Vector2(-200, -200), tag + "_p1round"))
				_at(t0 + 0.3, "call", func(): _tp_mark(tag))
				_at(t0 + 0.5, "call", func(): _tp_measure(tag))
				_at(t0 + 0.55, "release", "p2_move_left")
				_at(t0 + 0.55, "release", "p1_move_right")
			_at(5.8, "key_down", "p1_time_control")
			_at(5.95, "key_up", "p1_time_control")
			_at(6.05, "call", func():
				var g = _stress_game()
				_tp_check("cast went through", TimeFlow.active and g.get_player_by_slot(1).get_time_control_cooldown_left() > 30.0)
				_tp_check("caster keeps normal time", g.get_player_by_slot(1).time_scale == 1.0))
			_at(6.12, "shot", "time_0_cast")
			_at(6.5, "shot", "time_1_slowed")
			_at(7.4, "shot", "time_2_slowed")
			_at(7.1, "key_down", "p1_time_control")
			_at(7.25, "key_up", "p1_time_control")
			_at(7.35, "call", func():
				var left: float = _stress_game().get_player_by_slot(1).get_time_control_cooldown_left()
				_tp_check("recast refused on cooldown (%.1f s left)" % left, left < 34.0 and left > 30.0))
			_at(8.7, "shot", "time_3_late")
			_at(9.25, "shot", "time_4_release")
			_at(9.6, "call", func(): _tp_check("slow wore off", not TimeFlow.active and _stress_game().get_player_by_slot(2).time_scale == 1.0))
			# The other way round: the opponent casts, the local player is the slowed one (full-screen grade).
			_at(10.7, "call", func():
				root.get_node("ResearchManager")._remote_marks_by_player[2] = {"time_control": 1}
				var g = _stress_game()
				_tp_check("opponent's cast slows the local player", g.request_time_control(g.get_player_by_slot(2)) and g.get_player_by_slot(1).is_time_slowed()))
			_at(11.4, "shot", "time_5_self_slowed")
			_at(11.5, "call", func(): _tp_report())
			_at(11.6, "quit")
		"time_freeze":
			# Time Control Mk III: the opponent and their rounds stop dead for 1.5 s, then run slow. Checks the
			# hang, the blocked inputs, the damage cap (35% of max health, never the last point) and that nobody
			# casts while the kill banner is up.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_bot_world", "verdant"))
			_at(0.3, "call", func():
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(1.0, "call", func():
				root.get_node("ResearchManager")._local_marks["time_control"] = 3
				var p2 = _stress_game().get_player_by_slot(2)
				p2.configure_local_control(2, &"p2_move_left", &"p2_move_right", &"p2_jump", &"p2_shoot", &"p2_block", false)
				p2.time_control_action = &"")
			_at(4.0, "call", func(): _tp_reset_positions())
			_at(4.1, "call", func(): _tp_spawn_round(2, Vector2(-200, -140), "freeze_p2round"))
			_at(4.3, "key_down", "p1_time_control")
			_at(4.45, "key_up", "p1_time_control")
			_at(4.5, "press", "p2_move_left")
			_at(4.6, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				_tp_check("Mk III freezes the opponent", p2.is_time_frozen())
				_tp_marks["freeze"] = {"round": _tp_rounds["freeze_p2round"].global_position, "p2": p2.global_position})
			_at(4.7, "shot", "freeze_0")
			_at(4.8, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				for i in range(3):
					p2.apply_incoming_damage(40, 1, p2.global_position + Vector2(-60, 0))
				_tp_check("frozen player loses at most 35%% (health %d)" % p2.health_component.health, p2.health_component.health == 65))
			_at(5.5, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				var m: Dictionary = _tp_marks["freeze"]
				var round_moved: float = (_tp_rounds["freeze_p2round"].global_position - (m["round"] as Vector2)).length()
				var p2_moved: float = (p2.global_position - (m["p2"] as Vector2)).length()
				print("TIME_PROBE frozen 0.9 s: round moved %.2f px, P2 moved %.2f px" % [round_moved, p2_moved])
				_tp_check("frozen round hangs in the air", round_moved < 0.5)
				_tp_check("frozen player cannot move", p2_moved < 0.5))
			_at(5.55, "release", "p2_move_left")
			_at(5.6, "shot", "freeze_1")
			_at(6.3, "call", func():
				var p2 = _stress_game().get_player_by_slot(2)
				_tp_check("freeze ends into the slow", not p2.is_time_frozen() and p2.is_time_slowed())
				_tp_marks["thaw"] = _tp_rounds["freeze_p2round"].global_position.x)
			_at(6.5, "call", func():
				var speed: float = (_tp_rounds["freeze_p2round"].global_position.x - float(_tp_marks["thaw"])) / 0.2
				_tp_check("round flies on slowed after the freeze (%.0f px/s)" % speed, absf(speed - 315.0) < 25.0))
			_at(6.55, "shot", "freeze_2")
			# The last point: a fresh freeze on a nearly dead player.
			_at(10.5, "call", func():
				var g = _stress_game()
				var p1 = g.get_player_by_slot(1)
				var p2 = g.get_player_by_slot(2)
				p1._time_control_cooldown = 0.0
				p2.health_component.health = 10
				_tp_check("second cast", g.request_time_control(p1))
				p2.apply_incoming_damage(60, 1, p2.global_position)
				_tp_check("a freeze never takes the last point (health %d)" % p2.health_component.health, p2.health_component.health == 1 and not p2.is_eliminated()))
			_at(12.5, "call", func():
				var g = _stress_game()
				var p1 = g.get_player_by_slot(1)
				var p2 = g.get_player_by_slot(2)
				_tp_check("cap lifts when the freeze ends", p2.health_component.damage_floor == 0)
				p2.apply_incoming_damage(60, 1, p2.global_position)
				p1._time_control_cooldown = 0.0
				_tp_check("no cast while the kill banner is up", p2.is_eliminated() and not g.request_time_control(p1)))
			_at(12.7, "call", func(): _tp_report())
			_at(12.8, "quit")
		"time_bot":
			# Hard bot with Time Control Mk III: it casts when it is low and the player is reloading, and backs
			# off when the player slows it.
			_at(0.1, "call", func():
				root.get_node("UserSettings").set_value(&"progress_bot_world", "verdant")
				root.get_node("UserSettings").set_value(&"gameplay_bot_difficulty", 2))
			_at(0.3, "call", func():
				root.get_node("NetworkSession").start_bot_duel()
				_main.start_game())
			_at(3.5, "call", func():
				var g = _stress_game()
				_tp_check("hard bot has Time Control Mk III", root.get_node("ResearchManager").get_time_control_mark(2) == 3)
				_tp_reset_positions()
				g.get_player_by_slot(2).health_component.health = 30
				g.get_player_by_slot(1).get_gun()._start_reload())
			for i in range(123):
				_at(3.6 + i * 0.1, "call", func():
					var g = _stress_game()
					var p1 = g.get_player_by_slot(1)
					var p2 = g.get_player_by_slot(2)
					# Keep the fight going: the probe is about the decision, not who wins.
					p1.health_component.health = p1.health_component.max_health
					if i < 80:
						p2.health_component.health = 30
					if i % 10 == 0 and i < 80:
						print("TIME_PROBE bot t=%.1f vis=%.2f reloading=%s intro=%s elim=%s/%s can_cast=%s" % [_time, p2.ai_brain._visible_time, p1.get_gun().is_reloading(), g.is_round_intro_running(), p1.is_eliminated(), p2.is_eliminated(), p2.can_cast_time_control()])
					if not _tp_marks.has("bot_cast") and p1.is_time_slowed():
						_tp_marks["bot_cast"] = _time
						print("TIME_PROBE bot cast after %.1f s" % (_time - 3.5)))
			_at(11.5, "call", func(): _tp_check("low bot casts once it sees the player", _tp_marks.has("bot_cast")))
			_at(14.0, "call", func():
				var g = _stress_game()
				root.get_node("ResearchManager")._local_marks["time_control"] = 1
				var p1 = g.get_player_by_slot(1)
				var p2 = g.get_player_by_slot(2)
				p1.health_component.health = p1.health_component.max_health
				p2.health_component.health = p2.health_component.max_health
				p1._time_control_cooldown = 0.0
				p1._clear_time_slow()
				p2._clear_time_slow()
				p2._time_control_cooldown = 99.0
				_tp_reset_positions()
				# On the right-hand flat, with about 95 px of floor behind the bot to back off over.
				p2.global_position.x -= 80.0
				_tp_marks["gap"] = absf(p2.global_position.x - p1.global_position.x)
				_tp_check("player slows the bot", g.request_time_control(p1)))
			_at(15.8, "call", func():
				var g = _stress_game()
				var gap: float = absf(g.get_player_by_slot(2).global_position.x - g.get_player_by_slot(1).global_position.x)
				print("TIME_PROBE slowed bot gap %.0f -> %.0f px" % [float(_tp_marks["gap"]), gap])
				_tp_check("slowed bot backs off", gap > float(_tp_marks["gap"]) + 25.0))
			_at(15.9, "call", func(): _tp_report())
			_at(16.0, "quit")
		"time_online":
			# Time Control's online path without Steam (sends are no-ops): the sandbox is flipped into a hosted
			# set with P2 as the remote peer, then into a client; the time module gets the packets a peer sends.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func():
				var g = _stress_game()
				var session = root.get_node("NetworkSession")
				session.mode = &"host"
				session._match_active = true
				session.local_player_slot = 1
				root.get_node("OnlineMatch")._reset_current_set_stats()
				root.get_node("OnlineMatch").phase = &"playing_set"
				g.get_player_by_slot(2).configure_remote_control(2)
				root.get_node("ResearchManager")._local_marks["time_control"] = 3
				root.get_node("ResearchManager")._remote_marks_by_player[2] = {"time_control": 3}
				g._game_sync.setup(g)
				g.get_player_by_slot(2).reset_network_state_to_current_transform())
			# Host: the client asks; the host freezes its own player and starts the client's cooldown.
			_at(2.0, "call", func():
				var g = _stress_game()
				_time_packet(&"time_cast_request", 2, {})
				_tp_check("host casts the client's request", g.get_player_by_slot(1).is_time_frozen() and g.get_player_by_slot(2).get_time_control_cooldown_left() > 20.0)
				var snapshot: Dictionary = g._game_sync.get_module(&"time").build_snapshot()
				_tp_check("host snapshot carries the slow", (snapshot.get("players", {}) as Dictionary).has(1)))
			_at(2.1, "call", func():
				var g = _stress_game()
				for slot in [1, 2]:
					g.get_player_by_slot(slot).reset_time_control_state()
					g.get_player_by_slot(slot)._time_control_cooldown = 0.0
				_time_packet(&"time_cast_request", 1, {})
				_tp_check("spoofed request (claims the host's slot) ignored", not g.get_player_by_slot(2).is_time_slowed() and not g.get_player_by_slot(1).is_time_slowed()))
			# Host's own cast: the client's copy and its rounds (authoritative here) freeze.
			_at(2.3, "call", func():
				var g = _stress_game()
				_tp_spawn_round(2, Vector2(-200, -140), "online_round")
				_tp_check("host's own cast", g.request_time_control(g.get_player_by_slot(1)))
				_tp_marks["online_cast"] = {"caster": 2, "targets": [1], "scale": 0.35, "duration": 3.0, "freeze": 1.5, "cooldown": 26.0})
			_at(2.8, "call", func(): _tp_marks["online_round_at"] = _tp_rounds["online_round"].global_position)
			_at(3.3, "call", func(): _tp_check("client's round frozen on the host", _tp_rounds["online_round"].global_position.distance_to(_tp_marks["online_round_at"]) < 0.5))
			# Kill banner: the set stops, every slow ends on both sides and no cast is accepted. All in one frame,
			# since the host's match flow would move a faked phase on by itself.
			_at(3.5, "call", func():
				var g = _stress_game()
				var online_match = root.get_node("OnlineMatch")
				online_match.phase = &"kill_banner"
				g._game_sync.get_module(&"time").physics_sync_tick(0.016)
				_tp_check("phase change ends the slow", not g.get_player_by_slot(2).is_time_slowed() and g.get_player_by_slot(2).time_scale == 1.0)
				g.get_player_by_slot(2)._time_control_cooldown = 0.0
				_time_packet(&"time_cast_request", 2, {})
				_tp_check("request during the kill banner ignored", not g.get_player_by_slot(1).is_time_slowed() and g.get_player_by_slot(2).get_time_control_cooldown_left() == 0.0)
				online_match.phase = &"playing_set")
			# Client: the host's cast freezes the client's own player, which simulates itself frozen.
			_at(4.0, "call", func():
				var g = _stress_game()
				root.get_node("NetworkSession").mode = &"client"
				root.get_node("OnlineMatch").phase = &"playing_set"
				for slot in [1, 2]:
					g.get_player_by_slot(slot).reset_time_control_state()
					g.get_player_by_slot(slot)._time_control_cooldown = 0.0
				_time_packet(&"time_cast", 2, _tp_marks["online_cast"])
				var p1 = g.get_player_by_slot(1)
				_tp_check("client sees itself frozen", p1.is_time_frozen() and g.get_player_by_slot(2).get_time_control_cooldown_left() > 20.0)
				_tp_marks["client_p1"] = p1.global_position)
			_at(4.05, "press", "p1_move_right")
			_at(4.6, "call", func():
				var g = _stress_game()
				var p1 = g.get_player_by_slot(1)
				_tp_check("frozen client cannot move", p1.global_position.distance_to(_tp_marks["client_p1"]) < 0.5)
				# A frozen round mirrored from the host takes the host's spot outright.
				var projectiles = g._game_sync.get_module(&"projectile")
				projectiles._apply_projectile_spawn({"net_id": 9001, "owner_slot": 1, "spawn_position": p1.global_position + Vector2(-150, -150), "direction": Vector2.RIGHT, "projectile": {"muzzle_speed": 900.0, "gravity": 0.0, "max_distance": 100000.0}}))
			_at(4.7, "call", func():
				var g = _stress_game()
				var spot: Vector2 = g.get_player_by_slot(1).global_position + Vector2(-120, -150)
				g._game_sync.get_module(&"projectile").apply_snapshot({"projectiles": [{"net_id": 9001, "position": spot, "velocity": Vector2(900, 0), "rotation": 0.0}]})
				_tp_marks["frozen_spot"] = spot)
			_at(5.0, "call", func():
				var g = _stress_game()
				var shot = g._game_sync.get_module(&"projectile")._projectiles.get(9001, null)
				_tp_check("frozen round lines up with the host", shot != null and shot.global_position.distance_to(_tp_marks["frozen_spot"]) < 0.5))
			# After the freeze: the client runs slowed, and its snapshot reports real speed.
			_at(6.0, "call", func():
				var p1 = _stress_game().get_player_by_slot(1)
				var snap: Dictionary = _stress_game()._game_sync.get_module(&"player")._build_player_snapshot(p1)
				var sent: Vector2 = snap["velocity"]
				print("TIME_PROBE slowed client: own velocity %s, sent %s" % [p1.velocity.round(), sent.round()])
				_tp_check("snapshot sends real-time velocity", p1.is_time_slowed() and absf(sent.x - p1.velocity.x * p1.time_scale) < 1.0 and absf(sent.x) < absf(p1.velocity.x)))
			_at(6.1, "release", "p1_move_right")
			# The host's snapshot moves a drifting timer, leaves a close one alone, ends a stale slow.
			_at(6.2, "call", func():
				var p1 = _stress_game().get_player_by_slot(1)
				var time_sync = _stress_game()._game_sync.get_module(&"time")
				var before: float = p1.get_time_slow_left()
				time_sync.apply_snapshot({"players": {1: {"slow": before - 0.1, "freeze": 0.0, "scale": 0.35, "cooldown": 0.0}}})
				_tp_check("small drift left alone", is_equal_approx(p1.get_time_slow_left(), before))
				time_sync.apply_snapshot({"players": {1: {"slow": 0.6, "freeze": 0.0, "scale": 0.35, "cooldown": 0.0}}})
				_tp_check("large drift corrected (%.2f s left)" % p1.get_time_slow_left(), absf(p1.get_time_slow_left() - 0.6) < 0.05)
				time_sync.apply_snapshot({"players": {}}))
			_at(6.6, "call", func(): _tp_check("stale slow ends on the host's word", not _stress_game().get_player_by_slot(1).is_time_slowed()))
			# A cast arriving after a phase change is dropped.
			_at(6.8, "call", func():
				var g = _stress_game()
				root.get_node("OnlineMatch").phase = &"intermission"
				_time_packet(&"time_cast", 2, _tp_marks["online_cast"])
				_tp_check("late cast during intermission ignored", not g.get_player_by_slot(1).is_time_slowed()))
			_at(7.0, "call", func():
				var session = root.get_node("NetworkSession")
				session._match_active = false
				session.mode = &"training"
				root.get_node("OnlineMatch").phase = &"playing_set"
				_tp_report())
			_at(7.1, "quit")
		"killcam_flow":
			# The kill cam end to end, headless. Set flow (shop bot duel): a plain mid-set kill (no replay), a
			# highlight (the victim slowed by Time Control), a set-winning kill skipped with ui_cancel. A
			# first-to-5 duel: Easy bot refused / allowed, setting Off and Final only, the match-winning replay
			# with its hold (a late skip ignored once the banner is over). Kill names from notes as the hit sites
			# leave them. The sandbox (never). Online without Steam: the host names the kill and broadcasts it,
			# the client replays the host's kill from its own record. Prints KILLCAM PASS/FAIL lines.
			_at(0.1, "call", func():
				var settings = root.get_node("UserSettings")
				settings.set_value(&"progress_bot_world", "verdant")
				settings.set_value(&"gameplay_kill_cam", 2)
				settings.set_value(&"gameplay_kill_cam_easy_bots", false)
				settings.set_value(&"gameplay_bot_difficulty", 1)
				settings.set_value(&"gameplay_bot_phase_shop", true)
				root.get_node("OnlineMatch").phase_changed.connect(_kc_on_phase)
				_hooks.append(_kc_watch))
			_at(0.3, "call", func(): _main.start_bot_match())
			_at(1.2, "call", func(): _kc_calm_bot())
			# 1) Set flow, plain mid-set kill: no replay.
			_at(3.4, "call", func(): _kc_kill(1, 2))
			_at(3.9, "call", func():
				var d: Dictionary = _kc_cam().last_decision
				_kc_check("plain mid-set kill: no replay", d.get("played", true) == false and d.get("reason", "") == "plain kill", str(d)))
			_at(5.6, "call", func(): _kc_banner_check("plain kill"))
			# 2) A highlight mid-set: P1 slowed by Time Control and finished.
			_at(6.2, "call", func():
				_kc_calm_bot()
				_p1().apply_time_slow(0.35, 3.0)
				_kc_kill(2, 1))
			_at(6.75, "call", func():
				var d: Dictionary = _kc_cam().last_decision
				_kc_check("slowed victim: highlight replay plays", _kc_cam().is_playing() and str(d.get("label", "")).contains("slow time"), str(d.get("label", "")))
				_kc_check("live fighters hidden, puppets shown", not _p1().visible and not _stress_game().get_player_by_slot(2).visible and _kc_cam().get_node("ReplayFighter2").visible))
			_at(8.6, "call", func():
				_kc_check("offline the replay slows the world (lowest time_scale %.2f)" % float(_kc_marks.get("min_scale", 1.0)), float(_kc_marks.get("min_scale", 1.0)) < 0.7)
				_kc_banner_check("highlight"))
			# 3) The set-winning kill (P1's second), skipped.
			_at(9.6, "call", func():
				_kc_calm_bot()
				_kc_kill(1, 2))
			_at(10.15, "call", func(): _kc_check("set-winning kill plays", _kc_cam().is_playing() and int(_kc_cam().last_decision.get("tier", -1)) == 1, str(_kc_cam().last_decision.get("label", ""))))
			_at(10.2, "action", "ui_cancel")
			_at(10.3, "call", func():
				var g = _stress_game()
				_kc_check("skip ends the replay", not _kc_cam().is_playing() and _kc_cam().last_decision.get("skipped", false) == true)
				_kc_check("skip restores time_scale exactly (%.3f)" % Engine.time_scale, Engine.time_scale == 1.0 and not root.get_node("GameJuice").is_time_scale_held())
				_kc_check("skip gives the world back", g.get_player_by_slot(1).visible and g.get_projectiles_root().visible and not g.get_player_by_slot(2).visible and not root.get_node("AudioDirector").world_muted)
				_kc_check("skip leaves the pause menu closed", not paused))
			# 4) First-to-5 duel against an Easy bot.
			_at(12.5, "call", func():
				var settings = root.get_node("UserSettings")
				settings.set_value(&"gameplay_bot_phase_shop", false)
				settings.set_value(&"gameplay_bot_difficulty", 0)
				_main.start_bot_match())
			_at(13.4, "call", func(): _kc_calm_bot())
			_at(15.6, "call", func(): _kc_kill(1, 2))
			_at(16.0, "call", func(): _kc_check("Easy bot: no replay by default", _kc_cam().last_decision.get("reason", "") == "easy bot", str(_kc_cam().last_decision)))
			_at(17.8, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_kill_cam_easy_bots", true)
				_kc_calm_bot()
				_kc_kill(1, 2))
			_at(18.3, "call", func(): _kc_check("Easy bot allowed: a round kill replays", _kc_cam().is_playing() and int(_kc_cam().last_decision.get("tier", -1)) == 0))
			_at(20.4, "call", func():
				_kc_respawn_check("round kill")
				root.get_node("UserSettings").set_value(&"gameplay_kill_cam", 0)
				_kc_calm_bot()
				_kc_kill(1, 2))
			_at(20.9, "call", func(): _kc_check("setting Off: no replay", not _kc_cam().is_playing() and _kc_cam().last_decision.get("reason", "") == "off"))
			_at(23.0, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_kill_cam", 1)
				_kc_calm_bot()
				_kc_kill(1, 2))
			_at(23.5, "call", func(): _kc_check("Final kills only: round kill skipped", not _kc_cam().is_playing() and _kc_cam().last_decision.get("reason", "") == "final kills only"))
			# Kill names, from notes as the hit sites leave them.
			_at(24.0, "call", func(): _kc_label_checks())
			# 5) The match-winning kill (P1's fifth point): full replay with a hold, running on behind the results.
			_at(25.6, "call", func():
				_kc_calm_bot()
				_kc_marks["late_skip"] = true
				_kc_kill(1, 2))
			_at(26.1, "call", func(): _kc_check("match-winning kill plays in Final-only mode", _kc_cam().is_playing() and int(_kc_cam().last_decision.get("tier", -1)) == 2))
			_at(31.5, "call", func():
				_kc_check("match replay ignored a late skip", _kc_marks.get("late_skip_result", "") == "kept playing", str(_kc_marks.get("late_skip_result", "none")))
				_kc_check("match replay ended by itself after its hold", not _kc_cam().is_playing() and Engine.time_scale == 1.0)
				var runs: Array = _kc_marks.get("runs", [])
				var last: Dictionary = runs[-1] if not runs.is_empty() else {}
				_kc_check("match replay ran %.2f s (budget 3.4 + hold 0.9)" % float(last.get("seconds", -1.0)), float(last.get("seconds", 99.0)) <= 4.4 and float(last.get("seconds", 0.0)) >= 3.0))
			# 6) Never in the sandbox.
			_at(32.0, "call", func(): _main._on_sandbox_requested())
			_at(34.0, "call", func(): _kc_kill(1, 2))
			_at(34.6, "call", func():
				var kc = _kc_cam()
				_kc_check("sandbox: nothing recorded or replayed", kc != null and kc.get_recorder().frame_count() == 0 and kc.last_decision.is_empty() and not kc.is_playing()))
			# 7) Online without Steam, host side, from a first-to-5 duel flipped into a hosted set.
			_at(35.0, "call", func():
				var settings = root.get_node("UserSettings")
				settings.set_value(&"gameplay_kill_cam", 2)
				settings.set_value(&"gameplay_bot_difficulty", 1)
				_main.start_bot_match())
			_at(37.6, "call", func():
				var g = _stress_game()
				var session = root.get_node("NetworkSession")
				var online_match = root.get_node("OnlineMatch")
				session.mode = &"host"
				session._match_active = true
				session.local_player_slot = 1
				online_match._reset_current_set_stats()
				online_match.set_kills = {1: 0, 2: 0}
				online_match.match_points = {1: 0, 2: 0}
				online_match.phase = &"playing_set"
				g.get_player_by_slot(2).configure_remote_control(2)
				g._game_sync.setup(g)
				g.get_player_by_slot(2).reset_network_state_to_current_transform())
			_at(38.2, "call", func():
				var g = _stress_game()
				var p2 = g.get_player_by_slot(2)
				load("res://scenes/killcam/kill_log.gd").note_shove(p2, 1, &"slam")
				g._game_sync.get_module(&"combat").apply_hit(2, 1, 0, 999)
				var state: Dictionary = root.get_node("OnlineMatch").build_state()
				_kc_check("host names the kill and broadcasts it", root.get_node("OnlineMatch").phase == &"kill_banner" and str((state.get("last_kill", {}) as Dictionary).get("label", "")) == "Slam", str(state.get("last_kill", {}))))
			_at(39.2, "call", func():
				_kc_check("host replays its own kill", _kc_cam().is_playing() and str(_kc_cam().last_decision.get("label", "")) == "Slam")
				_kc_check("online the world keeps real time (time_scale %.2f)" % Engine.time_scale, Engine.time_scale == 1.0))
			_at(41.1, "call", func(): _kc_banner_check("host"))
			# Client side: the host's kill arrives in the match state; the client replays it from its own record.
			_at(41.4, "call", func():
				root.get_node("NetworkSession").mode = &"client"
				_p1().health_component.damage(999))
			_at(41.45, "call", func():
				root.get_node("OnlineMatch")._apply_state({"phase": "kill_banner", "last_winner_slot": 2, "set_kills": {1: 0, 2: 2}, "match_points": {1: 0, 2: 1},
					"last_kill": {"label": "Ricochet · Bouncy Bullets MK III", "highlight": true, "victim": 1, "killer": 2}})
				_kc_marks["client_banner_frame"] = _kc_frames)
			_at(42.45, "call", func(): _kc_check("client replays the host's kill under the host's name", _kc_cam().is_playing() and str(_kc_cam().last_decision.get("label", "")) == "Ricochet · Bouncy Bullets MK III" and int(_kc_cam().last_decision.get("tier", -1)) == 1))
			_at(44.2, "call", func():
				var runs: Array = _kc_marks.get("runs", [])
				var last: Dictionary = runs[-1] if not runs.is_empty() else {}
				var after: float = (float(last.get("end_frame", 1e9)) - float(_kc_marks["client_banner_frame"])) / 60.0
				_kc_check("client replay over inside the banner (%.2f s after the state)" % after, not _kc_cam().is_playing() and after <= 2.5)
				root.get_node("OnlineMatch")._apply_state({"phase": "playing_set", "set_kills": {1: 0, 2: 0}}))
			_at(44.6, "call", func():
				var session = root.get_node("NetworkSession")
				session._match_active = false
				session.mode = &"bot"
				root.get_node("OnlineMatch").phase = &"locker"
				_kc_report())
			_at(44.8, "quit")
		"killcam_cost":
			# What the kill cam costs during a round: record() timed directly, and the frame time of a hard-bot
			# duel (kill cam Off, so no replays) with the idle puppets present, freed, and present again.
			_at(0.1, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_kill_cam", 0)
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", false))
			_at(0.3, "call", func(): _main.start_bot_match())
			_at(3.0, "call", func():
				_stress_game().get_player_by_slot(1).configure_ai_control(1, 2)
				var kc = _kc_cam()
				var g = _stress_game()
				var start: int = Time.get_ticks_usec()
				for i in range(2000):
					kc.get_recorder().record(0.0, kc._fighters, g.get_projectiles_root())
				print("KC_COST record() %.2f us per frame" % (float(Time.get_ticks_usec() - start) / 2000.0))
				_hooks.append(_kc_cost_tick))
			_at(13.0, "call", func(): _kc_cost_report("puppets idle"); for p in _kc_cam()._puppets: p.visible = false)
			_at(13.05, "call", func():
				for p in _kc_cam()._puppets: p.get_parent().remove_child(p))
			_at(23.0, "call", func(): _kc_cost_report("puppets removed"); for p in _kc_cam()._puppets: _kc_cam().add_child(p))
			_at(33.0, "call", func(): _kc_cost_report("puppets idle again"))
			_at(33.2, "quit")
		"ko_armor":
			# A fighter in full armor is knocked out: vest and boots go with the body, shield and gun fly off.
			_at(0.1, "call", func():
				var settings = root.get_node("UserSettings")
				settings.set_value(&"gameplay_kill_cam", 0)
				settings.set_value(&"gameplay_bot_phase_shop", false))
			_at(0.3, "call", func(): _main.start_bot_match())
			_at(1.0, "call", func():
				_kc_calm_bot()
				var armor = root.get_node("ArmorInventory")
				for piece in armor.get_reward_definitions():
					if str(piece.item_id) in ["frosty_shield_mk1", "stationary_armor_mk1", "jump_boots_mk1"]:
						armor.equip_for_player(2, piece.duplicate(true))
				_dash_spot = _build_test_floor(Vector2(380.0, 150.0), 760.0))
			for at in [1.2, 2.0, 2.4]:
				_at(at, "call", func(): _kc_place(620.0, 760.0))
			# Two notices are up when the point banner comes in: they step below it.
			_at(2.3, "call", func():
				for title in ["HIGH TIDE", "DEBRIEF"]:
					get_first_node_in_group(&"hud_toasts").push(title, "Low ground floods", Color(0.5, 0.92, 1.0), &""))
			_at(2.45, "shot", "ko_armor_before")
			_at(2.5, "call", func(): _kc_kill(1, 2))
			for i in range(12):
				_at(2.6 + i * 0.12, "shot", "ko_armor_%02d" % i)
			_at(4.2, "quit")
		"killcam_look":
			# A ricochet kill on a plain rig above Verdant (P1 Bouncy Bullets MK III bounces a round off the floor
			# into a parked P2), the replay shot frame by frame; a sniper kill across 650 px; the match-winning kill
			# with its hold behind the results.
			_at(0.1, "call", func():
				var settings = root.get_node("UserSettings")
				settings.set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
				settings.set_value(&"gameplay_kill_cam", 2)
				settings.set_value(&"gameplay_bot_difficulty", 1)
				settings.set_value(&"gameplay_bot_phase_shop", false)
				_hooks.append(_kc_watch))
			_at(0.3, "call", func(): _main.start_bot_match())
			_at(1.0, "call", func():
				_kc_calm_bot()
				_give_parts(1, "bouncy_bullets_mk1:3,sniper_barrel_mk1:2")
				_dash_spot = _build_test_floor(Vector2(380.0, 150.0), 760.0))
			# Placed well before the shot, so the recorded lead-up shows them standing there.
			for at in [1.2, 2.0, 2.8, 3.1]:
				_at(at, "call", func(): _kc_place(500.0, 820.0))
			_at(3.2, "call", func(): _kc_ricochet())
			for i in range(14):
				_at(3.4 + i * 0.12, "shot", "kc_ricochet_%02d" % i)
			for at in [5.7, 6.4, 7.2, 7.5]:
				_at(at, "call", func(): _kc_place(420.0, 1100.0))
			_at(7.6, "call", func(): _kc_sniper())
			for i in range(13):
				_at(7.75 + i * 0.12, "shot", "kc_sniper_%02d" % i)
			# The match-winning kill (P1 at match point): the full replay, then the hold on the winner behind
			# the results screen.
			_at(10.2, "call", func(): _stress_game()._offline_score[1] = 4)
			for at in [10.3, 11.0, 11.8, 12.1]:
				_at(at, "call", func(): _kc_place(560.0, 860.0))
			_at(12.2, "call", func(): _kc_kill(1, 2))
			for i in range(12):
				_at(12.5 + i * 0.3, "shot", "kc_match_%02d" % i)
			_at(16.4, "call", func(): _kc_report())
			_at(16.5, "quit")
		"time_sandbox":
			# Time Control in the sandbox: free to try, slows every dummy, nobody else.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(900, 400))
			_at(1.4, "key_down", "p1_time_control")
			_at(1.55, "key_up", "p1_time_control")
			_at(1.6, "press", "p1_shoot")
			_at(1.75, "release", "p1_shoot")
			_at(1.8, "call", func():
				var g = _stress_game()
				var slowed: int = 0
				var dummies: int = 0
				for node in g.get_tree().get_nodes_in_group(&"players"):
					if node.player_slot == 1:
						_tp_check("sandbox caster keeps normal time", node.time_scale == 1.0)
					else:
						dummies += 1
						if node.time_scale < 1.0:
							slowed += 1
				_tp_check("sandbox slows every dummy (%d/%d)" % [slowed, dummies], dummies > 0 and slowed == dummies))
			_at(1.9, "shot", "time_sandbox_0")
			_at(2.6, "shot", "time_sandbox_1")
			_at(5.0, "call", func(): _tp_check("sandbox slow wore off", not TimeFlow.active))
			_at(5.1, "call", func(): _tp_report())
			_at(5.2, "quit")
		"online_ui":
			_at(0.5, "call", func(): _main._show_locker_room())
			_at(2.0, "shot", "locker")
			_at(2.2, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(3.5, "shot", "intermission")
			_at(3.6, "quit")
		"terrain":
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func(): _freeze_camera(Vector2(1140, 400), 0.56))
			_at(2.4, "shot", "terrain_overview")
			var spots: Array = [Vector2(600, 560), Vector2(1000, 590), Vector2(1270, 590), Vector2(1700, 590), Vector2(140, 560), Vector2(2140, 560), Vector2(764, 470), Vector2(1140, 300), Vector2(1140, 680), Vector2(975, 400), Vector2(1516, 330)]
			for i in range(spots.size()):
				var spot: Vector2 = spots[i]
				_at(2.6 + i * 0.3, "call", func(): _freeze_camera(spot, 3.0))
				_at(2.8 + i * 0.3, "shot", "terrain_%02d" % i)
			_at(2.8 + spots.size() * 0.3 + 0.2, "quit")
		"loadout2":
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu").pause_game())
			_at(2.3, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_loadout_pressed())
			_at(2.4, "mouse", Vector2(640, 700))
			_at(3.4, "shot", "loadout_sandbox")
			_at(3.5, "call", func(): _equip(["laser_scope_mk1", "poison_rounds_mk1", "heavy_barrel_mk1"]))
			_at(3.9, "shot", "loadout_equipped")
			_at(4.0, "quit")
		"merge_look":
			# The merge band in the sandbox loadout: first without coins (inspector says why), then with.
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu").pause_game())
			_at(2.3, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_loadout_pressed())
			_at(3.0, "call", func():
				var inv = root.get_node("ExtensionInventory")
				var first = null
				for item in inv.get_inventory_for_player(1):
					if str(item.get_definition_id()) == "heavy_barrel_mk1" and item.mark == 1:
						first = item
				var twin = WeaponExtensionItem.create(first.definition, 64.0, 1)
				inv.add_item_for_player(1, twin)
				_merge_pair = [first, twin]
				root.get_node("OnlineMatch").coin_balances[1] = 0)
			_at(3.4, "call", func(): _loadout_page()._on_merge_requested(_merge_pair[0], _merge_pair[1]))
			_at(3.9, "shot", "merge_no_coins")
			_at(4.0, "call", func():
				root.get_node("OnlineMatch").coin_balances[1] = 99
				_loadout_page()._on_merge_requested(_merge_pair[0], _merge_pair[1]))
			_at(4.6, "shot", "merge_band")
			_at(4.65, "call", func(): _log_focus("merge"))
			_at(4.7, "call", func(): _loadout_page()._merge_dialog.confirm())
			_at(5.6, "shot", "merge_done")
			_at(5.7, "quit")
		"inter_full":
			# The intermission as it stands after three sets: builds on both sides, a stocked shop, owned parts with
			# a twin to merge, coins and earnings. Summary, loadout, a hovered offer, an owned part, a restock.
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				_main._on_bot_requested(1))
			_at(1.6, "call", func(): _fill_intermission())
			_at(2.0, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			for i in range(24):
				_at(2.2 + i * 0.4, "call", func(): root.get_node("InputDevice")._set_gamepad(false))
			_at(2.9, "shot", "full_summary_reveal")
			_at(6.0, "shot", "full_summary")
			_at(6.1, "call", func(): _lo_mouse_to(Vector2(560, 400)))
			_at(6.4, "shot", "full_summary_hover")
			_at(6.5, "call", func(): _lo_mouse_to(Vector2(640, 700)))
			_at(6.6, "call", func(): _main.get_node("SceneRoot").get_child(-1).call("_set_page", -1))
			_at(6.85, "shot", "full_loadout_deal")
			_at(8.2, "shot", "full_loadout")
			_at(8.3, "call", func(): _lo_mouse_to(_offer_center()))
			_at(8.7, "shot", "full_loadout_offer")
			_at(8.8, "call", func(): _lo_mouse_to_tile("sniper_barrel_mk1", Vector2.ZERO))
			_at(9.2, "shot", "full_loadout_owned")
			_at(9.3, "call", func(): _press_key(KEY_X))
			_at(9.5, "shot", "full_loadout_sell")
			_at(9.6, "call", func(): _sell_log("armed"); _press_key(KEY_X))
			_at(9.8, "call", func(): _sell_log("sold"))
			_at(9.9, "call", func(): _lo_mouse_to_tile("shotgun_mk1", Vector2.ZERO))
			_at(10.1, "call", func(): _press_key(KEY_M))
			_at(10.5, "shot", "full_loadout_merge")
			_at(10.6, "call", func():
				var page = _main.get_node("SceneRoot").get_child(-1).get("_loadout_page")
				print("MERGE BAND open=%s" % page.is_modal_open())
				page._merge_dialog.confirm())
			_at(10.8, "call", func(): print("MERGED barrel mark=%d coins=%d" % [root.get_node("ExtensionInventory").get_equipped_item_for_local(&"front").mark, root.get_node("OnlineMatch").get_local_coin_balance()]))
			_at(10.9, "call", func():
				var rewards = root.get_node_or_null("RoundRewardInventory")
				if rewards.has_method("restock"):
					var before: int = root.get_node("OnlineMatch").get_local_coin_balance()
					_main.get_node("SceneRoot").get_child(-1).get("_loadout_page")._on_restock_pressed()
					print("RESTOCK coins %d -> %d, next %d" % [before, root.get_node("OnlineMatch").get_local_coin_balance(), rewards.get_restock_cost()]))
			_at(12.0, "shot", "full_loadout_restocked")
			_at(12.1, "call", func(): _press_key(KEY_R))
			_at(12.4, "call", func(): print("AFTER READY phase=%s" % root.get_node("OnlineMatch").phase))
			_at(12.5, "quit")
		"inter_saved":
			# The loadout with every blueprint slot researched and two in use.
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				_main._on_bot_requested(1))
			_at(1.6, "call", func():
				_fill_intermission()
				root.get_node("ResearchManager")._local_marks[&"blueprint_storage"] = 3
				root.get_node("ResearchManager").research_changed.emit()
				root.get_node("RoundRewardInventory").move_to_saved(&"offer", 1, 0)
				root.get_node("RoundRewardInventory").move_to_saved(&"offer", 2, 1))
			_at(2.0, "call", func(): _main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(2.8, "call", func():
				root.get_node("InputDevice")._set_gamepad(false)
				_main.get_node("SceneRoot").get_child(-1).call("_set_page", -1))
			_at(4.2, "shot", "saved_loadout")
			_at(4.3, "quit")
		"hud_build":
			# The build strips over both player cards, with a part arriving.
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				_main._on_bot_requested(1))
			_at(1.5, "call", func():
				_give_parts(1, "shotgun_mk1:2,fire_rounds_mk1:1")
				_give_parts(2, "sniper_barrel_mk1:1,laser_scope_mk1:2,freeze_rounds_mk1:3"))
			_at(3.2, "shot", "hud_build_new")
			_at(7.5, "shot", "hud_build")
			_at(7.6, "quit")
		"loadout_inter":
			_at(0.3, "call", func():
				root.get_node("UserSettings").set_value(&"gameplay_bot_phase_shop", true)
				_main._on_bot_requested(1))
			_at(2.0, "call", func():
				var om = root.get_node("OnlineMatch")
				om.coin_balances[1] = 40
				_main.change_scene(_main.get_scene("res://scenes/menus/intermission_menu.tscn")))
			_at(4.5, "shot", "inter_summary")
			_at(4.6, "call", func(): _main.get_node("SceneRoot").get_child(-1).call("_set_page", -1))
			_at(5.4, "shot", "inter_loadout")
			_at(5.5, "quit")
		"armor_art":
			_at(0.3, "call", func(): _main.queue_free())
			_at(0.5, "call", func():
				var canvas: Control = Control.new()
				canvas.size = Vector2(1280, 720)
				_viewport.add_child(canvas)
				var armor = load("res://scenes/items/armor/armor_art.gd")
				var ids: Array = ["training_shield", "frosty_shield", "healing_shield", "pull_shield", "tactical_reload_shield", "scout_vest", "light_kevlar_vest", "arctic_jacket", "delayed_armor", "reflective_armor", "stationary_armor", "light_boots", "jump_boots", "adrenaline_boots", "chasing_boots", "escape_boots"]
				canvas.draw.connect(func():
					canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(0.07, 0.1, 0.11))
					for i in range(ids.size()):
						for mark in [1, 3]:
							var rect: Rect2 = Rect2(Vector2(20 + (i % 8) * 156, 20 + (i / 8) * 340 + (mark - 1) * 80), Vector2(140, 150))
							armor.draw_icon(canvas, rect, StringName(ids[i]), mark, {"team": Color(0.32, 0.67, 1.0), "flash": 0.3 if mark == 3 and i % 3 == 0 else 0.0, "desaturate": 0.5 if i % 4 == 1 else 0.0}))
				canvas.queue_redraw())
			_at(1.2, "shot", "armor_sheet")
			_at(1.3, "quit")
		"art":
			_at(0.3, "call", func(): _main.queue_free())
			_at(0.5, "call", func(): _build_art_sheet())
			_at(1.2, "shot", "art_sheet")
			_at(1.3, "quit")
		"lo_interact":
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu").pause_game())
			_at(2.3, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_loadout_pressed())
			_at(2.32, "shot", "open_a")
			_at(2.45, "shot", "open_b")
			_at(3.2, "call", func(): _lo_mouse_to_tile("laser_scope_mk1", Vector2.ZERO))
			_at(3.6, "shot", "hover_scope")
			_at(3.7, "call", func(): _lo_press(true))
			_at(3.75, "call", func(): _lo_mouse_to_tile("laser_scope_mk1", Vector2(12, -8)))
			_at(3.8, "call", func(): _lo_mouse_to_tile("laser_scope_mk1", Vector2(40, -30)))
			_at(3.9, "call", func(): _lo_mouse_to(Vector2(330, 260)))
			_at(4.1, "shot", "drag_mid")
			_at(4.2, "call", func(): _lo_mouse_to(Vector2(250, 160)))
			_at(4.45, "shot", "drag_over_gun")
			_at(4.5, "call", func(): _lo_press(false))
			_at(4.56, "shot", "drop_snap_a")
			_at(4.7, "shot", "drop_snap_b")
			_at(5.2, "shot", "after_drop")
			_at(5.3, "call", func(): _lo_mouse_to_tile("arctic_jacket_mk1", Vector2.ZERO))
			_at(5.5, "shot", "hover_armor")
			_at(5.55, "call", func(): _lo_press(true))
			_at(5.6, "call", func(): _lo_mouse_to_tile("arctic_jacket_mk1", Vector2(-20, -20)))
			_at(5.7, "call", func(): _lo_mouse_to(Vector2(1010, 150)))
			_at(5.95, "shot", "drag_armor")
			_at(6.0, "call", func(): _lo_press(false))
			_at(6.12, "shot", "armor_snap")
			_at(6.8, "shot", "armor_done")
			_at(6.9, "quit")
		"mars":
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "mars"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(820, 400))
			_at(3.0, "shot", "mars_game")
			_at(3.2, "call", func(): _freeze_camera(Vector2(1080, 400), 0.59))
			_at(3.5, "shot", "mars_overview")
			var mars_spots: Array = [Vector2(300, 470), Vector2(800, 600), Vector2(1080, 520), Vector2(1080, 300), Vector2(1800, 470)]
			for i in range(mars_spots.size()):
				var spot: Vector2 = mars_spots[i]
				_at(3.7 + i * 0.4, "call", func(): _freeze_camera(spot, 2.2))
				_at(3.95 + i * 0.4, "shot", "mars_close_%d" % i)
			_at(6.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(6.3, "quit")
		"tidewater", "rimefall":
			var world_id: String = _scenario
			var close_spots: Array = [Vector2(260, 440), Vector2(620, 520), Vector2(900, 560), Vector2(1110, 420), Vector2(1110, 620)]
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", world_id))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(820, 400))
			_at(3.0, "shot", "%s_game" % world_id)
			_at(3.2, "call", func(): _freeze_camera(Vector2(get_first_node_in_group(&"map_bounds").bounds.get_center().x, 420), 0.57))
			_at(3.5, "shot", "%s_overview" % world_id)
			for i in range(close_spots.size()):
				var spot: Vector2 = close_spots[i]
				_at(3.7 + i * 0.4, "call", func(): _freeze_camera(spot, 2.0))
				_at(3.95 + i * 0.4, "shot", "%s_close_%d" % [world_id, i])
			_at(6.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(6.3, "quit")
		"tide_play":
			# A flood with P1 standing in the courtyard: the warning, the rise lifting P1, swimming, a leap out.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "tidewater"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func(): _place_p1(Vector2(900, 630)))
			_at(2.2, "call", func(): _tide().skip_to_tide(false, true))
			_at(3.0, "shot", "tide_warning")
			for i in range(30):
				_at(2.4 + i * 0.4, "call", func():
					var p1 = _stress_game().get_player_by_slot(1)
					print("TIDE t=%.1f phase=%d level=%.0f forecast=%.0f p1=%s state=%s depth=%.0f" % [_time, _tide()._phase, WorldConditions.water_level, WorldConditions.water_forecast, p1.global_position.round(), p1._state_machine.current_state.name, p1.get_water_depth()]))
			_at(8.0, "shot", "tide_rising")
			_at(10.5, "shot", "tide_swim")
			_at(10.6, "press", "p1_move_left")
			_at(12.0, "press", "p1_jump")
			_at(12.3, "release", "p1_jump")
			_at(13.0, "release", "p1_move_left")
			_at(13.5, "shot", "tide_out")
			_at(13.6, "mouse", Vector2(900, 600))
			_at(13.7, "press", "p1_shoot")
			_at(13.75, "release", "p1_shoot")
			_at(14.0, "shot", "tide_round_in_water")
			_at(14.4, "call", func(): _tide().hold_flood(true))
			_at(15.5, "shot", "tide_spring")
			_at(16.0, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(16.1, "quit")
		"fx_close":
			# Combat feedback up close: P1 next to the sandbox dummy (the game's own camera: aiming goes through it,
			# so a frozen one shoots past the pointer; crop the frames instead). Frame-by-frame
			# shots of a round leaving the barrel and landing, of the kill, and of a round hitting the ground.
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func():
				var dummy = _stress_game()._dummy_players[0]
				_place_p1(dummy.global_position + Vector2(-190.0, -6.0)))
			# Rounds drop about 45 px over this distance: hold over.
			_at(1.9, "call", func(): _aim_at(_stress_game()._dummy_players[0].global_position + Vector2(0.0, -20.0)))
			_at(2.0, "press", "p1_shoot")
			for i in range(14):
				_at(2.0 + float(i + 1) / 60.0, "shot", "hit_%02d" % i)
			# The dummy takes 29 a round: the fourth one kills.
			_hooks.append(func():
				if _stress_game() == null or _stress_game()._dummy_players.is_empty():
					return
				var dummy = _stress_game()._dummy_players[0]
				var health: int = dummy.health_component.health
				if health != _fx_last_health:
					print("FX t=%.3f dummy health %d -> %d" % [_time, _fx_last_health, health])
					_fx_last_health = health)
			_at(2.6, "release", "p1_shoot")
			# One round from death, standing where it started: the next shot is the kill.
			_at(3.9, "call", func():
				var dummy = _stress_game()._dummy_players[0]
				dummy.health_component.health = 10
				_place_p1(dummy.global_position + Vector2(-190.0, -6.0)))
			_at(4.15, "call", func(): _aim_at(_stress_game()._dummy_players[0].global_position + Vector2(0.0, -20.0)))
			_at(4.2, "press", "p1_shoot")
			for i in range(30):
				_at(4.25 + float(i) / 60.0, "shot", "kill_%02d" % i)
			for i in range(8):
				_at(4.8 + float(i) / 10.0, "shot", "after_%02d" % i)
			_at(6.0, "release", "p1_shoot")
			_at(6.4, "call", func(): _aim_at(_p1().global_position + Vector2(90.0, 46.0)))
			_at(6.6, "press", "p1_shoot")
			_at(6.65, "release", "p1_shoot")
			for i in range(10):
				_at(6.6 + float(i + 1) / 60.0, "shot", "ground_%02d" % i)
			_at(7.2, "quit")
		"ground_fx":
			# What each world's ground throws up: a round into the ground beside P1, then a jump and its landing.
			# BF_WORLD picks the world; on Rimefall P1 stands on the lake, so the round bites into ice.
			var ground_world: String = OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "rimefall"
			_at(0.1, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", ground_world))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			if ground_world == "rimefall":
				_at(1.6, "call", func(): _place_p1(Vector2(800, 600)))
			_at(2.4, "call", func(): _aim_at(_p1().global_position + Vector2(110.0, 60.0)))
			_at(2.5, "press", "p1_shoot")
			_at(2.55, "release", "p1_shoot")
			for i in range(5):
				_at(2.5 + float(i * 2 + 6) / 60.0, "shot", "%s_shot_%d" % [ground_world, i])
			_at(3.2, "press", "p1_jump")
			_at(3.3, "release", "p1_jump")
			for i in range(8):
				_at(3.75 + float(i) / 20.0, "shot", "%s_land_%d" % [ground_world, i])
			_at(4.4, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(4.5, "quit")
		"shark_look":
			# The sharks at work, frame by frame: a held flood with P1 parked dry on the left gallery (so the
			# camera sits over the water) while the left shark patrols and turns (turn_NN, 8 a second), then P1
			# left floating until it is hunted (hunt_NN, 20 a second). Prints SHARK lines (states, both soak
			# timers, both health values, the left shark's place and speed); BF_SPRING=1 holds a spring tide.
			var shark_spring: bool = OS.has_environment("BF_SPRING")
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "tidewater"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func(): _tide().hold_flood(shark_spring))
			_at(1.8, "call", func(): _place_p1(Vector2(880, 380)))
			for i in range(120):
				_at(3.0 + float(i) * 0.1, "call", func():
					var sharks = _stress_game().get_node("Arena/Sharks")
					var dummy = _stress_game().get_player_by_slot(2)
					var left = sharks._hunters[0]
					print("SHARK t=%.1f states=%s soak=%.1f/%.1f hp=%d/%d left=%s v=%s" % [_time, sharks.states(), sharks.soak_of(1), sharks.soak_of(2), _p1().health_component.health, dummy.health_component.health, left.position.round(), left.velocity.round()]))
			for i in range(40):
				_at(4.0 + float(i) / 8.0, "shot", "turn_%02d" % i)
			_at(9.2, "call", func(): _place_p1(Vector2(900, WorldConditions.water_level + 10.0)))
			for i in range(70):
				_at(11.6 + float(i) / 20.0, "shot", "hunt_%02d" % i)
			_at(15.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(15.3, "quit")
		"shark_sync":
			# Online: a second set of sharks set up as the client follows the host's (every state change at once,
			# the regular snapshot four times a second, the way WorldSync delivers them). P1 floats in a held
			# flood so the host's sharks hunt. Prints the largest distance between a host shark and its copy,
			# and whether their states ever disagreed at a snapshot.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "tidewater"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.6, "call", func(): _tide().hold_flood(false))
			_at(2.0, "call", func():
				var host = _stress_game().get_node("Arena/Sharks")
				var client: Node2D = load("res://scenes/maps/tidewater/tidewater_sharks.gd").new()
				client.name = "ClientSharks"
				client.set(&"lane", host.lane)
				client.set(&"homes", host.homes)
				client.set(&"floor_y", host.floor_y)
				_stress_game().get_node("Arena").add_child(client)
				client.remove_from_group(&"net_world")
				client._authority = false
				client._announced = true
				_shark_client = client)
			_at(4.6, "call", func(): _place_p1(Vector2(900, WorldConditions.water_level + 10.0)))
			_hooks.append(func():
				if _shark_client == null or not is_instance_valid(_shark_client):
					return
				var host = _stress_game().get_node("Arena/Sharks")
				_shark_frame += 1
				if host._step != _shark_step:
					_shark_step = host._step
					_shark_client.apply_net_state(host.net_state())
				elif _shark_frame % 15 == 0:
					if host.states() != _shark_client.states():
						_shark_state_slips += 1
					_shark_client.apply_net_state(host.net_state())
				for index in range(host._hunters.size()):
					if host._hunters[index].state != 0:
						_shark_worst = maxf(_shark_worst, host._hunters[index].position.distance_to(_shark_client._hunters[index].position)))
			_at(16.0, "call", func():
				print("SHARK_SYNC worst_distance=%.1f px state_slips=%d host_bites_hp=%d" % [_shark_worst, _shark_state_slips, _p1().health_component.health])
				print("SHARK_SYNC %s" % ("PASS" if _shark_worst < 24.0 and _shark_state_slips == 0 and _p1().health_component.health < 100 else "FAIL")))
			_at(16.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(16.3, "quit")
		"tide_look":
			# The looks of Tidewater's weather: a held flood in the rain, then a spring tide in the storm.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "tidewater"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(820, 300))
			_at(2.0, "call", func():
				_tide().hold_flood(false)
				_stress_game().get_node("Arena/Weather").force_storm(0.72))
			_at(4.0, "shot", "flood_game")
			_at(4.1, "call", func(): _freeze_camera_keep_players(Vector2(1120, 420), 0.57))
			_at(4.4, "shot", "flood_overview")
			_at(4.5, "call", func(): _freeze_camera_keep_players(Vector2(900, 600), 2.0))
			_at(4.8, "shot", "flood_close")
			_at(5.0, "call", func():
				_tide().hold_flood(true)
				_stress_game().get_node("Arena/Weather").force_storm(1.0)
				_freeze_camera_keep_players(Vector2(1120, 420), 0.8))
			_at(7.0, "shot", "spring_wide")
			_at(7.1, "call", func():
				_stress_game().get_node("Arena/Weather")._flash = 1.0
				_stress_game().get_node("Arena/Weather")._flash_timer = 50.0)
			_at(7.15, "shot", "spring_flash")
			_at(7.5, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(7.6, "quit")
		"tide_sync":
			# Online: a second tide set up as the client follows the host's states (reliable phase events plus
			# the regular snapshot, the way WorldSync delivers them) and must stand at the same level.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "tidewater"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func():
				var client: Node2D = load("res://scenes/maps/tidewater/tidewater_tide.gd").new()
				client.name = "ClientTide"
				client.set(&"ebb_level", _tide().ebb_level)
				client.set(&"flood_level", _tide().flood_level)
				client.set(&"spring_level", _tide().spring_level)
				client.set(&"arena_rect", _tide().arena_rect)
				_stress_game().get_node("Arena").add_child(client)
				client.remove_from_group(&"net_world")
				client._follow_host = true
				_tide().skip_to_tide(true, true))
			for i in range(80):
				_at(2.1 + i * 0.25, "call", func():
					var host: Node = _tide()
					var client: Node = _stress_game().get_node("Arena/ClientTide")
					var state: Dictionary = host.net_state()
					# Phase events go out the moment they happen; snapshots arrive ~10 times a second.
					if state["step"] != client._step or i % 2 == 0:
						client.apply_net_state(state)
					print("SYNC t=%.2f phase=%d/%d level host=%.1f client=%.1f diff=%.1f" % [_time, host._phase, client._phase, host.get_level(), client.get_level(), absf(host.get_level() - client.get_level())]))
			_at(22.5, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(22.6, "quit")
		"ice_play":
			# P1 runs across the frozen lake and lets go: the glide, the skid spray, the stop distance.
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "rimefall"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			# The open ice of the tunnel under the arch.
			_at(2.0, "call", func(): _place_p1(Vector2(930, 600)))
			_at(2.5, "press", "p1_move_right")
			_at(2.85, "release", "p1_move_right")
			_at(3.0, "shot", "ice_skid")
			_at(3.25, "shot", "ice_skid_late")
			_at(4.2, "press", "p1_move_left")
			_at(4.3, "shot", "ice_turn")
			_at(4.9, "release", "p1_move_left")
			for i in range(24):
				_at(2.4 + i * 0.15, "call", func():
					var p1 = _stress_game().get_player_by_slot(1)
					print("ICE t=%.2f x=%.0f vx=%.0f on_ice=%s sliding=%s" % [_time, p1.global_position.x, p1.velocity.x, p1.is_on_ice(), p1._ice_sliding]))
			# The snow of the spawn ledge, for comparison.
			_at(6.0, "call", func(): _place_p1(Vector2(60, 530)))
			_at(6.3, "press", "p1_move_right")
			_at(6.7, "release", "p1_move_right")
			_at(6.75, "call", func(): print("SNOW stop from vx=", _stress_game().get_player_by_slot(1).velocity.x))
			_at(7.0, "call", func(): print("SNOW x=", _stress_game().get_player_by_slot(1).global_position.x, " vx=", _stress_game().get_player_by_slot(1).velocity.x))
			_at(7.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(7.3, "quit")
		"mars_play":
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "mars"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.5, "call", func():
				var g = get_first_node_in_group(&"game_world")
				var p1 = g.get_player_by_slot(1)
				p1.global_position = g.get_node("Arena/Geyser1").global_position + Vector2(0, -24)
				p1.velocity = Vector2.ZERO
				print("GRAVITY scale=", WorldConditions.gravity_scale, " proj=", WorldConditions.projectile_gravity_scale))
			for i in range(40):
				_at(2.6 + i * 0.2, "call", func():
					var g = get_first_node_in_group(&"game_world")
					var geyser = g.get_node("Arena/Geyser1")
					print("t=%.1f p1=%s phase=%d wind=%s" % [_time, g.get_player_by_slot(1).global_position.round(), geyser._phase, WorldConditions.wind.round()]))
			_at(3.0, "call", func(): get_first_node_in_group(&"game_world").get_node("Arena/Weather").skip_to_storm(false, 1.0, false))
			_at(3.4, "shot", "mars_warn")
			_at(6.2, "shot", "mars_gust")
			_at(6.0, "mouse", Vector2(1200, 300))
			_at(6.1, "press", "p1_shoot")
			_at(6.15, "release", "p1_shoot")
			_at(6.45, "shot", "mars_gust_shot")
			_at(6.5, "call", func():
				var w = get_first_node_in_group(&"game_world").get_node("Arena/Weather")
				print("WEATHER phase=", w._phase, " storm=", w._storm, " emitting=", w._streaks.emitting, " vis=", w._streaks.is_visible_in_tree(), " veil=", w._veil.visible, " gpos=", w._streaks.global_position, " z=", w.z_index))
			_at(7.4, "shot", "mars_gust_peak")
			_at(8.2, "shot", "mars_gust_late")
			_at(10.6, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(10.7, "quit")
		"world_switch":
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "call", func(): _equip(["sniper_barrel_mk1", "poison_rounds_mk1"]))
			_at(2.2, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu").pause_game())
			_at(2.6, "shot", "pause_world")
			_at(2.7, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_world_pressed(&"mars"))
			_at(4.5, "call", func():
				var g = get_first_node_in_group(&"game_world")
				print("SWITCH arena=", g.get_node("Arena").name if g != null else "none", " children0=", g.get_child(0).name, " paused=", paused, " equipped=", root.get_node("ExtensionInventory").get_equipped_item_for_local(&"front").get_definition_id(), " grav=", WorldConditions.gravity_scale))
			_at(4.6, "shot", "after_switch")
			_at(4.8, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu").pause_game())
			_at(5.2, "shot", "pause_world_mars")
			_at(5.3, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_world_pressed(&"verdant"))
			_at(7.2, "call", func(): print("BACK arena_bounds=", get_first_node_in_group(&"map_bounds").bounds, " grav=", WorldConditions.gravity_scale, " wind=", WorldConditions.wind))
			_at(7.3, "quit")
		"scope_check":
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.5, "call", func():
				var gun = _stress_game().get_player_by_slot(1).get_gun()
				print("SCOPE stock ", gun.get_ballistics(), " dmg=", gun._get_modified_damage(), " interval=", gun._get_modified_fire_interval()))
			_at(1.6, "call", func(): _equip(["laser_scope_mk1"]))
			_at(1.7, "call", func():
				var gun = _stress_game().get_player_by_slot(1).get_gun()
				print("SCOPE standard ", gun.get_ballistics(), " dmg=", gun._get_modified_damage(), " interval=", gun._get_modified_fire_interval()))
			_at(1.8, "call", func(): _equip(["laser_scope_mk1"]))
			_at(1.9, "call", func():
				var gun = _stress_game().get_player_by_slot(1).get_gun()
				print("SCOPE laser ", gun.get_ballistics(), " dmg=", gun._get_modified_damage(), " interval=", gun._get_modified_fire_interval(), " laser=", gun._has_laser_scope))
			_at(2.0, "quit")
		"world_look":
			# One world (BF_WORLD) in about three seconds of play: the duel framing, both fighters close up in its
			# light, the whole arena without HUD, and the results of a fight with a blast in it.
			var look_world: String = OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant"
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", look_world))
			_at(0.4, "call", func(): _main._on_sandbox_requested())
			_at(0.9, "mouse", Vector2(820, 380))
			_at(2.0, "shot", "%s_play" % look_world)
			_at(2.02, "call", func():
				var p1 = _stress_game().get_player_by_slot(1)
				p1.global_position += Vector2(0.0, -4.0)
				_freeze_camera_keep_players(p1.global_position + Vector2(40.0, -30.0), 3.4))
			_at(2.2, "shot", "%s_fighter" % look_world)
			_at(2.22, "call", func():
				var p1 = _stress_game().get_player_by_slot(1)
				root.get_node("GameJuice").spawn_explosion(p1.global_position + Vector2(130.0, 0.0), 90.0))
			_at(2.3, "shot", "%s_blast" % look_world)
			_at(2.42, "shot", "%s_blast2" % look_world)
			_at(2.56, "shot", "%s_blast3" % look_world)
			_at(2.58, "call", func(): _freeze_camera(Vector2(get_first_node_in_group(&"map_bounds").bounds.get_center().x, 400), 0.6))
			_at(2.8, "shot", "%s_overview" % look_world)
			_at(2.82, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(2.9, "quit")
		"menu_plate":
			# Source pictures for the main menu's backdrop (see tools/build_menu_plates.py): the world's landscape
			# without its arena, and a ledge of its ground shot over black and over white, which gives its alpha.
			var plate_world: String = OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant"
			var plate_script: GDScript = load("res://scenes/maps/world_catalog.gd")
			var plate_path: String = str(plate_script.WORLDS[StringName(plate_world)]["scene"])
			_at(0.2, "call", func():
				root.get_node("UserSettings").set_value(&"progress_sandbox_world", plate_world)
				_main._background_queue.clear()
				_main._finish_background_load()
				_main._scenes[plate_path] = _plate_arena(plate_path, plate_world)
				if plate_world == "verdant":
					# The match scene carries this arena itself.
					var match_scene: Node = (load("res://scenes/game.tscn") as PackedScene).instantiate()
					var old: Node = match_scene.get_node("Arena")
					var at_index: int = old.get_index()
					match_scene.remove_child(old)
					old.free()
					var swapped: Node = _main._scenes[plate_path].instantiate()
					swapped.name = "Arena"
					match_scene.add_child(swapped)
					match_scene.move_child(swapped, at_index)
					swapped.owner = match_scene
					var repacked: PackedScene = PackedScene.new()
					repacked.pack(match_scene)
					match_scene.free()
					_main._scenes["res://scenes/game.tscn"] = repacked)
			_at(0.4, "call", func(): _main._on_sandbox_requested())
			_at(1.4, "call", func(): _plate_hide())
			_at(2.4, "call", func(): _plate_aim(plate_world))
			_at(2.5, "shot", "%s_back" % plate_world)
			_at(2.52, "call", func(): _plate_front(plate_world))
			_at(2.8, "quit")
		"bg_look":
			_at(0.6, "shot", "menu_bg")
			_at(0.8, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(1.0, "call", func(): _main._on_sandbox_requested())
			_at(3.0, "call", func(): _freeze_camera(Vector2(1140, 300), 0.8))
			_at(3.5, "shot", "arena_bg")
			_at(3.6, "quit")
		"laser_look":
			var world_name: String = OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant"
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", world_name))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(1000, 300))
			_at(1.5, "call", func(): _equip(["laser_scope_mk1"]))
			_at(1.6, "call", func():
				var gun = _stress_game().get_player_by_slot(1).get_gun()
				print("LASER has=", gun._has_laser_scope, " can=", gun._can_show_laser_sight(), " src=", gun._get_source_extensions()))
			_at(2.4, "call", func():
				var gun = _stress_game().get_player_by_slot(1).get_gun()
				print("LASER vis=", gun._laser_sight.is_visible_in_tree(), " pts=", gun._laser_sight.points.size(), " pos=", gun._laser_sight.global_position.round()))
			_at(2.5, "shot", "laser_up")
			_at(2.6, "mouse", Vector2(1150, 420))
			_at(3.2, "shot", "laser_flat")
			_at(3.3, "mouse", Vector2(200, 500))
			_at(3.9, "shot", "laser_left")
			_at(4.0, "quit")
		"gun_ingame":
			_at(0.2, "call", func(): root.get_node("UserSettings").set_value(&"progress_sandbox_world", "verdant"))
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(900, 330))
			_at(2.0, "call", func(): _freeze_camera_keep_players(get_first_node_in_group(&"game_world").get_player_by_slot(1).global_position + Vector2(20, -10), 3.2))
			_at(2.3, "shot", "gun_stock")
			_at(2.4, "call", func(): _equip(["sniper_barrel_mk1", "laser_scope_mk1", "poison_rounds_mk1"]))
			_at(2.7, "shot", "gun_sniper")
			_at(2.8, "call", func(): _equip(["shotgun_mk1", "laser_scope_mk1", "big_bullets_mk1"]))
			_at(3.1, "shot", "gun_shotgun")
			_at(3.2, "call", func(): _equip(["kinetic_amplifier_mk1", "reload_improver_mk1", "grenades_mk1"]))
			_at(3.5, "shot", "gun_kinetic")
			_at(3.6, "call", func(): _freeze_camera_keep_players(Vector2(640, 420), 1.0))
			_at(3.9, "shot", "gun_normal_zoom")
			_at(4.0, "quit")
		"loadout":
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(2.0, "action", "pause")
			_at(2.4, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_loadout_pressed())
			_at(3.2, "shot", "loadout")
			_at(3.3, "quit")
		"pause":
			_at(1.0, "call", func(): _main.get_node("SceneRoot").get_child(0)._open_bot_panel())
			_at(1.5, "call", func(): _main.get_node("SceneRoot").get_child(0)._on_bot_start_pressed())
			_at(1.62, "shot", "transition_cover")
			_at(2.05, "shot", "transition_reveal")
			_at(6.0, "action", "pause")
			_at(6.6, "shot", "pause")
			_at(6.8, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_settings_pressed())
			_at(7.3, "shot", "pause_settings")
			_at(7.4, "quit")
		"flow":
			_at(1.0, "call", func(): _main.get_node("SceneRoot").get_child(0)._open_bot_panel())
			_at(1.5, "call", func(): _main.get_node("SceneRoot").get_child(0)._on_bot_start_pressed())
			_at(2.5, "call", func(): get_first_node_in_group(&"game_world").get_player_by_slot(1).configure_ai_control(1, 2))
			_at(6.0, "action", "pause")
			_at(6.5, "shot", "flow_pause")
			_at(6.8, "call", func(): get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_settings_pressed())
			_at(7.3, "shot", "flow_pause_settings")
			_at(7.5, "action", "ui_cancel")
			_at(7.8, "action", "ui_cancel")
			for i in range(30):
				_at(8.0 + i * 3.0, "call", func(): _log_state())
			_at(98.0, "shot", "flow_end")
			_at(99.0, "quit")
		"hud":
			_at(0.3, "call", func(): root.get_node("NetworkSession").start_bot_duel(); _main.start_game())
			_at(0.6, "call", func(): get_first_node_in_group(&"game_world").get_player_by_slot(1).configure_ai_control(1, 1))
			_at(0.5, "mouse", Vector2(700, 380))
			_at(0.9, "shot", "hud_intro_a")
			_at(2.0, "shot", "hud_intro_b")
			_at(3.15, "shot", "hud_fight")
			_at(5.5, "call", func():
				var g = get_first_node_in_group(&"game_world")
				print("LOCAL ", g.get_local_player().name if g.get_local_player() else "none")
				for n in get_nodes_in_group(&"players"):
					print("PL ", n.get_path(), " pos=", n.global_position, " vis=", n.visible, " elim=", n.is_eliminated(), " screen=", g.get_viewport().get_canvas_transform() * n.global_position))
			for i in range(12):
				_at(5.0 + i * 1.5, "shot", "hud_play_%02d" % i)
			_at(24.0, "quit")
		"combat":
			_at(0.5, "call", func(): _main._on_sandbox_requested())
			_at(1.0, "mouse", Vector2(440, 430))
			_at(1.5, "shot", "combat_idle")
			for i in range(3):
				var t0: float = 1.6 + i * 0.7
				_at(t0, "press", "p1_shoot")
				_at(t0 + 0.017, "shot", "combat_fire%d" % i)
				_at(t0 + 0.05, "release", "p1_shoot")
				_at(t0 + 0.12, "shot", "combat_hit%d" % i)
				_at(t0 + 0.3, "shot", "combat_after%d" % i)
			_at(4.0, "mouse", Vector2(700, 200))
			_at(4.2, "press", "p1_block")
			_at(4.25, "shot", "combat_block")
			_at(4.3, "release", "p1_block")
			_at(4.6, "quit")
		_:
			_at(0.5, "quit")


func _build_art_sheet() -> void:
	var canvas: Control = Control.new()
	canvas.size = Vector2(1280, 720)
	_viewport.add_child(canvas)
	var art = load("res://scenes/ui/loadout/weapon_art.gd")
	var configs: Array = [
		{},
		{&"front": {"id": &"sniper_barrel_mk1", "mark": 3}, &"middle": {"id": &"laser_scope_mk1", "mark": 2}, &"ammo": {"id": &"freeze_rounds_mk1", "mark": 1}},
		{&"front": {"id": &"heavy_barrel_mk1", "mark": 1}, &"middle": {"id": &"laser_scope_mk1", "mark": 1}, &"ammo": {"id": &"poison_rounds_mk1", "mark": 2}},
		{&"front": {"id": &"shotgun_mk1", "mark": 1}, &"middle": {"id": &"reload_improver_mk1", "mark": 1}, &"ammo": {"id": &"explosive_bullet_mk1", "mark": 1}},
		{&"front": {"id": &"kinetic_amplifier_mk1", "mark": 2}, &"middle": {"id": &"ground_hover_mk1", "mark": 1}, &"ammo": {"id": &"shocking_rounds_mk1", "mark": 1}},
		{&"front": {"id": &"multi_barrel_mk1", "mark": 1}, &"ammo": {"id": &"grenades_mk1", "mark": 1}},
		{&"front": {"id": &"lighter_barrel_mk1", "mark": 1}, &"ammo": {"id": &"big_bullets_mk1", "mark": 1}},
		{&"front": {"id": &"extended_barrel_mk1", "mark": 1}, &"ammo": {"id": &"drill_bullets_mk1", "mark": 1}, &"middle": {"id": &"laser_scope_mk1", "mark": 1}},
	]
	var ids: Array = ["extended_barrel_mk1", "heavy_barrel_mk1", "kinetic_amplifier_mk1", "lighter_barrel_mk1", "multi_barrel_mk1", "shotgun_mk1", "sniper_barrel_mk1", "laser_scope_mk1", "reload_improver_mk1", "ground_hover_mk1", "poison_rounds_mk1", "freeze_rounds_mk1", "shocking_rounds_mk1", "explosive_bullet_mk1", "grenades_mk1", "drill_bullets_mk1", "bouncy_bullets_mk1", "big_bullets_mk1"]
	canvas.draw.connect(func():
		canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(0.07, 0.1, 0.11))
		for i in range(configs.size()):
			var origin: Vector2 = Vector2(250 + (i % 2) * 620, 70 + (i / 2) * 135)
			art.draw_weapon(canvas, Transform2D(0.0, Vector2(1.75, 1.75), 0.0, origin), configs[i], {"accent": Color(0.32, 0.67, 1.0)})
			art.draw_fx(canvas, Transform2D(0.0, Vector2(1.75, 1.75), 0.0, origin), configs[i], 1.3)
		for j in range(ids.size()):
			var rect: Rect2 = Rect2(Vector2(20 + j * 65, 645), Vector2(58, 58))
			canvas.draw_rect(rect, Color(0.12, 0.16, 0.17))
			art.draw_part_icon(canvas, rect.grow(-6), StringName(ids[j]), {"mark": 2}))
	canvas.queue_redraw()


var _lo_mouse_pos: Vector2 = Vector2.ZERO


func _lo_find_tile(id: String) -> Control:
	for node in _viewport.find_children("*", "LoadoutItemTile", true, false):
		var tile = node
		if tile.visible and tile.item != null and not "source_kind" in tile:
			var item_id: String = str(tile.item.get_definition_id()) if tile.item is WeaponExtensionItem else str(tile.item.item_id)
			if item_id == id:
				return tile
	return null


func _lo_mouse_to_tile(id: String, offset: Vector2) -> void:
	var tile: Control = _lo_find_tile(id)
	if tile == null:
		print("TILE NOT FOUND ", id)
		return
	_lo_mouse_to(tile.get_global_rect().get_center() + offset)


func _lo_mouse_to(pos: Vector2) -> void:
	var steps: int = 4
	var start: Vector2 = _lo_mouse_pos
	for i in range(1, steps + 1):
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.position = start.lerp(pos, float(i) / steps)
		motion.global_position = motion.position
		motion.relative = (pos - start) / steps
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _lo_down else 0
		_viewport.push_input(motion, true)
	_lo_mouse_pos = pos


var _lo_down: bool = false


func _lo_press(down: bool) -> void:
	_lo_down = down
	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = down
	button.position = _lo_mouse_pos
	button.global_position = _lo_mouse_pos
	button.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	_viewport.push_input(button, true)


func _freeze_camera_keep_players(at: Vector2, zoom_level: float) -> void:
	var g = get_first_node_in_group(&"game_world")
	var cam: Camera2D = g.get_node("Camera2D")
	cam.set_process(false)
	cam.zoom = Vector2.ONE * zoom_level
	cam.global_position = at
	cam.offset = Vector2.ZERO


## A career for pictures: nothing yet, or a seasoned one.
func _career_fill(full: bool) -> void:
	var career: GDScript = load("res://scenes/career/career.gd")
	DirAccess.remove_absolute(career.SAVE_PATH)
	career.reload()
	if not full:
		return
	var record: Dictionary = {"xp": 740, "matches": 34, "wins": 21, "rounds": 118, "shots": 900, "hits": 342, "blocks": 131, "best_streak": 6}
	for key in record.keys():
		career.add(key, record[key])
	for id in [&"wallbang", &"blast", &"slam", &"edge", &"perfect", &"clutch", &"guard", &"longshot"]:
		career.earn(id)
	career.wear_pattern(3)


func _career_flow_tick() -> void:
	var game = _stress_game()
	if game == null or game.get_career_report().is_empty():
		return
	var career: GDScript = load("res://scenes/career/career.gd")
	var report: Dictionary = game.get_career_report()
	var won: bool = game.get_score_for_slot(1) >= 5
	var rounds: int = game.get_score_for_slot(1)
	var expected: int = int(round((25 + rounds * 12 + (45 if won else 0)) * 0.6)) + 40 * report["marks"].size()
	var check: Callable = func(name: String, ok: bool, detail: Variant) -> void:
		print("CAREER %s %s %s" % ["PASS" if ok else "FAIL", name, detail])
	check.call("xp", report["xp_after"] - report["xp_before"] == expected, "%d expected %d" % [report["xp_after"], expected])
	check.call("counts", career.count("matches") == 1 and career.count("wins") == int(won) and career.count("rounds") == rounds, "won=%s rounds=%d" % [won, rounds])
	check.call("shots", career.count("shots") == int(game.get_match_stats(1).get("shots", 0)) and career.count("shots") > 0, career.count("shots"))
	print("CAREER marks ", report["marks"])
	print("CAREER seen notes ", career._notes)
	var xp: int = career.count("xp")
	var marks: int = career.mark_count()
	career.reload()
	check.call("reload", career.count("xp") == xp and career.mark_count() == marks, "%d xp %d marks" % [xp, marks])
	check.call("locked pattern", not career.pattern_unlocked(7), career.rank())
	var file: FileAccess = FileAccess.open(career.SAVE_PATH, FileAccess.WRITE)
	file.store_string("[career]\nxp=\"many\"\nmarks=7\nworlds={}\nnotes=[1]\npattern=[]\n")
	file.close()
	career.reload()
	check.call("damaged file", career.count("xp") == 0 and career.pattern() == 0 and career.mark_count() == 0, career.count("xp"))
	quit()


const PLATE_BODY: Dictionary = {"verdant": "StaticBody2D2", "mars": "RightMesa", "tidewater": "RightTower", "rimefall": "RightRampart"}
## Camera of the landscape shot per world: centre and zoom.
const PLATE_CAMERA: Dictionary = {"verdant": [Vector2(700, 380), 1.0], "mars": [Vector2(1500, 330), 1.0], "tidewater": [Vector2(-2700, 330), 1.0], "rimefall": [Vector2(1000, 330), 1.0]}


## The arena with all its ground replaced by one ledge that runs off to the right.
func _plate_arena(path: String, world: String) -> PackedScene:
	var arena: Node = (load(path) as PackedScene).instantiate()
	var ledge: PackedVector2Array = PackedVector2Array([
		Vector2(1140, 500), Vector2(2400, 500), Vector2(2400, 1500), Vector2(1190, 1500), Vector2(1176, 640), Vector2(1150, 584), Vector2(1144, 536), Vector2(1128, 512),
	])
	for child in arena.get_children():
		if child.name != PLATE_BODY[world] and (child is StaticBody2D or (child.name.contains("Platform") and child.name != "PlatformSkin")):
			arena.remove_child(child)
			child.free()
	var body: Node2D = arena.get_node(PLATE_BODY[world])
	for child in body.get_children():
		if child is Polygon2D or child is CollisionPolygon2D:
			child.polygon = (body.transform * child.transform).affine_inverse() * ledge
		elif child is LightOccluder2D:
			child.free()
	for unwanted in ["Weather", "Tide", "Sharks", "Columns", "Geyser1", "Geyser2", "AirdropManager", "IceNotice"]:
		var node: Node = arena.get_node_or_null(unwanted)
		if node != null:
			node.free()
	var packed: PackedScene = PackedScene.new()
	arena.scene_file_path = ""
	packed.pack(arena)
	# Under a path of its own the match scene can carry it as an instance.
	packed.take_over_path("res://plate_arena_%s.tscn" % world)
	arena.free()
	return packed


func _plate_hide() -> void:
	_freeze_camera(Vector2(1140, 400), 1.0)
	for p in get_nodes_in_group(&"players"):
		p.process_mode = Node.PROCESS_MODE_DISABLED
	for node in _stress_game().find_children("*", "CPUParticles2D", true, false):
		node.visible = false
	for flies in _stress_game().find_children("Fireflies", "", true, false):
		flies.visible = false


func _plate_aim(world: String) -> void:
	_freeze_camera(PLATE_CAMERA[world][0], PLATE_CAMERA[world][1])
	var game: Node = _stress_game()
	for body in game.find_children("*", "StaticBody2D", true, false):
		body.visible = false
	for named in ["PlatformSkin", "Decorations", "WorldLight", "EdgeLight", "Abyss", "ImpactDecals", "MapBorder"]:
		for node in game.find_children(named, "", true, false):
			node.visible = false


func _plate_front(world: String) -> void:
	Engine.time_scale = 0.0
	_freeze_camera(Vector2(1122.5, 433.3), 2.85)
	var game: Node = _stress_game()
	for body in game.find_children("*", "StaticBody2D", true, false):
		body.visible = true
	for named in ["PlatformSkin", "Decorations", "WorldLight", "EdgeLight"]:
		for node in game.find_children(named, "", true, false):
			node.visible = true
	for environment_name in ["ArenaEnvironment", "Environment"]:
		for environment in game.find_children(environment_name, "", true, false):
			for child in environment.get_children():
				if not child is PointLight2D:
					child.visible = false
	game.get_node("ScreenFx").visible = false
	# Time stands still between the two shots, so grass and lamps match.
	for shade in [["black", Color.BLACK], ["white", Color.WHITE]]:
		RenderingServer.set_default_clear_color(shade[1])
		for _i in range(3):
			await process_frame
		_shot_now("%s_%s" % [world, shade[0]])
	Engine.time_scale = 1.0


func _freeze_camera(at: Vector2, zoom_level: float) -> void:
	var g = get_first_node_in_group(&"game_world")
	var cam: Camera2D = g.get_node("Camera2D")
	cam.set_process(false)
	cam.zoom = Vector2.ONE * zoom_level
	cam.global_position = at
	cam.offset = Vector2.ZERO
	for p in g.get_tree().get_nodes_in_group(&"players"):
		p.visible = false
	var hud = g.get_node_or_null("HUD")
	if hud != null:
		hud.visible = false


func _equip(ids: Array) -> void:
	var inv = root.get_node("ExtensionInventory")
	for item in inv.get_inventory_for_player(1).duplicate():
		if ids.has(str(item.get_definition_id())):
			inv.equip_item_for_player(1, item)
			print("equipped ", item.get_definition_id())


var _fx_last_health: int = -1
var _shark_client: Node2D = null
var _shark_step: int = -1
var _shark_frame: int = 0
var _shark_worst: float = 0.0
var _shark_state_slips: int = 0
var _tracker = null
var _merge_pair: Array = []


func _push_pad_button(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		_viewport.push_input(event)


## Autoloads are not global identifiers yet when a -s script compiles, so the harness reaches them by node.
func _input_device() -> Node:
	return root.get_node("InputDevice")


func _user_settings() -> Node:
	return root.get_node("UserSettings")


func _log_focus(label: String) -> void:
	var owner: Control = _viewport.gui_get_focus_owner()
	var text: String = "none"
	if owner != null:
		var label_text: String = str(owner.get("text")) if owner.get("text") != null else ""
		if owner.get("research_id") != null:
			label_text = str(owner.get("research_id"))
		elif owner.get("item") != null:
			label_text = str(owner.get("item").get("item_id") if owner.get("item").get("item_id") != null else owner.get("item").call("get_definition_id"))
		text = "%s '%s' in %s" % [owner.get_class(), label_text, owner.get_parent().name]
	print("FOCUS %-10s -> %s" % [label, text])


func _loadout_page() -> Node:
	return get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._loadout_instance
var _last_tick: int = 0


func _botshop_tick() -> void:
	var om = root.get_node("OnlineMatch")
	var g = get_first_node_in_group(&"game_world")
	if om.phase == &"intermission":
		var ext = root.get_node("ExtensionInventory").get_equipped_for_player(2)
		var names: Array = []
		for k in ext.keys():
			if ext[k] != null:
				names.append(str(ext[k].get_definition_id()))
		var arm: Array = []
		for c in [&"boots", &"vest", &"shield"]:
			var it = root.get_node("ArmorInventory").get_equipped_item_for_player(2, c)
			if it != null:
				arm.append(str(it.item_id))
		print("INTER bot ext=%s armor=%s coins=%s scene=%s" % [names, arm, om.coin_balances, _main.get_node("SceneRoot").get_child(-1).name])
		om.set_local_intermission_ready(true)
		return
	if g != null and g.get_player_by_slot(1) != null and g.get_player_by_slot(1).control_mode != &"ai":
		g.get_player_by_slot(1).configure_ai_control(1, 2)
	if g != null:
		var p1 = g.get_player_by_slot(1)
		var p2 = g.get_player_by_slot(2)
		print("t=%.0f phase=%s hp=%d/%d sets=%s kills=%s" % [_time, om.phase, p1.health_component.health, p2.health_component.health, om.match_points, om.set_kills])


var _tour_shots: int = 0


func _tour_tick() -> void:
	var om = root.get_node("OnlineMatch")
	if om.phase == &"intermission" and _tour_shots < 3:
		var scene = _main.get_node("SceneRoot").get_child(-1)
		if scene.name != "IntermissionMenu":
			return
		if _tour_shots == 0:
			_shot_now("tour_inter_summary")
			scene._set_page(-1)
		elif _tour_shots == 1:
			_shot_now("tour_inter_shop")
			om.set_local_intermission_ready(true)
		_tour_shots += 1
	elif om.phase == &"playing_set" and _tour_shots >= 2 and _tour_shots < 4:
		_shot_now("tour_set2_%d" % _tour_shots)
		_tour_shots += 1
	elif om.phase == &"kill_banner":
		_shot_now("tour_banner_%d" % int(_time))
	if om.phase == &"playing_set" and _tour_shots < 2:
		var g = get_first_node_in_group(&"game_world")
		if g != null and not g.is_round_intro_running():
			var p2 = g.get_player_by_slot(2)
			if p2 != null and not p2.is_eliminated():
				p2.apply_resolved_damage(40, g.get_player_by_slot(1).global_position)


func _shot_now(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image: Image = _viewport.get_texture().get_image()
	image.save_png(_out_dir.path_join(label + ".png"))
	print("CAPTURED ", label)


func _push_action(action_name: String) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = StringName(action_name)
	event.pressed = true
	_viewport.push_input(event)
	var release: InputEventAction = InputEventAction.new()
	release.action = StringName(action_name)
	release.pressed = false
	_viewport.push_input(release)


func _log_state() -> void:
	var game: Node = get_first_node_in_group(&"game_world")
	if game == null:
		print("no game")
		return
	var p1 = game.get_player_by_slot(1)
	var p2 = game.get_player_by_slot(2)
	print("t=%.1f P1 %s hp=%d | P2 %s hp=%d v=%s elim=%s | score %d-%d intro=%s" % [_time, p1.global_position.round(), p1.health_component.health, p2.global_position.round(), p2.health_component.health, p2.velocity.round(), p2.is_eliminated(), game.get_score_for_slot(1), game.get_score_for_slot(2), game.is_round_intro_running()])


func _at(time: float, kind: String, arg: Variant = null) -> void:
	_actions.append({"t": time, "k": kind, "a": arg})


func _process(delta: float) -> bool:
	_time += delta
	if _aim_sampling:
		var g = get_first_node_in_group(&"game_world")
		if g != null:
			_aim_samples.append(g.get_player_by_slot(1).get_aim_world_position())
	if _stress_recording:
		var now_usec: int = Time.get_ticks_usec()
		if _stress_prev_usec > 0:
			var ms: float = (now_usec - _stress_prev_usec) / 1000.0
			_stress_frames.append(ms)
			var node_count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			if ms > 6.0:
				var g = get_first_node_in_group(&"game_world")
				_stress_spikes.append([_time, ms, g.get_projectiles_root().get_child_count() if g != null else -1, node_count, node_count - _stress_prev_nodes, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, _stress_events + " prev=" + str(_stress_added_prev) + " cur=" + str(_stress_added)])
			_stress_prev_nodes = node_count
			if Engine.has_meta(&"prof"):
				var prof: Dictionary = Engine.get_meta(&"prof")
				if ms > 9.0 and not prof.is_empty():
					var keys: Array = prof.keys()
					keys.sort_custom(func(x, y): return prof[x] > prof[y])
					var parts: PackedStringArray = PackedStringArray()
					for k in keys.slice(0, 9):
						parts.append("%s=%.1f" % [k, prof[k] / 1000.0])
					_stress_spikes[-1].append(" | ".join(parts))
				for k in prof.keys():
					_stress_prof_total[k] = int(_stress_prof_total.get(k, 0)) + int(prof[k])
				prof.clear()
		_stress_prev_usec = now_usec
		_stress_events = ""
		_stress_added_prev = _stress_added.duplicate()
		_stress_added.clear()
	for hook in _hooks:
		(hook as Callable).call()
	_frame += 1
	var now: int = Time.get_ticks_usec()
	if _last_tick > 0:
		if now - _last_tick > 34000 and _frame > 30 and not OS.has_environment("BF_NOHITCH"):
			print("HITCH t=%.2f ms=%.1f" % [_time, (now - _last_tick) / 1000.0])
	_last_tick = now
	if _frame == 3 and DisplayServer.get_name() != "headless":
		print("WINDOW pos=", DisplayServer.window_get_position(), " size=", DisplayServer.window_get_size())
	while not _actions.is_empty() and _actions[0]["t"] <= _time:
		var action: Dictionary = _actions.pop_front()
		_run(action)
	return _done


func _run(action: Dictionary) -> void:
	match action["k"]:
		"shot":
			if DisplayServer.get_name() == "headless":
				return
			var image: Image = _viewport.get_texture().get_image()
			var path: String = _out_dir.path_join(str(action["a"]) + ".png")
			image.save_png(path)
			print("CAPTURED ", path)
		"crop":
			# [name, Rect2 in viewport pixels, scale]: a close-up of one region, upscaled.
			if DisplayServer.get_name() == "headless":
				return
			var spec: Array = action["a"]
			var region: Image = _viewport.get_texture().get_image().get_region(Rect2i(spec[1]))
			region.resize(int(region.get_width() * float(spec[2])), int(region.get_height() * float(spec[2])), Image.INTERPOLATE_LANCZOS)
			var crop_path: String = _out_dir.path_join(str(spec[0]) + ".png")
			region.save_png(crop_path)
			print("CAPTURED ", crop_path)
		"call":
			(action["a"] as Callable).call()
		"mouse":
			var motion: InputEventMouseMotion = InputEventMouseMotion.new()
			motion.position = action["a"]
			motion.global_position = action["a"]
			_viewport.push_input(motion, true)
		"action":
			var event: InputEventAction = InputEventAction.new()
			event.action = StringName(action["a"])
			event.pressed = true
			_viewport.push_input(event)
			var release: InputEventAction = InputEventAction.new()
			release.action = StringName(action["a"])
			release.pressed = false
			_viewport.push_input(release)
		"key_down", "key_up":
			# Through the input queue like a real key, so is_action_just_pressed sees it in the next physics
			# step even when rendering runs frames at a different pace than physics.
			var key_event: InputEventAction = InputEventAction.new()
			key_event.action = StringName(action["a"])
			key_event.pressed = action["k"] == "key_down"
			Input.parse_input_event(key_event)
		"raw_key":
			# A real InputEventKey (not an action), which is what a rebinding chip captures.
			var raw: InputEventKey = InputEventKey.new()
			raw.physical_keycode = int(action["a"])
			raw.pressed = bool(action.get("up", false)) == false
			# Into the game's SubViewport: Input.parse_input_event would only reach the hidden root window.
			_viewport.push_input(raw)
		"press":
			Input.action_press(StringName(action["a"]))
		"release":
			Input.action_release(StringName(action["a"]))
		"quit":
			_done = true


var _stress_rounds: int = 0
var _stress_deaths: PackedStringArray = PackedStringArray()
var _stress_log: PackedStringArray = PackedStringArray()
var _stress_frames: PackedFloat32Array = PackedFloat32Array()
var _stress_spikes: Array = []
var _stress_prev_usec: int = 0
var _stress_recording: bool = false
var _stress_prev_nodes: int = 0
var _stress_events: String = ""
var _stress_added_prev: Dictionary = {}
var _stress_prof_total: Dictionary = {}
var _stress_shots: int = 0
var _stress_loadouts: int = 0
var _stress_seeded: Dictionary = {}
var _stress_next_loadout: float = 0.0
var _stress_focus: String = ""


func _stress_frame_report() -> void:
	_stress_recording = false
	var frames: Array = _stress_frames.duplicate()
	frames.sort()
	if frames.is_empty():
		return
	var n: int = frames.size()
	var over8: int = 0
	var over16: int = 0
	for v in frames:
		if v > 8.0:
			over8 += 1
		if v > 16.7:
			over16 += 1
	print("FRAMES n=%d p50=%.2f p95=%.2f p99=%.2f p999=%.2f max=%.2f >8ms=%d >16.7ms=%d" % [n, frames[n / 2], frames[int(n * 0.95)], frames[int(n * 0.99)], frames[mini(n - 1, int(n * 0.999))], frames[n - 1], over8, over16])
	_stress_spikes.sort_custom(func(x, y): return x[1] > y[1])
	for i in range(mini(25, _stress_spikes.size())):
		var sp: Array = _stress_spikes[i]
		print("  SPIKE t=%.2f %.2fms proj=%d nodes=%d dnodes=%+d ev=%s" % [sp[0], sp[1], sp[2], sp[3], sp[4], sp[7]])
		if sp.size() > 8:
			print("      ", sp[8])
	if not _stress_prof_total.is_empty():
		var keys: Array = _stress_prof_total.keys()
		keys.sort_custom(func(x, y): return _stress_prof_total[x] > _stress_prof_total[y])
		print("PROF TOTAL (ms per frame avg over %d frames)" % n)
		for k in keys.slice(0, 40):
			print("   %-55s %.3f" % [k, _stress_prof_total[k] / 1000.0 / n])


func _stress_start() -> void:
	_stress_focus = OS.get_environment("BF_STRESS_FOCUS") if OS.has_environment("BF_STRESS_FOCUS") else ""
	root.get_node("UserSettings").set_value(&"progress_bot_world", OS.get_environment("BF_WORLD") if OS.has_environment("BF_WORLD") else "verdant")
	root.get_node("NetworkSession").start_bot_duel()
	_main.start_game()
	_stress_seeded.clear()
	_stress_hook.call_deferred()


func _stress_hook() -> void:
	var g = get_first_node_in_group(&"game_world")
	if g == null:
		return
	if not node_added.is_connected(_stress_node_added):
		node_added.connect(_stress_node_added)
	g.get_projectiles_root().child_entered_tree.connect(func(_n): _stress_events += "s")
	for slot in [1, 2]:
		var p = g.get_player_by_slot(slot)
		if p != null:
			p.health_component.health_changed.connect(func(a = null, b = null, c = null): _stress_events += "h%d" % slot)
			p.health_component.health_depleted.connect(func(a = null):
				_stress_events += "D%d" % slot
				_stress_deaths.append("t=%.0f slot%d at %s wind=%.0f" % [_time, slot, p.global_position.round(), WorldConditions.wind.x]))


func _stress_game() -> Node:
	return get_first_node_in_group(&"game_world")


## --- Rebinding (rebind) -------------------------------------------------------------------------------------

## Every row as the InputMap currently holds it: both device columns, plus which rows are off-default.
func _print_bindings(label: String) -> void:
	print("BIND %s gamepad=%s overrides=%d" % [label, _input_device().using_gamepad, (_user_settings().get_value(_user_settings().INPUT_BINDINGS) as Dictionary).size()])
	for row in _input_device().CONTROL_ROWS:
		var cells: PackedStringArray = PackedStringArray()
		for action in (row["actions"] as Array):
			cells.append("%s kb=%s pad=%s" % [action,
				_input_device().describe_event(_input_device().binding_for(action, _input_device().KEYBOARD)),
				_input_device().describe_event(_input_device().binding_for(action, _input_device().GAMEPAD))])
		print("  %-20s %s" % [str(row["label"]), " | ".join(cells) if not cells.is_empty() else "(fixed)"])


## The text on one chip, read straight off the button the menu is showing.
func _print_chip(menu: Node, action: StringName, kind: StringName) -> void:
	var chip: Button = menu.call("_chip_for", action, kind) as Button
	print("CHIP %s/%s text=%s" % [action, kind, chip.text if chip != null else "<missing>"])


## True when the InputMap really carries `label` on that action, not just what InputDevice reports.
func _input_map_has(action: StringName, kind: StringName, label: String) -> bool:
	var from_map: String = ""
	for event in InputMap.action_get_events(action):
		if _input_device().event_kind(event) == kind:
			from_map = _input_device().describe_event(event)
			break
	return from_map == label


func _check(what: String, ok: bool, detail: String = "") -> void:
	print("REBIND %s %s %s" % ["PASS" if ok else "FAIL", what, detail])


func _stress_tick() -> void:
	var game: Node = _stress_game()
	if game == null or game.is_match_over():
		_stress_rounds += 1
		print("STRESS t=%.0f restart (match over or left)" % _time)
		_stress_start()
		return
	var p1 = game.get_player_by_slot(1)
	if p1 != null and p1.control_mode != &"ai":
		p1.configure_ai_control(1, 2)
	if _time >= _stress_next_loadout:
		_stress_next_loadout = _time + 6.0
		for slot in [1, 2]:
			_stress_random_loadout(slot)
		_stress_loadouts += 1
	var proj: Node = game.get_projectiles_root()
	_stress_shots = maxi(_stress_shots, proj.get_child_count())
	if int(_time) % 20 == 0 and not _stress_recording:
		var p2 = game.get_player_by_slot(2)
		print("STRESS t=%.0f nodes=%d objs=%d proj=%d fps=%d score=%d-%d hp=%d/%d" % [_time, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), proj.get_child_count(), Performance.get_monitor(Performance.TIME_FPS), game.get_score_for_slot(1), game.get_score_for_slot(2), p1.health_component.health, p2.health_component.health])


func _stress_random_loadout(slot: int) -> void:
	var inv = root.get_node("ExtensionInventory")
	if not _stress_seeded.has(slot):
		_stress_seeded[slot] = true
		inv.add_all_definitions_for_player(slot)
		inv.add_all_definitions_for_player(slot)
	var by_slot: Dictionary = {}
	for item in inv.get_inventory_for_player(slot):
		var key: StringName = item.get_slot()
		if not by_slot.has(key):
			by_slot[key] = []
		by_slot[key].append(item)
	var picked: Array = []
	for key in [&"front", &"middle", &"ammo"]:
		var options: Array = by_slot.get(key, [])
		if _stress_focus != "" and key == &"front":
			for item in options:
				if str(item.get_definition_id()) == _stress_focus:
					item.mark = randi_range(1, 3)
					inv.equip_item_for_player(slot, item)
					picked.append("%s%d" % [item.get_definition_id(), item.mark])
					break
			continue
		if options.is_empty() or randf() < 0.15:
			inv.unequip_for_player(slot, key)
			continue
		var choice = options[randi() % options.size()]
		choice.mark = randi_range(1, 3)
		inv.equip_item_for_player(slot, choice)
		picked.append("%s%d" % [choice.get_definition_id(), choice.mark])
	_stress_log.append("t=%.0f p%d %s" % [_time, slot, ", ".join(PackedStringArray(picked))])


var _stress_move: String = ""


func _stress_sandbox_tick() -> void:
	var game: Node = _stress_game()
	if game == null:
		print("STRESS no game at t=%.1f" % _time)
		return
	var p1 = game.get_player_by_slot(1)
	if _time >= _stress_next_loadout:
		_stress_next_loadout = _time + 5.0
		_stress_random_loadout(1)
		_stress_loadouts += 1
	# Sweep the aim around the player, mostly towards the dummies.
	var center: Vector2 = Vector2(640, 360)
	var angle: float = _time * 2.3 + sin(_time * 0.7) * 2.0
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = center + Vector2(cos(angle), sin(angle) * 0.6) * 300.0
	motion.global_position = motion.position
	_viewport.push_input(motion, true)
	if randf() < 0.08:
		if _stress_move != "":
			Input.action_release(_stress_move)
		_stress_move = ["p1_move_left", "p1_move_right", "", "p1_jump"][randi() % 4]
		if _stress_move != "":
			Input.action_press(_stress_move)
	if randf() < 0.02:
		Input.action_press("p1_block")
	elif randf() < 0.1:
		Input.action_release("p1_block")
	var proj: Node = game.get_projectiles_root()
	_stress_shots = maxi(_stress_shots, proj.get_child_count())
	if int(_time * 10.0) % 200 == 0 and not _stress_recording:
		print("STRESS t=%.0f nodes=%d objs=%d proj=%d fps=%d pos=%s" % [_time, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), proj.get_child_count(), Performance.get_monitor(Performance.TIME_FPS), p1.global_position.round()])


var _stress_added: Dictionary = {}


func _stress_node_added(node: Node) -> void:
	if not _stress_recording:
		return
	var label: String = node.get_class()
	var sc: Script = node.get_script()
	if sc != null:
		label = sc.resource_path.get_file().get_basename()
	_stress_added[label] = int(_stress_added.get(label, 0)) + 1


var _probe_marks: Dictionary = {}
var _tp_marks: Dictionary = {}
var _tp_rounds: Dictionary = {}
var _tp_results: Dictionary = {}
var _tp_failures: int = 0


## Hands the time module a packet as if the other peer had sent it.
func _time_packet(packet_type: StringName, from_slot: int, payload: Dictionary) -> void:
	_stress_game()._game_sync.get_module(&"time").handle_packet({"type": str(packet_type), "from_slot": from_slot, "tick": 0, "payload": payload})


func _tp_check(label: String, ok: bool) -> void:
	if not ok:
		_tp_failures += 1
	print("TIME_PROBE %s %s" % ["PASS" if ok else "FAIL", label])


## Puts both fighters on the flat ground either side of the pit in the arena's middle (Verdant: 125 px of
## level ground each), so the short measured run stays on the flat.
func _tp_reset_positions() -> void:
	var g = _stress_game()
	g._set_spawn_positions()
	var middle: float = (g.get_player_by_slot(1).global_position.x + g.get_player_by_slot(2).global_position.x) * 0.5
	var space: PhysicsDirectSpaceState2D = g.get_world_2d().direct_space_state
	for slot in [1, 2]:
		var x: float = middle + (-260.0 if slot == 1 else 260.0)
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(Vector2(x, 420.0), Vector2(x, 3000.0), 1))
		var p = g.get_player_by_slot(slot)
		p.global_position = Vector2(x, float(hit["position"].y) - 40.0) if not hit.is_empty() else p.global_position
		p.velocity = Vector2.ZERO


## A probe round with no collision, flying flat above the arena, so only time changes its speed.
func _tp_spawn_round(slot: int, offset: Vector2, key: String) -> void:
	var g = _stress_game()
	var projectile = g.PROJECTILE_SCENE.instantiate()
	projectile.configure_from_data(0, slot, Vector2.RIGHT, {"muzzle_speed": 900.0, "gravity": 0.0, "linear_damping": 0.0, "max_distance": 100000.0})
	projectile.collision_mask = 0
	projectile.collision_layer = 0
	g.spawn_projectile(projectile, g.get_player_by_slot(1).global_position + offset)
	_tp_rounds[key] = projectile


func _tp_mark(tag: String) -> void:
	var g = _stress_game()
	_tp_marks[tag] = {"t": _time, "p1": g.get_player_by_slot(1).global_position.x, "p2": g.get_player_by_slot(2).global_position.x,
		"r2": _tp_rounds[tag + "_p2round"].global_position.x, "r1": _tp_rounds[tag + "_p1round"].global_position.x}


func _tp_measure(tag: String) -> void:
	var g = _stress_game()
	var m: Dictionary = _tp_marks[tag]
	var dt: float = _time - float(m["t"])
	var result: Dictionary = {
		"p1_run": absf(g.get_player_by_slot(1).global_position.x - float(m["p1"])) / dt,
		"p2_run": absf(g.get_player_by_slot(2).global_position.x - float(m["p2"])) / dt,
		"p2_round": absf(_tp_rounds[tag + "_p2round"].global_position.x - float(m["r2"])) / dt,
		"p1_round": absf(_tp_rounds[tag + "_p1round"].global_position.x - float(m["r1"])) / dt,
		"p2_scale": g.get_player_by_slot(2).time_scale,
	}
	_tp_results[tag] = result
	print("TIME_PROBE %-6s P1 run %.0f px/s | P2 run %.0f px/s | P2 round %.0f px/s | P1 round %.0f px/s | P2 time_scale %.2f" % [tag, result["p1_run"], result["p2_run"], result["p2_round"], result["p1_round"], result["p2_scale"]])
	for key in [tag + "_p2round", tag + "_p1round"]:
		if is_instance_valid(_tp_rounds[key]):
			_tp_rounds[key].queue_free()


func _tp_report() -> void:
	if _tp_results.has("normal") and _tp_results.has("slowed"):
		var normal: Dictionary = _tp_results["normal"]
		var slowed: Dictionary = _tp_results["slowed"]
		var run_ratio: float = float(slowed["p2_run"]) / maxf(float(normal["p2_run"]), 1.0)
		var round_ratio: float = float(slowed["p2_round"]) / maxf(float(normal["p2_round"]), 1.0)
		print("TIME_PROBE ratio slowed/normal: P2 run %.2f, P2 round %.2f, P1 run %.2f, P1 round %.2f" % [run_ratio, round_ratio,
			float(slowed["p1_run"]) / maxf(float(normal["p1_run"]), 1.0), float(slowed["p1_round"]) / maxf(float(normal["p1_round"]), 1.0)])
		_tp_check("slowed player runs at ~35%", absf(run_ratio - 0.35) < 0.06)
		_tp_check("slowed player's rounds fly at ~35%", absf(round_ratio - 0.35) < 0.03)
		_tp_check("caster runs at full speed", absf(float(slowed["p1_run"]) - float(normal["p1_run"])) < 8.0)
		_tp_check("caster's rounds fly at full speed", absf(float(slowed["p1_round"]) - float(normal["p1_round"])) < 5.0)
	if _tp_results.has("after") and _tp_results.has("normal"):
		_tp_check("speed back to normal after", absf(float(_tp_results["after"]["p2_run"]) - float(_tp_results["normal"]["p2_run"])) < 8.0)
	print("TIME_PROBE done, %d failure(s)" % _tp_failures)


func _weather() -> Node:
	return _stress_game().get_node("Arena/Weather")


func _tide() -> Node:
	return _stress_game().get_node("Arena/Tide")


## Moves the pointer onto a world position (through the canvas transform, so it holds under a frozen camera).
func _aim_at(world_position: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = _stress_game().get_viewport().get_canvas_transform() * world_position
	motion.global_position = motion.position
	print("AIM screen=%s p1=%s target=%s" % [motion.position.round(), _p1().global_position.round(), world_position.round()])
	_viewport.push_input(motion, true)


func _place_p1(at: Vector2) -> void:
	var p1 = _stress_game().get_player_by_slot(1)
	p1.global_position = at
	p1.velocity = Vector2.ZERO


func _probe_mark(label: String) -> void:
	var p1 = _stress_game().get_player_by_slot(1)
	_probe_marks[label] = [p1.global_position, _time]


func _probe_report(label: String) -> void:
	var p1 = _stress_game().get_player_by_slot(1)
	var start: Array = _probe_marks[label]
	var dt: float = _time - float(start[1])
	var dx: float = p1.global_position.x - (start[0] as Vector2).x
	print("PROBE %-16s dx=%+.0f over %.2fs (%.0f px/s) wind=%.0f exposure=%.2f grounded=%s" % [label, dx, dt, dx / maxf(dt, 0.01), WorldConditions.wind.x, p1.get_wind_exposure(), p1.is_grounded()])


var _aim_samples: Array = []
var _aim_sampling: bool = false


func _recycler_center() -> Vector2:
	for node in _viewport.find_children("*", "LoadoutRecycler", true, false):
		if node.is_visible_in_tree():
			return node.get_global_rect().get_center()
	print("NO RECYCLER")
	return Vector2(640, 360)


func _offer_center() -> Vector2:
	for node in _viewport.find_children("*", "LoadoutRewardTile", true, false):
		if node.is_visible_in_tree() and node.source_kind == &"offer" and not node.reward.is_empty():
			return node.get_global_rect().get_center()
	print("NO OFFER")
	return Vector2(640, 360)


func _press_key(code: Key) -> void:
	for down in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		_viewport.push_input(event)


func _fill_intermission() -> void:
	var online = root.get_node("OnlineMatch")
	var extensions = root.get_node("ExtensionInventory")
	var armor = root.get_node("ArmorInventory")
	_give_parts(1, "shotgun_mk1:2,fire_rounds_mk1:1")
	_give_parts(2, "sniper_barrel_mk1:1,laser_scope_mk1:2,freeze_rounds_mk1:3")
	var pieces: Dictionary = {}
	for piece in armor.get_reward_definitions():
		pieces[str(piece.item_id)] = piece
	for id in ["light_kevlar_vest_mk1", "jump_boots_mk1"]:
		armor.equip_item(pieces[id].duplicate(true))
	for id in ["reflective_armor_mk1", "frosty_shield_mk1"]:
		armor.equip_for_player(2, pieces[id].duplicate(true))
	for id in ["light_kevlar_vest_mk1", "healing_shield_mk1"]:
		armor.register_item(pieces[id].duplicate(true))
	for entry in [["shotgun_mk1", 2], ["sniper_barrel_mk1", 1], ["laser_scope_mk1", 1]]:
		var item = load("res://scenes/weapons/extensions/weapon_extension_item.gd").create(load("res://scenes/weapons/extensions/%s.tres" % entry[0]), 82.0, entry[1])
		extensions.add_item_for_player(1, item)
	online.match_points = {1: 2, 2: 1}
	online.last_winner_slot = 1
	online.coin_balances = {1: 47, 2: 12}
	online.last_set_earnings = {
		1: {"damage": 268, "damage_coins": 26, "survival_seconds": 74, "survival_coins": 9, "blocked_damage": 45, "block_coins": 4, "first_hit": true, "first_hit_coins": 10, "earned": 49, "base_earned": 49, "interest_bonus": 0, "hits": 11, "best_hit": 62},
		2: {"damage": 212, "damage_coins": 21, "survival_seconds": 74, "survival_coins": 9, "blocked_damage": 90, "block_coins": 8, "first_hit": false, "first_hit_coins": 0, "earned": 38, "base_earned": 38, "interest_bonus": 0, "hits": 7, "best_hit": 81},
	}
	root.get_node("RoundRewardInventory")._rng.seed = 5
	root.get_node("RoundRewardInventory").prepare_for_round(3)


func _sell_log(tag: String) -> void:
	var inv = root.get_node("ExtensionInventory")
	var rri = root.get_node("RoundRewardInventory")
	var offers: int = 0
	for i in range(6):
		if not rri.get_offer(i).is_empty():
			offers += 1
	print("SELL %-28s coins=%d inventory=%d offers=%d ratio=%.2f" % [tag, root.get_node("OnlineMatch").get_local_coin_balance(), inv.get_inventory_for_local().size(), offers, rri.get_sell_ratio()])


# --- Movement probes (dash) ------------------------------------------------------------------------

## Callables run once per frame (probes that watch state continuously).
var _hooks: Array = []
var _dash_spot: Vector2 = Vector2.ZERO
var _dash_was: Dictionary = {}
var _dash_start: Dictionary = {}
var _dash_count: int = 0
var _slide_count: int = 0
var _probe_round: Variant = null
var _dummy_start: Vector2 = Vector2.ZERO


func _p1() -> Node:
	return _stress_game().get_player_by_slot(1)


func _set_dash_mark(mark: int) -> void:
	root.get_node("ResearchManager")._local_marks["dashing"] = mark
	print("PROBE dashing mark=%d cooldown=%.1f shockwave=%s protection=%s" % [mark, root.get_node("ResearchManager").get_dash_cooldown(1), root.get_node("ResearchManager").has_dash_shockwave(1), root.get_node("ResearchManager").has_dash_protection(1)])


## Puts P1 at the start of the flat stretch, facing right, at rest.
func _dash_reset_p1() -> void:
	var p1 = _p1()
	p1.global_position = Vector2(_dash_spot.x + 60.0, _dash_spot.y - 26.0)
	p1.velocity = Vector2.ZERO
	p1.last_dir = 1.0


func _park_dummy(ahead: float) -> void:
	var dummy = _stress_game().get_player_by_slot(2)
	dummy.global_position = Vector2(_dash_spot.x + 60.0 + ahead, _dash_spot.y - 26.0)
	dummy.velocity = Vector2.ZERO
	_dummy_start = dummy.global_position


func _report_dummy(label: String) -> void:
	var dummy = _stress_game().get_player_by_slot(2)
	var p1 = _p1()
	print("PROBE %s dummy moved dx=%+.0f dy=%+.0f | p1 dx_from_start=%+.0f" % [label, dummy.global_position.x - _dummy_start.x, dummy.global_position.y - _dummy_start.y, p1.global_position.x - (_dash_spot.x + 60.0)])
	dummy.global_position = Vector2(_dash_spot.x + 1400.0, _dash_spot.y - 60.0)


## A straight, gravity-free round from the dummy's side, `ahead` px in front of P1, flying at P1.
func _fire_at_p1(ahead: float) -> void:
	var p1 = _p1()
	var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
	shot.configure_from_data(0, 2, Vector2.LEFT, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 25, "max_distance": 700.0})
	_stress_game().spawn_projectile(shot, p1.global_position + Vector2(ahead, 0.0))
	_probe_round = shot


## A plain static floor for movement probes (top-left corner at `top_left`), drawn as a dark slab so it
## shows in captures, and placed in the map so bot navigation sees it. Returns the top-left corner.
func _build_test_floor(top_left: Vector2, width: float, height: float = 24.0) -> Vector2:
	var body: StaticBody2D = StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(width, height)
	shape.shape = rect
	shape.position = Vector2(width, height) * 0.5
	body.add_child(shape)
	var slab: Polygon2D = Polygon2D.new()
	slab.polygon = PackedVector2Array([Vector2.ZERO, Vector2(width, 0.0), Vector2(width, height), Vector2(0.0, height)])
	slab.color = Color(0.16, 0.17, 0.15, 1.0)
	body.add_child(slab)
	body.position = top_left
	var bounds_node = get_first_node_in_group(&"map_bounds")
	var map_root: Node = bounds_node.get_parent() if bounds_node != null and bounds_node.get_parent() != null else _stress_game()
	map_root.add_child(body)
	return top_left


## Hands the movement sync module a packet as if it came from `from_slot`.
func _movement_packet(packet_type: StringName, from_slot: int, payload: Dictionary) -> void:
	var packet: Dictionary = {"type": str(packet_type), "seq": 0, "tick": 0, "from_slot": from_slot, "payload": payload}
	_stress_game()._game_sync.get_module(&"movement").handle_packet(packet)


## Logs every dash of either player (start, and at the end the burst distance and the largest vertical
## speed) and every slide start.
func _watch_dashes() -> void:
	var game = _stress_game()
	if game == null:
		return
	for slot in [1, 2]:
		var p = game.get_player_by_slot(slot)
		if p == null:
			continue
		var now: bool = p._dashing
		var was: bool = bool(_dash_was.get(slot, false))
		if now and not was:
			_dash_count += 1
			_dash_start[slot] = [p.global_position, _time, 0.0]
			print("DASH start slot=%d t=%.2f dir=%+.0f grounded=%s protected=%s" % [slot, _time, p.get_dash_direction(), p.is_grounded(), p.is_dash_protected()])
		elif now:
			_dash_start[slot][2] = maxf(float(_dash_start[slot][2]), absf(p.velocity.y))
		elif was:
			var start: Array = _dash_start[slot]
			print("DASH end   slot=%d t=%.2f burst_dx=%+.0f dy=%+.0f took=%.3f max_vy=%.0f" % [slot, _time, p.global_position.x - (start[0] as Vector2).x, p.global_position.y - (start[0] as Vector2).y, _time - float(start[1]), float(start[2])])
		_dash_was[slot] = now
		var sliding: bool = p._state_machine.current_state != null and p._state_machine.current_state.name == &"SlideState"
		if sliding and not bool(_dash_was.get(slot + 10, false)):
			_slide_count += 1
			print("SLIDE start slot=%d t=%.2f x=%.0f" % [slot, _time, p.global_position.x])
		_dash_was[slot + 10] = sliding
		if OS.has_environment("BF_SLIDE_TRACE") and p.ai_brain != null:
			var planned: bool = p.ai_brain._timed.is_pending(&"slide")
			if planned and not bool(_dash_was.get(slot + 20, false)):
				print("PLAN slide slot=%d t=%.2f dir=%+.0f grounded=%s state=%s" % [slot, _time, float(p.ai_brain._timed.data_of(&"slide")), p.is_grounded(), p._state_machine.current_state.name])
			_dash_was[slot + 20] = planned


# --- Movement probes (wall jumps) -----------------------------------------------------------------

var _wall_stats: Dictionary = {}


## Removes the arena's terrain and builds the wall rig: a long floor (top 640), a 400 px wall block at
## x 800-1060 (top 240) and a low platform at x 360-560 whose underside is 100 px up.
func _build_wall_rig() -> void:
	_clear_terrain()
	_build_test_floor(Vector2(100.0, 640.0), 1300.0, 40.0)
	_build_test_floor(Vector2(800.0, 240.0), 260.0, 400.0)
	_build_test_floor(Vector2(360.0, 520.0), 200.0, 20.0)


func _clear_terrain() -> void:
	for body in _stress_game().find_children("*", "StaticBody2D", true, false):
		body.get_parent().remove_child(body)
		body.queue_free()


## The bot climb rig: floor (top 640), a 160 px step at x 420-660 and a 400 px wall block at x 900-1160.
func _build_climb_rig() -> void:
	_clear_terrain()
	_build_test_floor(Vector2(100.0, 640.0), 1300.0, 40.0)
	_build_test_floor(Vector2(420.0, 480.0), 240.0, 160.0)
	_build_test_floor(Vector2(900.0, 240.0), 260.0, 400.0)


## Sends a bot to the nav point nearest `goal` and keeps it there (no goal searches of its own).
func _bot_goal(player: Node, goal: Vector2) -> void:
	var brain = player.ai_brain
	brain._ensure_navigation()
	brain._goal_point = brain._nav.nearest_point(goal, 120.0)
	brain._plan_path(player.global_position + Vector2(0.0, player.hover_dist))
	var moves: PackedStringArray = PackedStringArray()
	for index in range(brain._path.size() - 1):
		moves.append(str(int(brain._nav.get_move(int(brain._path[index]), int(brain._path[index + 1]))["move"])))
	print("CLIMB slot=%d goal=%s reach=%.0f path=%d moves=%s (3 = climb)" % [player.player_slot, goal, brain._climb_reach(), brain._path.size(), ",".join(moves)])


func _hold_bot_goals() -> void:
	for slot in [1, 2]:
		var p = _stress_game().get_player_by_slot(slot)
		if p != null and p.ai_brain != null:
			p.ai_brain._replan_timer = 999.0
			p.ai_brain._search_queue.clear()


func _set_wall_mark(mark: int) -> void:
	root.get_node("ResearchManager")._local_marks["wall_jumps"] = mark


func _wall_reset(at: Vector2) -> void:
	var p1 = _p1()
	p1.global_position = at
	p1.velocity = Vector2.ZERO
	p1.last_dir = 1.0
	p1._state_machine.change_state("RunState")
	_wall_stats = {"start_y": at.y, "min_y": at.y, "cling": 0.0, "topped": false, "stuck": 0.0, "stuck_max": 0.0, "prev_pos": at}


## Climb height (body centre above the start), most wall jumps in one airtime, time spent clinging, whether
## the player stood on the wall top, and the longest time hung motionless in the air (stuck).
func _watch_wall() -> void:
	if _wall_stats.is_empty():
		return
	var p1 = _p1()
	_wall_stats["min_y"] = minf(float(_wall_stats["min_y"]), p1.global_position.y)
	var grounded: bool = p1.is_grounded()
	var clinging: bool = p1.get("_wall_cling_timer") != null and float(p1.get("_wall_cling_timer")) > 0.0
	if clinging:
		_wall_stats["cling"] = float(_wall_stats["cling"]) + 1.0 / 60.0
	if grounded and p1.global_position.y < 250.0:
		_wall_stats["topped"] = true
	_wall_stats["used_max"] = maxi(int(_wall_stats.get("used_max", 0)), p1.get_wall_jumps_used())
	# Stuck: airborne, not clinging, and not moving for a while (hung on a corner or an edge).
	if not grounded and not clinging and p1.global_position.distance_to(_wall_stats["prev_pos"]) < 0.1:
		_wall_stats["stuck"] = float(_wall_stats["stuck"]) + 1.0 / 60.0
		_wall_stats["stuck_max"] = maxf(float(_wall_stats["stuck_max"]), float(_wall_stats["stuck"]))
	else:
		_wall_stats["stuck"] = 0.0
	_wall_stats["prev_pos"] = p1.global_position
	if OS.has_environment("BF_WALL_TRACE"):
		var used: int = p1.get_wall_jumps_used()
		if used != int(_wall_stats.get("used", 0)):
			print("TRACE t=%.2f used=%d y=%.0f vy=%.0f state=%s on_wall=%s" % [_time, used, p1.global_position.y, p1.velocity.y, p1._state_machine.current_state.name, p1.is_on_wall()])
			_wall_stats["used"] = used


func _report_wall(label: String) -> void:
	print("WALL %s climb=%.0f px wall_jumps=%d cling=%.2f s stood_on_top=%s longest_stuck=%.2f s" % [label, float(_wall_stats["start_y"]) - float(_wall_stats["min_y"]), int(_wall_stats.get("used_max", 0)), float(_wall_stats["cling"]), _wall_stats["topped"], float(_wall_stats["stuck_max"])])


# --- Movement probes (slide) ----------------------------------------------------------------------

var _slide_stats: Dictionary = {}


## Floor (top 640), a low tunnel at x 700-900 whose ceiling is 30 px above the floor, and a dead-end
## pocket at x 960-1100 under the same low ceiling, closed by a wall at x 1100-1140.
func _build_slide_rig() -> void:
	_clear_terrain()
	_build_test_floor(Vector2(100.0, 640.0), 1300.0, 40.0)
	_build_test_floor(Vector2(700.0, 590.0), 200.0, 20.0)
	_build_test_floor(Vector2(960.0, 590.0), 140.0, 20.0)
	_build_test_floor(Vector2(1100.0, 400.0), 40.0, 240.0)


func _set_slide_mark(mark: int) -> void:
	root.get_node("ResearchManager")._local_marks["sliding"] = mark
	_slide_stats = {}


## A straight round from the right at the given height (world y), `ahead` px in front of P1, flying left.
func _fire_at_height(y: float, ahead: float) -> void:
	var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
	shot.configure_from_data(0, 2, Vector2.LEFT, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 25, "max_distance": 700.0})
	_stress_game().spawn_projectile(shot, Vector2(_p1().global_position.x + ahead, y))


## Per slide: time in the slide, distance, top speed, how long it sat still (stuck) and whether the player
## ever stood up without room (overlapping a ceiling).
func _watch_slide() -> void:
	var p1 = _p1()
	var sliding: bool = p1._state_machine.current_state.name == &"SlideState"
	if sliding and not bool(_slide_stats.get("active", false)):
		_slide_stats = {"active": true, "start_x": p1.global_position.x, "start_t": _time, "top": 0.0, "still": 0.0, "still_max": 0.0, "prev": p1.global_position, "bad_stand": 0, "jump_x": _slide_stats.get("jump_x", 0.0)}
	if sliding:
		_slide_stats["top"] = maxf(float(_slide_stats["top"]), absf(p1.velocity.x))
		if p1.global_position.distance_to(_slide_stats["prev"]) < 0.1:
			_slide_stats["still"] = float(_slide_stats["still"]) + 1.0 / 60.0
			_slide_stats["still_max"] = maxf(float(_slide_stats["still_max"]), float(_slide_stats["still"]))
		else:
			_slide_stats["still"] = 0.0
		_slide_stats["prev"] = p1.global_position
	elif bool(_slide_stats.get("active", false)):
		_slide_stats["active"] = false
		_slide_stats["end_x"] = p1.global_position.x
		_slide_stats["took"] = _time - float(_slide_stats["start_t"])
	if not _slide_stats.is_empty() and not sliding and p1.is_grounded() and not p1.has_headroom():
		_slide_stats["bad_stand"] = int(_slide_stats.get("bad_stand", 0)) + 1


func _report_slide(label: String) -> void:
	var p1 = _p1()
	if not _slide_stats.has("start_x"):
		print("SLIDE %s never slid" % label)
		return
	print("SLIDE %s took=%.2f s distance=%+.0f top_speed=%.0f longest_still=%.2f s stood_without_room=%d frames now x=%.0f state=%s" % [label, float(_slide_stats.get("took", -1.0)), float(_slide_stats.get("end_x", p1.global_position.x)) - float(_slide_stats["start_x"]), float(_slide_stats["top"]), float(_slide_stats["still_max"]), int(_slide_stats.get("bad_stand", 0)), p1.global_position.x, p1._state_machine.current_state.name])


# --- Air Jump / Ground Slam / extension trait probes ---------------------------------------------------

var _air_stats: Dictionary = {}


func _set_air_marks(air: int, slam: int) -> void:
	var research = root.get_node("ResearchManager")
	research._local_marks["air_jump"] = air
	research._local_marks["ground_slam"] = slam
	# The sandbox hands out Mk I of both for free; a 0 here still means Mk I there.


func _air_reset(at: Vector2) -> void:
	_wall_reset(at)
	_air_stats = {"start_y": at.y, "min_y": at.y, "landed_t": 0.0, "dummy_min_y": 616.0, "was_slamming": false}


func _watch_air() -> void:
	if _air_stats.is_empty() or _stress_game() == null:
		return
	var p1 = _p1()
	_air_stats["min_y"] = minf(float(_air_stats["min_y"]), p1.global_position.y)
	if p1.is_slamming():
		_air_stats["was_slamming"] = true
	elif bool(_air_stats["was_slamming"]) and float(_air_stats["landed_t"]) == 0.0:
		_air_stats["landed_t"] = _time
	var dummy = _stress_game().get_player_by_slot(2)
	_air_stats["dummy_min_y"] = minf(float(_air_stats["dummy_min_y"]), dummy.global_position.y)


## Presses jump once, the first frame P1 falls within 24 px of the floor (top 640), and holds it 0.3 s.
func _press_jump_near_floor() -> void:
	var p1 = _p1()
	if _air_stats.get("near_pressed", false) or p1.velocity.y <= 0.0 or p1.global_position.y < 640.0 - 24.0 - 24.0:
		return
	_air_stats["near_pressed"] = true
	_air_stats["count_at_press"] = p1._air_jump_count
	_air_stats["min_y"] = 616.0
	Input.action_press(&"p1_jump")
	create_timer(0.3).timeout.connect(func(): Input.action_release(&"p1_jump"))
	_hooks.erase(_press_jump_near_floor)


func _report_air(label: String) -> void:
	print("AIR %s peak=%.0f px air_jumps_used=%d" % [label, float(_air_stats["start_y"]) - float(_air_stats["min_y"]), _p1()._air_jumps_used])


func _print_extension_marks() -> void:
	var dir: DirAccess = DirAccess.open("res://scenes/weapons/extensions")
	var names: Array = []
	for file in dir.get_files():
		if file.ends_with(".tres"):
			names.append(file)
	names.sort()
	for file in names:
		var definition = load("res://scenes/weapons/extensions/" + file)
		for mark in [1, 2, 3]:
			var item = load("res://scenes/weapons/extensions/weapon_extension_item.gd").create(definition, 100.0, mark)
			var stats: Dictionary = item.build_effective_stats()
			print("EXT %s mk%d tags=%s effects=%s trait=\"%s\"" % [definition.extension_id, mark, str(stats["projectile_tags"]), str((stats["projectile_effects"] as Dictionary).keys()), definition.get_mark_trait(mark)])


func _trait_setup(_label: String) -> void:
	var dummy = _stress_game().get_player_by_slot(2)
	dummy.status_effect_manager.clear_all()
	dummy.health_component.health = 60
	dummy._block_active = false
	dummy._stun_timer = 0.0
	dummy.global_position = Vector2(640.0, 616.0)
	dummy.velocity = Vector2.ZERO
	dummy._state_machine.change_state("RunState")
	_dummy_start = dummy.global_position
	_air_stats = {"hp0": 60}
	if _label in ["guard_chip_blocked", "blocked_plain", "drill_through_shield"]:
		_block_dummy()


## Raises the dummy's shield toward P1's side (left) for the whole trial.
func _block_dummy() -> void:
	var dummy = _stress_game().get_player_by_slot(2)
	dummy.last_dir = -1.0
	dummy._begin_block()
	dummy._block_timer = 5.0
	print("TRAIT dummy blocking=%s guard_broken=%s" % [dummy._block_active, dummy.is_guard_broken()])


## A straight round from P1 (slot 1) at the dummy, `behind` px to its left.
func _trait_fire(effects: Dictionary, tags: Array, behind: float) -> void:
	var dummy = _stress_game().get_player_by_slot(2)
	var shot = load("res://scenes/projectiles/projectile.tscn").instantiate()
	shot.configure_from_data(0, 1, Vector2.RIGHT, {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 20, "max_distance": 1400.0, "extension_tags": tags, "extension_effects": effects})
	_stress_game().spawn_projectile(shot, dummy.global_position + Vector2(-behind, -6.0))


func _trait_report(label: String) -> void:
	var dummy = _stress_game().get_player_by_slot(2)
	var hp_before_heal: int = dummy.health_component.health
	dummy.health_component.heal(10)
	var healed: int = dummy.health_component.health - hp_before_heal
	print("TRAIT %s damage=%d dx=%+.0f stunned=%s frozen=%s slow=%.2f healed=%d guard_broken=%s" % [label, int(_air_stats.get("hp0", 60)) - hp_before_heal, dummy.global_position.x - _dummy_start.x, dummy._stun_timer > 0.0, dummy.status_effect_manager.has_effect(&"frozen"), dummy.status_effect_manager.get_slow_multiplier(), healed, dummy.is_guard_broken()])


func _open_sandbox_loadout() -> void:
	get_first_node_in_group(&"game_world").get_node("HUD/PauseMenu")._on_loadout_pressed()


## Sets P1's own copy of the part to that mark and hovers its tile, so the inspector shows it.
func _inspect_part(id: String, mark: int) -> void:
	var inv = root.get_node("ExtensionInventory")
	for item in inv.get_inventory_for_player(1):
		if str(item.get_definition_id()) == id:
			item.mark = mark
	_lo_mouse_to(Vector2(4.0, 4.0))
	_lo_mouse_to_tile(id, Vector2.ZERO)


# --- Bot loop detector ------------------------------------------------------------------------------------

var _loop_samples: Dictionary = {}
var _loop_flags: Array = []
var _loop_next_sample: float = 0.0
var _loop_last_flag: Dictionary = {}
var _loop_traced: Dictionary = {}
var _loop_slams: Dictionary = {}
var _loop_last_state: Dictionary = {}
var _loop_trace_slot: int = 0
var _loop_trace_until: float = 0.0


## Every 0.2 s per bot: where it is, which way it pushes, whether it is pressing jump, its goal and path.
func _watch_loops() -> void:
	if _time < _loop_next_sample or _stress_game() == null:
		return
	_loop_next_sample = _time + 0.2
	for slot in [1, 2]:
		var p = _stress_game().get_player_by_slot(slot)
		if p == null or p.ai_brain == null:
			continue
		var b = p.ai_brain
		if p.is_eliminated() or not p.movement_enabled:
			_loop_samples[slot] = []
			continue
		var state_now: String = str(p._state_machine.current_state.name)
		if state_now == "SlamState" and str(_loop_last_state.get(slot, "")) != "SlamState":
			_loop_slams[slot] = int(_loop_slams.get(slot, 0)) + 1
		_loop_last_state[slot] = state_now
		var list: Array = _loop_samples.get(slot, [])
		list.append({"t": _time, "pos": p.global_position, "dir": signf(b.move_direction), "jump": b.jump_held,
			"goal": b._goal_point, "path": b._path.size(), "index": b._path_index, "state": str(p._state_machine.current_state.name),
			"target_dx": (b._target.global_position.x - p.global_position.x) if b._target != null else 0.0, "climb": b._climb_direction})
		while not list.is_empty() and _time - float(list[0]["t"]) > 6.0:
			list.pop_front()
		_loop_samples[slot] = list
		if list.size() < 28:
			continue
		var box: Rect2 = Rect2(list[0]["pos"], Vector2.ZERO)
		var turns: int = 0
		var jumps: int = 0
		var goals: Dictionary = {}
		var travelled: float = 0.0
		var last_dir: float = 0.0
		var last_jump: bool = false
		var states: Dictionary = {}
		for i in range(list.size()):
			var sample: Dictionary = list[i]
			box = box.expand(sample["pos"])
			if i > 0:
				travelled += (sample["pos"] as Vector2).distance_to(list[i - 1]["pos"])
			var d: float = float(sample["dir"])
			if d != 0.0 and last_dir != 0.0 and d != last_dir:
				turns += 1
			if d != 0.0:
				last_dir = d
			if bool(sample["jump"]) and not last_jump:
				jumps += 1
			last_jump = bool(sample["jump"])
			goals[sample["goal"]] = true
			states[sample["state"]] = int(states.get(sample["state"], 0)) + 1
		var small: bool = box.size.x < 220.0 and box.size.y < 160.0
		if small and travelled > 500.0 and (turns >= 6 or jumps >= 5):
			if _time - float(_loop_last_flag.get(slot, -100.0)) < 6.0:
				continue
			_loop_last_flag[slot] = _time
			var last: Dictionary = list[-1]
			var flag: String = "LOOP t=%.1f P%d box=%s travelled=%.0f turns=%d jumps=%d goals=%s path=%d/%d states=%s target_dx=%.0f climb=%.0f world=%s" % [
				_time, slot, str(box.position.round()) + "+" + str(box.size.round()), travelled, turns, jumps, str(goals.keys()),
				int(last["index"]), int(last["path"]), str(states), float(last["target_dx"]), float(last["climb"]), str(root.get_node("UserSettings").get_value(&"progress_bot_world"))]
			print(flag)
			_loop_flags.append(flag)
			if absf(float(last["target_dx"])) > 400.0 and not _loop_traced.has(slot):
				_loop_traced[slot] = true
				_loop_trace_slot = slot
				_loop_trace_until = _time + 2.0
	if _loop_trace_slot > 0 and _time < _loop_trace_until:
		var p = _stress_game().get_player_by_slot(_loop_trace_slot)
		var b = p.ai_brain
		var moves: PackedStringArray = PackedStringArray()
		for idx in range(b._path.size() - 1):
			moves.append("%d>%d:%d" % [b._path[idx], b._path[idx + 1], int(b._nav.get_move(int(b._path[idx]), int(b._path[idx + 1]))["move"])])
		var cur: Vector2 = b._nav.points[int(b._path[b._path_index])] if b._path_index < b._path.size() else Vector2.INF
		var next_move: String = "-"
		if b._path_index > 0 and b._path_index < b._path.size():
			next_move = "%d>%d:%d" % [b._path[b._path_index - 1], b._path[b._path_index], int(b._nav.get_move(int(b._path[b._path_index - 1]), int(b._path[b._path_index]))["move"])]
		print("LTRACE t=%.1f P%d pos=%s v=%s st=%s dir=%.1f jump=%s idx=%d/%d last_move=%s cur=%s goal=%d air=%d>%d airborne=%s stuck=%.2f events=%d avoid=%d fidget=%.0f" % [_time, _loop_trace_slot, p.global_position.round(), p.velocity.round(), p._state_machine.current_state.name, b.move_direction, b.jump_held, b._path_index, b._path.size(), next_move, cur.round() if cur != Vector2.INF else cur, b._goal_point, b._air_move_from, b._air_move_to, b._air_move_airborne, b._stuck_timer, b._memory.stuck_count(), b._memory.avoided_count(), b._fidget_x])


func _report_loops() -> void:
	print("LOOPS total=%d over %.0f s" % [_loop_flags.size(), _time])
	for slot in [1, 2]:
		var p = _stress_game().get_player_by_slot(slot)
		print("MOVES P%d air_jumps=%d slams=%d" % [slot, p._air_jump_count, int(_loop_slams.get(slot, 0))])


# --- Bot hazard / condition play ------------------------------------------------------------------------------

var _haz: Dictionary = {}
var _haz_last: float = 0.0


## Equips a bot's slot with parts from "id:mark,id:mark" (the bot keeps them between sets).
func _give_parts(slot: int, spec: String) -> void:
	var inv = root.get_node("ExtensionInventory")
	for entry in spec.split(",", false):
		var bits: PackedStringArray = entry.split(":")
		var definition = load("res://scenes/weapons/extensions/%s.tres" % bits[0])
		var item = load("res://scenes/weapons/extensions/weapon_extension_item.gd").create(definition, 100.0, int(bits[1]) if bits.size() > 1 else 1)
		inv.add_item_for_player(slot, item)
		inv.equip_item_for_player(slot, item)
	print("HAZ P%d parts=%s" % [slot, spec])


func _watch_hazard_play() -> void:
	var g = _stress_game()
	if g == null:
		return
	var delta: float = _time - _haz_last
	_haz_last = _time
	if delta <= 0.0 or delta > 0.2:
		return
	for slot in [1, 2]:
		var p = g.get_player_by_slot(slot)
		var other = g.get_player_by_slot(3 - slot)
		if p == null or other == null or p.is_eliminated() or not p.movement_enabled:
			continue
		var stats: Dictionary = _haz.get(slot, {"fire_in": 0.0, "fire_near": 0.0, "burn_hp": 0, "marked": 0.0, "marked_dist": 0.0, "marked_los": 0.0, "broken": 0.0, "broken_blocks": 0, "broken_dodges": 0, "hp_last": p.health_component.health})
		var hazards: Array[Dictionary] = BotHazardsRef().collect(get_root_tree(), slot)
		var danger: float = BotHazardsRef().danger_at(hazards, p.global_position)
		if danger > 0.0:
			stats["fire_in"] = float(stats["fire_in"]) + delta
		for hazard in hazards:
			if (hazard["area"] as Rect2).grow(160.0).has_point(p.global_position):
				stats["fire_near"] = float(stats["fire_near"]) + delta
				break
		var effects = p.status_effect_manager
		if effects.has_effect(&"burn") or danger > 0.0:
			stats["burn_hp"] = int(stats["burn_hp"]) + maxi(int(stats["hp_last"]) - p.health_component.health, 0)
		if effects.has_mark_from(other.player_slot):
			stats["marked"] = float(stats["marked"]) + delta
			stats["marked_dist"] = float(stats["marked_dist"]) + p.global_position.distance_to(other.global_position) * delta
			var query := PhysicsRayQueryParameters2D.create(other.global_position, p.global_position, 1, [other.get_rid(), p.get_rid()])
			if p.get_world_2d().direct_space_state.intersect_ray(query).is_empty():
				stats["marked_los"] = float(stats["marked_los"]) + delta
		if p.is_guard_broken():
			stats["broken"] = float(stats["broken"]) + delta
			if p.ai_brain.block_pressed:
				stats["broken_blocks"] = int(stats["broken_blocks"]) + 1
			if p.ai_brain.dash_pressed or p.ai_brain.jump_pressed or p.ai_brain.slide_pressed:
				stats["broken_dodges"] = int(stats["broken_dodges"]) + 1
		stats["hp_last"] = p.health_component.health
		_haz[slot] = stats


func BotHazardsRef():
	return load("res://scenes/player/bot/bot_hazards.gd")


func get_root_tree() -> SceneTree:
	return self


func _report_hazard_play() -> void:
	for slot in [1, 2]:
		var st: Dictionary = _haz.get(slot, {})
		if st.is_empty():
			continue
		var marked: float = maxf(float(st["marked"]), 0.001)
		print("HAZ P%d fire_in=%.1fs fire_near=%.1fs burn_hp=%d marked=%.1fs avg_dist=%.0f los_share=%.2f broken=%.1fs blocks=%d dodges=%d" % [slot, float(st["fire_in"]), float(st["fire_near"]), int(st["burn_hp"]), float(st["marked"]), float(st["marked_dist"]) / marked, float(st["marked_los"]) / marked, float(st["broken"]), int(st["broken_blocks"]), int(st["broken_dodges"])])


var _fire_trial: Dictionary = {}
var _fire_total: float = 0.0
var _fire_count: int = 0


func _watch_fire_escape() -> void:
	if _fire_trial.is_empty() or _stress_game() == null:
		return
	var p2 = _stress_game().get_player_by_slot(2)
	var hazards: Array[Dictionary] = BotHazardsRef().collect(self, 2)
	var inside: bool = BotHazardsRef().danger_at(hazards, p2.global_position) > 0.0
	if not inside or _time - float(_fire_trial["start"]) > 3.4:
		var stood: float = _time - float(_fire_trial["start"])
		print("FIRE stood=%.2fs out=%s state=%s" % [stood, not inside, p2._state_machine.current_state.name])
		_fire_total += stood
		_fire_count += 1
		_fire_trial = {}


## --- Kill cam (killcam_flow, killcam_look) ----------------------------------------------------------------

var _kc_frames: int = 0
var _kc_checks: int = 0
var _kc_failures: int = 0
var _kc_marks: Dictionary = {}
var _kc_was_playing: bool = false
var _kc_phase_frames: Array = []
var _kc_down: Dictionary = {}
var _kc_respawns: Array = []


func _kc_cam() -> Node:
	var g = _stress_game()
	return g.get_kill_cam() if g != null and g.has_method(&"get_kill_cam") else null


func _kc_check(label: String, ok: bool, detail: String = "") -> void:
	_kc_checks += 1
	if not ok:
		_kc_failures += 1
	print("KILLCAM %s %s%s" % ["PASS" if ok else "FAIL", label, ("  [" + detail + "]") if detail != "" and not ok else ""])


func _kc_report() -> void:
	print("KILLCAM %s %d/%d checks" % ["PASS" if _kc_failures == 0 else "FAIL", _kc_checks - _kc_failures, _kc_checks])


func _kc_on_phase(phase: StringName) -> void:
	_kc_phase_frames.append([str(phase), _kc_frames])


## Every frame: replay runs (start / end frame, real seconds: one frame is 1/60 s at --fixed-fps 60), the
## late skip of the match test, and when each fighter went down and came back.
func _kc_watch() -> void:
	_kc_frames += 1
	var kc = _kc_cam()
	var playing: bool = kc != null and kc.is_playing()
	if playing and not _kc_was_playing:
		_kc_marks["run_start"] = _kc_frames
	elif _kc_was_playing and not playing:
		var start: int = int(_kc_marks.get("run_start", _kc_frames))
		var runs: Array = _kc_marks.get("runs", [])
		var label: String = str(kc.last_decision.get("label", "")) if kc != null else ""
		runs.append({"start_frame": start, "end_frame": _kc_frames, "seconds": float(_kc_frames - start) / 60.0, "label": label})
		_kc_marks["runs"] = runs
		print("KILLCAM run \"%s\" %.2f s, time_scale after %.3f" % [label, float(_kc_frames - start) / 60.0, Engine.time_scale])
	_kc_was_playing = playing
	if playing:
		_kc_marks["min_scale"] = minf(float(_kc_marks.get("min_scale", 1.0)), Engine.time_scale)
	if playing and _kc_marks.get("late_skip", false) == true and float(kc._since_trigger) > 2.7:
		_kc_marks["late_skip"] = false
		_push_action("ui_cancel")
		_kc_marks["late_skip_result"] = "kept playing" if kc.is_playing() else "stopped"
	var g = _stress_game()
	if g == null:
		return
	for slot in [1, 2]:
		var p = g.get_player_by_slot(slot)
		if p == null:
			continue
		if p.is_eliminated() and not _kc_down.has(slot):
			_kc_down[slot] = _kc_frames
		elif not p.is_eliminated() and _kc_down.has(slot):
			_kc_respawns.append([slot, int(_kc_down[slot]), _kc_frames])
			_kc_down.erase(slot)


## The bot stands still and never shoots: kills in these tests come from the scripted rounds only.
func _kc_calm_bot() -> void:
	var g = _stress_game()
	if g != null:
		g.get_player_by_slot(2).configure_ai_control(2, -1)


## A gravity-free, deadly round from killer's side, 70 px from the victim and flying at it.
func _kc_kill(killer_slot: int, victim_slot: int, extra: Dictionary = {}) -> void:
	var g = _stress_game()
	var victim = g.get_player_by_slot(victim_slot)
	var from: Vector2 = victim.global_position + Vector2(-70.0 if killer_slot == 1 else 70.0, 0.0)
	var data: Dictionary = {"muzzle_speed": 900.0, "gravity": 0.0, "damage": 999, "max_distance": 400.0}
	data.merge(extra, true)
	var shot = g.PROJECTILE_SCENE.instantiate()
	shot.configure_from_data(0, killer_slot, (victim.global_position - from).normalized(), data)
	g.spawn_projectile(shot, from)


## The last kill banner (set flow) lasted no longer than POINT_TRANSITION_SECONDS and the replay was over before it ended.
func _kc_banner_check(label: String) -> void:
	var start: int = -1
	var end: int = -1
	for i in range(_kc_phase_frames.size() - 1, -1, -1):
		if _kc_phase_frames[i][0] == "kill_banner":
			start = int(_kc_phase_frames[i][1])
			if i + 1 < _kc_phase_frames.size():
				end = int(_kc_phase_frames[i + 1][1])
			break
	if start < 0 or end < 0:
		_kc_check("%s: banner seen" % label, false, str(_kc_phase_frames))
		return
	var seconds: float = float(end - start) / 60.0
	_kc_check("%s: banner %.2f s (at most 2.50)" % [label, seconds], seconds <= 2.5 + 0.04)
	_kc_replay_inside(label, start, end)


## First-to-N duel: the fighter came back no later than POINT_TRANSITION_SECONDS after going down, replay over by then.
func _kc_respawn_check(label: String) -> void:
	if _kc_respawns.is_empty():
		_kc_check("%s: respawn seen" % label, false)
		return
	var last: Array = _kc_respawns[-1]
	var seconds: float = float(int(last[2]) - int(last[1])) / 60.0
	_kc_check("%s: next round after %.2f s (at most 2.50)" % [label, seconds], seconds <= 2.5 + 0.06)
	_kc_replay_inside(label, int(last[1]), int(last[2]))


func _kc_replay_inside(label: String, start: int, end: int) -> void:
	var runs: Array = _kc_marks.get("runs", [])
	if not runs.is_empty() and int(runs[-1]["start_frame"]) >= start:
		_kc_check("%s: replay over %d frames before the next round" % [label, end - int(runs[-1]["end_frame"])], int(runs[-1]["end_frame"]) <= end)
	_kc_check("%s: time_scale back to exactly 1" % label, Engine.time_scale == 1.0)


## Kill names from notes as the hit sites leave them (projectile, fire patch, border, shark, shove sites).
func _kc_label_checks() -> void:
	var g = _stress_game()
	var kc = _kc_cam()
	var p2 = g.get_player_by_slot(2)
	var cases: Array = [
		["bouncy_bullets_mk1:3"],
		[&"round", {"bounced": true, "walls": 0, "distance": 320.0, "extensions": ["bouncy_bullets_mk1"], "look": "bouncy_bullets_mk1"}, &"", "Ricochet · Bouncy Bullets MK III", true],
		["drill_bullets_mk1:2"],
		[&"round", {"bounced": false, "walls": 1, "distance": 300.0, "extensions": ["drill_bullets_mk1"], "look": "drill_bullets_mk1"}, &"", "Through the wall · Drill Bullets MK II", true],
		[&"round", {"bounced": false, "walls": 0, "distance": 742.0, "extensions": ["sniper_barrel_mk1"], "look": "sniper_barrel_mk1"}, &"", "Sniper · 740 px", true],
		[&"round", {"bounced": false, "walls": 0, "distance": 420.0, "extensions": ["sniper_barrel_mk1"], "look": "sniper_barrel_mk1"}, &"", "Sniper Barrel", false],
		[&"round", {"bounced": false, "walls": 0, "distance": 200.0, "extensions": [], "look": ""}, &"", "Knockout", false],
		[&"fire", {"slot": 1}, &"impact", "Into the fire", true],
		[&"border", {}, &"slam", "Slam · Over the edge", true],
		[&"shark", {}, &"dash", "Fed to the sharks", true],
		[&"shark", {}, &"", "Shark", false],
	]
	for case in cases:
		if case.size() == 1:
			_give_parts(1, case[0])
			continue
		kc._damage_notes.clear()
		kc._shove_notes.clear()
		kc._on_damage_noted(p2, case[0], case[1])
		if case[2] != &"":
			kc._on_shove_noted(p2, 1, case[2])
		var named: Dictionary = kc.describe_kill(2)
		_kc_check("name \"%s\"%s" % [case[3], " (highlight)" if case[4] else ""], named["label"] == case[3] and named["highlight"] == case[4], str(named))
	kc._damage_notes.clear()
	kc._shove_notes.clear()


## Both fighters on the look rig, at rest, facing each other.
func _kc_place(p1_x: float, p2_x: float) -> void:
	var g = _stress_game()
	for slot in [1, 2]:
		var p = g.get_player_by_slot(slot)
		p.global_position = Vector2(p1_x if slot == 1 else p2_x, _dash_spot.y - 26.0)
		p.velocity = Vector2.ZERO
		p.last_dir = 1.0 if slot == 1 else -1.0
		p.set_controls_enabled(false)


## P1's Bouncy Bullets round, fired down at the floor halfway to P2 so it comes off it into P2's body.
func _kc_ricochet() -> void:
	var g = _stress_game()
	var p1 = g.get_player_by_slot(1)
	var p2 = g.get_player_by_slot(2)
	var from: Vector2 = p1.global_position + Vector2(18.0, -6.0)
	var floor_point: Vector2 = Vector2(lerpf(from.x, p2.global_position.x, 0.62), _dash_spot.y)
	var shot = g.PROJECTILE_SCENE.instantiate()
	shot.configure_from_data(0, 1, (floor_point - from).normalized(), {"muzzle_speed": 820.0, "gravity": 0.0, "damage": 999, "max_distance": 900.0,
		"extension_tags": ["bouncy"], "extension_effects": {"bouncy": {"bounces": 2}}, "source_extensions": ["bouncy_bullets_mk1"]})
	g.spawn_projectile(shot, from)
	print("KILLCAM look: ricochet fired from %s at the floor %s" % [from.round(), floor_point.round()])


## P1's sniper round across the rig at a parked P2.
func _kc_sniper() -> void:
	var g = _stress_game()
	var p1 = g.get_player_by_slot(1)
	var p2 = g.get_player_by_slot(2)
	var from: Vector2 = p1.global_position + Vector2(18.0, -4.0)
	var shot = g.PROJECTILE_SCENE.instantiate()
	shot.configure_from_data(0, 1, (p2.global_position - from).normalized(), {"muzzle_speed": 1500.0, "gravity": 0.0, "damage": 999, "max_distance": 1400.0,
		"source_extensions": ["sniper_barrel_mk1"]})
	g.spawn_projectile(shot, from)


var _kc_cost_frames: PackedFloat32Array = PackedFloat32Array()
var _kc_cost_prev: int = 0


func _kc_cost_tick() -> void:
	var now: int = Time.get_ticks_usec()
	if _kc_cost_prev > 0:
		_kc_cost_frames.append(float(now - _kc_cost_prev) / 1000.0)
	_kc_cost_prev = now


func _kc_cost_report(label: String) -> void:
	var total: float = 0.0
	for ms in _kc_cost_frames:
		total += ms
	print("KC_COST %s: mean frame %.3f ms over %d frames, nodes %d" % [label, total / maxf(float(_kc_cost_frames.size()), 1.0), _kc_cost_frames.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	_kc_cost_frames.clear()
