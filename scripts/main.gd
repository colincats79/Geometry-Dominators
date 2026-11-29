extends Node2D
## Plays one level: builds it from levels.gd, follows the cube with the camera,
## plays the music, and shows the menu when you crash or reach the finish.

const Levels := preload("res://scripts/levels.gd")
const Skins := preload("res://scripts/skins.gd")
const SpikeScene := preload("res://scenes/spike.tscn")
const Portal := preload("res://scripts/portal.gd")
const TILE := Levels.TILE
const CAMERA_LEAD := 350.0
const CRASH_SOUND := preload("res://audio/crash.wav")
const WIN_SOUND := preload("res://audio/win.wav")

var level: Dictionary
var _start_x := 0.0
var _level_end_x := 0.0
var _game_over := false
var _completed := false

@onready var player: CharacterBody2D = $Player
@onready var camera: Camera2D = $Camera2D
@onready var blocks: StaticBody2D = $Blocks
@onready var spikes: Node2D = $Spikes
@onready var portals: Node2D = $Portals
@onready var finish: Area2D = $Finish
@onready var menu: CanvasLayer = $GameOverMenu
@onready var music: AudioStreamPlayer = $Music
@onready var sfx: AudioStreamPlayer = $Sfx
@onready var attempt_label: Label = $HUD/AttemptLabel
@onready var level_label: Label = $HUD/LevelLabel
@onready var progress_bar: ProgressBar = $HUD/ProgressBar


func _ready() -> void:
	level = Levels.CUSTOM_LEVEL if Game.playing_custom else Levels.LEVELS[Game.current_level]
	_apply_colors()
	_build_level()
	_start_x = player.position.x
	player.died.connect(_on_player_died)
	finish.body_entered.connect(_on_finish_body_entered)
	menu.primary_pressed.connect(_on_menu_primary)
	menu.back_pressed.connect(Game.go_to_menu)
	attempt_label.text = "Attempt %d" % Game.attempt
	if Game.playing_custom:
		level_label.text = level.name
		menu.back_button.text = "Back to level maker"
	else:
		level_label.text = "%d. %s" % [Game.current_level + 1, level.name]
	music.stream = load(level.music)
	if Game.playing_custom:
		music.finished.connect(music.play)  # custom levels can be any length
	music.play()
	_update_camera()


func _physics_process(_delta: float) -> void:
	_update_camera()
	if not _completed:
		progress_bar.value = _progress_percent()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.go_to_menu()


func _apply_colors() -> void:
	$Background/Sky.color = level.sky
	$Ground/Fill.color = level.ground
	blocks.color = level.block


func _build_level() -> void:
	var rows := Game.custom_rows() if Game.playing_custom else Levels.build_rows(Game.current_level)
	var height := rows.size()
	for r in height:
		var line: String = rows[r]
		var tiles_up := height - 1 - r  # 0 = the row sitting on the ground
		var top_y := -(tiles_up + 1) * TILE
		var c := 0
		while c < line.length():
			var x := Levels.START_X + c * TILE
			match line[c]:
				"#":
					var count := 1
					while c + count < line.length() and line[c + count] == "#":
						count += 1
					blocks.add_run(Vector2(x, top_y), count)
					c += count - 1
				"^":
					_add_spike(Vector2(x + TILE / 2.0, top_y + TILE), 0.0)
				"v":
					_add_spike(Vector2(x + TILE / 2.0, top_y), PI)
				"S", "C":
					# One gate per vertical stack of the same letter; start at its top.
					if r == 0 or rows[r - 1][c] != line[c]:
						var n := 1
						while r + n < height and rows[r + n][c] == line[c]:
							n += 1
						_add_portal(Vector2(x + TILE / 2.0, top_y + n * TILE / 2.0), n * TILE, line[c] == "S")
			c += 1
	_level_end_x = Levels.START_X + rows[0].length() * TILE
	finish.position.x = _level_end_x


func _add_spike(base_center: Vector2, angle: float) -> void:
	var spike := SpikeScene.instantiate()
	spike.position = base_center
	spike.rotation = angle
	spikes.add_child(spike)


func _add_portal(center: Vector2, height_px: float, to_ship: bool) -> void:
	var portal := Portal.new()
	portal.position = center
	portal.height = height_px
	portal.to_ship = to_ship
	portals.add_child(portal)


func _update_camera() -> void:
	camera.position.x = player.position.x + CAMERA_LEAD


func _progress_percent() -> float:
	return clampf(inverse_lerp(_start_x, _level_end_x, player.position.x), 0.0, 1.0) * 100.0


func _on_player_died() -> void:
	if _game_over:
		return
	_game_over = true
	music.stop()
	sfx.stream = CRASH_SOUND
	sfx.play()
	var percent := int(_progress_percent())
	if not Game.playing_custom:
		Game.record_progress(Game.current_level, percent)
	var subtitle := "Attempt %d  ·  %d%% complete" % [Game.attempt, percent]
	Game.attempt += 1
	# Let the explosion play before the menu appears.
	await get_tree().create_timer(0.8).timeout
	menu.open("You crashed!", subtitle, "Restart")


func _on_finish_body_entered(body: Node2D) -> void:
	if body != player or _game_over:
		return
	_game_over = true
	_completed = true
	player.stop()
	progress_bar.value = 100.0
	sfx.stream = WIN_SOUND
	sfx.play()
	if Game.playing_custom:
		var n := Game.attempt
		menu.open("Level complete!", "Your level, beaten in %d attempt%s" % [n, "" if n == 1 else "s"], "Play again")
		return
	var first_clear := Game.best_progress(Game.current_level) < 100
	Game.record_progress(Game.current_level, 100)
	var tries := Game.attempt
	var has_next: bool = Game.current_level + 1 < Levels.LEVELS.size()
	print("Level complete in %d attempts" % tries)
	var subtitle := "Finished in %d attempt%s" % [tries, "" if tries == 1 else "s"]
	if first_clear:
		for skin in Skins.SKINS:
			if skin.unlock_level == Game.current_level:
				subtitle += "\nNew cube unlocked: %s!" % skin.name
	menu.open("Level complete!", subtitle, "Next level" if has_next else "Play again")


func _on_menu_primary() -> void:
	if _completed and Game.playing_custom:
		Game.play_custom()
	elif _completed:
		var next: int = Game.current_level + 1
		Game.start_level(next if next < Levels.LEVELS.size() else Game.current_level)
	else:
		get_tree().reload_current_scene()
