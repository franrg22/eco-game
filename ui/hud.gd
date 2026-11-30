extends CanvasLayer
## HUD: tiempo del bucle, ecos, planta, RESERVA (años de Leo) y avisos.

const UI := preload("res://ui/ui_helpers.gd")
const Art := preload("res://core/art.gd")
const Palette := preload("res://core/palette.gd")
const BAR_X := 440.0
const BAR_WIDTH := 400.0

var _level_label: Label
var _time_label: Label
var _bar_fill: ColorRect
var _echo_label: Label
var _reserve_label: Label
var _reserve_delta: Label
var _tip_label: Label
var _flash: ColorRect
var _banner: Label
var _alert: Label
var _alert_tween: Tween


func _ready() -> void:
	layer = 2
	var ui_font := Art.font(Art.FONT_UI)
	var bold := Art.font(Art.FONT_UI_BOLD)
	var vignette := Art.tex("res://assets/ui/vignette.png")
	if vignette != null:
		var vig := UI.texture(self, vignette, Vector2.ZERO, Vector2(1280, 720))
		vig.modulate.a = 0.55
	UI.rect(self, Vector2(0, 0), Vector2(1280, 58), Color(0.02, 0.02, 0.04, 0.7))
	UI.rect(self, Vector2(0, 58), Vector2(1280, 1), Color(Palette.UI_AMBER, 0.35))
	_level_label = UI.label(self, Vector2(24, 4), Vector2(400, 30), 17, Palette.UI_AMBER, HORIZONTAL_ALIGNMENT_LEFT, bold)
	_reserve_label = UI.label(self, Vector2(24, 28), Vector2(400, 24), 14, Color(Palette.UI_AMBER, 0.8), HORIZONTAL_ALIGNMENT_LEFT, ui_font)
	_reserve_delta = UI.label(self, Vector2(220, 28), Vector2(200, 24), 14, Palette.DANGER.clamp(), HORIZONTAL_ALIGNMENT_LEFT, ui_font)
	_reserve_delta.modulate.a = 0.0
	_time_label = UI.label(self, Vector2(BAR_X, 0), Vector2(BAR_WIDTH, 44), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, bold)
	UI.rect(self, Vector2(BAR_X, 44), Vector2(BAR_WIDTH, 4), Color(1, 1, 1, 0.1))
	_bar_fill = UI.rect(self, Vector2(BAR_X, 44), Vector2(BAR_WIDTH, 4), Palette.UI_ECHO)
	_echo_label = UI.label(self, Vector2(856, 4), Vector2(400, 50), 18, Palette.UI_ECHO, HORIZONTAL_ALIGNMENT_RIGHT, bold)
	_tip_label = UI.label(self, Vector2(90, 648), Vector2(1100, 28), 17, Color(1.0, 0.88, 0.7), HORIZONTAL_ALIGNMENT_CENTER, Art.font(Art.FONT_STORY))
	UI.add_shadow(_tip_label)
	var controls := UI.label(self, Vector2(90, 682), Vector2(1100, 24), 13, Palette.UI_DIM, HORIZONTAL_ALIGNMENT_CENTER, ui_font)
	controls.text = "WASD mover  ·  E usar  ·  ESPACIO cerrar bucle  ·  R reiniciar planta  ·  ESC pausa"
	UI.add_shadow(controls)
	_flash = UI.rect(self, Vector2.ZERO, Vector2(1280, 720), Color(0.4, 0.9, 1.0, 0.0))
	_alert = UI.label(self, Vector2(0, 240), Vector2(1280, 70), 42, Palette.UI_ECHO, HORIZONTAL_ALIGNMENT_CENTER, bold)
	UI.add_shadow(_alert, Vector2(3, 3))
	_alert.modulate.a = 0.0
	_banner = UI.label(self, Vector2(0, 310), Vector2(1280, 100), 64, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, bold)
	UI.add_shadow(_banner, Vector2(3, 3))
	_banner.modulate.a = 0.0
	LoopManager.time_changed.connect(_on_time_changed)
	GameState.reserve_changed.connect(_on_reserve_changed)
	_on_time_changed(LoopManager.loop_duration, LoopManager.loop_duration)
	_refresh_reserve()


