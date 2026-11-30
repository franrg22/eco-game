extends StaticBody2D
## Puerta. La abre el Level cuando TODAS las placas de su canal están pulsadas.
## No se cierra si Vera está justo debajo (para que no se quede atrapada).

const Palette := preload("res://core/palette.gd")
const HALF := 16.0

@export var channel := "a"
## true si la puerta está en un muro horizontal (paredes a izquierda y derecha).
@export var horizontal := false

var is_open := false
var _open_amount := 0.0

@onready var _shape: CollisionShape2D = $CollisionShape2D
@onready var _occupancy: Area2D = $Occupancy


func set_open(value: bool) -> void:
	if value == is_open:
		return
	if not value and _occupancy.has_overlapping_bodies():
		return
	is_open = value
	_shape.set_deferred("disabled", value)


func _process(delta: float) -> void:
	var target := 1.0 if is_open else 0.0
	if not is_equal_approx(_open_amount, target):
		_open_amount = move_toward(_open_amount, target, delta * 6.0)
		queue_redraw()


func _draw() -> void:
	var col := Palette.channel_color(channel)
	var closed := 1.0 - _open_amount
	var dim := Color(col.r, col.g, col.b, 0.25)
	if horizontal:
		var w := HALF * closed
		draw_rect(Rect2(-HALF, -6.0, w, 12.0), col)
		draw_rect(Rect2(HALF - w, -6.0, w, 12.0), col)
		draw_line(Vector2(-HALF, -7.0), Vector2(HALF, -7.0), dim, 1.0)
		draw_line(Vector2(-HALF, 7.0), Vector2(HALF, 7.0), dim, 1.0)
	else:
		var h := HALF * closed
		draw_rect(Rect2(-6.0, -HALF, 12.0, h), col)
		draw_rect(Rect2(-6.0, HALF - h, 12.0, h), col)
		draw_line(Vector2(-7.0, -HALF), Vector2(-7.0, HALF), dim, 1.0)
		draw_line(Vector2(7.0, -HALF), Vector2(7.0, HALF), dim, 1.0)
