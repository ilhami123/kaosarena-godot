class_name PowerUpCatalog
extends Resource
## Ordered list of power-ups. The index is what gets replicated (player.active_index).

@export var entries: Array[PowerUpData] = []


func get_entry(index: int) -> PowerUpData:
	if index < 0 or index >= entries.size():
		return null
	return entries[index]


func index_of(id: StringName) -> int:
	for i: int in entries.size():
		if entries[i].id == id:
			return i
	return -1


## Weighted random index; -1 when the catalog is empty.
func roll(rng: RandomNumberGenerator) -> int:
	var total: float = 0.0
	for e: PowerUpData in entries:
		total += e.weight
	if total <= 0.0:
		return -1
	var r: float = rng.randf() * total
	for i: int in entries.size():
		r -= entries[i].weight
		if r < 0.0:
			return i
	return entries.size() - 1
