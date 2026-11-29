extends Node2D
## The level maker. Place blocks, spikes and portals on a grid, then press Play.
## The finish line goes CUSTOM_END_GAP columns after the last thing you placed.
## The level is kept in Game.custom_cells and saved to user://custom_level.cfg.
##
## Left click / drag: place     Right click / drag: erase
## A / D, arrows or mouse wheel: scroll     Middle drag: scroll     1-6: pick a tool

const Levels := preload("res://scripts/levels.gd")
const Portal := preload("res://scripts/portal.gd")
const TILE := 64.0
const ROWS := 8  # rows you can build in, counted up from the ground
const MAX_COLUMNS := 1000
const SCROLL_SPEED := 900.0
const CAMERA_Y := -230.0
const MIN_CAMERA_X := 640.0  # left edge of the view at x = 0, so the start is visible
const OUTLINE := Color(0.95, 0.95, 1)
const SPIKE_FILL := Color(0.1, 0.1, 0.16)

## [letter, button text, hint]. The letters are the same as in levels.gd.
const TOOLS := [
	["#", "Block", "Solid block: land on top, don't hit the side"],
	["^", "Spike", "Spike pointing up"],
	["v", "Hanging spike", "Spike hanging down"],
	["S", "Ship portal", "Turns you into the ship. Stack them for a taller portal"],
	["C", "Cube portal", "Turns you back into the cube. Stack them for a taller portal"],
	["", "Eraser", "Removes whatever is in the square"],
]

var _tool := 0
var _paint_button := MOUSE_BUTTON_NONE
var _hover := Vector2i(-1, -1)
var _clear_armed := false
var _tool_buttons: Array[Button] = []
var _block_color: Color = Levels.CUSTOM_LEVEL.block

var camera: Camera2D
var length_label: Label
var hint_label: Label
var clear_button: Button
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	var sky := ColorRect.new()
	sky.color = Levels.CUSTOM_LEVEL.sky
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE  # let clicks through to the grid
	var background := CanvasLayer.new()
	background.layer = -1
	background.add_child(sky)
	add_child(background)

	camera = Camera2D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # scrolled every frame
	camera.position = Vector2(maxf(Game.editor_scroll_x, MIN_CAMERA_X), CAMERA_Y)
	add_child(camera)

	_build_ui()
	_select_tool(0)
	_update_length()


# --- UI --------------------------------------------------------------------------

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	# Top bar: title, level length, Play / Clear / Back.
	var top := PanelContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_stylebox_override("panel", _bar_style())
	ui.add_child(top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	top.add_child(top_row)
	var title := Label.new()
	title.text = "Level maker"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1, 0.78, 0.2))
	top_row.add_child(title)
	length_label = Label.new()
	length_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	length_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	length_label.add_theme_font_size_override("font_size", 18)
	top_row.add_child(length_label)
	top_row.add_child(_make_button("▶ Play", _on_play))
	clear_button = _make_button("Clear all", _on_clear)
	top_row.add_child(clear_button)
	top_row.add_child(_make_button("Back", _on_back))

	# Bottom bar: tools and a hint line.
	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_stylebox_override("panel", _bar_style())
	ui.add_child(bottom)
	var bottom_col := VBoxContainer.new()
	bottom.add_child(bottom_col)
	var tool_row := HBoxContainer.new()
	tool_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tool_row.add_theme_constant_override("separation", 8)
	bottom_col.add_child(tool_row)
	var group := ButtonGroup.new()
	for i in TOOLS.size():
		var b := _make_button("%d  %s" % [i + 1, TOOLS[i][1]], _select_tool.bind(i))
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.x = 150
		tool_row.add_child(b)
		_tool_buttons.append(b)
	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.modulate.a = 0.75
	hint_label.add_theme_font_size_override("font_size", 15)
	bottom_col.add_child(hint_label)


func _bar_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.14, 0.92)
	style.set_content_margin_all(8)
	return style


func _make_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # so Space / arrows don't press buttons
	b.add_theme_font_size_override("font_size", 18)
	b.custom_minimum_size.y = 40
	b.pressed.connect(action)
	return b


func _select_tool(index: int) -> void:
	_tool = index
	_tool_buttons[index].button_pressed = true
	hint_label.text = "%s   ·   Left click: place   ·   Right click: erase   ·   A/D, arrows or wheel: scroll" % TOOLS[index][2]
	queue_redraw()


