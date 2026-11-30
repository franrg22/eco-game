extends Area2D
## Salida de la planta. Solo cuenta si llega Vera (los ecos no pueden salir).

signal reached

const Palette := preload("res://core/palette.gd")

var _time := 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and LoopManager.running:
		reached.emit()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var col := Palette.EXIT
	var pulse := 0.5 + 0.5 * sin(_time * 2.5)
	draw_rect(Rect2(-14.0, -14.0, 28.0, 28.0), Color(col.r, col.g, col.b, 0.08 + 0.08 * pulse))
	draw_rect(Rect2(-14.0, -14.0, 28.0, 28.0), col, false, 2.0)
	for i in 3:
		var s := fmod(_time * 0.6 + i / 3.0, 1.0)
		var half := 14.0 * (1.0 - s)
		draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), Color(col.r, col.g, col.b, s * 0.6), false, 1.0)
