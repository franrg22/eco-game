extends CharacterBody2D
## CELADOR. Antiguos empleados que vendieron su sueño a plazos: ya no duermen, solo vigilan.
## - Patrulla entre puntos (o vigila quieto si solo tiene uno).
## - Si ve a Vera un instante, sospecha ("?"). Si la sigue viendo, la atrapa: el bucle se pierde.
## - Si ve un ECO, lo persigue ("!") y lo rompe al alcanzarlo. Úsalo como cebo.

const Vision := preload("res://gameplay/enemies/vision.gd")
const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const SPRITE_PATH := "res://assets/sprites/celador.png"

const PATROL_SPEED := 72.0
const CHASE_SPEED := 128.0
const VIEW_RANGE := 175.0
const HALF_ANGLE := 0.58
const CATCH_DIST := 20.0

enum State { PATROL, WAIT, CHASE, SEARCH }

## Puntos de patrulla en coordenadas del nivel (los rellena el Level).
var waypoints := PackedVector2Array()
var wait_time := 1.2
var idle_facing := 0.0
var level = null
var facing := 0.0
var state := State.PATROL

var _wp_index := 0
var _path := PackedVector2Array()
var _wait_left := 0.0
var _wait_facing := 0.0
var _target_echo = null
var _last_seen := Vector2.ZERO
var _lost_time := 0.0
var _repath := 0.0
var _stuck := 0.0
var _suspicion := 0.0
var _cone := PackedVector2Array()
var _time := 0.0
var _caught := false
var _tex: Texture2D
var _light: PointLight2D


func _ready() -> void:
	add_to_group("enemy")
	collision_layer = 8
	collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 10.0
	shape.shape = circle
	add_child(shape)
	_tex = Art.tex(SPRITE_PATH)
	_light = Art.make_light(Color(1.0, 0.68, 0.32), 190.0, 1.1)
	add_child(_light)
	if waypoints.size() > 0:
		position = waypoints[0]
	facing = idle_facing
	if waypoints.size() <= 1:
		_begin_wait()
	else:
		_go_to_waypoint(1)


func _physics_process(delta: float) -> void:
	if not LoopManager.running or _caught:
		return
	_time += delta
	match state:
		State.PATROL:
			_follow_path(PATROL_SPEED, delta)
			if _path.is_empty():
				_begin_wait()
		State.WAIT:
			_wait_left -= delta
			var sweep := sin(_time * 1.7) * 0.55
			facing = lerp_angle(facing, _wait_facing + sweep, minf(1.0, 4.0 * delta))
			if _wait_left <= 0.0 and waypoints.size() > 1:
				_go_to_waypoint((_wp_index + 1) % waypoints.size())
		State.CHASE:
			_update_chase(delta)
		State.SEARCH:
			_follow_path(PATROL_SPEED, delta)
			if _path.is_empty():
				_wait_left -= delta
				facing += delta * 2.5
				if _wait_left <= 0.0:
					_go_to_waypoint(_wp_index)
	if _caught:
		return
	_look(delta)
	_cone = Vision.cone_points(get_world_2d().direct_space_state, global_position, facing, HALF_ANGLE, VIEW_RANGE)
	_light.position = Vector2.from_angle(facing) * 16.0
	queue_redraw()


func _go_to_waypoint(index: int) -> void:
	_wp_index = index
	state = State.PATROL
	_path = level.find_path(position, waypoints[index])


func _begin_wait() -> void:
	state = State.WAIT
	_wait_left = wait_time
	_wait_facing = idle_facing if waypoints.size() <= 1 else facing


func _begin_search() -> void:
	state = State.SEARCH
	_target_echo = null
	_wait_left = 1.5
	_path = level.find_path(position, _last_seen)


func _follow_path(speed: float, delta: float) -> void:
	while _path.size() > 0 and position.distance_to(_path[0]) < 6.0:
		_path.remove_at(0)
	if _path.is_empty():
		velocity = Vector2.ZERO
		return
	var dir := (_path[0] - position).normalized()
	velocity = dir * speed
	move_and_slide()
	facing = lerp_angle(facing, dir.angle(), minf(1.0, 8.0 * delta))
	if get_real_velocity().length() < 8.0:
		_stuck += delta
		if _stuck > 0.6:
			_stuck = 0.0
			_path.remove_at(0)
	else:
		_stuck = 0.0


