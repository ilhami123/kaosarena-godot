class_name PowerUpCrate
extends Area3D
## A pickup on the arena. Server only decides who takes it: the first eligible player inside
## (alive, not held, not dying; a thrown or lying player counts too) takes it, once. The look is CrateVisual (every peer).

signal taken(player: Player)

## Seconds until a crate nobody took disappears (the server removes it on every peer).
@export var lifetime: float = 10.0

## -1 = surprise (the server rolls the content at pickup).
var shown_index: int = -1
var is_taken: bool = false
var _age: float = 0.0

@onready var _visual: CrateVisual = $Visual


func _ready() -> void:
	_visual.show_index(shown_index)
	_visual.lifetime = lifetime


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or is_taken:
		return
	for body: Node3D in get_overlapping_bodies():
		var p := body as Player
		if p != null and _eligible(p):
			is_taken = true
			taken.emit(p)
			return
	_age += delta
	if _age >= lifetime:
		is_taken = true  # nobody can take it any more
		queue_free()


func _eligible(p: Player) -> bool:
	return p.is_alive and not p._dying and not p.grab.is_held()
