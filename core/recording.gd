extends RefCounted
## Grabación de un bucle: una muestra por frame de físicas.
## Los ecos la reproducen tal cual (posición, orientación y si pulsaste E).

const ACTION_INTERACT := 1

var positions := PackedVector2Array()
var facings := PackedFloat32Array()
var actions := PackedByteArray()


func add(pos: Vector2, facing: float, action: int) -> void:
	positions.append(pos)
	facings.append(facing)
	actions.append(action)


func size() -> int:
	return positions.size()
