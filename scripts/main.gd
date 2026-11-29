extends Node2D
## Builds the level from LEVEL, follows the cube with the camera,
## and shows the menu when you crash or reach the finish.

const TILE := 64
const LEVEL_START_X := 800.0
const CAMERA_LEAD := 350.0

## The level, left to right. Each character is one 64 px tile:
##   "." = empty ground    "^" = spike
## Edit this string to change the level.
const LEVEL := (
	"..........^..........^..........^^.........^......^.........^^^"
	+ "..........^.....^.....^..........^^......^^..........^^^......^^^"
	+ "..........^......^^......^^^..........^.....^.....^^.....^^^......"
	+ "......"
)

const SpikeScene := preload("res://scenes/spike.tscn")

var _start_x := 0.0
var _level_end_x := 0.0
var _game_over := false

@onready var player: CharacterBody2D = $Player
@onready var camera: Camera2D = $Camera2D
@onready var spikes: Node2D = $Spikes
@onready var finish: Area2D = $Finish
@onready var menu: CanvasLayer = $GameOverMenu
@onready var attempt_label: Label = $HUD/AttemptLabel
@onready var progress_bar: ProgressBar = $HUD/ProgressBar


func _ready() -> void:
	_build_level()
	_start_x = player.position.x
	player.died.connect(_on_player_died)
	finish.body_entered.connect(_on_finish_body_entered)
	menu.restart_requested.connect(_restart)
	attempt_label.text = "Attempt %d" % Game.attempt
	_update_camera()


func _physics_process(_delta: float) -> void:
	_update_camera()
	progress_bar.value = _progress_percent()


func _build_level() -> void:
	for i in LEVEL.length():
		if LEVEL[i] == "^":
			var spike := SpikeScene.instantiate()
			spike.position = Vector2(LEVEL_START_X + i * TILE + TILE / 2.0, 0)
			spikes.add_child(spike)
	_level_end_x = LEVEL_START_X + LEVEL.length() * TILE
	finish.position.x = _level_end_x


func _update_camera() -> void:
	camera.position.x = player.position.x + CAMERA_LEAD


func _progress_percent() -> float:
	return clampf(inverse_lerp(_start_x, _level_end_x, player.position.x), 0.0, 1.0) * 100.0


func _on_player_died() -> void:
	if _game_over:
		return
	_game_over = true
	var subtitle := "Attempt %d  ·  %d%% complete" % [Game.attempt, _progress_percent()]
	Game.attempt += 1
	# Let the explosion play before the menu appears.
	await get_tree().create_timer(0.8).timeout
	menu.open("You crashed!", subtitle)


func _on_finish_body_entered(body: Node2D) -> void:
	if body != player or _game_over:
		return
	_game_over = true
	player.stop()
	progress_bar.value = 100.0
	var tries := Game.attempt
	Game.attempt = 1
	print("Level complete in %d attempts" % tries)
	menu.open("Level complete!", "Finished in %d attempt%s" % [tries, "" if tries == 1 else "s"], "Play again")


func _restart() -> void:
	get_tree().reload_current_scene()
