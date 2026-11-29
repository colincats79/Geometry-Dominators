extends Node
## Global game state (autoload "Game"). Survives scene changes.

const SAVE_PATH := "user://progress.cfg"
const MENU_SCENE := "res://scenes/menu.tscn"
const LEVEL_SCENE := "res://scenes/main.tscn"
const Skins := preload("res://scripts/skins.gd")

var current_level := 0
var attempt := 1
## Set to false to stop progress being written to disk (the level checker does this).
var save_enabled := true

## Which cube skin you play as (index into skins.gd).
var selected_skin := 0

var _best := {}  # level index -> best percent reached


func _ready() -> void:
	_add_action("jump", [KEY_SPACE, KEY_UP, KEY_W], true)
	_add_action("restart", [KEY_R, KEY_ENTER, KEY_KP_ENTER], false)
	_load_progress()


func start_level(index: int) -> void:
	current_level = index
	attempt = 1
	get_tree().change_scene_to_file.call_deferred(LEVEL_SCENE)


func go_to_menu() -> void:
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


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
