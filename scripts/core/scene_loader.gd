extends Node
## Autoload: the only place that changes the current scene.

signal scene_changed(scene_path: String)

const MAIN_MENU: String = "res://scenes/main_menu/main_menu.tscn"
const LOBBY: String = "res://scenes/lobby/lobby.tscn"
const ARENA: String = "res://scenes/arena/mushroom_arena.tscn"


func change_scene_to_file(scene_path: String) -> Error:
	if not ResourceLoader.exists(scene_path):
		push_error("SceneLoader: scene not found: %s" % scene_path)
		return ERR_FILE_NOT_FOUND
	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("SceneLoader: failed to change scene (%s): %s" % [error_string(err), scene_path])
		return err
	scene_changed.emit(scene_path)
	return OK
