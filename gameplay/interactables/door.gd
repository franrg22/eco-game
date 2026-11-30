extends StaticBody2D
## Puerta. El Level la abre cuando TODAS las fuentes (placas/palancas) de su canal están activas.
## No se cierra si Vera, un eco o un Celador están debajo. Si un eco intenta atravesarla cerrada
## (porque el mundo ya no es como cuando se grabó), el eco se rompe: PARADOJA.

const Palette := preload("res://core/palette.gd")
const HALF := 16.0

@export var channel := "a"
## true si la puerta está en un muro horizontal (paredes a izquierda y derecha).
@export var horizontal := false

var is_open := false
var cell := Vector2i.ZERO
var _open_amount := 0.0
var _occluder: LightOccluder2D

@onready var _shape: CollisionShape2D = $CollisionShape2D
@onready var _occupancy: Area2D = $Occupancy


func _ready() -> void:
	_occluder = LightOccluder2D.new()
	var poly := OccluderPolygon2D.new()
	poly.polygon = PackedVector2Array([Vector2(-HALF, -HALF), Vector2(HALF, -HALF), Vector2(HALF, HALF), Vector2(-HALF, HALF)])
	_occluder.occluder = poly
	add_child(_occluder)


func set_open(value: bool) -> void:
	if value == is_open:
		return
	if not value and (_occupancy.has_overlapping_bodies() or _occupancy.has_overlapping_areas()):
		return
	is_open = value
	_shape.set_deferred("disabled", value)
	_occluder.visible = not value


func _physics_process(_delta: float) -> void:
	if is_open or _open_amount > 0.5:
		return
	for area in _occupancy.get_overlapping_areas():
		# Sin tipo: Area2D no tiene shatter() y el analizador lo daría por error.
		var echo = area
		if echo.has_method("shatter"):
			echo.shatter("door")


func _process(delta: float) -> void:
	var target := 1.0 if is_open else 0.0
	if not is_equal_approx(_open_amount, target):
		_open_amount = move_toward(_open_amount, target, delta * 6.0)
		queue_redraw()


func _draw() -> void:
	var col := Palette.channel_color(channel)
	var brass := Color(0.75, 0.55, 0.25)
	var closed := 1.0 - _open_amount
	if horizontal:
		draw_rect(Rect2(-HALF, -9.0, 2.0 * HALF, 18.0), Color(0.03, 0.03, 0.05, 0.6 * closed))
		var w := HALF * closed
		_panel(Rect2(-HALF, -7.0, w, 14.0), col, closed)
		_panel(Rect2(HALF - w, -7.0, w, 14.0), col, closed)
		draw_line(Vector2(-HALF, -9.0), Vector2(HALF, -9.0), brass, 1.5)
		draw_line(Vector2(-HALF, 9.0), Vector2(HALF, 9.0), brass, 1.5)
	else:
		draw_rect(Rect2(-9.0, -HALF, 18.0, 2.0 * HALF), Color(0.03, 0.03, 0.05, 0.6 * closed))
		var h := HALF * closed
		_panel(Rect2(-7.0, -HALF, 14.0, h), col, closed)
		_panel(Rect2(-7.0, HALF - h, 14.0, h), col, closed)
		draw_line(Vector2(-9.0, -HALF), Vector2(-9.0, HALF), brass, 1.5)
		draw_line(Vector2(9.0, -HALF), Vector2(9.0, HALF), brass, 1.5)


func _panel(r: Rect2, col: Color, closed: float) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	draw_rect(r, Color(0.08, 0.07, 0.09))
	draw_rect(r.grow(-2.0), Color(col.r, col.g, col.b, 0.35 + 0.4 * closed))
	draw_rect(r, col, false, 1.5)