func _update_length() -> void:
	var width := _level_width()
	var seconds := (Levels.START_X + width * TILE - 200.0) / Levels.RUN_SPEED
	length_label.text = "Level length: %d sec   ·   %d things placed" % [roundi(seconds), Game.custom_cells.size()]


## Columns up to the finish line.
func _level_width() -> int:
	var width := 0
	for cell: Vector2i in Game.custom_cells:
		width = maxi(width, cell.x + 1)
	return width + Game.CUSTOM_END_GAP


# --- Buttons -----------------------------------------------------------------------

func _on_play() -> void:
	Game.editor_scroll_x = camera.position.x
	Game.play_custom()


func _on_back() -> void:
	Game.editor_scroll_x = camera.position.x
	Game.save_custom()
	Game.open_main_menu()


func _on_clear() -> void:
	if not _clear_armed:
		_clear_armed = true
		clear_button.text = "Sure? Click again"
		get_tree().create_timer(2.5).timeout.connect(_disarm_clear)
		return
	_disarm_clear()
	Game.custom_cells.clear()
	Game.save_custom()
	_update_length()
	queue_redraw()


func _disarm_clear() -> void:
	_clear_armed = false
	clear_button.text = "Clear all"


# --- Editing ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.physical_keycode - KEY_1
		if n >= 0 and n < TOOLS.size():
			_select_tool(n)
		elif event.physical_keycode == KEY_ESCAPE:
			_on_back()
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_scroll(-3 * TILE)
			MOUSE_BUTTON_WHEEL_DOWN:
				_scroll(3 * TILE)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_paint_button = event.button_index
					_paint(_cell_at(make_input_local(event).position))
				elif event.button_index == _paint_button:
					_paint_button = MOUSE_BUTTON_NONE
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_scroll(-event.relative.x)
		elif _paint_button != MOUSE_BUTTON_NONE:
			_paint(_cell_at(make_input_local(event).position))


func _process(delta: float) -> void:
	var dir := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir += 1.0
	if dir != 0.0:
		var fast := 2.5 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
		_scroll(dir * SCROLL_SPEED * fast * delta)
	var cell := _cell_at(get_global_mouse_position())
	if cell != _hover:
		_hover = cell
		queue_redraw()


func _scroll(amount: float) -> void:
	var max_x := Levels.START_X + MAX_COLUMNS * TILE
	camera.position.x = clampf(camera.position.x + amount, MIN_CAMERA_X, max_x)
	queue_redraw()


## Grid square at a world position, or (-1, -1) if it's outside the building area.
func _cell_at(p: Vector2) -> Vector2i:
	var col := floori((p.x - Levels.START_X) / TILE)
	var up := floori(-p.y / TILE)
	if col < 0 or col >= MAX_COLUMNS or up < 0 or up >= ROWS:
		return Vector2i(-1, -1)
	return Vector2i(col, up)


