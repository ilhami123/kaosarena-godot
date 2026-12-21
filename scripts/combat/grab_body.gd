class_name GrabBody
extends RefCounted
## Server: while held, the carried player's shape is part of the carrier's rigid body (one body:
## heavier, top-heavy, it sways as a unit). Mass is set by Player.refresh_mass().


## Adds the held shape to the carrier and lifts its center of mass toward the hold.
static func merge(carrier: Player, target: Player, hold_offset: Vector3, base_com: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.name = "HeldShape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	place(shape, hold_offset)
	shape.disabled = true  # solid once the body is really up there (carry_tick)
	carrier.add_child(shape)
	# Full height = 38° lean while running (measured), so the center of mass rises only part way.
	carrier.center_of_mass = base_com.lerp(hold_offset, carrier.stats.carry_com_rise)
	target.set_shape_enabled(false)


## Moves the held shape to the hold point (only when it changed: the carrier's size changes).
static func place(shape: CollisionShape3D, hold_offset: Vector3) -> void:
	var t: Transform3D = GrabLift.hold_local(hold_offset) * Transform3D(Basis.IDENTITY, GrabLift.CENTER)
	if not shape.transform.is_equal_approx(t):
		shape.transform = t


## Removes the held shape and restores the carrier's center of mass.
static func split(carrier: Player, target: Player, base_com: Vector3) -> void:
	var shape := carrier.get_node_or_null(^"HeldShape") as CollisionShape3D
	if shape != null:
		# No remove_child: this also runs from _exit_tree, when the parent is busy.
		shape.disabled = true
		shape.name = &"HeldShapeFreed"
		shape.queue_free()
	carrier.center_of_mass = base_com
	target.set_shape_enabled(true)
