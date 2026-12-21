class_name DevTuning
extends CanvasLayer
## Debug-only tuning panel (F1). Sliders edit the shared PlayerStats / CameraSettings resources
## live; "Kaydet" writes every value to kaosarena/dev/logs/ayarlar.json for Claude to copy into
## the .tres files. Tune on the HOST window: gameplay runs on the server.

const STATS_PATH: String = "res://resources/characters/default_player_stats.tres"
const CAMERA_PATH: String = "res://resources/settings/default_camera_settings.tres"
const POWERUP_DIR: String = "res://resources/powerups/"
const SAVE_PATH: String = "../dev/logs/ayarlar.json"
## res://-relative save file; tests point it elsewhere so they never overwrite a user's save.
var save_path: String = SAVE_PATH
## [kaynak ("stats"|"camera"), özellik, min, max, adım, Türkçe etiket]
const PARAMS: Array[Array] = [
	["stats", "punch_cooldown", 0.1, 1.0, 0.01, "Yumruk bekleme (sn)"],
	["stats", "punch_damage_per_speed", 2.0, 40.0, 0.5, "Hasar / yumruk hızı"],
	["stats", "punch_knockback_per_speed", 0.0, 1.5, 0.05, "İtme / yumruk hızı"],
	["stats", "punch_min_speed", 0.0, 15.0, 0.5, "En düşük yumruk hızı"],
	["stats", "punch_heavy_speed", 8.0, 40.0, 0.5, "Sert vuruş hızı (devirir)"],
	["stats", "knockdown_min", 0.3, 4.0, 0.1, "Yerde kalma en az (sn)"],
	["stats", "knockdown_max", 0.5, 5.0, 0.1, "Yerde kalma en çok (sn)"],
	["stats", "walk_speed", 3.0, 10.0, 0.1, "Yürüme hızı"],
	["stats", "sprint_speed", 5.0, 15.0, 0.1, "Koşu hızı"],
	["stats", "acceleration", 5.0, 80.0, 1.0, "Hızlanma"],
	["stats", "deceleration", 3.0, 60.0, 1.0, "Durma freni (düşük = kayar)"],
	["stats", "push_brake", 2.0, 30.0, 0.5, "İtme freni (düşük = itme uzar)"],
	["stats", "balance_gain", 2.0, 15.0, 0.25, "Denge gücü (düşük = yalpalar)"],
	["stats", "lean_per_accel", 0.0, 0.05, 0.001, "Ivmeye eğilme"],
	["stats", "hit_tilt_kick", 0.0, 2.0, 0.05, "Vuruşta sarsılma"],
	["stats", "spin_fall_push", 2.0, 15.0, 0.5, "Dönerek savrulma hızı"],
	["stats", "grab_reach", 0.4, 1.8, 0.05, "Tutma menzili (m)"],
	["stats", "grab_reach_time", 0.0, 0.6, 0.01, "Kolların uzanma süresi (sn)"],
	["stats", "grab_lift_time", 0.1, 1.5, 0.05, "Kaldırma süresi (sn)"],
	["stats", "carry_speed_mult", 0.3, 1.0, 0.05, "Taşırken hız çarpanı"],
	["stats", "throw_base", 0.0, 25.0, 0.5, "Fırlatma temel gücü"],
	["stats", "throw_velocity_share", 0.0, 2.0, 0.05, "Fırlatmada koşu payı"],
	["stats", "throw_spin_share", 0.0, 3.0, 0.05, "Fırlatmada dönüş payı"],
	["stats", "escape_delay", 0.0, 6.0, 0.1, "Tutulan kaç sn sonra kurtulabilir"],
	["stats", "throw_lift", 0.0, 10.0, 0.5, "Fırlatma yukarı gücü"],
	["stats", "throw_knockdown_speed", 3.0, 20.0, 0.5, "Fırlatmada düşürme hızı"],
	["stats", "knockdown_tip", 0.0, 2.0, 0.05, "Bayılmada devrilme gücü"],
	["stats", "knocked_friction", 0.1, 2.0, 0.05, "Yerde sürtünme (düşük = kayar)"],
	["stats", "getup_time", 0.2, 3.0, 0.1, "Kalkış süresi (sn)"],
	["stats", "spin_slip_rate", 8.0, 30.0, 0.5, "Dönerek kayma hızı (rad/sn)"],
	["growth", "body_scale", 1.0, 2.0, 0.05, "Büyüme boyutu (x)"],
	["growth", "duration", 3.0, 40.0, 0.5, "Büyüme süresi (sn)"],
	["growth", "damage_mult", 1.0, 3.0, 0.05, "Büyüme hasar çarpanı"],
	["super_punch", "damage_mult", 1.0, 4.0, 0.05, "Süper yumruk hasar çarpanı"],
	["super_punch", "knockback_mult", 1.0, 4.0, 0.05, "Süper yumruk itme çarpanı"],
	["super_punch", "duration", 3.0, 30.0, 0.5, "Süper yumruk süresi (sn)"],
	["shield", "shield_hp", 50.0, 1000.0, 10.0, "Kalkan canı"],
	["shield", "duration", 3.0, 60.0, 0.5, "Kalkan süresi (sn)"],
	["bomb", "fuse_time", 1.0, 8.0, 0.1, "Bomba süresi (sn)"],
	["bomb", "throw_base", 2.0, 20.0, 0.5, "Bomba atış gücü"],
	["bomb", "throw_lift", 0.0, 10.0, 0.5, "Bomba atış yüksekliği"],
	["bomb", "bounce", 0.0, 0.95, 0.05, "Bomba sekmesi"],
	["bomb", "roll_drag", 0.0, 3.0, 0.05, "Bomba yuvarlanırken yavaşlama"],
	["bomb", "roll_resist", 0.0, 10.0, 0.25, "Bomba yer sürtünmesi (durdurur)"],
	["bomb", "bounce_keep", 0.1, 1.0, 0.05, "Sekince kalan hız (düşük = yakında durur)"],
	["bomb", "radius", 1.5, 6.0, 0.1, "Patlama yarıçapı (m)"],
	["bomb", "damage_core", 0.0, 1000.0, 10.0, "Patlama hasarı (merkez)"],
	["bomb", "push_core", 2.0, 30.0, 0.5, "Patlama itmesi (merkez)"],
	["bomb", "lift_core", 0.0, 15.0, 0.5, "Patlama uçurması (merkez)"],
	["camera", "shake_max_offset", 0.0, 1.5, 0.05, "Sarsıntı büyüklüğü"],
	["camera", "shake_decay", 0.5, 6.0, 0.1, "Sarsıntı sönme hızı"],
]

