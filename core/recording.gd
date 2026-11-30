extends RefCounted
## Grabación de un bucle: una muestra (posición + orientación) por frame de físicas.
## Los ecos la reproducen tal cual, así nunca se desincronizan.

var positions := PackedVector2Array()
var facings := PackedFloat32Array()


func add(pos: Vector2, facing: float) -> void:
	positions.append(pos)
	facings.append(facing)


func size() -> int:
	return positions.size()
