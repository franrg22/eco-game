extends CanvasLayer
## Pantalla de historia entre plantas: número de planta gigante, título y texto con máquina de escribir.
## Uso: await story_card.show_story("TÍTULO", "texto...", "-3")

signal closed

const UI := preload("res://ui/ui_helpers.gd")
const Art := preload("res://core/art.gd")
const Palette := preload("res://core/palette.gd")

var _bg: ColorRect
var _number: Label
var _title: Label
var _body: Label
var _prompt: Label
var _line: ColorRect
var _active := false
var _tween: Tween
var _time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = UI.rect(self, Vector2.ZERO, Vector2(1280, 720), Color(0.025, 0.022, 0.035, 0.98))
	var vignette := Art.tex("res://assets/ui/vignette.png")
	if vignette != null:
		UI.texture(self, vignette, Vector2.ZERO, Vector2(1280, 720))
	_number = UI.label(self, Vector2(60, 60), Vector2(600, 260), 220, Color(Palette.UI_AMBER, 0.07), HORIZONTAL_ALIGNMENT_LEFT, Art.font(Art.FONT_UI_BOLD))
	_title = UI.label(self, Vector2(200, 130), Vector2(880, 50), 26, Palette.UI_AMBER, HORIZONTAL_ALIGNMENT_LEFT, Art.font(Art.FONT_UI_BOLD))
	_line = UI.rect(self, Vector2(200, 182), Vector2(120, 2), Palette.UI_AMBER)
	_body = UI.label(self, Vector2(200, 205), Vector2(880, 420), 27, Palette.UI_TEXT, HORIZONTAL_ALIGNMENT_LEFT, Art.font(Art.FONT_STORY))
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_constant_override("line_spacing", 4)
	_prompt = UI.label(self, Vector2(200, 640), Vector2(880, 30), 15, Palette.UI_ECHO, HORIZONTAL_ALIGNMENT_RIGHT, Art.font(Art.FONT_UI))
	_prompt.text = "ENTER  continuar"
	visible = false


func show_story(title: String, body: String, number := "") -> void:
	_number.text = number
	_title.text = title
	_body.text = body
	_body.visible_ratio = 0.0
	visible = true
	_active = true
	_time = 0.0
	for node in [_title, _line, _number]:
		var c: CanvasItem = node
		c.modulate.a = 0.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_number, "modulate:a", 1.0, 0.6)
	_tween.parallel().tween_property(_title, "modulate:a", 1.0, 0.6)
	_tween.parallel().tween_property(_line, "modulate:a", 1.0, 0.6)
	_tween.tween_property(_body, "visible_ratio", 1.0, maxf(0.6, body.length() * 0.024))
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
			_tween.kill()
			_body.visible_ratio = 1.0
			for node in [_title, _line, _number]:
				var c: CanvasItem = node
				c.modulate.a = 1.0
		else:
			_active = false
			visible = false
			closed.emit()
