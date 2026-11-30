extends Node2D
## Orquesta la partida: carga plantas, reinicia bucles, crea ecos y muestra la historia.
## Cada bucle reconstruye la planta entera, así todo vuelve exactamente a su estado inicial.

const LevelScript := preload("res://gameplay/level/level.gd")
const Levels := preload("res://data/levels.gd")
const TITLE_SCENE := "res://ui/title_screen.tscn"

@onready var level_holder: Node2D = $LevelHolder
@onready var hud = $HUD
@onready var story_card = $StoryCard
@onready var terminal_panel = $TerminalPanel

var level = null
var _data: Dictionary = {}
## true mientras hay una transición (rebobinado, historia...). Bloquea el input de partida.
var _busy := false


func _ready() -> void:
	LoopManager.loop_ended.connect(_on_loop_ended)
	_load_level()


func _exit_tree() -> void:
	LoopManager.stop()


func _unhandled_input(event: InputEvent) -> void:
	if _busy or not LoopManager.running:
		return
	if event.is_action_pressed("restart_level"):
		get_viewport().set_input_as_handled()
		_restart_level()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		LoopManager.stop()
		get_tree().change_scene_to_file(TITLE_SCENE)


func _load_level() -> void:
	_busy = true
	_data = GameState.get_level_data()
	LoopManager.setup_level(_data.get("loop_time", 30.0), _data.get("max_echoes", 3))
	_clear_world()
	hud.set_level(_data["title"], _data.get("tip", ""))
	hud.set_echoes(0, LoopManager.max_echoes)
	await story_card.show_story(_data["title"], _data["intro"])
	await _begin_loop()


func _begin_loop() -> void:
	_busy = true
	_build_world()
	await hud.play_loop_intro(LoopManager.loop_number + 1)
	_busy = false
	LoopManager.start_loop()


func _build_world() -> void:
	_clear_world()
	level = LevelScript.new()
	level.name = "Level"
	level_holder.add_child(level)
	level.build(_data)
	level.spawn_echoes(LoopManager.recordings)
	level.spawn_player()
	level.completed.connect(_on_level_completed)
	level.terminal_opened.connect(_on_terminal_opened)
	var view := get_viewport_rect().size
	var level_size: Vector2 = level.pixel_size()
	level.position = ((view - level_size) / 2.0 + Vector2(0.0, 20.0)).floor()
	hud.set_echoes(LoopManager.recordings.size(), LoopManager.max_echoes)


func _clear_world() -> void:
	if level != null:
		level_holder.remove_child(level)
		level.queue_free()
		level = null


func _restart_level() -> void:
	_busy = true
	LoopManager.stop()
	LoopManager.setup_level(_data.get("loop_time", 30.0), _data.get("max_echoes", 3))
	await hud.play_rewind("restart")
	await _begin_loop()


func _on_loop_ended(reason: String) -> void:
	if _busy:
		return
	_busy = true
	await hud.play_rewind(reason)
	await _begin_loop()


func _on_level_completed() -> void:
	if _busy:
		return
	_busy = true
	LoopManager.stop()
	await hud.show_message("PLANTA SUPERADA", 1.3)
	await story_card.show_story(_data["title"], _data["outro"])
	if GameState.advance_level():
		_load_level()
	else:
		await story_card.show_story("CONTINUARÁ", Levels.DEMO_END)
		get_tree().change_scene_to_file(TITLE_SCENE)


func _on_terminal_opened(text: String) -> void:
	terminal_panel.open(text)
