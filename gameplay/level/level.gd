extends Node2D
## Construye una planta a partir de un mapa ASCII y la lista de enemigos (ver data/levels.gd).
##
## Leyenda del mapa:
##   #  muro            .  suelo           P  inicio de Vera
##   X  salida          T  terminal (textos en orden, de "terminals")
##   a-d  placa de presión del canal a-d
##   1-4  palanca del canal a-d (1 = a, 2 = b...)
##   A-D  puerta del canal A-D: se abre cuando TODAS las placas y palancas de su letra están activas

signal completed
signal terminal_opened(text: String)
signal echo_broken(cause: String)

const Palette := preload("res://core/palette.gd")
const Art := preload("res://core/art.gd")
const TILE := 32
const PlayerScene := preload("res://gameplay/player/player.tscn")
const EchoScene := preload("res://gameplay/echo/echo.tscn")
const PlateScene := preload("res://gameplay/interactables/pressure_plate.tscn")
const DoorScene := preload("res://gameplay/interactables/door.tscn")
const ExitScene := preload("res://gameplay/interactables/exit_zone.tscn")
const TerminalScene := preload("res://gameplay/interactables/terminal.tscn")
const LeverScript := preload("res://gameplay/interactables/lever.gd")
const CeladorScript := preload("res://gameplay/enemies/celador.gd")
const PenduloScript := preload("res://gameplay/enemies/pendulo.gd")
const LapsoScript := preload("res://gameplay/enemies/lapso.gd")
const LEVER_CHANNELS := {"1": "a", "2": "b", "3": "c", "4": "d"}
const INTERACT_RADIUS := 30.0

var rows: Array = []
var size_tiles := Vector2i.ZERO
var spawn_position := Vector2.ZERO
var theme_name := "lobby"
var player = null
## Fuentes de cada canal (placas y palancas) y puertas.
var sources: Array = []
var doors: Array = []
var astar := AStarGrid2D.new()

var _entities: Node2D
var _echoes: Node2D
var _enemies: Node2D
var _floor_tex: Array = []
var _wall_tex: Texture2D


func build(data: Dictionary) -> void:
	add_to_group("level")
	rows = data["map"]
	theme_name = data.get("theme", "lobby")
	size_tiles = Vector2i(String(rows[0]).length(), rows.size())
	for i in 3:
		_floor_tex.append(Art.tex("res://assets/tiles/floor_%s_%d.png" % [theme_name, i]))
	_wall_tex = Art.tex("res://assets/tiles/wall_%s.png" % theme_name)
	_setup_astar()
	_build_walls()

	_entities = Node2D.new()
	_entities.name = "Entities"
	add_child(_entities)
	_echoes = Node2D.new()
	_echoes.name = "Echoes"
	add_child(_echoes)
	_enemies = Node2D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)

	var terminal_texts: Array = data.get("terminals", [])
	var terminal_index := 0
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var c := row[x]
			var center := cell_to_local(Vector2i(x, y))
			match c:
				"P":
					spawn_position = center
				"X":
					var exit_zone = ExitScene.instantiate()
					exit_zone.position = center
					exit_zone.reached.connect(_on_exit_reached)
					_entities.add_child(exit_zone)
				"T":
					var terminal = TerminalScene.instantiate()
					terminal.position = center
					if terminal_index < terminal_texts.size():
						terminal.text = terminal_texts[terminal_index]
					terminal_index += 1
					terminal.opened.connect(_on_terminal_opened)
					_entities.add_child(terminal)
					astar.set_point_solid(Vector2i(x, y), true)
				"a", "b", "c", "d":
					var plate = PlateScene.instantiate()
					plate.position = center
					plate.channel = c
					_entities.add_child(plate)
					sources.append(plate)
				"1", "2", "3", "4":
					var lever = LeverScript.new()
					lever.position = center
					lever.channel = LEVER_CHANNELS[c]
					_entities.add_child(lever)
					sources.append(lever)
				"A", "B", "C", "D":
					var door = DoorScene.instantiate()
					door.position = center
					door.channel = c.to_lower()
					door.cell = Vector2i(x, y)
					door.horizontal = _is_wall(x - 1, y) and _is_wall(x + 1, y)
					_entities.add_child(door)
					doors.append(door)
					astar.set_point_solid(Vector2i(x, y), true)
	_spawn_enemies(data.get("enemies", []))
	queue_redraw()


