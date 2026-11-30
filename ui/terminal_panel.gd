extends CanvasLayer
## Ventana de las terminales de CRONOS (fósforo verde, fuente VT323). Pausa el juego mientras está abierta.

const UI := preload("res://ui/ui_helpers.gd")
const Art := preload("res://core/art.gd")

var _body: Label
var _active := false
var _tween: Tween
var _cursor: ColorRect
var _time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var mono := Art.font(Art.FONT_TERMINAL)
	var green := Color(0.45, 1.0, 0.6)
	var dim := Color(0.25, 0.6, 0.38)
	UI.rect(self, Vector2.ZERO, Vector2(1280, 720), Color(0, 0, 0, 0.65))
	UI.rect(self, Vector2(200, 110), Vector2(880, 500), Color(0.015, 0.05, 0.03, 0.98))
	UI.rect(self, Vector2(200, 110), Vector2(880, 2), green)
	UI.rect(self, Vector2(200, 608), Vector2(880, 2), green)
	# Líneas de barrido CRT
	for i in 62:
		UI.rect(self, Vector2(200, 112 + i * 8), Vector2(880, 1), Color(0, 0, 0, 0.25))
	var header := UI.label(self, Vector2(230, 122), Vector2(820, 30), 24, dim, HORIZONTAL_ALIGNMENT_LEFT, mono)
	header.text = "CRONOS S.A. :: TERMINAL DE ACCESO INTERNO"
	_body = UI.label(self, Vector2(230, 165), Vector2(820, 400), 27, green, HORIZONTAL_ALIGNMENT_LEFT, mono)
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cursor = UI.rect(self, Vector2(1040, 570), Vector2(12, 20), green)
	var hint := UI.label(self, Vector2(230, 568), Vector2(780, 30), 22, dim, HORIZONTAL_ALIGNMENT_LEFT, mono)
	hint.text = "[E] CERRAR"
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


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	_cursor.visible = fmod(_time, 1.0) < 0.5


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