func set_level(title: String, tip: String) -> void:
	_level_label.text = title
	_tip_label.text = tip


func set_echoes(count: int, max_count: int) -> void:
	_echo_label.text = "ECOS  %d / %d" % [count, max_count]


func play_loop_intro(loop_number: int) -> void:
	_banner.text = "BUCLE %d" % loop_number
	_banner.modulate.a = 0.0
	_banner.scale = Vector2.ONE
	var t := create_tween()
	t.tween_property(_banner, "modulate:a", 1.0, 0.15)
	t.tween_interval(0.35)
	t.tween_property(_banner, "modulate:a", 0.0, 0.3)
	await get_tree().create_timer(0.55).timeout


## Destello de rebobinado. Vuelve en el pico del destello (cuando conviene reconstruir).
func play_rewind(reason: String) -> void:
	var msg := "<<  REBOBINANDO"
	var flash_col := Color(0.4, 0.9, 1.0, 0.0)
	match reason:
		"time":
			msg = "TIEMPO AGOTADO"
		"restart":
			msg = "PLANTA REINICIADA"
		"caught":
			msg = "TE HAN VISTO"
			flash_col = Color(1.0, 0.25, 0.2, 0.0)
	_flash.color = flash_col
	_show_alert(msg, 0.7, Palette.DANGER.clamp() if reason == "caught" else Palette.UI_ECHO)
	var t := create_tween()
	t.tween_property(_flash, "color:a", 0.5, 0.12)
	t.tween_interval(0.2)
	t.tween_property(_flash, "color:a", 0.0, 0.45)
	await get_tree().create_timer(0.25).timeout


func show_message(text: String, duration: float) -> void:
	_show_alert(text, duration, Palette.UI_AMBER)
	await get_tree().create_timer(duration).timeout


func show_paradox(cause: String) -> void:
	var msg := "PARADOJA"
	match cause:
		"celador":
			msg = "UN CELADOR HA ROTO UN ECO"
		"lapso":
			msg = "EL LAPSO HA DEVORADO UN ECO"
		"door":
			msg = "PARADOJA · UN ECO HA CHOCADO CON EL PRESENTE"
	_show_alert(msg, 1.2, Color(0.75, 0.5, 1.0))


func _show_alert(text: String, duration: float, color: Color) -> void:
	_alert.text = text
	_alert.add_theme_color_override("font_color", color)
	if _alert_tween:
		_alert_tween.kill()
	_alert_tween = create_tween()
	_alert_tween.tween_property(_alert, "modulate:a", 1.0, 0.12)
	_alert_tween.tween_interval(maxf(duration - 0.3, 0.1))
	_alert_tween.tween_property(_alert, "modulate:a", 0.0, 0.3)


func _on_time_changed(time_left: float, duration: float) -> void:
	_time_label.text = "%.1f" % time_left
	var ratio := 0.0 if duration <= 0.0 else time_left / duration
	_bar_fill.size.x = BAR_WIDTH * ratio
	var low := time_left < 5.0
	_bar_fill.color = Color(1.0, 0.3, 0.3) if low else Palette.UI_ECHO
	_time_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45) if low else Color.WHITE)


func _refresh_reserve() -> void:
	if GameState.campaign:
		_reserve_label.text = "RESERVA  " + GameState.format_months(GameState.reserve_months)
	else:
		_reserve_label.text = "PRÁCTICA"


func _on_reserve_changed(_months: int) -> void:
	_refresh_reserve()
	_reserve_delta.text = "-%d meses" % GameState.MONTHS_PER_LOOP
	_reserve_delta.modulate.a = 1.0
	var t := create_tween()
	t.tween_interval(0.8)
	t.tween_property(_reserve_delta, "modulate:a", 0.0, 0.6)