func spawn_echoes(recordings: Array) -> void:
	for i in recordings.size():
		var echo = EchoScene.instantiate()
		echo.setup(recordings[i], i)
		echo.broken.connect(_on_echo_broken)
		_echoes.add_child(echo)


func spawn_player() -> void:
	player = PlayerScene.instantiate()
	player.position = spawn_position
	add_child(player)


func pixel_size() -> Vector2:
	return Vector2(size_tiles) * TILE


func cell_to_local(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE + TILE / 2.0, cell.y * TILE + TILE / 2.0)


func local_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.y / TILE))


## Camino por casillas (para los enemigos). Coordenadas locales del nivel.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := local_to_cell(from)
	var b := local_to_cell(to)
	if not astar.is_in_boundsv(a) or not astar.is_in_boundsv(b):
		return PackedVector2Array([to])
	if a == b:
		return PackedVector2Array([to])
	var path := astar.get_point_path(a, b, true)
	if path.is_empty():
		return PackedVector2Array([to])
	return path


## E de Vera (by_echo = false) o de un eco que repite su grabación (by_echo = true).
func interact_at(pos: Vector2, by_echo: bool) -> void:
	var best = null
	var best_d := INTERACT_RADIUS
	for node in _entities.get_children():
		if not node.is_in_group("interactable"):
			continue
		var n2d := node as Node2D
		var d := pos.distance_to(n2d.position)
		if d < best_d:
			best_d = d
			best = node
	if best != null:
		best.interact(by_echo)


func _physics_process(_delta: float) -> void:
	# Un canal está activo si TODAS sus fuentes (placas y palancas) lo están.
	var active := {}
	for source in sources:
		var ch: String = source.channel
		if not active.has(ch):
			active[ch] = true
		active[ch] = active[ch] and source.is_active()
	for door in doors:
		var was_open: bool = door.is_open
		door.set_open(active.get(door.channel, false))
		if door.is_open != was_open:
			astar.set_point_solid(door.cell, not door.is_open)


func _spawn_enemies(list: Array) -> void:
	for e in list:
		var info: Dictionary = e
		var kind: String = info.get("type", "")
		var enemy = null
		match kind:
			"celador":
				enemy = CeladorScript.new()
				var pts := PackedVector2Array()
				for p in info.get("path", []):
					pts.append(cell_to_local(Vector2i(int(p[0]), int(p[1]))))
				enemy.waypoints = pts
				enemy.wait_time = float(info.get("wait", 1.2))
				enemy.idle_facing = deg_to_rad(float(info.get("facing", 0.0)))
			"pendulo":
				enemy = PenduloScript.new()
				var p: Array = info.get("pos", [0, 0])
				enemy.position = cell_to_local(Vector2i(int(p[0]), int(p[1])))
				enemy.base_angle = deg_to_rad(float(info.get("angle", 90.0)))
				enemy.sweep = deg_to_rad(float(info.get("sweep", 45.0)))
				enemy.sweep_speed = float(info.get("speed", 0.9))
				enemy.view_range = float(info.get("range", 220.0))
			"lapso":
				enemy = LapsoScript.new()
				var p: Array = info.get("pos", [0, 0])
				enemy.position = cell_to_local(Vector2i(int(p[0]), int(p[1])))
		if enemy != null:
			enemy.level = self
			_enemies.add_child(enemy)


