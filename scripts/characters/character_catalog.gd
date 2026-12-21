class_name CharacterCatalog
extends Resource
## Ordered list of character skins. The index is what gets replicated (player.skin_index).

const PATH: String = "res://resources/characters/character_catalog.tres"

@export var skins: Array[CharacterSkin] = []


static func load_default() -> CharacterCatalog:
	return load(PATH) as CharacterCatalog


func count() -> int:
	return skins.size()


## Out-of-range indices (bad RPC, old save) fall back to the first skin.
func clamp_index(index: int) -> int:
	return index if index >= 0 and index < skins.size() else 0


func get_skin(index: int) -> CharacterSkin:
	return skins[clamp_index(index)] if not skins.is_empty() else null


## Wraps around: next(last, 1) = 0.
func step(index: int, delta: int) -> int:
	if skins.is_empty():
		return 0
	return posmod(clamp_index(index) + delta, skins.size())
