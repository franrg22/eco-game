extends CanvasLayer
## Pantalla de historia a pantalla completa con efecto máquina de escribir.
## Uso: await story_card.show_story("TÍTULO", "texto...")

signal closed

const UI := preload("res://ui/ui_helpers.gd")
const Palette := preload("res://core/palette.gd")

var _title: Label
var _body: Label
var _prompt: Label
var _active := false
var _tween: Tween
var _time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UI.rect(self, Vector2.ZERO, Vector2(1280, 720), Color(0.02, 0.02, 0.04, 0.97))
	_title = UI.label(self, Vector2(190, 120), Vector2(900, 60), 30, Color(1.0, 0.6, 0.4))
	_body = UI.label(self, Vector2(190, 190), Vector2(900, 420), 21, Color(0.85, 0.87, 0.95))
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt = UI.label(self, Vector2(190, 630), Vector2(900, 30), 16, Color(0.5, 0.9, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	_prompt.text = "ENTER  continuar"
	visible = false


func show_story(title: String, body: String) -> void:
	_title.text = title
	_body.text = body
	_body.visible_ratio = 0.0
	visible = true
	_active = true
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_body, "visible_ratio", 1.0, maxf(0.5, body.length() * 0.022))
	await closed


func _process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	_prompt.modulate.a = (0.5 + 0.5 * sin(_time * 4.0)) if _body.visible_ratio >= 1.0 else 0.0


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		if _body.visible_ratio < 1.0:
			# Primera pulsación: mostrar todo el texto de golpe.
			_tween.kill()
			_body.visible_ratio = 1.0
		else:
			_active = false
			visible = false
			closed.emit()
