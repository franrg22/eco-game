extends Node
## Autoload "GameState": progreso de la partida (en qué planta estás).

const Levels := preload("res://data/levels.gd")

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

var current_level := 0


func _ready() -> void:
	_ensure_input_actions()


func start_new_game() -> void:
	current_level = 0


func level_count() -> int:
	return Levels.LEVELS.size()


func get_level_data() -> Dictionary:
	return Levels.LEVELS[current_level]


## Pasa a la siguiente planta. Devuelve false si ya no quedan.
func advance_level() -> bool:
	current_level += 1
	return current_level < level_count()


func _ensure_input_actions() -> void:
	for action in DEFAULT_KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in DEFAULT_KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
