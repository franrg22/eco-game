extends Area2D
## Salida de la planta (ascensor de servicio). Solo cuenta si llega Vera.

signal reached

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const SPRITE_PATH := "res://assets/sprites/exit.png"

var _time := 0.0
var _tex: Texture2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_tex = Art.tex(SPRITE_PATH)
	add_child(Art.make_light(Color(0.6, 1.0, 0.75), 120.0, 1.0))


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and LoopManager.running:
		reached.emit()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var col := Palette.EXIT
	if _tex != null:
		draw_texture(_tex, -_tex.get_size() / 2.0)
	var pulse := 0.5 + 0.5 * sin(_time * 2.5)
	draw_rect(Rect2(-14.0, -14.0, 28.0, 28.0), Color(col.r, col.g, col.b, 0.06 + 0.08 * pulse))
	for i in 3:
		var s := fmod(_time * 0.6 + i / 3.0, 1.0)
		var half := 16.0 * (1.0 - s)
		draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), Color(col.r, col.g, col.b, s * 0.7), false, 1.0)
