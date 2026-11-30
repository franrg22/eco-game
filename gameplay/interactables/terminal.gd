extends Area2D
## Terminal de CRONOS. Acércate y pulsa E para leerla (el tiempo se congela mientras lees).
## Los ecos no pueden leer.

signal opened(text: String)

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const SPRITE_PATH := "res://assets/sprites/terminal.png"

@export_multiline var text := ""

## Textos ya leídos (se recuerdan entre bucles).
static var read_texts := {}

var read := false
var _player_near := false
var _time := 0.0
var _tex: Texture2D
var _light: PointLight2D


func _ready() -> void:
	add_to_group("interactable")
	read = read_texts.has(text)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_tex = Art.tex(SPRITE_PATH)
	_light = Art.make_light(Color(0.5, 1.0, 0.6), 80.0, 0.7, false)
	add_child(_light)


func interact(by_echo: bool) -> void:
	if by_echo or text.is_empty():
		return
	read = true
	read_texts[text] = true
	opened.emit(text)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = true


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_near = false


func _process(delta: float) -> void:
	_time += delta
	_light.energy = 0.55 + 0.15 * sin(_time * 17.0) * sin(_time * 3.0)
	queue_redraw()


func _draw() -> void:
	var col := Palette.TERMINAL
	if _tex != null:
		draw_texture(_tex, -_tex.get_size() / 2.0)
	else:
		draw_rect(Rect2(-11.0, -11.0, 22.0, 22.0), Color(0.03, 0.08, 0.05))
		draw_rect(Rect2(-11.0, -11.0, 22.0, 22.0), col, false, 2.0)
	if not read:
		var pulse := 0.5 + 0.5 * sin(_time * 4.0)
		draw_arc(Vector2.ZERO, 16.0 + pulse * 2.0, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.35), 1.0, true)
	if _player_near:
		var bob := sin(_time * 4.0) * 2.0
		draw_string(ThemeDB.fallback_font, Vector2(-5.0, -20.0 + bob), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