## Source name ("stats", "camera", "growth", ...) -> the resource that PARAMS rows edit.
var _sources: Dictionary[String, Resource] = {}
var _sliders: Array[HSlider] = []
var _value_labels: Array[Label] = []
var _defaults: PackedFloat32Array = PackedFloat32Array()
var _status: Label


func _ready() -> void:
	layer = 50
	visible = false
	_sources["stats"] = load(STATS_PATH) as PlayerStats
	_sources["camera"] = load(CAMERA_PATH) as CameraSettings
	_sources["bomb"] = Bomb.tuning
	for name: String in ["growth", "super_punch", "shield"]:
		_sources[name] = load(POWERUP_DIR + name + ".tres") as PowerUpData
	for idx: int in PARAMS.size():
		var row: Array = PARAMS[idx]
		var prop: String = row[1]
		_defaults.append(float(_resource_for(row[0]).get(prop)))
	_build_panel()


func _build_panel() -> void:
	var panel := PanelContainer.new()
	# Anchored top-right and growing LEFT/down, otherwise it opens off-screen to the right.
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_END
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	panel.add_theme_stylebox_override("panel", bg)
	add_child(panel)
	# Many rows: the list scrolls inside a fixed-height box so the panel stays on screen.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520.0, 460.0)
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var title := Label.new()
	title.text = "Ayarlar (F1) — iki pencerede ortak, istediğinde ayarla"
	column.add_child(title)
	for idx: int in PARAMS.size():
		column.add_child(_make_row(idx))
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var save_button := Button.new()
	save_button.text = "Kaydet"
	save_button.focus_mode = Control.FOCUS_NONE
	save_button.pressed.connect(func() -> void: save())
	buttons.add_child(save_button)
	var reset_button := Button.new()
	reset_button.text = "Varsayılana dön"
	reset_button.focus_mode = Control.FOCUS_NONE
	reset_button.pressed.connect(func() -> void: reset())
	buttons.add_child(reset_button)
	_status = Label.new()
	column.add_child(_status)


