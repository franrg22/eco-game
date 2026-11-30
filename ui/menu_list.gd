extends Control
## Lista de opciones navegable con teclado (W/S o flechas + ENTER). La usan el título y la pausa.

signal chosen(id: String)

const Art := preload("res://core/art.gd")
const Palette := preload("res://core/palette.gd")

var _ids: Array[String] = []
var _labels: Array[Label] = []
var _enabled: Array[bool] = []
var _index := 0
var _time := 0.0
var font_size := 26
var spacing := 46.0
var align := HORIZONTAL_ALIGNMENT_CENTER


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_options(options: Array) -> void:
	for l in _labels:
		l.queue_free()
	_ids.clear()
	_labels.clear()
	_enabled.clear()
	var font := Art.font(Art.FONT_UI_BOLD)
	for i in options.size():
		var opt: Dictionary = options[i]
		var l := Label.new()
		l.text = opt.get("text", "")
		l.position = Vector2(0, i * spacing)
		l.size = Vector2(size.x, spacing)
		l.horizontal_alignment = align
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", font_size)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		_labels.append(l)
		_ids.append(String(opt.get("id", "")))
		_enabled.append(bool(opt.get("enabled", true)))
	_index = 0
	while _index < _enabled.size() - 1 and not _enabled[_index]:
		_index += 1
	_refresh()


func _process(delta: float) -> void:
	_time += delta
	if _index < _labels.size():
		_labels[_index].modulate.a = 0.8 + 0.2 * sin(_time * 5.0)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _labels.is_empty():
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_up"):
		_move(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_down"):
		_move(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if _enabled[_index]:
			chosen.emit(_ids[_index])


func _move(dir: int) -> void:
	var n := _labels.size()
	for i in n:
		_index = (_index + dir + n) % n
		if _enabled[_index]:
			break
	_refresh()


func _refresh() -> void:
	for i in _labels.size():
		var l := _labels[i]
		var selected := i == _index
		var col := Palette.UI_AMBER if selected else Palette.UI_TEXT
		if not _enabled[i]:
			col = Color(0.35, 0.35, 0.42)
		l.add_theme_color_override("font_color", col)
		l.modulate.a = 1.0
		var base: String = l.text.trim_prefix("›  ").trim_suffix("  ‹")
		l.text = ("›  " + base + "  ‹") if selected else base
