extends Node
## Autoload "GameState": progreso, guardado y la RESERVA (los años de Leo que consume cada bucle).

const Levels := preload("res://data/levels.gd")
const SAVE_PATH := "user://eco_save.cfg"

## 37 años en meses. Cada bucle de la campaña consume MONTHS_PER_LOOP.
const START_RESERVE_MONTHS := 444
const MONTHS_PER_LOOP := 3
## Si al final quedan al menos estos meses -> final "vida". Si no -> final "una tarde".
const GOOD_ENDING_MONTHS := 240

## Teclas por defecto. Solo se usan si faltan en Proyecto > Configuración > Mapa de entrada.
const DEFAULT_KEYS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"interact": [KEY_E],
	"end_loop": [KEY_SPACE],
	"restart_level": [KEY_R],
}

signal reserve_changed(months: int)

var current_level := 0
## true = partida de historia (los bucles cuestan). false = rejugando una planta desde el menú.
var campaign := true
var reserve_months := START_RESERVE_MONTHS
var total_loops := 0
var unlocked_level := 0
var campaign_level := 0
var has_save := false
## true justo después de "Nueva partida": la partida empieza con la cinemática de introducción.
var play_intro := false


func _ready() -> void:
	_ensure_input_actions()
	load_game()


func level_count() -> int:
	return Levels.LEVELS.size()


func get_level_data() -> Dictionary:
	return Levels.LEVELS[current_level]


func start_new_game() -> void:
	campaign = true
	current_level = 0
	campaign_level = 0
	reserve_months = START_RESERVE_MONTHS
	total_loops = 0
	has_save = true
	save_game()


func continue_game() -> void:
	campaign = true
	current_level = campaign_level


func play_single_level(index: int) -> void:
	campaign = false
	current_level = clampi(index, 0, level_count() - 1)


## Lo llama la partida al empezar cada bucle.
func spend_loop() -> void:
	if not campaign:
		return
	total_loops += 1
	reserve_months = maxi(reserve_months - MONTHS_PER_LOOP, 0)
	reserve_changed.emit(reserve_months)
	save_game()


## Pasa a la siguiente planta. Devuelve false si ya no quedan.
func advance_level() -> bool:
	current_level += 1
	unlocked_level = maxi(unlocked_level, mini(current_level, level_count() - 1))
	if campaign:
		campaign_level = mini(current_level, level_count() - 1)
	save_game()
	return current_level < level_count()


## Partida terminada: la próxima vez "Continuar" no estará disponible.
func finish_campaign() -> void:
	has_save = false
	campaign_level = 0
	save_game()


func is_good_ending() -> bool:
	return reserve_months >= GOOD_ENDING_MONTHS


static func format_months(months: int) -> String:
	return "%da %02dm" % [floori(months / 12.0), months % 12]


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "unlocked_level", unlocked_level)
	cfg.set_value("progress", "campaign_level", campaign_level)
	cfg.set_value("progress", "reserve_months", reserve_months)
	cfg.set_value("progress", "total_loops", total_loops)
	cfg.set_value("progress", "has_save", has_save)
	cfg.save(SAVE_PATH)


func load_game() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	unlocked_level = cfg.get_value("progress", "unlocked_level", 0)
	campaign_level = cfg.get_value("progress", "campaign_level", 0)
	reserve_months = cfg.get_value("progress", "reserve_months", START_RESERVE_MONTHS)
	total_loops = cfg.get_value("progress", "total_loops", 0)
	has_save = cfg.get_value("progress", "has_save", false)


func _ensure_input_actions() -> void:
	for action in DEFAULT_KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in DEFAULT_KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