func _setup_astar() -> void:
	astar.region = Rect2i(0, 0, size_tiles.x, size_tiles.y)
	astar.cell_size = Vector2(TILE, TILE)
	astar.offset = Vector2(TILE / 2.0, TILE / 2.0)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for y in size_tiles.y:
		for x in size_tiles.x:
			if _is_wall(x, y):
				astar.set_point_solid(Vector2i(x, y), true)


func _build_walls() -> void:
	# Une los muros seguidos de cada fila en un rectángulo de colisión y de sombra.
	var body := StaticBody2D.new()
	body.name = "Walls"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for y in rows.size():
		var row: String = rows[y]
		var x := 0
		while x < row.length():
			if row[x] != "#":
				x += 1
				continue
			var start := x
			while x < row.length() and row[x] == "#":
				x += 1
			var w := float((x - start) * TILE)
			var center := Vector2((start + x) * TILE / 2.0, y * TILE + TILE / 2.0)
			var shape := RectangleShape2D.new()
			shape.size = Vector2(w, TILE)
			var col_shape := CollisionShape2D.new()
			col_shape.shape = shape
			col_shape.position = center
			body.add_child(col_shape)
			var occ := LightOccluder2D.new()
			var poly := OccluderPolygon2D.new()
			var hw := w / 2.0
			var hh := TILE / 2.0
			poly.polygon = PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)])
			occ.occluder = poly
			occ.position = center
			add_child(occ)


func _is_wall(x: int, y: int) -> bool:
	if y < 0 or y >= rows.size():
		return true
	var row: String = rows[y]
	if x < 0 or x >= row.length():
		return true
	return row[x] == "#"


func _is_floor(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= size_tiles.x or y >= size_tiles.y:
		return false
	return not _is_wall(x, y)


func _draw() -> void:
	var th := Palette.theme(theme_name)
	var edge: Color = th["edge"]
	var fallback: Color = th["fallback"]
	var tile_size := Vector2(TILE, TILE)
	for y in size_tiles.y:
		for x in size_tiles.x:
			var rect := Rect2(Vector2(x, y) * TILE, tile_size)
			if _is_wall(x, y):
				if _wall_tex != null:
					draw_texture_rect(_wall_tex, rect, false)
				else:
					draw_rect(rect, Color(0.015, 0.015, 0.03))
			else:
				var variant := 0
				var h := absi((x * 73856093) ^ (y * 19349663)) % 11
				if h == 0:
					variant = 1
				elif h == 1:
					variant = 2
				var tex: Texture2D = _floor_tex[variant]
				if tex != null:
					draw_texture_rect(tex, rect, false)
				else:
					draw_rect(rect, fallback)
					draw_rect(rect, Color(1, 1, 1, 0.04), false, 1.0)
	# Remate de los muros donde tocan el suelo.
	var shade := Color(0, 0, 0, 0.35)
	for y in size_tiles.y:
		for x in size_tiles.x:
			if not _is_wall(x, y):
				continue
			var x0 := float(x * TILE)
			var y0 := float(y * TILE)
			var x1 := x0 + TILE
			var y1 := y0 + TILE
			if _is_floor(x, y - 1):
				draw_line(Vector2(x0, y0), Vector2(x1, y0), edge, 1.5)
			if _is_floor(x, y + 1):
				draw_line(Vector2(x0, y1), Vector2(x1, y1), edge, 1.5)
				# Sombra proyectada sobre el suelo de abajo.
				draw_rect(Rect2(x0, y1, TILE, 6.0), shade)
			if _is_floor(x - 1, y):
				draw_line(Vector2(x0, y0), Vector2(x0, y1), edge, 1.5)
			if _is_floor(x + 1, y):
				draw_line(Vector2(x1, y0), Vector2(x1, y1), edge, 1.5)


func _on_exit_reached() -> void:
	completed.emit()


func _on_terminal_opened(text: String) -> void:
	terminal_opened.emit(text)


func _on_echo_broken(_echo: Node, cause: String) -> void:
	echo_broken.emit(cause)
