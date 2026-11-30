extends Node
## Autoload "LoopManager": controla el tiempo de cada bucle y guarda las grabaciones de los ecos.

signal loop_started(loop_number: int)
signal loop_ended(reason: String)
signal time_changed(time_left: float, duration: float)

const Recording := preload("res://core/recording.gd")

var loop_duration := 30.0
var max_echoes := 3
## Grabaciones de los bucles anteriores (la más antigua primero).
var recordings: Array = []
var current_recording = null
var time_left := 0.0
var loop_number := 0
var running := false


## Prepara una planta nueva: borra todos los ecos.
func setup_level(duration: float, echoes: int) -> void:
	loop_duration = duration
	max_echoes = echoes
	recordings.clear()
	loop_number = 0
	time_left = duration
	running = false
	current_recording = null
	time_changed.emit(time_left, loop_duration)


func start_loop() -> void:
	loop_number += 1
	time_left = loop_duration
	current_recording = Recording.new()
	running = true
	loop_started.emit(loop_number)


## Lo llama el jugador en cada frame de físicas.
func record(pos: Vector2, facing: float, action: int) -> void:
	if running and current_recording != null:
		current_recording.add(pos, facing, action)


## Cierra el bucle. Si no te han pillado, lo que hiciste se convierte en un eco.
func end_loop(reason: String) -> void:
	if not running:
		return
	running = false
	if reason != "caught" and current_recording != null and current_recording.size() > 0:
		recordings.append(current_recording)
		# Si te pasas del límite, el eco más antiguo se desvanece.
		while recordings.size() > max_echoes:
			recordings.pop_front()
	current_recording = null
	loop_ended.emit(reason)


## Para el tiempo sin crear eco (planta superada, reinicio, salir al menú).
func stop() -> void:
	running = false
	current_recording = null


func _physics_process(delta: float) -> void:
	if not running:
		return
	time_left = maxf(time_left - delta, 0.0)
	time_changed.emit(time_left, loop_duration)
	if time_left <= 0.0:
		end_loop("time")
