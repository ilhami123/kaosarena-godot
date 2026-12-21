extends Node
## Bootstrap scene script: hands off to the main menu once autoloads are ready.


func _ready() -> void:
	_go_to_main_menu.call_deferred()


func _go_to_main_menu() -> void:
	# Debug shortcut (kaosarena/dev/kaos_oyna.sh): --kaos-host / --kaos-join=<ip> skip the menu.
	# Added under the root BEFORE the scene change (this node leaves the tree), so it survives.
	var dev: DevAutostart = DevAutostart.from_cmdline()
	if dev != null:
		get_tree().root.add_child(dev)
	GameManager.set_app_state(GameManager.AppState.MAIN_MENU)
	SceneLoader.change_scene_to_file(SceneLoader.MAIN_MENU)