func _make_row(idx: int) -> HBoxContainer:
	var row_data: Array = PARAMS[idx]
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = row_data[5]
	label.custom_minimum_size = Vector2(220.0, 0.0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = row_data[2]
	slider.max_value = row_data[3]
	slider.step = row_data[4]
	slider.custom_minimum_size = Vector2(220.0, 0.0)
	slider.focus_mode = Control.FOCUS_NONE  # mouse only: arrow keys must keep moving the player
	slider.value = _defaults[idx]
	row.add_child(slider)
	var value_label := Label.new()
	value_label.text = "%.2f" % _defaults[idx]
	row.add_child(value_label)
	slider.value_changed.connect(_on_slider_changed.bind(idx))
	_sliders.append(slider)
	_value_labels.append(value_label)
	return row


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F1:
		visible = not visible


## Test/automation hook: sets a parameter through its slider (same path as the user).
func set_param(prop: String, value: float) -> void:
	for idx: int in PARAMS.size():
		var row: Array = PARAMS[idx]
		if row[1] == prop:
			_sliders[idx].value = value
			return
	push_error("DevTuning: bilinmeyen özellik %s" % prop)


## Any window: a slider moved -> the server applies it and broadcasts it to every peer, so the
## value affects the gameplay (which runs on the host) whichever window the user tunes in.
func _on_slider_changed(value: float, idx: int) -> void:
	request_tuning_set.rpc_id(1, idx, value)


## Server (debug builds only; this node does not exist in release): validate and broadcast.
@rpc("any_peer", "call_local", "reliable")
func request_tuning_set(idx: int, value: float) -> void:
	if not multiplayer.is_server() or idx < 0 or idx >= PARAMS.size():
		return
	var row: Array = PARAMS[idx]
	sync_tuning_set.rpc(idx, clampf(value, float(row[2]), float(row[3])))


## Every peer: apply one tuning value and update the panel.
@rpc("authority", "call_local", "reliable")
func sync_tuning_set(idx: int, value: float) -> void:
	if idx < 0 or idx >= PARAMS.size():
		return
	var row: Array = PARAMS[idx]
	_apply_value(_resource_for(row[0]), row[1], value)
	_sliders[idx].set_value_no_signal(value)
	_value_labels[idx].text = "%.2f" % value
	_reapply_all()


func _apply_value(res: Resource, prop: String, value: float) -> void:
	if typeof(res.get(prop)) == TYPE_INT:
		res.set(prop, int(value))
	else:
		res.set(prop, value)


func _resource_for(source: String) -> Resource:
	return _sources[source]


func _reapply_all() -> void:
	if not is_inside_tree():
		return
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player: Player = node as Player
		if player != null:
			player.reapply_stats()


## Writes all current values to the dev log. Returns the file path, or "" on failure.
func save() -> String:
	var values: Dictionary = {}
	for idx: int in PARAMS.size():
		var row: Array = PARAMS[idx]
		var source: String = row[0]
		if not values.has(source):
			values[source] = {}
		(values[source] as Dictionary)[row[1]] = float(_resource_for(source).get(row[1]))
	values["zaman"] = Time.get_datetime_string_from_system()
	var path: String = ProjectSettings.globalize_path("res://").path_join(save_path).simplify_path()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_status.text = "Kaydedilemedi: %s" % path
		push_error("DevTuning: kayıt açılamadı %s" % path)
		return ""
	file.store_string(JSON.stringify(values, "  "))
	file.close()
	_status.text = "Kaydedildi: %s" % path
	print("DEV: ayarlar kaydedildi")
	return path


## Restores the values read at _ready (the .tres values) and updates the sliders.
func reset() -> void:
	for idx: int in PARAMS.size():
		request_tuning_set.rpc_id(1, idx, _defaults[idx])
	_status.text = "Varsayılana dönüldü"
