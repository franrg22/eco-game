extends Node2D
## Construye una planta a partir de un mapa ASCII (ver data/levels.gd).
##
## Leyenda del mapa:
##   #  muro            .  suelo           P  inicio de Vera
##   X  salida          T  terminal (textos en orden, de "terminals")
##   a-d  placa de presión del canal a-d
##   A-D  puerta del canal A-D (se abre con TODAS las placas de su letra pulsadas)

signal completed
signal terminal_opened(text: String)

const Palette := preload("res://core/palette.gd")
const TILE := 32
const PlayerScene := preload("res://gameplay/player/player.tscn")
const EchoScene := preload("res://gameplay/echo/echo.tscn")
const PlateScene := preload("res://gameplay/interactables/pressure_plate.tscn")
const DoorScene := preload("res://gameplay/interactables/door.tscn")
const ExitScene := preload("res://gameplay/interactables/exit_zone.tscn")
const TerminalScene := preload("res://gameplay/interactables/terminal.tscn")

var rows: Array = []
var size_tiles := Vector2i.ZERO
var spawn_position := Vector2.ZERO
var player = null
var plates: Array = []
var doors: Array = []

var _entities: Node2D
var _echoes: Node2D


func build(data: Dictionary) -> void:
	rows = data["map"]
	size_tiles = Vector2i(String(rows[0]).length(), rows.size())
	var terminal_texts: Array = data.get("terminals", [])
	var terminal_index := 0

	_build_wall_collision()
	_entities = Node2D.new()
	_entities.name = "Entities"
	add_child(_entities)
	_echoes = Node2D.new()
	_echoes.name = "Echoes"
	add_child(_echoes)

	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var c := row[x]
			var center := Vector2(x * TILE + TILE / 2.0, y * TILE + TILE / 2.0)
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
				"a", "b", "c", "d":
					var plate = PlateScene.instantiate()
					plate.position = center
					plate.channel = c
					_entities.add_child(plate)
					plates.append(plate)
				"A", "B", "C", "D":
					var door = DoorScene.instantiate()
					door.position = center
					door.channel = c.to_lower()
					door.horizontal = _is_wall(x - 1, y) and _is_wall(x + 1, y)
					_entities.add_child(door)
					doors.append(door)
	queue_redraw()


func spawn_echoes(recordings: Array) -> void:
	for i in recordings.size():
		var echo = EchoScene.instantiate()
		echo.setup(recordings[i], i)
		_echoes.add_child(echo)


func spawn_player() -> void:
	player = PlayerScene.instantiate()
	player.position = spawn_position
	add_child(player)


func pixel_size() -> Vector2:
	return Vector2(size_tiles) * TILE


func _physics_process(_delta: float) -> void:
	# Un canal está activo si TODAS sus placas están pulsadas.
	var active := {}
	for plate in plates:
		var ch: String = plate.channel
		if not active.has(ch):
			active[ch] = true
		active[ch] = active[ch] and plate.pressed
	for door in doors:
		door.set_open(active.get(door.channel, false))


func _is_wall(x: int, y: int) -> bool:
	if y < 0 or y >= rows.size():
		return true
	var row: String = rows[y]
	if x < 0 or x >= row.length():
		return true
	return row[x] == "#"


func _build_wall_collision() -> void:
	# Une los muros seguidos de cada fila en un solo rectángulo de colisión.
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
			var shape := RectangleShape2D.new()
			shape.size = Vector2((x - start) * TILE, TILE)
			var col_shape := CollisionShape2D.new()
			col_shape.shape = shape
			col_shape.position = Vector2((start + x) * TILE / 2.0, y * TILE + TILE / 2.0)
			body.add_child(col_shape)


func _draw() -> void:
	var tile_size := Vector2(TILE, TILE)
	for y in size_tiles.y:
		for x in size_tiles.x:
			var rect := Rect2(Vector2(x, y) * TILE, tile_size)
			if _is_wall(x, y):
				draw_rect(rect, Palette.WALL)
			else:
				draw_rect(rect, Palette.FLOOR)
				draw_rect(rect, Palette.FLOOR_LINE, false, 1.0)
	# Bordes de neón donde un muro toca el suelo.
	for y in size_tiles.y:
		for x in size_tiles.x:
			if not _is_wall(x, y):
				continue
			var x0 := float(x * TILE)
			var y0 := float(y * TILE)
			var x1 := x0 + TILE
			var y1 := y0 + TILE
			if _is_floor(x, y - 1):
				draw_line(Vector2(x0, y0), Vector2(x1, y0), Palette.WALL_EDGE, 2.0)
			if _is_floor(x, y + 1):
				draw_line(Vector2(x0, y1), Vector2(x1, y1), Palette.WALL_EDGE, 2.0)
			if _is_floor(x - 1, y):
				draw_line(Vector2(x0, y0), Vector2(x0, y1), Palette.WALL_EDGE, 2.0)
			if _is_floor(x + 1, y):
				draw_line(Vector2(x1, y0), Vector2(x1, y1), Palette.WALL_EDGE, 2.0)


func _is_floor(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= size_tiles.x or y >= size_tiles.y:
		return false
	return not _is_wall(x, y)


func _on_exit_reached() -> void:
	completed.emit()


func _on_terminal_opened(text: String) -> void:
	terminal_opened.emit(text)
