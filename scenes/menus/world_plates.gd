class_name WorldPlates
extends RefCounted

## Pictures of the worlds for the menus: the landscape and a ledge of its ground, shot from the game itself
## (tools/build_menu_plates.py). Loaded on first use, so the title screen only waits for the one it shows.

const PATH: String = "res://assets/menu/%s_%s.webp"

static var _loaded: Dictionary = {}


static func back(world_id: StringName) -> Texture2D:
	return _plate(world_id, "back")


static func ledge(world_id: StringName) -> Texture2D:
	return _plate(world_id, "ledge")


static func _plate(world_id: StringName, part: String) -> Texture2D:
	var path: String = PATH % [str(world_id) if WorldCatalog.WORLDS.has(world_id) else str(WorldCatalog.DEFAULT_WORLD), part]
	if not _loaded.has(path):
		_loaded[path] = load(path) as Texture2D
	return _loaded[path]
