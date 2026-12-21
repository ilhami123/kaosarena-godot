class_name CharacterSelector
extends HBoxContainer
## ◀ name ▶ picker over CharacterCatalog. Emits the new index; does not save or send it.

signal skin_changed(index: int)

var index: int = 0
var _catalog: CharacterCatalog = CharacterCatalog.load_default()
var _name: Label
var _count: Label


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 18)
	add_child(_arrow("◀", -1))
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(340.0, 0.0)
	box.add_theme_constant_override("separation", 0)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_font_size_override("font_size", 48)
	_name.add_theme_constant_override("outline_size", 14)
	box.add_child(_name)
	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_font_size_override("font_size", 24)
	_count.add_theme_constant_override("outline_size", 8)
	_count.modulate = Color(1.0, 1.0, 1.0, 0.85)
	box.add_child(_count)
	add_child(box)
	add_child(_arrow("▶", 1))
	set_index(index)


func set_index(value: int) -> void:
	index = _catalog.clamp_index(value)
	if _name == null:
		return
	_name.text = _catalog.get_skin(index).display_name
	_count.text = "Karakter %d / %d" % [index + 1, _catalog.count()]


func _arrow(text: String, step: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(84.0, 84.0)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void:
		set_index(_catalog.step(index, step))
		skin_changed.emit(index))
	return b
