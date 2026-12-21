class_name PlayerHealthBars
extends Control
## Semi-transparent health bars above every alive player (presentation only).
## Each bar is placed every frame at the player's head, projected through the active camera.
## Damage numbers float up from the bar when health drops (every peer, from the replicated health).

@export var bar_size: Vector2 = Vector2(84.0, 9.0)
## Height (m) above the player's feet where the bar sits (head top is ~1.85 m).
@export var head_offset: float = 2.05
@export var background_color: Color = Color(0.0, 0.0, 0.0, 0.35)
@export var fill_alpha: float = 0.65
@export var low_health_threshold: int = 150
@export var low_health_color: Color = Color(1.0, 0.15, 0.15, 0.85)
@export var flash_time: float = 0.25
## Damage number: rises this many px in number_time seconds, then fades and is removed.
const SHIELD_NUMBER_COLOR: Color = Color(0.45, 0.8, 1.0)
@export var number_rise: float = 50.0
@export var number_time: float = 0.9
## Shield bar: a thin blue line just above the health bar; absorbed damage shows as a blue number.
@export var shield_bar_height: float = 4.0
@export var shield_color: Color = Color(0.3, 0.7, 1.0, 0.9)

var players_root: Node3D
## player -> bar data {"root": Control, "fill": ColorRect, "ratio": float, "flash": float, "color": Color, "health": int}
var _bars: Dictionary[Node, Dictionary] = {}
var _time: float = 0.0
var _numbers_alive: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Health ratio shown for a player (tests / debug). -1 if the player has no bar.
func bar_ratio(player: Node) -> float:
	return float(_bars[player]["ratio"]) if _bars.has(player) else -1.0


func bar_count() -> int:
	return _bars.size()


## Damage numbers still on screen (tests / debug).
func number_count() -> int:
	return _numbers_alive


func _process(delta: float) -> void:
	_time += delta
	if players_root == null:
		return
	_sync_players()
	var camera: Camera3D = get_viewport().get_camera_3d()
	for player: Node in _bars.keys():
		_update_bar(player, _bars[player], camera, delta)


func _sync_players() -> void:
	for child: Node in players_root.get_children():
		if child is Player and not _bars.has(child):
			_add_bar(child as Player)


## Removal happens on tree_exiting (player still valid there), so no freed key is ever iterated.
func _remove_bar(player: Node) -> void:
	if not _bars.has(player):
		return
	(_bars[player]["root"] as Control).queue_free()
	_bars.erase(player)
	var p := player as Player
	if p != null and p.health != null:
		for c: Dictionary in p.health.health_changed.get_connections():
			if (c["callable"] as Callable).get_object() == self:
				p.health.health_changed.disconnect(c["callable"])
	if player.tree_exiting.is_connected(_remove_bar):
		player.tree_exiting.disconnect(_remove_bar)


func _add_bar(player: Player) -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size = bar_size
	var bg := ColorRect.new()
	bg.color = background_color
	bg.size = bar_size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.size = bar_size
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	root.add_child(fill)
	add_child(root)
	var visuals := player.get_node("VisualRoot") as PlayerVisuals
	var team: Color = visuals.team_colors[posmod(player.color_index, visuals.team_colors.size())] if not visuals.team_colors.is_empty() else Color.WHITE
	team.a = fill_alpha
	var shield_fill := ColorRect.new()
	shield_fill.size = Vector2(bar_size.x, shield_bar_height)
	shield_fill.position = Vector2(0.0, -shield_bar_height - 2.0)
	shield_fill.color = shield_color
	shield_fill.visible = false
	shield_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shield_fill)
	var data: Dictionary = {"root": root, "fill": fill, "ratio": 1.0, "flash": 0.0, "color": team, "health": player.health.health,
		"shield_fill": shield_fill, "shield": player.power_ups.shield, "shield_max": 1, "pending": 0}
	_bars[player] = data
	player.health.health_changed.connect(_on_health_changed.bind(player))
	player.power_ups.shield_changed.connect(_on_shield_changed.bind(player))
	player.power_ups.shield_broken.connect(_on_shield_broken.bind(player))
	player.tree_exiting.connect(_remove_bar.bind(player))
	_on_health_changed(player.health.health, player.health.max_health, player)


