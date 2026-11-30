extends CharacterBody2D
## Vera. Movimiento top-down. Graba cada frame (posición, orientación y si pulsó E) para crear su eco.

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const Recording := preload("res://core/recording.gd")
const ScarfScript := preload("res://gameplay/player/scarf.gd")
const SPRITE_PATH := "res://assets/sprites/vera.png"

const SPEED := 170.0
const ACCEL := 1600.0
const RADIUS := 10.0

var facing := 0.0
var _walk_time := 0.0
var _interact_queued := false
var _sprite: Sprite2D
var _scarf: ScarfScript


func _ready() -> void:
	add_to_group("player")
	_scarf = ScarfScript.new()
	add_child(_scarf)
	_scarf.setup(self, Palette.SCARF, 4.0)
	_sprite = Sprite2D.new()
	_sprite.texture = Art.tex(SPRITE_PATH)
	add_child(_sprite)
	var light := Art.make_light(Color(1.0, 0.85, 0.7), 150.0, 0.9)
	add_child(light)


func _physics_process(delta: float) -> void:
	if not LoopManager.running:
		velocity = Vector2.ZERO
		_interact_queued = false
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = velocity.move_toward(input * SPEED, ACCEL * delta)
	move_and_slide()
	if velocity.length() > 10.0:
		facing = lerp_angle(facing, velocity.angle(), minf(1.0, 18.0 * delta))
		_walk_time += delta
	var action := 0
	if _interact_queued:
		_interact_queued = false
		action = Recording.ACTION_INTERACT
		var level = get_parent()
		if level != null and level.has_method("interact_at"):
			level.interact_at(position, false)
	LoopManager.record(position, facing, action)
	_update_visual()


func _unhandled_input(event: InputEvent) -> void:
	if not LoopManager.running:
		return
	if event.is_action_pressed("end_loop"):
		# ESPACIO: cerrar el bucle ya. Lo que has hecho se queda como eco.
		get_viewport().set_input_as_handled()
		LoopManager.end_loop("manual")
	elif event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_interact_queued = true


func _update_visual() -> void:
	var bob := sin(_walk_time * 16.0)
	_sprite.rotation = facing
	_sprite.scale = Vector2(1.0 + bob * 0.03, 1.0 - bob * 0.03)
	queue_redraw()


func _draw() -> void:
	# Sombra en el suelo y, si falta el sprite, un dibujo de respaldo.
	draw_circle(Vector2(2, 3), RADIUS + 1.0, Color(0, 0, 0, 0.35))
	# Halo y borde de luz para que Vera se distinga sobre suelos oscuros.
	draw_circle(Vector2.ZERO, RADIUS + 5.0, Color(1.0, 0.55, 0.35, 0.12))
	draw_arc(Vector2.ZERO, RADIUS + 2.0, 0.0, TAU, 32, Color(1.5, 0.75, 0.45, 0.7), 1.5, true)
	if _sprite == null or _sprite.texture == null:
		draw_circle(Vector2.ZERO, RADIUS, Color(0.1, 0.05, 0.07))
		draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 32, Palette.PLAYER, 2.0, true)
		var dir := Vector2.from_angle(facing)
		draw_line(dir * 3.0, dir * (RADIUS + 6.0), Palette.PLAYER, 2.5, true)
