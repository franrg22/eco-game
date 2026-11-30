extends Area2D
## Un eco: repite exactamente la grabación de un bucle anterior (movimiento y uso de palancas).
## Si algo lo alcanza (un Celador, un Lapso, una puerta cerrada) se rompe: PARADOJA.

signal broken(echo: Node, cause: String)

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const Recording := preload("res://core/recording.gd")
const ScarfScript := preload("res://gameplay/player/scarf.gd")
const SHADER := preload("res://gameplay/echo/echo.gdshader")
const SPRITE_PATH := "res://assets/sprites/vera.png"
const TRAIL_LENGTH := 12
const RADIUS := 10.0

var recording = null
var echo_index := 0
var facing := 0.0
var finished := false
var is_broken := false
var _frame := 0
var _trail: Array[Vector2] = []
var _time := 0.0
var _break_time := 0.0
var _shards: Array = []
var _sprite: Sprite2D
var _material: ShaderMaterial
var _scarf: ScarfScript
var _light: PointLight2D


func setup(rec, index: int) -> void:
	recording = rec
	echo_index = index
	if rec.size() > 0:
		position = rec.positions[0]
		facing = rec.facings[0]


func _ready() -> void:
	add_to_group("echo")
	_scarf = ScarfScript.new()
	add_child(_scarf)
	_scarf.setup(self, Color(0.3, 1.1, 1.5, 0.45), 3.0)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("seed", float(echo_index) * 3.7)
	_sprite = Sprite2D.new()
	_sprite.texture = Art.tex(SPRITE_PATH)
	_sprite.material = _material
	_sprite.rotation = facing
	add_child(_sprite)
	_light = Art.make_light(Color(0.4, 0.9, 1.0), 70.0, 0.5, false)
	add_child(_light)


func _physics_process(delta: float) -> void:
	_time += delta
	if is_broken:
		_update_break(delta)
		return
	if recording != null and LoopManager.running:
		if _frame < recording.size():
			position = recording.positions[_frame]
			facing = recording.facings[_frame]
			if recording.actions[_frame] & Recording.ACTION_INTERACT:
				var level = get_tree().get_first_node_in_group("level")
				if level != null:
					level.interact_at(position, true)
			_frame += 1
		else:
			finished = true
	_sprite.rotation = facing
	_trail.push_front(position)
	if _trail.size() > TRAIL_LENGTH:
		_trail.pop_back()
	queue_redraw()


## Rompe el eco (paradoja). Deja de pisar placas y de bloquear la vista.
func shatter(cause: String) -> void:
	if is_broken:
		return
	is_broken = true
	remove_from_group("echo")
	set_deferred("monitorable", false)
	# Sin capa: los rayos del Péndulo (que sí chocan con áreas) dejan de verlo como obstáculo.
	set_deferred("collision_layer", 0)
	_scarf.visible = false
	for i in 14:
		var dir := Vector2.from_angle(randf() * TAU)
		_shards.append({"pos": Vector2.ZERO, "vel": dir * randf_range(40.0, 140.0), "rot": randf() * TAU})
	broken.emit(self, cause)


func _update_break(delta: float) -> void:
	_break_time += delta
	_material.set_shader_parameter("dissolve", clampf(_break_time * 2.0, 0.0, 1.0))
	_light.energy = maxf(0.0, 0.5 - _break_time)
	for s in _shards:
		s["pos"] += s["vel"] * delta
		s["vel"] *= 0.92
		s["rot"] += delta * 6.0
	if _break_time > 1.2:
		visible = false
		set_physics_process(false)
	queue_redraw()


func _draw() -> void:
	var col := Palette.ECHO
	if is_broken:
		var a := clampf(1.0 - _break_time, 0.0, 1.0)
		for s in _shards:
			var p: Vector2 = s["pos"]
			var r: float = s["rot"]
			var v := Vector2.from_angle(r) * 3.0
			draw_line(p - v, p + v, Color(col.r, col.g, col.b, a), 2.0)
		return
	for i in range(1, _trail.size()):
		var k := 1.0 - float(i) / TRAIL_LENGTH
		draw_circle(_trail[i] - position, RADIUS * k * 0.8, Color(col.r, col.g, col.b, 0.07 * k))
	if _sprite.texture == null:
		draw_circle(Vector2.ZERO, RADIUS, Color(0.05, 0.15, 0.2, 0.5))
		draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 32, col, 2.0, true)
	if finished:
		var pulse := 0.5 + 0.5 * sin(_time * 3.0)
		draw_arc(Vector2.ZERO, RADIUS + 5.0 + pulse * 3.0, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.3), 1.5, true)
	# Número del eco
	draw_string(ThemeDB.fallback_font, Vector2(-4, -16), str(echo_index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col.r, col.g, col.b, 0.8))
