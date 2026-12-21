extends Node
## Autoload: high-level application state. No gameplay logic.

signal app_state_changed(new_state: AppState)

enum AppState { BOOT, MAIN_MENU, LOBBY, IN_MATCH }

var app_state: AppState = AppState.BOOT

const DEBUG_OVERLAY_SCENE: String = "res://scenes/ui/debug_overlay.tscn"


func _ready() -> void:
	if OS.is_debug_build():
		var overlay: Node = (load(DEBUG_OVERLAY_SCENE) as PackedScene).instantiate()
		add_child(overlay)


func set_app_state(new_state: AppState) -> void:
	if new_state == app_state:
		return
	app_state = new_state
	app_state_changed.emit(new_state)
