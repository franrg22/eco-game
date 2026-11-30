extends Area2D
## Un eco: repite exactamente la grabación de un bucle anterior.
## Cuando la grabación termina, se queda quieto en su último sitio hasta el final del bucle.

const Palette := preload("res://core/palette.gd")
const TRAIL_LENGTH := 14
const RADIUS := 10.0

var recording = null
var echo_index := 0
var facing := 0.0
var finished := false
var _frame := 0
var _trail: Array[Vector2] = []
var _time := 0.0


func setup(rec, index: int) -> void:
	recording = rec
	echo_index = index
	if rec.size() > 0:
		position = rec.positions[0]
		facing = rec.facings[0]


func _physics_process(delta: float) -> void:
	_time += delta
	if recording != null and LoopManager.running:
		if _frame < recording.size():
			position = recording.positions[_frame]
			facing = recording.facings[_frame]
			_frame += 1
		else:
			finished = true
	_trail.push_front(position)
	if _trail.size() > TRAIL_LENGTH:
		_trail.pop_back()
	queue_redraw()


func _draw() -> void:
	var col := Palette.ECHO
	var flicker := 0.75 + 0.25 * sin(_time * 9.0 + echo_index * 1.7)
	for i in range(1, _trail.size()):
		var a := 1.0 - float(i) / TRAIL_LENGTH
		draw_circle(_trail[i] - position, RADIUS * a, Color(col.r, col.g, col.b, 0.1 * a))
	draw_circle(Vector2.ZERO, RADIUS, Color(0.05, 0.15, 0.2, 0.5 * flicker))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 32, Color(col.r, col.g, col.b, flicker), 2.0, true)
	var dir := Vector2.from_angle(facing)
	draw_line(dir * 3.0, dir * (RADIUS + 5.0), Color(col.r, col.g, col.b, flicker), 2.0, true)
	if finished:
		var pulse := 0.5 + 0.5 * sin(_time * 3.0)
		draw_arc(Vector2.ZERO, RADIUS + 4.0 + pulse * 3.0, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.35), 1.5, true)