func _paint(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	var letter: String = TOOLS[_tool][0]
	var erase := _paint_button == MOUSE_BUTTON_RIGHT or letter == ""
	if erase:
		if not Game.custom_cells.erase(cell):
			return
	else:
		if Game.custom_cells.get(cell, "") == letter:
			return
		Game.custom_cells[cell] = letter
	_update_length()
	queue_redraw()


# --- Drawing ----------------------------------------------------------------------

func _draw() -> void:
	var left := camera.position.x - 700.0
	var right := camera.position.x + 700.0
	var top := -ROWS * TILE

	# Ground.
	draw_rect(Rect2(left, 0, right - left, 800), Levels.CUSTOM_LEVEL.ground)
	draw_rect(Rect2(left, 0, right - left, 4), OUTLINE)

	# Grid over the building area.
	var first_col := maxi(0, floori((left - Levels.START_X) / TILE))
	var last_col := ceili((right - Levels.START_X) / TILE)
	var grid := Color(1, 1, 1, 0.07)
	var area_left := maxf(Levels.START_X, left)
	for c in range(first_col, last_col + 1):
		var x := Levels.START_X + c * TILE
		draw_line(Vector2(x, top), Vector2(x, 0), grid if c % 4 else Color(1, 1, 1, 0.14))
	for r in ROWS + 1:
		draw_line(Vector2(area_left, -r * TILE), Vector2(right, -r * TILE), grid)
	# Ship ceiling.
	_dashed(Vector2(area_left, top), Vector2(right, top), Color(1, 0.35, 0.8, 0.6))
	draw_string(font, Vector2(area_left + 8, top - 8), "The ship can't fly above this line",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.6, 0.9, 0.8))

	# Where the player starts.
	draw_rect(Rect2(168, -64, 64, 64), Color(1, 1, 1, 0.25), false, 3.0)
	draw_string(font, Vector2(168, -76), "Start", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.6))

	# Everything placed.
	for cell: Vector2i in Game.custom_cells:
		if cell.x >= first_col - 1 and cell.x <= last_col + 1:
			_draw_piece(cell, Game.custom_cells[cell], 1.0)

	# Finish line.
	var finish_x := Levels.START_X + _level_width() * TILE
	if finish_x > left and finish_x < right:
		draw_rect(Rect2(finish_x - 6, top - 40, 12, -top + 40), Color(0.4, 1, 0.5, 0.9))
		draw_string(font, Vector2(finish_x + 12, -20), "Finish", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.5, 1, 0.6))

	# Preview of what a click would do.
	if _hover.x >= 0:
		var letter: String = TOOLS[_tool][0]
		var rect := _cell_rect(_hover)
		if letter == "":
			draw_rect(rect, Color(1, 0.3, 0.3, 0.9), false, 3.0)
		else:
			_draw_piece(_hover, letter, 0.45)
			draw_rect(rect, Color(1, 1, 1, 0.5), false, 2.0)


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Levels.START_X + cell.x * TILE, -(cell.y + 1) * TILE, TILE, TILE)


func _draw_piece(cell: Vector2i, letter: String, alpha: float) -> void:
	var r := _cell_rect(cell)
	match letter:
		"#":
			draw_rect(r, Color(OUTLINE, alpha))
			draw_rect(r.grow(-3), Color(_block_color.darkened(0.55), alpha))
			draw_rect(r.grow(-16), Color(_block_color, alpha))
		"^", "v":
			var base_y := r.end.y if letter == "^" else r.position.y
			var dir := -1.0 if letter == "^" else 1.0
			var cx := r.get_center().x
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 32, base_y),
				Vector2(cx, base_y + dir * 64), Vector2(cx + 32, base_y)]), Color(OUTLINE, alpha))
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 25, base_y + dir * 3),
				Vector2(cx, base_y + dir * 53), Vector2(cx + 25, base_y + dir * 3)]), Color(SPIKE_FILL, alpha))
		"S", "C":
			# Each square is drawn as a slice of the gate, so stacked squares join up.
			var color := Portal.SHIP_COLOR if letter == "S" else Portal.CUBE_COLOR
			var above: bool = Game.custom_cells.get(cell + Vector2i(0, 1), "") == letter and alpha >= 1.0
			var below: bool = Game.custom_cells.get(cell - Vector2i(0, 1), "") == letter and alpha >= 1.0
			var cap_top := 0.0 if above else 14.0
			var cap_bottom := 0.0 if below else 14.0
			var slice := Rect2(r.get_center().x - 16, r.position.y + cap_top, 32, TILE - cap_top - cap_bottom)
			draw_rect(slice, Color(color, 0.25 * alpha))
			draw_line(slice.position, slice.position + Vector2(0, slice.size.y), Color(color, alpha), 6.0)
			draw_line(slice.position + Vector2(32, 0), slice.end, Color(color, alpha), 6.0)
			if not above:
				draw_line(slice.position, slice.position + Vector2(32, 0), Color(color, alpha), 6.0)
			if not below:
				draw_line(slice.position + Vector2(0, slice.size.y), slice.end, Color(color, alpha), 6.0)
			draw_string(font, Vector2(r.get_center().x - 6, r.get_center().y + 7), letter,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, alpha))


func _dashed(a: Vector2, b: Vector2, color: Color) -> void:
	var x := a.x - fposmod(a.x, 32.0)
	while x < b.x:
		draw_line(Vector2(maxf(x, a.x), a.y), Vector2(minf(x + 18, b.x), a.y), color, 2.0)
		x += 32.0
