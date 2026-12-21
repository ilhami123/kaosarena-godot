class_name DevRecorder
extends Node
## Developer playtest recorder (debug builds, started by DevAutostart). Presentation/debug only.
## - F12 on any window: saves a screenshot to kaosarena/dev/logs/shots/.
## - Server: writes every punch (nearest opponent distance + angle, hit or whiff), hit tiers,
##   knockdowns and eliminations to kaosarena/dev/logs/olaylar.log, so Claude can read what
##   happened during a human playtest.

## A punch with no hit this many seconds after it started counts as a whiff.
const WHIFF_AFTER: float = 0.45

var role: String = "oyun"
## Only the host writes olaylar.log (a client is "server" too until it has joined).
var is_host: bool = false
var _dir: String = ""
var _file: FileAccess
var _watched: Array[Player] = []
## attacker -> {"t": start time, "dist": m, "angle": deg, "strong": bool, "hit": bool}
var _pending: Dictionary[Player, Dictionary] = {}
var _start_ms: int = 0
var _manager: PowerUpManager = null


func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	_dir = ProjectSettings.globalize_path("res://").path_join("../dev/logs").simplify_path()
	DirAccess.make_dir_recursive_absolute(_dir.path_join("shots"))
	if is_host:
		_file = FileAccess.open(_dir.path_join("olaylar.log"), FileAccess.WRITE)
		_log("KAYIT başladı %s" % Time.get_datetime_string_from_system())


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F12:
		var stamp: String = "%s_%03d" % [Time.get_datetime_string_from_system().replace(":", "-"), Time.get_ticks_msec() % 1000]
		var path: String = _dir.path_join("shots/%s_%s.png" % [role, stamp])
		get_viewport().get_texture().get_image().save_png(path)
		print("DEV: ekran görüntüsü %s" % path)
		_log("F12 ekran görüntüsü (%s)" % role)


func _process(_delta: float) -> void:
	if _file == null:
		return
	for node: Node in get_tree().get_nodes_in_group(&"bombs"):
		var bomb := node as Bomb
		if bomb != null and not bomb.exploded.is_connected(_on_bomb_exploded):
			bomb.exploded.connect(_on_bomb_exploded.bind(bomb))
	if _manager == null:
		_manager = get_tree().root.find_child("PowerUpManager", true, false) as PowerUpManager
		if _manager != null:
			_manager.crate_taken.connect(_on_crate_taken)
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var player := node as Player
		if player != null and not _watched.has(player):
			_watch(player)
	var now: float = _now()
	for key: Variant in _pending.keys():
		if not is_instance_valid(key):
			_pending.erase(key)
			continue
		var attacker: Player = key
		var p: Dictionary = _pending[attacker]
		if now - float(p["t"]) > WHIFF_AFTER:
			if not bool(p["hit"]):
				_log("BOŞ    %s %s  en yakın rakip %.2f m, açı %+.0f°" % [attacker.name, "SERT" if p["strong"] else "normal", p["dist"], p["angle"]])
			_pending.erase(attacker)
	# Plain loop: a typed lambda would error on freed players.
	for i: int in range(_watched.size() - 1, -1, -1):
		if not is_instance_valid(_watched[i]):
			_watched.remove_at(i)


func _watch(player: Player) -> void:
	_watched.append(player)
	player.combat.punch_started.connect(_on_punch.bind(player))
	player.combat.hit_landed.connect(_on_hit.bind(player))
	player.knocked_down.connect(func() -> void: _log("DÜŞTÜ  %s (can %d)" % [player.name, player.health.health]))
	player.got_up.connect(func() -> void: _log("KALKTI %s" % player.name))
	player.grab.grabbed.connect(func(target: Player) -> void: _log("TUTTU  %s → %s" % [player.name, target.name]))
	player.grab.released.connect(func(target: Player, v: Vector3) -> void: _log("BIRAKTI %s → %s  hız %.1f m/s" % [player.name, target.name if is_instance_valid(target) else "?", v.length()]))
	player.bombs.holding_changed.connect(func(holding: bool) -> void: _log("BOMBA  %s %s" % [player.name, "eline aldı" if holding else "elinden çıktı"]))
	player.power_ups.picked_up.connect(func(d: PowerUpData) -> void: _log("GÜÇ    %s %s" % [player.name, d.display_name]))
	player.power_ups.power_up_changed.connect(_on_power_changed.bind(player))
	player.eliminated.connect(func(_id: int) -> void: _log("ELENDİ %s (can %d, son vuran %d)" % [player.name, player.health.health, player.last_hit_by]))


func _on_punch(_arm: int, attacker: Player) -> void:
	var best: float = INF
	var angle: float = 0.0
	var forward: Vector3 = -attacker.global_basis.z
	for other: Player in _watched:
		if other == attacker or not is_instance_valid(other) or not other.is_alive:
			continue
		var to: Vector3 = other.global_position - attacker.global_position
		to.y = 0.0
		if to.length() < best:
			best = to.length()
			angle = rad_to_deg(Vector2(forward.x, forward.z).angle_to(Vector2(to.x, to.z)))
	_pending[attacker] = {"t": _now(), "dist": best, "angle": angle, "strong": attacker.combat.get("_strong_punch") == true, "hit": false}


func _on_hit(target: Node3D, hit: HitInfo, attacker: Player) -> void:
	var dist: float = Vector2(target.global_position.x - attacker.global_position.x, target.global_position.z - attacker.global_position.z).length()
	if _pending.has(attacker):
		_pending[attacker]["hit"] = true
	var tiers: Array[String] = ["hafif", "orta", "SERT"]
	_log("İSABET %s → %s  %s, %.2f m, hasar %d" % [attacker.name, target.name, tiers[clampi(hit.tier, 0, 2)], dist, hit.damage])


func _on_power_changed(d: PowerUpData, player: Player) -> void:
	if d == null:
		_log("GÜÇ BİTTİ %s" % player.name)


func _on_crate_taken(player: Player, index: int, was_mystery: bool) -> void:
	var name_text: String = PlayerPowerUps.CATALOG.get_entry(index).display_name if index >= 0 else "?"
	_log("KUTU    %s %s (%s)" % [player.name, name_text, "sürpriz" if was_mystery else "belli"])


func _on_bomb_exploded(bomb: Bomb) -> void:
	var near: PackedStringArray = PackedStringArray()
	for p: Player in _watched:
		if is_instance_valid(p) and p.is_alive and p.global_position.distance_to(bomb.global_position) < 6.0:
			near.append("%s %.1f m (can %d)" % [p.name, p.global_position.distance_to(bomb.global_position), p.health.health])
	_log("PATLADI sahibi %d, son tutan %d; yakındakiler: %s" % [bomb.owner_id, bomb.last_holder_id, ", ".join(near)])


func _now() -> float:
	return float(Time.get_ticks_msec() - _start_ms) / 1000.0


func _log(line: String) -> void:
	if _file == null:
		return
	_file.store_line("[%7.2f] %s" % [_now(), line])
	_file.flush()
