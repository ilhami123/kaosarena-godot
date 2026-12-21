class_name PlayerReactions
extends RefCounted
## Server-side reactions of a Player, split out of player.gd (size limit): physics body setup,
## hit knockback and the spin fall. Static helpers working on the given player.


## Physics body settings (Sprint 04). Clients keep the body frozen (kinematic) and only show
## the replicated transform; the server simulates it.
static func configure_body(p: Player) -> void:
	p.mass = p.stats.body_mass
	p.can_sleep = false
	p.contact_monitor = true  # grounded check reads the body's contacts (PlayerMovement)
	p.max_contacts_reported = 6
	var material := PhysicsMaterial.new()
	material.friction = p.stats.body_friction
	p.physics_material_override = material
	p.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	p.center_of_mass = Vector3(0.0, 0.65, 0.0)  # origin is at the feet
	p.gravity_scale = p.stats.gravity_multiplier
	p.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	p.freeze = not p.multiplayer.is_server()


## Server: knocked down -> balance off and grippier (the body tumbles and stays put); getting
## up -> balance back on, ramping in over getup_time so the body rises instead of snapping.
static func set_knocked_physics(p: Player, knocked: bool) -> void:
	if not p.multiplayer.is_server():
		return
	p.balance_enabled = not knocked
	p.balance_weight = 1.0 if knocked else 0.0
	(p.physics_material_override as PhysicsMaterial).friction = p.stats.knocked_friction if knocked else p.stats.body_friction
	# A standing capsule with a low center of mass is a roly-poly: raise it while down so the
	# body really goes over, and kick it over along the push.
	p.center_of_mass = Vector3(0.0, p.stats.knocked_com_height if knocked else 0.65, 0.0)
	if knocked:
		var push := Vector3(p.linear_velocity.x, 0.0, p.linear_velocity.z)
		var dir: Vector3 = push.normalized() if push.length() > 0.5 else -p.global_basis.z
		p.angular_velocity += Vector3.UP.cross(dir).normalized() * maxf(push.length(), 3.0) * p.stats.knockdown_tip


## Server: start a knockdown; duration grows with the knockback speed.
static func knock_down(p: Player, knock_velocity: Vector3, spin: float) -> void:
	p.grab.drop_falling()  # a carrier that falls drops the held player, who falls too
	set_knocked_physics(p, true)  # balance off: the body really tumbles
	var t: float = clampf(knock_velocity.length() / maxf(p.stats.knockdown_full_speed, 0.01), 0.0, 1.0)
	p._knockdown_left = lerpf(p.stats.knockdown_min, p.stats.knockdown_max, t)
	p.combat.cancel_punch()
	p.knockdown_impulse = knock_velocity * p.stats.ragdoll_impulse_scale + Vector3.UP * p.stats.ragdoll_lift
	p.knockdown_spin = spin
	p.power_ups.on_knocked_down()
	p.knockdown_seq += 1
	p.is_knocked_down = true


## Server: push the player along the hit direction (adds to the body velocity).
static func on_hit_received(p: Player, hit: HitInfo) -> void:
	if not p.multiplayer.is_server() or not p.is_alive:
		return
	p.last_hit_by = hit.attacker_peer_id
	# Physics punch: hit.knockback is the fist's impact speed times punch_knockback_per_speed.
	var mult: float = p.stats.knockback_multiplier_for(p.health.health) * p.knockback_taken_multiplier * p.power_ups.knockback_taken_mult() * (p.stats.carry_knockback_taken_mult if p.grab.is_holding() else 1.0)
	var strong: bool = hit.tier == HitInfo.Tier.HEAVY  # HEAVY = fast enough to knock down
	p.external_velocity = hit.direction * hit.knockback * mult
	# Every hit tips the upper body toward the push; the balance controller then wobbles it back.
	p.angular_velocity += Vector3.UP.cross(hit.direction).normalized() * hit.knockback * mult * p.stats.hit_tilt_kick
	p.velocity.y = maxf(p.velocity.y, 0.0) + p.stats.knockback_lift * (p.stats.strong_lift_mult if strong else 1.0)
	# Already down: hits still push and hurt, but never restart the knockdown (no chain stun-lock).
	if (strong or p._dying) and not p.is_knocked_down and (p._getup_protect_left <= 0.0 or p._dying):
		p._knock_down(hit.direction * hit.knockback * mult)


## Server: spun too much -> flung out of the spin (tangent to the turn, plus own movement),
## the body keeps turning as it falls (same knockdown path as a heavy hit).
static func spin_fall(p: Player) -> void:
	var forward: Vector3 = -p.global_basis.z
	forward.y = 0.0
	var tangent: Vector3 = forward.normalized().rotated(Vector3.UP, p._spin.dir * PI * 0.5)
	var own := Vector3(p.velocity.x, 0.0, p.velocity.z)
	var push: Vector3 = tangent * p.stats.spin_fall_push
	p.external_velocity = push  # adds to the body's own velocity (it keeps its momentum)
	p.velocity.y = maxf(p.velocity.y, 0.0) + p.stats.spin_fall_lift
	p._knock_down(push + own * 0.5, p._spin.dir * p.stats.spin_fall_ragdoll_spin)
