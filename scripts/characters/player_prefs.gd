class_name PlayerPrefs
extends RefCounted
## Local player choices kept between runs (user://kaos_ayarlar.cfg). Not replicated by itself:
## the lobby sends the chosen skin to the server.

const FILE: String = "user://kaos_ayarlar.cfg"

static var _loaded: bool = false
static var _skin: int = 0


static func get_skin() -> int:
	_load()
	return _skin


static func set_skin(index: int) -> void:
	_load()
	_skin = index
	var cfg := ConfigFile.new()
	cfg.load(FILE)  # keep other keys; a missing file is fine
	cfg.set_value("oyuncu", "karakter", index)
	cfg.save(FILE)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		_skin = int(cfg.get_value("oyuncu", "karakter", 0))
	var arg: String = _cmdline_skin()
	if not arg.is_empty():
		_skin = int(arg)


## --kaos-skin=N (test windows) overrides the saved choice for this run only.
static func _cmdline_skin() -> String:
	for a: String in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--kaos-skin="):
			return a.get_slice("=", 1)
	return ""
