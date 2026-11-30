extends Node2D
## LAPSO. El tiempo sobrante de los ecos rotos se condensa y cobra hambre.
## Persigue al eco más cercano y lo devora. Si no hay ecos, se arrastra hacia Vera.
## Lento, pero no se detiene nunca.

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const TEX_PATH := "res://assets/sprites/lapso.png"
const SPEED_ECHO := 70.0
const SPEED_PLAYER := 40.0
const EAT_DIST := 16.0
const POINTS := 22

var level = null
var facing := 0.0

var _path := PackedVector2Array()
var _repath := 0.0
var _digest := 0.0
var _growth := 0.0
var _time := 0.0
var _tex: Texture2D


func _ready() -> void:
	add_to_group("enemy")
	_tex = Art.tex(TEX_PATH)
	var hole := Art.make_light(Color(1, 1, 1), 110.0, 0.8, false)
	hole.blend_mode = Light2D.BLEND_MODE_SUB
	add_child(hole)


func _physics_process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if not LoopManager.running:
		return
	if _digest > 0.0:
		_digest -= delta
		return
	var best = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("echo"):
		var echo := node as Node2D
		if echo == null:
			continue
		var d := position.distance_to(echo.position)
		if d < best_d:
			best_d = d
			best = echo
	var player = level.player
	if player != null and position.distance_to(player.position as Vector2) < EAT_DIST + 4.0:
		LoopManager.end_loop("caught")
		return
	if best != null and best_d < EAT_DIST:
		best.shatter("lapso")
		_digest = 1.4
		_growth = minf(_growth + 0.2, 0.8)
		return
	var target := Vector2.ZERO
	var speed := SPEED_PLAYER
	if best != null:
		var best_pos: Vector2 = best.position
		target = best_pos
		speed = SPEED_ECHO
	elif player != null:
		var player_pos: Vector2 = player.position
		target = player_pos
	else:
		return
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.4
		_path = level.find_path(position, target)
	while _path.size() > 0 and position.distance_to(_path[0]) < 4.0:
		_path.remove_at(0)
	var next := target if _path.is_empty() else _path[0]
	var step := (next - position).limit_length(speed * delta)
	position += step
	if step.length() > 0.01:
		facing = step.angle()


func _draw() -> void:
	var r := 13.0 * (1.0 + _growth)
	if _tex != null:
		var s := (r * 3.2) / maxf(_tex.get_width(), 1.0)
		draw_set_transform(Vector2.ZERO, _time * 0.4, Vector2(s, s))
		draw_texture(_tex, -_tex.get_size() / 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var pts := PackedVector2Array()
	for i in POINTS:
		var a := TAU * i / POINTS
		var wobble := sin(a * 3.0 + _time * 4.0) * 2.0 + sin(a * 5.0 - _time * 3.0) * 1.2
		if _digest > 0.0:
			wobble += sin(a * 7.0 + _time * 20.0) * 2.5
		pts.append(Vector2.from_angle(a) * (r + wobble))
	draw_colored_polygon(pts, Color(0.02, 0.0, 0.04, 0.95))
	var rim := PackedVector2Array(pts)
	rim.append(pts[0])
	draw_polyline(rim, Palette.LAPSO, 1.5, true)
	# Motas de tiempo siendo absorbidas
	for i in 7:
		var k := fmod(_time * 0.5 + i / 7.0, 1.0)
		var ang := i * 2.4 + _time * 1.5
		var p := Vector2.from_angle(ang) * (r + 22.0 * (1.0 - k))
		draw_circle(p, 1.6, Color(Palette.AMBER.r, Palette.AMBER.g, Palette.AMBER.b, k))
	draw_arc(Vector2.ZERO, r * 0.45, _time * 2.0, _time * 2.0 + 2.5, 12, Color(Palette.LAPSO.r, Palette.LAPSO.g, Palette.LAPSO.b, 0.5), 1.0, true)
