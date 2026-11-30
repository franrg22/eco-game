extends CanvasLayer
## Ventana de lectura de las terminales de CRONOS. Pausa el juego mientras está abierta.

const UI := preload("res://ui/ui_helpers.gd")
const Palette := preload("res://core/palette.gd")

var _body: Label
var _active := false
var _tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "Courier New", "monospace"])
	var green := Color(0.45, 1.0, 0.6)
	UI.rect(self, Vector2.ZERO, Vector2(1280, 720), Color(0, 0, 0, 0.6))
	UI.rect(self, Vector2(220, 130), Vector2(840, 460), Color(0.02, 0.06, 0.04, 0.97))
	UI.rect(self, Vector2(220, 130), Vector2(840, 2), green)
	UI.rect(self, Vector2(220, 588), Vector2(840, 2), green)
	var header := UI.label(self, Vector2(250, 142), Vector2(780, 30), 16, Color(0.3, 0.7, 0.45))
	header.text = "CRONOS S.A. · TERMINAL DE ACCESO INTERNO"
	header.add_theme_font_override("font", mono)
	_body = UI.label(self, Vector2(250, 185), Vector2(780, 360), 18, green)
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_override("font", mono)
	var hint := UI.label(self, Vector2(250, 550), Vector2(780, 30), 14, Color(0.3, 0.7, 0.45), HORIZONTAL_ALIGNMENT_RIGHT)
	hint.text = "[E] cerrar"
	hint.add_theme_font_override("font", mono)
	visible = false


func open(text: String) -> void:
	_body.text = text
	_body.visible_ratio = 0.0
	visible = true
	_active = true
	get_tree().paused = true
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_body, "visible_ratio", 1.0, maxf(0.4, text.length() * 0.012))


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _body.visible_ratio < 1.0:
			_tween.kill()
			_body.visible_ratio = 1.0
		else:
			_active = false
			visible = false
			get_tree().paused = false
