extends Node2D
## Palanca. Se acciona con E (Vera) o cuando un eco repite el momento en que pulsaste E.
## Cuenta como fuente activa de su canal mientras está bajada.

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const SPRITE_PATH := "res://assets/sprites/lever_base.png"

var channel := "a"
var on := false
var _angle := -0.7
var _tex: Texture2D
var _light: PointLight2D


func _ready() -> void:
	add_to_group("interactable")
	_tex = Art.tex(SPRITE_PATH)
	var col := Palette.channel_color(channel)
	_light = Art.make_light(Color(col.r, col.g, col.b).clamp(), 55.0, 0.0, false)
	add_child(_light)


func is_active() -> bool:
	return on


func interact(_by_echo: bool) -> void:
	on = not on
	_light.energy = 0.9 if on else 0.0


func _process(delta: float) -> void:
	var target := 0.7 if on else -0.7
	if not is_equal_approx(_angle, target):
		_angle = move_toward(_angle, target, delta * 8.0)
		queue_redraw()


func _draw() -> void:
	var col := Palette.channel_color(channel)
	if _tex != null:
		draw_texture(_tex, -_tex.get_size() / 2.0)
	else:
		draw_rect(Rect2(-12, -12, 24, 24), Color(0.1, 0.1, 0.12))
	draw_rect(Rect2(-3, -9, 6, 18), Color(0.02, 0.02, 0.03))
	var tip := Vector2(sin(_angle), -cos(_angle)) * 11.0
	draw_line(Vector2.ZERO, tip, Color(0.8, 0.6, 0.3), 3.0, true)
	draw_circle(tip, 3.5, col if on else Color(col.r, col.g, col.b, 0.5))
	draw_circle(Vector2.ZERO, 2.5, Color(0.6, 0.45, 0.2))
