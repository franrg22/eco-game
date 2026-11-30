extends Area2D
## Terminal de CRONOS. Acércate y pulsa E para leerla (el tiempo se congela mientras lees).

signal opened(text: String)

const Palette := preload("res://core/palette.gd")

@export_multiline var text := ""

var _player_near := false
var _time := 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = true


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = false


func _unhandled_input(event: InputEvent) -> void:
	if _player_near and LoopManager.running and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		opened.emit(text)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var col := Palette.TERMINAL
	draw_rect(Rect2(-11.0, -11.0, 22.0, 22.0), Color(0.03, 0.08, 0.05))
	draw_rect(Rect2(-11.0, -11.0, 22.0, 22.0), col, false, 2.0)
	for i in 3:
		var w := 12.0 - i * 3.0
		draw_line(Vector2(-7.0, -5.0 + i * 4.0), Vector2(-7.0 + w, -5.0 + i * 4.0), Color(col.r, col.g, col.b, 0.6), 1.0)
	if fmod(_time, 1.0) < 0.5:
		draw_rect(Rect2(2.0, 4.0, 4.0, 2.0), col)
	if _player_near:
		var bob := sin(_time * 4.0) * 2.0
		draw_string(ThemeDB.fallback_font, Vector2(-5.0, -18.0 + bob), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
