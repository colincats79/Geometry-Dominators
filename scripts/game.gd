extends Node
## Global game state (autoload "Game"). Survives scene reloads.

var attempt := 1


func _ready() -> void:
	_add_action("jump", [KEY_SPACE, KEY_UP, KEY_W], true)
	_add_action("restart", [KEY_R, KEY_ENTER, KEY_KP_ENTER], false)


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
