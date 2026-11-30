extends Line2D
## La bufanda de Vera: una cadena de puntos que sigue al personaje y ondea.
## Funciona con cualquier nodo que tenga una variable "facing" (Vera o sus ecos).

const SEGMENTS := 10
const SEG_LEN := 3.4

var target: Node2D = null
var _pts: Array[Vector2] = []
var _t := 0.0
var _needs_reset := true


func setup(follow: Node2D, color: Color, line_width: float) -> void:
	target = follow
	top_level = true
	default_color = color
	width = line_width
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.15))
	width_curve = curve
	begin_cap_mode = Line2D.LINE_CAP_ROUND
	end_cap_mode = Line2D.LINE_CAP_ROUND
	joint_mode = Line2D.LINE_JOINT_ROUND
	antialiased = true
	reset()


func reset() -> void:
	_pts.clear()
	var a := _anchor()
	for i in SEGMENTS:
		_pts.append(a)
	points = PackedVector2Array(_pts)


func _anchor() -> Vector2:
	var facing: float = target.get("facing")
	return target.global_position - Vector2.from_angle(facing) * 5.0


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target) or _pts.is_empty():
		return
	if _needs_reset:
		# Primer frame: el nivel ya está colocado en su sitio definitivo.
		_needs_reset = false
		reset()
	_t += delta
	_pts[0] = _anchor()
	var facing: float = target.get("facing")
	var back := -Vector2.from_angle(facing)
	var side := back.orthogonal()
	for i in range(1, SEGMENTS):
		var prev := _pts[i - 1]
		var k := float(i) / SEGMENTS
		var p := _pts[i] + back * 0.7 + side * sin(_t * 9.0 + i * 0.9) * 0.45 * k
		var d := p - prev
		if d.length() > SEG_LEN:
			p = prev + d.normalized() * SEG_LEN
		_pts[i] = p
	points = PackedVector2Array(_pts)
