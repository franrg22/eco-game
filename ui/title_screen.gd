extends Node2D
## Pantalla de título. De fondo, Vera y sus ecos repiten la misma trayectoria con retraso.

const UI := preload("res://ui/ui_helpers.gd")
const Palette := preload("res://core/palette.gd")
const GAME_SCENE := "res://core/game.tscn"
const GHOSTS := 6

var _time := 0.0
var _prompt: Label


func _ready() -> void:
	LoopManager.stop()
	get_tree().paused = false
	var title := UI.label(self, Vector2(0, 170), Vector2(1280, 130), 110, Color(0.55, 1.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	title.text = "E C O"
	var subtitle := UI.label(self, Vector2(0, 300), Vector2(1280, 40), 22, Color(0.7, 0.75, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
	subtitle.text = "El tiempo no se recupera. Solo se usa."
	_prompt = UI.label(self, Vector2(0, 540), Vector2(1280, 40), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.text = "ENTER  empezar          ESC  salir"
	var version := UI.label(self, Vector2(0, 680), Vector2(1280, 30), 14, Color(0.4, 0.4, 0.55), HORIZONTAL_ALIGNMENT_CENTER)
	version.text = "Entrega 1 · prototipo"


func _process(delta: float) -> void:
	_time += delta
	_prompt.modulate.a = 0.55 + 0.45 * sin(_time * 3.0)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		GameState.start_new_game()
		get_tree().change_scene_to_file(GAME_SCENE)
	elif event.is_action_pressed("ui_cancel"):
		get_tree().quit()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.03, 0.03, 0.06))
	for i in GHOSTS:
		var t := _time * 0.35 - i * 0.5
		var p := Vector2(640.0 + cos(t) * 460.0, 420.0 + sin(t * 2.0) * 150.0)
		var col := Palette.PLAYER if i == 0 else Palette.ECHO
		var a := 1.0 if i == 0 else 0.5 - i * 0.07
		draw_circle(p, 11.0, Color(col.r * 0.06, col.g * 0.06, col.b * 0.06, a))
		draw_arc(p, 11.0, 0.0, TAU, 32, Color(col.r, col.g, col.b, a), 2.0, true)
