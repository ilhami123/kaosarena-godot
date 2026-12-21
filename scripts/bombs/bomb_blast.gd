class_name BombBlast
extends RefCounted
## Server only: what one explosion does. Everyone in the radius is hit, the thrower included.

const BODY_CENTER: float = 0.9


static func apply(bomb: Bomb) -> void:
	var data: BombData = Bomb.tuning
	var at: Vector3 = bomb.global_position
	var free: Array[Player] = []
	var carried: Array[Player] = []
	for node: Node in bomb.get_tree().get_nodes_in_group(&"players"):
		var p := node as Player
		if p != null and p.is_alive:
			(carried if p.grab.is_held() else free).append(p)
	# Carriers first: a carrier that goes down drops the held player, who is then hit as a free body.
	for p: Player in free + carried:
		_hit_player(bomb, p, at, data)
	for node: Node in bomb.get_tree().get_nodes_in_group(&"bombs"):
		var other := node as Bomb
		if other == null or other == bomb or not other.is_loose():
			continue
		var away: Vector3 = other.global_position - at
		var s: float = data.strength_at(away.length())
		if s >= 0.0:
			other.linear_velocity += (away.normalized() + Vector3.UP * 0.5) * data.bomb_push * lerpf(0.3, 1.0, s)


static func _hit_player(bomb: Bomb, p: Player, at: Vector3, data: BombData) -> void:
	var in_hand: bool = bomb.holder() == p
	var center: Vector3 = p.global_transform * Vector3(0.0, BODY_CENTER * p.power_ups.body_scale(), 0.0)
	var s: float = 1.0 if in_hand else data.strength_at(center.distance_to(at))
	if s < 0.0:
		return
	var away := Vector3(center.x - at.x, 0.0, center.z - at.z)
	if in_hand or away.length() < 0.1:
		away = Vector3(p.global_basis.z.x, 0.0, p.global_basis.z.z)  # backward, away from the hands
	# Still in someone's hands (the carrier's shield took the blast): hurt, but not torn away.
	var still_held: bool = p.grab.is_held()
	var tier: HitInfo.Tier = HitInfo.Tier.HEAVY if s >= data.knockdown_strength else HitInfo.Tier.MEDIUM
	var push: float = lerpf(data.push_edge, data.push_core, s)
	if still_held:
		tier = HitInfo.Tier.LIGHT
		push = 0.0
	var before: int = p.combat.hit_seq
	p.combat.receive_hit(HitInfo.new(bomb.last_holder_id, roundi(lerpf(data.damage_edge, data.damage_core, s)), away, tier, push))
	if p.combat.hit_seq != before and not still_held:  # not absorbed by a shield
		p.linear_velocity.y = maxf(p.linear_velocity.y, lerpf(data.lift_edge, data.lift_core, s) * p.power_ups.knockback_taken_mult())