func _on_health_changed(health: int, max_health: int, player: Node) -> void:
	if not _bars.has(player):
		return
	var data: Dictionary = _bars[player]
	var lost: int = int(data["health"]) - health
	if lost > 0:
		data["flash"] = flash_time
		_spawn_number(_bars[player]["root"] as Control, lost, _number_color(lost))
	data["health"] = health
	data["ratio"] = clampf(float(health) / float(maxi(max_health, 1)), 0.0, 1.0)


## Shield went down: a hit was absorbed (blue number). A break keeps the last value until
## shield_broken, because the same update also ends the power-up (expiry must show no number).
func _on_shield_changed(shield: int, max_shield: int, player: Node) -> void:
	if not _bars.has(player):
		return
	var data: Dictionary = _bars[player]
	if max_shield > 0:
		data["shield_max"] = max_shield
	var old: int = int(data["shield"])
	if shield > 0 and shield < old:
		_spawn_number(data["root"] as Control, old - shield, SHIELD_NUMBER_COLOR)
	if shield == 0:
		data["pending"] = old
	else:
		data["pending"] = 0
	data["shield"] = shield


func _on_shield_broken(player: Node) -> void:
	if not _bars.has(player):
		return
	var data: Dictionary = _bars[player]
	if int(data["pending"]) > 0:
		_spawn_number(data["root"] as Control, int(data["pending"]), SHIELD_NUMBER_COLOR)
	data["pending"] = 0


## Floating damage number over the bar: bigger and redder for bigger hits.
func _spawn_number(bar: Control, damage: int, tint: Color) -> void:
	var label := Label.new()
	label.text = str(damage)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", mini(26 + int(damage / 18.0), 52))
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	# Above the bar and the "SEN" marker, not on top of them.
	var start: Vector2 = bar.position + Vector2(bar_size.x * 0.5 - 14.0, -84.0)
	label.position = start
	label.pivot_offset = Vector2(14.0, 16.0)
	label.scale = Vector2(1.5, 1.5)
	add_child(label)
	_numbers_alive += 1
	var tween: Tween = create_tween()
	tween.tween_property(label, "scale", Vector2.ONE, 0.12)  # pop
	tween.parallel().tween_property(label, "position:y", start.y - number_rise, number_time)
	# Stay fully readable for most of the rise, fade only at the end.
	tween.parallel().tween_property(label, "modulate:a", 0.0, number_time * 0.4).set_delay(number_time * 0.6)
	tween.tween_callback(_free_number.bind(label))


func _number_color(damage: int) -> Color:
	if damage >= 250:
		return Color(1.0, 0.4, 0.15)
	if damage >= 150:
		return Color(1.0, 0.9, 0.2)
	return Color.WHITE


func _free_number(label: Label) -> void:
	_numbers_alive -= 1
	label.queue_free()


func _update_bar(player: Node, data: Dictionary, camera: Camera3D, delta: float) -> void:
	var root := data["root"] as Control
	var p := player as Player
	var visual := p.get_node("VisualRoot") as Node3D
	# The head sits higher on a grown player (body scale from the power-up).
	var head: Vector3 = visual.global_position + Vector3.UP * head_offset * p.power_ups.body_scale()
	if camera == null or not p.is_alive or camera.is_position_behind(head):
		root.visible = false
		return
	root.visible = true
	root.position = (camera.unproject_position(head) - bar_size * 0.5).round()
	var fill := data["fill"] as ColorRect
	fill.size = Vector2(bar_size.x * float(data["ratio"]), bar_size.y)
	var color: Color = data["color"]
	if int(data["health"]) <= low_health_threshold:
		# Low health: pulse red.
		color = low_health_color.lerp(color, 0.5 + 0.5 * sin(_time * 10.0))
	var flash: float = maxf(float(data["flash"]) - delta, 0.0)
	data["flash"] = flash
	if flash > 0.0:
		color = color.lerp(Color(1.0, 1.0, 1.0, 0.9), flash / flash_time)
	fill.color = color
	var shield_fill := data["shield_fill"] as ColorRect
	var shield_on: bool = p.is_alive and int(data["shield"]) > 0
	shield_fill.visible = shield_on
	if shield_on:
		var ratio: float = clampf(float(data["shield"]) / float(maxi(int(data["shield_max"]), 1)), 0.0, 1.0)
		shield_fill.size.x = bar_size.x * ratio
