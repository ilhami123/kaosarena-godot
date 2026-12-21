class_name Bomb
extends RigidBody3D
## One lit bomb. The server simulates it, counts the fuse and decides the explosion; clients keep it
## frozen and show the replicated position. While held it sits in the holder's hands on every peer.

signal holder_changed  # every peer
signal exploded  # every peer, once

## A static var, not a const: GDScript bakes the fields of a constant resource into the code, and the
## F1 panel would change nothing.
static var tuning: BombData = preload("res://resources/bombs/hand_bomb.tres")
## Below this height the bomb has left the arena: it disappears without an explosion.
const LOST_Y: float = -8.0
## The node stays this long after the explosion, so the event reaches every peer before the despawn.
const LINGER: float = 0.6
## The thrower does not collide with the bomb this long after letting go.
const THROWER_GHOST_TIME: float = 0.25
const BOUNCE_SPEED: float = 1.5

## Whose bomb slot this one uses (the player who lit it). Spawn data.
var owner_id: int = 0
var color_index: int = 0
## Replicated: peer id of the player holding it, 0 = loose.
var holder_id: int = 0:
	set = _set_holder_id
## Replicated: the server body's velocity (clients are frozen and have none of their own).
var net_velocity: Vector3 = Vector3.ZERO
## Every peer counts it down for the looks; only the server explodes the bomb.
var fuse_left: float = 4.0
var is_spent: bool = false
## Server: who gets the credit (the last player who held it).
var last_holder_id: int = 0
var _holder: Player = null
var _touching: bool = false


func _enter_tree() -> void:
	add_to_group(&"bombs")


func _ready() -> void:
	fuse_left = tuning.fuse_time
	can_sleep = false
	gravity_scale = tuning.gravity_scale
	linear_damp = tuning.linear_damp
	angular_damp = tuning.angular_damp
	# Only our own drag: the project's default damping would be added on top.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	(($CollisionShape3D as CollisionShape3D).shape as SphereShape3D).radius = tuning.ball_radius
	var material := PhysicsMaterial.new()
	material.bounce = tuning.bounce
	material.friction = tuning.friction
	physics_material_override = material
	contact_monitor = true  # rolling brake
	max_contacts_reported = 2
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	_apply_holder()


func _exit_tree() -> void:
	_link_holder(null)


func is_loose() -> bool:
	return holder_id == 0 and not is_spent


## A holder that has just left the game is out of the tree for a moment before it is freed.
func holder() -> Player:
	return _holder if is_instance_valid(_holder) and _holder.is_inside_tree() else null


## Server only. Into the hands of `player` (freshly lit or picked up from the ground).
func take(player: Player) -> void:
	freeze = true
	_set_solid(false)
	last_holder_id = player.owner_peer_id
	holder_id = player.owner_peer_id
	global_position = player.bombs.hold_point()


## Server only. Out of the hands with the given velocity.
func release(velocity: Vector3) -> void:
	var thrower: Player = holder()
	holder_id = 0
	freeze = false
	_set_solid(true)
	linear_velocity = velocity
	angular_velocity = Vector3.UP.cross(velocity) / tuning.ball_radius  # already rolling when it lands
	if thrower != null:
		add_collision_exception_with(thrower)
		get_tree().create_timer(THROWER_GHOST_TIME).timeout.connect(_end_ghost.bind(thrower.get_instance_id()))


func _end_ghost(thrower_instance: int) -> void:
	if is_instance_id_valid(thrower_instance):
		remove_collision_exception_with(instance_from_id(thrower_instance) as Player)


func _set_solid(solid: bool) -> void:
	($CollisionShape3D as CollisionShape3D).set_deferred(&"disabled", not solid)


func _physics_process(delta: float) -> void:
	if is_spent:
		return
	fuse_left = maxf(fuse_left - delta, 0.0)
	if not multiplayer.is_server():
		return
	var h: Player = holder()
	if h != null:
		global_position = h.bombs.hold_point()
		net_velocity = h.linear_velocity
	else:
		if get_contact_count() > 0:
			var flat := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
			var keep: float = exp(-tuning.roll_drag * delta)
			if not _touching and net_velocity.y < -BOUNCE_SPEED:  # it fell onto the ground: a bounce
				keep *= tuning.bounce_keep
			flat *= keep
			# Rolling resistance (constant, like friction on the ground): the ball really slows to
			# a stop instead of rolling on forever at ever lower speed.
			var speed: float = flat.length()
			if speed > 0.0001:
				flat *= maxf(speed - tuning.roll_resist * delta, 0.0) / speed
			linear_velocity.x = flat.x
			linear_velocity.z = flat.z
		_touching = get_contact_count() > 0
		net_velocity = linear_velocity
	if fuse_left <= 0.0:
		_explode()
	elif global_position.y < LOST_Y:
		is_spent = true
		queue_free()


func _explode() -> void:
	BombBlast.apply(self)
	show_explosion.rpc(global_position)
	freeze = true
	_set_solid(false)
	holder_id = 0
	get_tree().create_timer(LINGER).timeout.connect(queue_free)


@rpc("authority", "call_local", "reliable")
func show_explosion(at: Vector3) -> void:
	if is_spent:
		return
	is_spent = true
	global_position = at
	_link_holder(null)
	exploded.emit()


func _set_holder_id(value: int) -> void:
	if value == holder_id:
		return
	holder_id = value
	if is_node_ready():
		_apply_holder()


func _apply_holder() -> void:
	var found: Player = null
	if holder_id != 0 and not is_spent:
		for node: Node in get_tree().get_nodes_in_group(&"players"):
			if node is Player and (node as Player).owner_peer_id == holder_id:
				found = node as Player
	_link_holder(found)
	holder_changed.emit()


func _link_holder(player: Player) -> void:
	var old: Player = holder()
	_holder = player
	if old != null and old != player and old.bombs != null:
		old.bombs.on_bomb_left(self)
	if player != null and player.bombs != null:
		player.bombs.on_bomb_taken(self)
