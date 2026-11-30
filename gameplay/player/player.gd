extends CharacterBody2D
## Vera. Movimiento top-down. Graba cada frame en LoopManager para crear su eco.

const Palette := preload("res://core/palette.gd")

const SPEED := 170.0
const ACCEL := 1600.0
const RADIUS := 10.0

var facing := 0.0
var _walk_time := 0.0


func _ready() -> void:
	add_to_group("player")


func _physics_process(delta: float) -> void:
	if not LoopManager.running:
		velocity = Vector2.ZERO
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = velocity.move_toward(input * SPEED, ACCEL * delta)
	move_and_slide()
	if velocity.length() > 10.0:
		facing = velocity.angle()
		_walk_time += delta
	LoopManager.record(position, facing)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# ESPACIO: cerrar el bucle ya. Lo que has hecho se queda como eco.
	if event.is_action_pressed("end_loop") and LoopManager.running:
		get_viewport().set_input_as_handled()
		LoopManager.end_loop("manual")


func _draw() -> void:
	var col := Palette.PLAYER
	var bob := sin(_walk_time * 16.0) * 1.2
	var center := Vector2(0.0, bob)
	draw_circle(Vector2.ZERO, RADIUS + 7.0, Color(col.r, col.g, col.b, 0.07))
	draw_circle(center, RADIUS, Color(0.1, 0.05, 0.07))
	draw_arc(center, RADIUS, 0.0, TAU, 32, col, 2.0, true)
	var dir := Vector2.from_angle(facing)
	draw_line(center + dir * 3.0, center + dir * (RADIUS + 6.0), col, 2.5, true)
	# El Eco, en su muñeca
	draw_circle(center + dir.orthogonal() * 7.0, 2.5, Palette.ECHO)
