extends Node
## Global game state (autoload "Game"). Survives scene changes.

const SAVE_PATH := "user://progress.cfg"
const CUSTOM_PATH := "user://custom_level.cfg"
const MENU_SCENE := "res://scenes/menu.tscn"
const LEVEL_SCENE := "res://scenes/main.tscn"
const EDITOR_SCENE := "res://scenes/editor.tscn"
const Skins := preload("res://scripts/skins.gd")
## Every letter a level-maker square can hold (same letters as levels.gd).
const LETTERS := ["#", "^", "v", ">", "<", "/", "\\", "7", "F", "S", "C", "W", "U", "N",
	"o", "b", "j", "J", "g", "G"]
## Empty columns after the last block / spike / portal before the finish line.
const CUSTOM_END_GAP := 6

var current_level := 0
var attempt := 1
## Set to false to stop progress being written to disk (the level checker does this).
var save_enabled := true

## Which cube skin you play as (index into skins.gd).
var selected_skin := 0

## The level you're building in the level maker: Vector2i(column, rows up from the
## ground) -> one of LETTERS.
var custom_cells := {}
## True while playing the level-maker level (crashing / Esc go back to the editor).
var playing_custom := false
## Where the level maker was scrolled to, so it comes back to the same spot.
var editor_scroll := Vector2(-1.0, 0.0)

var _best := {}  # level index -> best percent reached


func _ready() -> void:
	_add_action("jump", [KEY_SPACE, KEY_UP, KEY_W], true)
	_add_action("restart", [KEY_R, KEY_ENTER, KEY_KP_ENTER], false)
	_bring_over_old_saves()
	_load_progress()
	_load_custom()


func start_level(index: int) -> void:
	current_level = index
	attempt = 1
	playing_custom = false
	get_tree().change_scene_to_file.call_deferred(LEVEL_SCENE)


## Play the level from the level maker.
func play_custom() -> void:
	save_custom()
	attempt = 1
	playing_custom = true
	get_tree().change_scene_to_file.call_deferred(LEVEL_SCENE)


func open_editor() -> void:
	playing_custom = false
	get_tree().change_scene_to_file.call_deferred(EDITOR_SCENE)


## Leave the current level: back to the level maker if it was a custom level,
## otherwise to the start menu.
func go_to_menu() -> void:
	if playing_custom:
		open_editor()
	else:
		open_main_menu()


func open_main_menu() -> void:
	playing_custom = false
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


## The custom level as text rows (top row first), like Levels.build_rows().
## The rows run CUSTOM_END_GAP columns past the last thing placed; the finish is there.
func custom_rows() -> PackedStringArray:
	var width := 0
	var height := 1
	for cell: Vector2i in custom_cells:
		width = maxi(width, cell.x + 1)
		height = maxi(height, cell.y + 1)
	width += CUSTOM_END_GAP
	var rows := PackedStringArray()
	for r in height:
		var line := ".".repeat(width)
		var up := height - 1 - r
		for cell: Vector2i in custom_cells:
			if cell.y == up:
				line[cell.x] = custom_cells[cell]
		rows.append(line)
	return rows


func save_custom() -> void:
	if not save_enabled:
		return
	var cfg := ConfigFile.new()
	var list := []
	for cell: Vector2i in custom_cells:
		list.append([cell.x, cell.y, custom_cells[cell]])
	cfg.set_value("level", "cells", list)
	cfg.save(CUSTOM_PATH)


## The game used to be called "Colin's Game", and Godot keeps saves in a folder named
## after the game. Copy saves from the old folder the first time, so nothing is lost.
## (The old files are left where they are.)
func _bring_over_old_saves() -> void:
	var old_dir := OS.get_user_data_dir().get_base_dir().path_join("Colin's Game")
	for file_name in [SAVE_PATH.get_file(), CUSTOM_PATH.get_file()]:
		var old_path := old_dir.path_join(file_name)
		var new_path := ProjectSettings.globalize_path("user://" + file_name)
		if FileAccess.file_exists(old_path) and not FileAccess.file_exists(new_path):
			DirAccess.make_dir_recursive_absolute(new_path.get_base_dir())
			DirAccess.copy_absolute(old_path, new_path)


func _load_custom() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CUSTOM_PATH) != OK:
		return
	for item in cfg.get_value("level", "cells", []):
		if item is Array and item.size() == 3 and str(item[2]) in LETTERS:
			custom_cells[Vector2i(int(item[0]), int(item[1]))] = str(item[2])


func best_progress(index: int) -> int:
	return _best.get(index, 0)


func record_progress(index: int, percent: int) -> void:
	if percent <= best_progress(index):
		return
	_best[index] = percent
	_save_progress()


func is_skin_unlocked(index: int) -> bool:
	var needed: int = Skins.SKINS[index].unlock_level
	return needed < 0 or best_progress(needed) >= 100


func select_skin(index: int) -> void:
	if not is_skin_unlocked(index):
		return
	selected_skin = index
	_save_progress()


func _save_progress() -> void:
	if not save_enabled:
		return
	var cfg := ConfigFile.new()
	for key in _best:
		cfg.set_value("best", "level_%d" % key, _best[key])
	cfg.set_value("settings", "skin", selected_skin)
	cfg.save(SAVE_PATH)


func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	if cfg.has_section("best"):
		for key in cfg.get_section_keys("best"):
			_best[int(key.trim_prefix("level_"))] = int(cfg.get_value("best", key))
	var skin := int(cfg.get_value("settings", "skin", 0))
	if skin >= 0 and skin < Skins.SKINS.size() and is_skin_unlocked(skin):
		selected_skin = skin


func _add_action(action: StringName, keys: Array, with_mouse: bool) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
	if with_mouse:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event(action, click)
