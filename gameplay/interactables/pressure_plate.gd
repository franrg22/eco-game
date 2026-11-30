extends Area2D
## Placa de presión. Activa mientras alguien (Vera o un eco) la pisa.

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const SPRITE_PATH := "res://assets/sprites/plate.png"

@export var channel := "a"
var pressed := false
var _tex: Texture2D
var _light: PointLight2D


func _ready() -> void:
	_tex = Art.tex(SPRITE_PATH)
	var col := Palette.channel_color(channel)
	_light = Art.make_light(Color(col.r, col.g, col.b).clamp(), 60.0, 0.0, false)
	add_child(_light)


func is_active() -> bool:
	return pressed


func _physics_process(_delta: float) -> void:
	var now := has_overlapping_bodies() or has_overlapping_areas()
	if now != pressed:
		pressed = now
		_light.energy = 0.9 if pressed else 0.0
		queue_redraw()


func _draw() -> void:
	var col := Palette.channel_color(channel)
	var r := Rect2(-13.0, -13.0, 26.0, 26.0)
	if _tex != null:
		draw_texture(_tex, -_tex.get_size() / 2.0)
	else:
		draw_rect(r, Color(0.12, 0.12, 0.14))
	if pressed:
		draw_rect(r.grow(-4.0), Color(col.r, col.g, col.b, 0.45))
	draw_rect(r, Color(col.r, col.g, col.b, 1.0 if pressed else 0.6), false, 2.0)
	var c := 4.0
	for corner in [Vector2(-13, -13), Vector2(13, -13), Vector2(13, 13), Vector2(-13, 13)]:
		var cv: Vector2 = corner
		draw_line(cv, cv - Vector2(signf(cv.x) * c, 0.0), col, 2.0)
		draw_line(cv, cv - Vector2(0.0, signf(cv.y) * c), col, 2.0)
