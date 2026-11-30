extends CanvasLayer
## Menú de pausa (ESC).

signal resume_requested
signal restart_requested
signal quit_requested

const UI := preload("res://ui/ui_helpers.gd")
const Art := preload("res://core/art.gd")
const Palette := preload("res://core/palette.gd")
const MenuList := preload("res://ui/menu_list.gd")

var is_open := false
var _menu = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 15
	UI.rect(self, Vector2.ZERO, Vector2(1280, 720), Color(0.02, 0.02, 0.04, 0.8))
	var title := UI.label(self, Vector2(0, 200), Vector2(1280, 80), 56, Palette.UI_AMBER, HORIZONTAL_ALIGNMENT_CENTER, Art.font(Art.FONT_UI_BOLD))
	title.text = "PAUSA"
	var quote := UI.label(self, Vector2(0, 275), Vector2(1280, 40), 22, Palette.UI_DIM, HORIZONTAL_ALIGNMENT_CENTER, Art.font(Art.FONT_STORY))
	quote.text = "El tiempo se detiene. Pero no vuelve."
	_menu = MenuList.new()
	_menu.position = Vector2(390, 350)
	_menu.size = Vector2(500, 200)
	add_child(_menu)
	_menu.set_options([
		{"id": "resume", "text": "CONTINUAR"},
		{"id": "restart", "text": "REINICIAR PLANTA"},
		{"id": "quit", "text": "SALIR AL MENÚ"},
	])
	_menu.chosen.connect(_on_chosen)
	visible = false


func open() -> void:
	is_open = true
	visible = true
	get_tree().paused = true


func close() -> void:
	is_open = false
	visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		resume_requested.emit()


func _on_chosen(id: String) -> void:
	close()
	match id:
		"resume":
			resume_requested.emit()
		"restart":
			restart_requested.emit()
		"quit":
			quit_requested.emit()
