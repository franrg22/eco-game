extends Area2D
## Placa de presión. Está activa mientras alguien (Vera o un eco) la pisa.
## Abre las puertas de su mismo canal (placa "a" -> puerta "A").

const Palette := preload("res://core/palette.gd")

@export var channel := "a"
var pressed := false


func _physics_process(_delta: float) -> void:
	var now := has_overlapping_bodies() or has_overlapping_areas()
	if now != pressed:
		pressed = now
		queue_redraw()


func _draw() -> void:
	var col := Palette.channel_color(channel)
	var r := Rect2(-12.0, -12.0, 24.0, 24.0)
	draw_rect(r, Color(col.r, col.g, col.b, 0.12))
	if pressed:
		draw_rect(r.grow(-3.0), Color(col.r, col.g, col.b, 0.7))
	draw_rect(r, col, false, 2.0)
