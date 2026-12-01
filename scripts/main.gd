extends Node2D
## Plays one level: builds it from levels.gd, follows the cube with the camera,
## plays the music, and shows the menu when you crash or reach the finish.

const Levels := preload("res://scripts/levels.gd")
const Skins := preload("res://scripts/skins.gd")
const SpikeScene := preload("res://scenes/spike.tscn")
const Portal := preload("res://scripts/portal.gd")
const Orb := preload("res://scripts/orb.gd")
const Pad := preload("res://scripts/pad.gd")
const TILE := Levels.TILE
const ShipLane := preload("res://scripts/ship_lane.gd")
const SlopesScript := preload("res://scripts/slopes.gd")
## Spike letters: which way it points (rotation) for each.
const SPIKE_ANGLES := {"^": 0.0, ">": PI / 2.0, "v": PI, "<": -PI / 2.0}
const CAMERA_LEAD := 350.0
## Lowest the camera goes (ground near the bottom of the screen).
const CAMERA_GROUND_Y := -180.0
## The cube can get this far above / below the middle of the screen before the camera follows.
const CAMERA_UP_ROOM := 200.0
const CAMERA_DOWN_ROOM := 200.0
## Highest the camera goes; above this you fly off the top of the world.
const CAMERA_TOP_Y := -2000.0
const CRASH_SOUND := preload("res://audio/crash.wav")
const WIN_SOUND := preload("res://audio/win.wav")

var level: Dictionary
var _start_x := 0.0
var _level_end_x := 0.0
var _game_over := false
var _completed := false
var _camera_target_y := CAMERA_GROUND_Y
var _lane: Node2D
var _slopes: Node2D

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
	_slopes = SlopesScript.new()
	_slopes.name = "Slopes"
	add_child(_slopes)
	move_child(_slopes, blocks.get_index() + 1)
	_apply_colors()
	_build_level()
	player.slope_cols = _slopes.cols
	player.block_cols = blocks.cols
	_start_x = player.position.x
	camera.make_current()
	_lane = ShipLane.new()
	_lane.camera = camera
	add_child(_lane)
	move_child(_lane, blocks.get_index())  # drawn behind the blocks and player
	player.mode_changed.connect(_on_player_mode_changed)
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
	_slopes.color = level.block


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
				"^", "v", ">", "<":
					# The spike's base sits on the side of the square opposite its point.
					var angle: float = SPIKE_ANGLES[line[c]]
					var centre := Vector2(x + TILE / 2.0, top_y + TILE / 2.0)
					_add_spike(centre - Vector2(0, -TILE / 2.0).rotated(angle), angle)
				"/", "\\", "7", "F":
					_slopes.add(x, top_y, line[c])
				"S", "C", "W", "U", "N":
					# One gate per vertical stack of the same letter; start at its top.
					if r == 0 or rows[r - 1][c] != line[c]:
						var n := 1
						while r + n < height and rows[r + n][c] == line[c]:
							n += 1
						_add_portal(Vector2(x + TILE / 2.0, top_y + n * TILE / 2.0), n * TILE, line[c])
				"o", "b":
					var orb := Orb.new()
					orb.kind = line[c]
					orb.position = Vector2(x + TILE / 2.0, top_y + TILE / 2.0)
					portals.add_child(orb)  # orbs and pads live with the portals
				"j", "J", "g", "G":
					var pad := Pad.new()
					pad.kind = line[c]
					pad.position = Pad.area_for(line[c], Vector2(x, top_y)).position
					portals.add_child(pad)
					player.pads.append(pad)
			c += 1
	_level_end_x = Levels.START_X + rows[0].length() * TILE
	finish.position.x = _level_end_x


func _add_spike(base_center: Vector2, angle: float) -> void:
	var spike := SpikeScene.instantiate()
	spike.position = base_center
	spike.rotation = angle
	spikes.add_child(spike)


func _add_portal(center: Vector2, height_px: float, letter: String) -> void:
	var portal := Portal.new()
	portal.position = center
	portal.height = height_px
	portal.to_mode = Portal.mode_for_letter(letter)
	portal.sets_gravity = Portal.gravity_for_letter(letter)
	portals.add_child(portal)
	if portal.sets_gravity != 0:
		player.gravity_portals.append(portal)


func _update_camera() -> void:
	camera.position.x = player.position.x + CAMERA_LEAD
	if player.is_dead:
		return
	if player.mode != player.MODE_CUBE:
		# Ship or wave: lock onto the middle of the lane.
		_camera_target_y = (player.lane_top + player.lane_bottom) / 2.0
	else:
		# Only move when the cube gets near the top or bottom of the screen.
		var y := player.position.y
		if y < _camera_target_y - CAMERA_UP_ROOM:
			_camera_target_y = y + CAMERA_UP_ROOM
		elif y > _camera_target_y + CAMERA_DOWN_ROOM:
			_camera_target_y = y - CAMERA_DOWN_ROOM
	_camera_target_y = clampf(_camera_target_y, CAMERA_TOP_Y, CAMERA_GROUND_Y)
	camera.position.y = lerpf(camera.position.y, _camera_target_y, 0.12)


func _on_player_mode_changed(new_mode: int, lane_top: float, lane_bottom: float) -> void:
	_lane.stop(player.position.x)  # ends any lane we were in (e.g. ship straight to wave)
	if new_mode != player.MODE_CUBE:
		_lane.start(player.position.x, lane_top, lane_bottom, Portal.color_for_mode(new_mode))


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
