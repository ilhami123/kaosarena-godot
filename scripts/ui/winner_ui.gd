class_name WinnerUI
extends CanvasLayer
## Victory overlay. Presentation only: reacts to MatchManager.winner_announced.

@export var match_manager: MatchManager

@onready var _panel: Control = %Panel
@onready var _title: Label = %TitleLabel
@onready var _subtitle: Label = %SubtitleLabel


func _ready() -> void:
	_panel.visible = false
	match_manager.winner_announced.connect(_on_winner_announced)


func _on_winner_announced(winner_peer_id: int) -> void:
	if winner_peer_id == 0:
		_title.text = "Berabere!"
	elif winner_peer_id == multiplayer.get_unique_id():
		_title.text = "Kazandın!"
	else:
		_title.text = "Oyuncu %d kazandı!" % winner_peer_id
	_subtitle.text = "Lobiye dönülüyor..."
	_panel.visible = true
