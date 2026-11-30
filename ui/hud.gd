extends CanvasLayer
## HUD: tiempo del bucle, ecos, nombre de la planta y efectos de rebobinado.

const UI := preload("res://ui/ui_helpers.gd")
const Palette := preload("res://core/palette.gd")
const BAR_X := 430.0
const BAR_WIDTH := 420.0

var _level_label: Label
var _time_label: Label
var _bar_fill: ColorRect
var _echo_label: Label
var _tip_label: Label
var _flash: ColorRect
var _banner: Label
var _alert: Label


func _ready() -> void:
	layer = 2
	_level_label = UI.label(self, Vector2(24, 12), Vector2(420, 32), 18, Color(0.75, 0.8, 1.0))
	_time_label = UI.label(self, Vector2(BAR_X, 4), Vector2(BAR_WIDTH, 40), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	UI.rect(self, Vector2(BAR_X, 46), Vector2(BAR_WIDTH, 5), Color(1, 1, 1, 0.12))
	_bar_fill = UI.rect(self, Vector2(BAR_X, 46), Vector2(BAR_WIDTH, 5), Color(0.4, 1.0, 1.0))
	_echo_label = UI.label(self, Vector2(856, 12), Vector2(400, 32), 18, Color(0.45, 0.95, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	_tip_label = UI.label(self, Vector2(90, 650), Vector2(1100, 26), 16, Color(1.0, 0.85, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	var controls := UI.label(self, Vector2(90, 682), Vector2(1100, 24), 14, Color(0.55, 0.55, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	controls.text = "WASD mover   ·   E interactuar   ·   ESPACIO cerrar bucle   ·   R reiniciar planta   ·   ESC menú"
	_flash = UI.rect(self, Vector2.ZERO, Vector2(1280, 720), Color(0.4, 0.9, 1.0, 0.0))
	_alert = UI.label(self, Vector2(0, 250), Vector2(1280, 70), 44, Color(0.6, 1.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	_alert.modulate.a = 0.0
	_banner = UI.label(self, Vector2(0, 320), Vector2(1280, 90), 60, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.modulate.a = 0.0
	LoopManager.time_changed.connect(_on_time_changed)
	_on_time_changed(LoopManager.loop_duration, LoopManager.loop_duration)


func set_level(title: String, tip: String) -> void:
	_level_label.text = title
	_tip_label.text = tip


func set_echoes(count: int, max_count: int) -> void:
	_echo_label.text = "ECOS  %d / %d" % [count, max_count]


## Muestra "BUCLE N" antes de empezar.
func play_loop_intro(loop_number: int) -> void:
	_banner.text = "BUCLE %d" % loop_number
	_banner.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_banner, "modulate:a", 1.0, 0.15)
	t.tween_interval(0.35)
	t.tween_property(_banner, "modulate:a", 0.0, 0.3)
	await get_tree().create_timer(0.55).timeout


## Destello cian de rebobinado. Vuelve en el pico del destello (cuando conviene reconstruir).
func play_rewind(reason: String) -> void:
	var msg := "<<  REBOBINANDO"
	match reason:
		"time":
			msg = "TIEMPO AGOTADO"
		"restart":
			msg = "PLANTA REINICIADA"
		"caught":
			msg = "TE HAN VISTO"
	_alert.text = msg
	var t := create_tween()
	t.tween_property(_flash, "color:a", 0.55, 0.12)
	t.parallel().tween_property(_alert, "modulate:a", 1.0, 0.12)
	t.tween_interval(0.2)
	t.tween_property(_flash, "color:a", 0.0, 0.45)
	t.parallel().tween_property(_alert, "modulate:a", 0.0, 0.6)
	await get_tree().create_timer(0.25).timeout


func show_message(text: String, duration: float) -> void:
	_alert.text = text
	var t := create_tween()
	t.tween_property(_alert, "modulate:a", 1.0, 0.2)
	t.tween_interval(maxf(duration - 0.4, 0.0))
	t.tween_property(_alert, "modulate:a", 0.0, 0.2)
	await get_tree().create_timer(duration).timeout


func _on_time_changed(time_left: float, duration: float) -> void:
	_time_label.text = "%.1f" % time_left
	var ratio := 0.0 if duration <= 0.0 else time_left / duration
	_bar_fill.size.x = BAR_WIDTH * ratio
	var low := time_left < 5.0
	_bar_fill.color = Color(1.0, 0.3, 0.3) if low else Color(0.4, 1.0, 1.0)
	_time_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45) if low else Color.WHITE)
