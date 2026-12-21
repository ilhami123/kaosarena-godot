class_name MainMenuUI
extends Control
## Main menu: forwards button presses to NetworkManager, shows status. No game logic.

@onready var _host_button: Button = %HostButton
@onready var _join_button: Button = %JoinButton
@onready var _quit_button: Button = %QuitButton
@onready var _ip_edit: LineEdit = %IpEdit
@onready var _port_edit: LineEdit = %PortEdit
@onready var _status_label: Label = %StatusLabel
@onready var _preview: CharacterPreview = %Preview
@onready var _selector: CharacterSelector = %Selector


func _ready() -> void:
	_host_button.pressed.connect(_on_host_pressed)
	_join_button.pressed.connect(_on_join_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	NetworkManager.join_failed.connect(_on_join_failed)
	_port_edit.text = str(NetworkManager.DEFAULT_PORT)
	_status_label.text = NetworkManager.last_error
	NetworkManager.last_error = ""
	_selector.set_index(PlayerPrefs.get_skin())
	_selector.skin_changed.connect(_on_skin_changed)
	_preview.show_skin(_selector.index)
	_host_button.grab_focus()


func _on_skin_changed(index: int) -> void:
	PlayerPrefs.set_skin(index)
	_preview.show_skin(index)


func _on_host_pressed() -> void:
	var port: int = _read_port()
	if port < 0:
		return
	_set_busy(true, "Sunucu açılıyor...")
	if NetworkManager.host_game(port) != OK:
		_set_busy(false, NetworkManager.last_error)


func _on_join_pressed() -> void:
	var port: int = _read_port()
	if port < 0:
		return
	var address: String = _ip_edit.text.strip_edges()
	if address.is_empty():
		_status_label.text = "IP adresi boş olamaz."
		return
	_set_busy(true, "Bağlanılıyor: %s:%d" % [address, port])
	if NetworkManager.join_game(address, port) != OK:
		_set_busy(false, NetworkManager.last_error)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_join_failed(reason: String) -> void:
	_set_busy(false, reason)


func _read_port() -> int:
	var text: String = _port_edit.text.strip_edges()
	if not text.is_valid_int() or int(text) < 1 or int(text) > 65535:
		_status_label.text = "Port 1-65535 arasında bir sayı olmalı."
		return -1
	return int(text)


func _set_busy(busy: bool, status: String) -> void:
	_host_button.disabled = busy
	_join_button.disabled = busy
	_status_label.text = status