func _look(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	var origin := global_position
	var player = level.player
	if player != null:
		var ppos: Vector2 = player.global_position
		var dist := origin.distance_to(ppos)
		if dist < CATCH_DIST:
			_catch()
			return
		if Vision.can_see(space, origin, facing, HALF_ANGLE, VIEW_RANGE, ppos):
			# Cuanto más cerca, antes te reconoce.
			var rate := lerpf(3.2, 1.1, clampf(dist / VIEW_RANGE, 0.0, 1.0))
			_suspicion += rate * delta
			if _suspicion >= 1.0:
				_catch()
				return
		else:
			_suspicion = maxf(0.0, _suspicion - delta * 1.3)
	if state == State.CHASE:
		return
	for node in get_tree().get_nodes_in_group("echo"):
		var echo := node as Node2D
		if echo == null:
			continue
		var epos: Vector2 = echo.global_position
		if Vision.can_see(space, origin, facing, HALF_ANGLE, VIEW_RANGE, epos):
			_target_echo = echo
			_last_seen = echo.position
			_lost_time = 0.0
			_repath = 0.0
			state = State.CHASE
			return


func _update_chase(delta: float) -> void:
	if _target_echo == null or not is_instance_valid(_target_echo) or _target_echo.is_broken:
		_begin_search()
		return
	var epos: Vector2 = _target_echo.position
	var space := get_world_2d().direct_space_state
	var epos_global: Vector2 = _target_echo.global_position
	if Vision.can_see(space, global_position, facing, HALF_ANGLE * 1.8, VIEW_RANGE * 1.4, epos_global):
		_last_seen = epos
		_lost_time = 0.0
	else:
		_lost_time += delta
		if _lost_time > 2.0:
			_begin_search()
			return
	if position.distance_to(epos) < CATCH_DIST:
		_target_echo.shatter("celador")
		_last_seen = epos
		_begin_search()
		return
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.25
		_path = level.find_path(position, _last_seen)
	_follow_path(CHASE_SPEED, delta)


func _catch() -> void:
	if _caught:
		return
	_caught = true
	_suspicion = 1.0
	queue_redraw()
	LoopManager.end_loop("caught")


func _draw() -> void:
	var alert := clampf(_suspicion, 0.0, 1.0)
	var cone_col := Palette.AMBER.lerp(Palette.DANGER, alert)
	if state == State.CHASE:
		cone_col = Palette.AMBER.lerp(Palette.ECHO, 0.4)
	Vision.draw_cone(self, _cone, cone_col, 0.16 + 0.18 * alert)
	draw_circle(Vector2(3, 4), 15.0, Color(0, 0, 0, 0.4))
	draw_set_transform(Vector2.ZERO, facing, Vector2.ONE)
	if _tex != null:
		draw_texture(_tex, -_tex.get_size() / 2.0)
	else:
		draw_circle(Vector2.ZERO, 14.0, Color(0.23, 0.08, 0.12))
		draw_circle(Vector2(14, 0), 4.0, Palette.AMBER)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Manecillas del reloj-cabeza: se aceleran cuando persigue.
	var speed := 7.0 if state == State.CHASE else 1.2
	var minute := _time * speed
	var hand := Color(0.12, 0.08, 0.05)
	draw_line(Vector2.ZERO, Vector2.from_angle(minute) * 8.0, hand, 1.5, true)
	draw_line(Vector2.ZERO, Vector2.from_angle(minute / 12.0) * 5.0, hand, 2.0, true)
	var font := ThemeDB.fallback_font
	if _caught or state == State.CHASE:
		draw_string(font, Vector2(-4, -26), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.DANGER if _caught else Palette.AMBER)
	elif alert > 0.05:
		draw_string(font, Vector2(-5, -26), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Palette.AMBER.lerp(Palette.DANGER, alert))
