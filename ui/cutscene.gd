extends CanvasLayer
## Reproductor de cinemáticas: ilustraciones en 3 capas con parallax, zoom lento, barras de cine,
## polvo de tiempo flotando y subtítulos con máquina de escribir.
## Uso: await cutscene.play(Story.INTRO)
## Cada plano: {"scene": "ciudad", "caption": "...", "lines": ["..."], "pan": [x, y], "zoom": [z0, z1]}

signal finished

const UI := preload("res://ui/ui_helpers.gd")
const Art := preload("res://core/art.gd")
const Palette := preload("res://core/palette.gd")
const LAYER_COUNT := 3
const SRC_SIZE := Vector2(1600, 900)
const VIEW := Vector2(1280, 720)
const OVERSCAN := 1.12

var _stage: Node2D
var _layers: Array[Sprite2D] = []
var _subtitle: Label
var _caption: Label
var _fade: ColorRect
var _particles: CPUParticles2D
var _skip_line := false
var _skip_all := false
var _playing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	UI.rect(self, Vector2.ZERO, VIEW, Color.BLACK)
	_stage = Node2D.new()
	add_child(_stage)
	for i in LAYER_COUNT:
		var s := Sprite2D.new()
		s.centered = true
		s.position = VIEW / 2.0
		_stage.add_child(s)
		_layers.append(s)
	_particles = _make_particles()
	add_child(_particles)
	var vignette := Art.tex("res://assets/ui/vignette.png")
	if vignette != null:
		UI.texture(self, vignette, Vector2.ZERO, VIEW)
	UI.rect(self, Vector2(0, 0), Vector2(1280, 62), Color.BLACK)
	UI.rect(self, Vector2(0, 658), Vector2(1280, 62), Color.BLACK)
	_caption = UI.label(self, Vector2(70, 76), Vector2(800, 30), 15, Palette.UI_AMBER, HORIZONTAL_ALIGNMENT_LEFT, Art.font(Art.FONT_UI_BOLD))
	UI.add_shadow(_caption)
	_subtitle = UI.label(self, Vector2(150, 520), Vector2(980, 130), 33, Palette.UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, Art.font(Art.FONT_STORY))
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.add_shadow(_subtitle, Vector2(2, 2), Color(0, 0, 0, 1))
	var hint := UI.label(self, Vector2(640, 672), Vector2(600, 36), 13, Color(0.45, 0.45, 0.55), HORIZONTAL_ALIGNMENT_RIGHT, Art.font(Art.FONT_UI))
	hint.text = "ENTER  siguiente      ESC  saltar"
	_fade = UI.rect(self, Vector2.ZERO, VIEW, Color(0, 0, 0, 1))
	visible = false


func play(shots: Array) -> void:
	visible = true
	_playing = true
	_skip_all = false
	_fade.color.a = 1.0
	for shot in shots:
		if _skip_all:
			break
		await _play_shot(shot)
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.4)
	await t.finished
	visible = false
	_playing = false
	finished.emit()


func _play_shot(shot: Dictionary) -> void:
	var scene: String = shot.get("scene", "")
	var lines: Array = shot.get("lines", [])
	_caption.text = shot.get("caption", "")
	_subtitle.text = ""
	for i in LAYER_COUNT:
		_layers[i].texture = Art.tex("res://assets/cinematics/%s/layer_%d.png" % [scene, i])
	var pan_arr: Array = shot.get("pan", [-70, 0])
	var pan := Vector2(float(pan_arr[0]), float(pan_arr[1]))
	var zoom_arr: Array = shot.get("zoom", [1.0, 1.06])
	var z0 := float(zoom_arr[0])
	var z1 := float(zoom_arr[1])
	var dust: Array = shot.get("dust", [1.0, 0.75, 0.4])
	_particles.color = Color(float(dust[0]), float(dust[1]), float(dust[2]), 0.55)
	var duration := 1.5
	for l in lines:
		duration += _line_time(String(l)) + 0.4
	_apply_camera(0.0, pan, z0, z1)
	var cam := create_tween()
	cam.tween_method(func(v: float) -> void: _apply_camera(v, pan, z0, z1), 0.0, 1.0, duration)
	var fade_in := create_tween()
	fade_in.tween_property(_fade, "color:a", 0.0, 0.9)
	await _wait(0.8)
	for l in lines:
		if _skip_all:
			break
		await _show_line(String(l))
	var fade_out := create_tween()
	fade_out.tween_property(_fade, "color:a", 1.0, 0.7)
	await _wait(0.75)
	cam.kill()


func _apply_camera(t: float, pan: Vector2, z0: float, z1: float) -> void:
	var base := maxf(VIEW.x / SRC_SIZE.x, VIEW.y / SRC_SIZE.y) * OVERSCAN
	var e := t * t * (3.0 - 2.0 * t)
	for i in LAYER_COUNT:
		var depth := 0.5 + 0.5 * i
		var z := lerpf(z0, z1, e) * (1.0 + 0.025 * i)
		_layers[i].scale = Vector2.ONE * base * z
		_layers[i].position = VIEW / 2.0 + pan * (e - 0.5) * depth


func _line_time(text: String) -> float:
	return clampf(2.0 + text.length() * 0.055, 3.0, 9.0)


func _show_line(text: String) -> void:
	_subtitle.text = text
	_subtitle.visible_ratio = 0.0
	_subtitle.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(_subtitle, "visible_ratio", 1.0, text.length() * 0.028)
	await _wait(_line_time(text))
	tw.kill()
	_subtitle.visible_ratio = 1.0
	var out := create_tween()
	out.tween_property(_subtitle, "modulate:a", 0.0, 0.35)
	await _wait(0.4)


func _wait(seconds: float) -> void:
	var t := 0.0
	_skip_line = false
	while t < seconds and not _skip_line and not _skip_all:
		await get_tree().process_frame
		t += get_process_delta_time()
	_skip_line = false


func _input(event: InputEvent) -> void:
	if not _playing:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_skip_all = true
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_skip_line = true


func _make_particles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 80
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.position = VIEW / 2.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(700, 420)
	p.direction = Vector2(0.25, -1.0)
	p.spread = 35.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 24.0
	p.scale_amount_min = 1.0
	p.scale_amount_max = 3.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.3, Color(1, 1, 1, 1))
	p.color_ramp = ramp
	return p
