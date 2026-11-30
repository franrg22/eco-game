extends Node2D
## Pantalla de título con menú: continuar, nueva partida, elegir planta, salir.

const UI := preload("res://ui/ui_helpers.gd")
const Art := preload("res://core/art.gd")
const Palette := preload("res://core/palette.gd")
const Levels := preload("res://data/levels.gd")
const MenuList := preload("res://ui/menu_list.gd")
const GAME_SCENE := "res://core/game.tscn"
const GHOSTS := 6

var _time := 0.0
var _bg: Texture2D
var _ui: CanvasLayer
var _main_menu = null
var _level_menu = null
var _info: Label


func _ready() -> void:
	LoopManager.stop()
	get_tree().paused = false
	_bg = Art.tex("res://assets/ui/title_bg.png")
	_ui = CanvasLayer.new()
	add_child(_ui)
	var vignette := Art.tex("res://assets/ui/vignette.png")
	if vignette != null:
		UI.texture(_ui, vignette, Vector2.ZERO, Vector2(1280, 720))
	var title := UI.label(_ui, Vector2(0, 110), Vector2(1280, 150), 150, Color(0.6, 1.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER, Art.font(Art.FONT_UI_BOLD))
	title.text = "E C O"
	UI.add_shadow(title, Vector2(0, 0), Color(0.2, 0.8, 1.0, 0.6))
	var subtitle := UI.label(_ui, Vector2(0, 262), Vector2(1280, 44), 28, Palette.UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, Art.font(Art.FONT_STORY))
	subtitle.text = "El tiempo no se recupera. Solo se usa."
	UI.add_shadow(subtitle)
	_info = UI.label(_ui, Vector2(0, 640), Vector2(1280, 30), 14, Palette.UI_DIM, HORIZONTAL_ALIGNMENT_CENTER, Art.font(Art.FONT_UI))
	_info.text = "Entrega 2  ·  W/S elegir  ·  ENTER aceptar"
	UI.add_shadow(_info)

	_main_menu = MenuList.new()
	_main_menu.position = Vector2(390, 360)
	_main_menu.size = Vector2(500, 240)
	_ui.add_child(_main_menu)
	var can_continue := GameState.has_save and (GameState.campaign_level > 0 or GameState.total_loops > 0)
	_main_menu.set_options([
		{"id": "continue", "text": "CONTINUAR", "enabled": can_continue},
		{"id": "new", "text": "NUEVA PARTIDA"},
		{"id": "levels", "text": "PLANTAS"},
		{"id": "quit", "text": "SALIR"},
	])
	_main_menu.chosen.connect(_on_main_chosen)

	_level_menu = MenuList.new()
	_level_menu.position = Vector2(340, 330)
	_level_menu.size = Vector2(600, 320)
	_level_menu.font_size = 20
	_level_menu.spacing = 32.0
	_ui.add_child(_level_menu)
	var options: Array = []
	for i in Levels.LEVELS.size():
		var data: Dictionary = Levels.LEVELS[i]
		options.append({"id": str(i), "text": data["title"], "enabled": i <= GameState.unlocked_level})
	options.append({"id": "back", "text": "VOLVER"})
	_level_menu.set_options(options)
	_level_menu.chosen.connect(_on_level_chosen)
	_level_menu.visible = false


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _level_menu.visible:
			_show_main()
		else:
			get_tree().quit()


func _on_main_chosen(id: String) -> void:
	match id:
		"continue":
			GameState.continue_game()
			get_tree().change_scene_to_file(GAME_SCENE)
		"new":
			GameState.start_new_game()
			GameState.play_intro = true
			get_tree().change_scene_to_file(GAME_SCENE)
		"levels":
			_main_menu.visible = false
			_level_menu.visible = true
			_info.text = "Las plantas rejugadas no gastan la reserva."
		"quit":
			get_tree().quit()


func _on_level_chosen(id: String) -> void:
	if id == "back":
		_show_main()
		return
	GameState.play_single_level(int(id))
	get_tree().change_scene_to_file(GAME_SCENE)


func _show_main() -> void:
	_level_menu.visible = false
	_main_menu.visible = true
	_info.text = "Entrega 2  ·  W/S elegir  ·  ENTER aceptar"


func _draw() -> void:
	if _bg != null:
		var drift := Vector2(sin(_time * 0.07) * 14.0, cos(_time * 0.05) * 6.0)
		draw_texture_rect(_bg, Rect2(Vector2(-20, -12) + drift, Vector2(1320, 744)), false)
	else:
		draw_rect(Rect2(0, 0, 1280, 720), Color(0.03, 0.03, 0.06))
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.0, 0.0, 0.02, 0.35))
	# Vera y sus ecos recorren la misma trayectoria con retraso.
	for i in GHOSTS:
		var t := _time * 0.3 - i * 0.45
		var p := Vector2(640.0 + cos(t) * 500.0, 520.0 + sin(t * 2.0) * 90.0)
		var col := Palette.PLAYER if i == 0 else Palette.ECHO
		var a := 1.0 if i == 0 else 0.5 - i * 0.07
		draw_circle(p, 8.0, Color(col.r * 0.05, col.g * 0.05, col.b * 0.05, a))
		draw_arc(p, 8.0, 0.0, TAU, 24, Color(col.r, col.g, col.b, a), 2.0, true)
