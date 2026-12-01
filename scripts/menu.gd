extends Control
## Start screen: pick a level, or pick which cube to play as.

const Levels := preload("res://scripts/levels.gd")
const Skins := preload("res://scripts/skins.gd")
const CubeArt := preload("res://scripts/cube_art.gd")
const MENU_MUSIC := preload("res://audio/menu.wav")
const SLOT_SIZE := Vector2(130, 150)

var _floaters: Array[Polygon2D] = []
var _slots: Array[Button] = []
var _preview: Node2D
var _selected_style: StyleBoxFlat

@onready var level_list: VBoxContainer = $Center/VBox/LevelList
@onready var cube_button: Button = $Center/VBox/CubeRow/CubeButton
@onready var preview_holder: Control = $Center/VBox/CubeRow/Preview
@onready var quit_button: Button = $Center/VBox/BottomRow/QuitButton
@onready var maker_button: Button = $Center/VBox/BottomRow/MakerButton
@onready var picker: Control = $CubePicker
@onready var grid: GridContainer = $CubePicker/Center/Panel/Margin/VBox/Grid
@onready var picker_hint: Label = $CubePicker/Center/Panel/Margin/VBox/Hint
@onready var close_button: Button = $CubePicker/Center/Panel/Margin/VBox/CloseButton
@onready var deco: Node2D = $Deco
@onready var music: AudioStreamPlayer = $Music


func _ready() -> void:
	for i in Levels.LEVELS.size():
		level_list.add_child(_make_level_button(i))
	level_list.get_child(0).grab_focus()
	quit_button.pressed.connect(get_tree().quit)
	maker_button.pressed.connect(Game.open_editor)

	_preview = CubeArt.new()
	_preview.position = Vector2(28, 28)
	_preview.scale = Vector2(0.8, 0.8)
	preview_holder.add_child(_preview)
	cube_button.pressed.connect(_open_picker)
	close_button.pressed.connect(_close_picker)
	_build_picker()
	_refresh_cube_ui()

	music.stream = MENU_MUSIC
	music.finished.connect(music.play)
	music.play()
	_spawn_floaters()


func _unhandled_input(event: InputEvent) -> void:
	if picker.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_picker()


func _make_level_button(index: int) -> Button:
	var lv: Dictionary = Levels.LEVELS[index]
	var best := Game.best_progress(index)
	var status := "★ Complete" if best >= 100 else "Best %d%%" % best
	var button := Button.new()
	button.custom_minimum_size = Vector2(560, 39)
	button.add_theme_font_size_override("font_size", 19)
	button.text = "%d. %s   ·   %s  ·  %d sec  ·  %s" % [
		index + 1, lv.name, lv.difficulty, roundi(Levels.length_seconds(index)), status
	]
	button.pressed.connect(Game.start_level.bind(index))
	return button


# --- Cube picker ----------------------------------------------------------------

func _build_picker() -> void:
	_selected_style = StyleBoxFlat.new()
	_selected_style.bg_color = Color(1, 0.78, 0.2, 0.22)
	_selected_style.border_color = Color(1, 0.78, 0.2)
	_selected_style.set_border_width_all(4)
	_selected_style.set_corner_radius_all(6)

	for i in Skins.SKINS.size():
		var unlocked := Game.is_skin_unlocked(i)
		var slot := Button.new()
		slot.custom_minimum_size = SLOT_SIZE
		var art := CubeArt.new()
		art.skin = i
		art.locked = not unlocked
		art.position = Vector2(SLOT_SIZE.x / 2, 62)
		slot.add_child(art)
		var label := Label.new()
		label.text = Skins.SKINS[i].name if unlocked else "Locked"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = Vector2(0, 108)
		label.size = Vector2(SLOT_SIZE.x, 30)
		label.add_theme_font_size_override("font_size", 18)
		slot.add_child(label)
		slot.pressed.connect(_on_slot_pressed.bind(i))
		grid.add_child(slot)
		_slots.append(slot)


func _on_slot_pressed(index: int) -> void:
	if Game.is_skin_unlocked(index):
		Game.select_skin(index)
		picker_hint.text = "Playing as %s" % Skins.SKINS[index].name
		_refresh_cube_ui()
	else:
		var level_index: int = Skins.SKINS[index].unlock_level
		picker_hint.text = "Beat level %d (%s) to unlock this cube" % [
			level_index + 1, Levels.LEVELS[level_index].name]


func _refresh_cube_ui() -> void:
	_preview.skin = Game.selected_skin
	cube_button.text = "Cube: %s" % Skins.SKINS[Game.selected_skin].name
	for i in _slots.size():
		var slot := _slots[i]
		for style_name in ["normal", "hover", "pressed"]:
			if i == Game.selected_skin:
				slot.add_theme_stylebox_override(style_name, _selected_style)
			else:
				slot.remove_theme_stylebox_override(style_name)


func _open_picker() -> void:
	picker_hint.text = "Beat levels to unlock more cubes"
	picker.show()
	_slots[Game.selected_skin].grab_focus()


func _close_picker() -> void:
	picker.hide()
	cube_button.grab_focus()


# --- Background decoration -------------------------------------------------------

## Slowly drifting, spinning squares in the background.
func _spawn_floaters() -> void:
	var rng := RandomNumberGenerator.new()
	var colors := [Color(1, 0.78, 0.2), Color(0.2, 0.85, 1), Color(0.35, 0.55, 1), Color(1, 0.45, 0.3)]
	for i in 14:
		var square := Polygon2D.new()
		var s := rng.randf_range(14, 40)
		square.polygon = PackedVector2Array([Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)])
		square.color = colors[i % colors.size()]
		square.modulate.a = rng.randf_range(0.15, 0.35)
		square.position = Vector2(rng.randf_range(0, 1280), rng.randf_range(0, 720))
		square.rotation = rng.randf() * TAU
		square.set_meta("speed", rng.randf_range(30, 90))
		deco.add_child(square)
		_floaters.append(square)


func _process(delta: float) -> void:
	var width := get_viewport_rect().size.x
	for square in _floaters:
		var speed: float = square.get_meta("speed")
		square.position.x -= speed * delta
		square.rotation += speed * 0.02 * delta
		if square.position.x < -60:
			square.position.x = width + 60
