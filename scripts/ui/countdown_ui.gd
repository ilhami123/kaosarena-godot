class_name CountdownUI
extends CanvasLayer
## Shows 5..1 and FIGHT! from MatchManager.countdown_ticked. Presentation only.

@export var match_manager: MatchManager
@export var fight_visible_seconds: float = 1.0

@onready var _label: Label = %CountdownLabel


func _ready() -> void:
	_label.visible = false
	match_manager.countdown_ticked.connect(_on_countdown_ticked)


func _on_countdown_ticked(value: int) -> void:
	_label.visible = true
	if value > 0:
		_label.text = str(value)
		return
	_label.text = "FIGHT!"
	await get_tree().create_timer(fight_visible_seconds).timeout
	_label.visible = false
