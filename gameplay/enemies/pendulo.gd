extends Node2D
## PÉNDULO. Centinela colgado del techo que barre la sala de lado a lado.
## Solo detecta TIEMPO VIVO: los ecos le son invisibles... y le tapan la vista.
## Un eco entre el Péndulo y Vera la esconde.

const Vision := preload("res://gameplay/enemies/vision.gd")
const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const SPRITE_PATH := "res://assets/sprites/pendulo.png"
const DETECT_TIME := 0.22

var base_angle := 0.0
var sweep := 0.8
var sweep_speed := 0.9
var view_range := 220.0
var half_angle := 0.36
var level = null
var facing := 0.0

var _t := 0.0
var _suspicion := 0.0
var _cone := PackedVector2Array()
var _caught := false
var _tex: Texture2D


func _ready() -> void:
	add_to_group("enemy")
	_tex = Art.tex(SPRITE_PATH)
	facing = base_angle
	add_child(Art.make_light(Color(1.0, 0.35, 0.25), 70.0, 0.8, false))


func _physics_process(delta: float) -> void:
	if not LoopManager.running or _caught:
		return
	_t += delta
	facing = base_angle + sin(_t * sweep_speed) * sweep
	var space := get_world_2d().direct_space_state
	var mask := Vision.WALL_MASK | Vision.ECHO_MASK
	_cone = Vision.cone_points(space, global_position, facing, half_angle, view_range, 18, mask, true)
	var player = level.player
	if player != null:
		var ppos: Vector2 = player.global_position
		if Vision.can_see(space, global_position, facing, half_angle, view_range, ppos, mask, true):
			_suspicion += delta / DETECT_TIME
			if _suspicion >= 1.0:
				_caught = true
				LoopManager.end_loop("caught")
		else:
			_suspicion = maxf(0.0, _suspicion - delta * 2.0)
	queue_redraw()


func _draw() -> void:
	var alert := clampf(_suspicion, 0.0, 1.0)
	var col := Color(1.6, 0.5, 0.35).lerp(Palette.DANGER, alert)
	Vision.draw_cone(self, _cone, col, 0.14 + 0.2 * alert)
	var swing := Vector2.from_angle(facing) * 2.0
	draw_set_transform(swing, facing, Vector2.ONE)
	if _tex != null:
		draw_texture(_tex, -_tex.get_size() / 2.0)
	else:
		draw_circle(Vector2.ZERO, 16.0, Color(0.5, 0.38, 0.18))
		draw_circle(Vector2.ZERO, 9.0, Color(0.05, 0.04, 0.04))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Iris que mira hacia donde apunta.
	var iris := swing + Vector2.from_angle(facing) * 3.0
	draw_circle(iris, 5.0, Color(0.15, 0.02, 0.02))
	draw_circle(iris, 3.0, col)
	draw_circle(iris + Vector2(-1, -1), 1.0, Color(1, 1, 1, 0.8))
