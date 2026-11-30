extends RefCounted
## Utilidades de visión compartidas por los enemigos (conos con raycasts).

const WALL_MASK := 1
const ECHO_MASK := 4


## ¿Se ve "target" desde "origin" dentro del cono? (coordenadas globales)
static func can_see(space: PhysicsDirectSpaceState2D, origin: Vector2, facing: float, half_angle: float,
		view_range: float, target: Vector2, mask := WALL_MASK, hit_areas := false) -> bool:
	var to_target := target - origin
	var dist := to_target.length()
	if dist > view_range:
		return false
	if dist > 2.0 and absf(angle_difference(facing, to_target.angle())) > half_angle:
		return false
	var query := PhysicsRayQueryParameters2D.create(origin, target, mask)
	query.collide_with_areas = hit_areas
	var hit := space.intersect_ray(query)
	return hit.is_empty()


## Puntos del cono recortado por las paredes: [origen, borde0, borde1, ...] (globales)
static func cone_points(space: PhysicsDirectSpaceState2D, origin: Vector2, facing: float, half_angle: float,
		view_range: float, rays := 20, mask := WALL_MASK, hit_areas := false) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(origin)
	for i in rays + 1:
		var a := facing - half_angle + (2.0 * half_angle) * float(i) / float(rays)
		var end := origin + Vector2.from_angle(a) * view_range
		var query := PhysicsRayQueryParameters2D.create(origin, end, mask)
		query.collide_with_areas = hit_areas
		var hit := space.intersect_ray(query)
		var p := end
		if not hit.is_empty():
			p = hit["position"]
		pts.append(p)
	return pts


## Dibuja un cono (puntos globales) sobre "canvas" con degradado desde el origen.
static func draw_cone(canvas: CanvasItem, pts: PackedVector2Array, color: Color, strength: float) -> void:
	if pts.size() < 3:
		return
	var c0 := Color(color.r, color.g, color.b, strength)
	var c1 := Color(color.r, color.g, color.b, strength * 0.12)
	var o := canvas.to_local(pts[0])
	var empty := PackedVector2Array()
	for i in range(1, pts.size() - 1):
		var tri := PackedVector2Array([o, canvas.to_local(pts[i]), canvas.to_local(pts[i + 1])])
		canvas.draw_primitive(tri, PackedColorArray([c0, c1, c1]), empty)
	var edge := Color(color.r, color.g, color.b, strength * 1.2)
	canvas.draw_line(o, canvas.to_local(pts[1]), edge, 1.0, true)
	canvas.draw_line(o, canvas.to_local(pts[pts.size() - 1]), edge, 1.0, true)
