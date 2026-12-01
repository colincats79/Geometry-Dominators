extends Node2D
## The level maker. Place blocks, spikes and portals on a grid, then press Play.
## The finish line goes CUSTOM_END_GAP columns after the last thing you placed.
## The level is kept in Game.custom_cells and saved to user://custom_level.cfg.
##
## Left click / drag: place     Right click / drag: erase
## A / D or wheel: scroll sideways     W / S or Shift + wheel: scroll up and down
## Middle drag: scroll any way     1-9: pick a tool (0 picks a 10th, if there is one)
## R or the Rotate button: turn spikes and slopes a quarter turn

const Levels := preload("res://scripts/levels.gd")
const Portal := preload("res://scripts/portal.gd")
const Orb := preload("res://scripts/orb.gd")
const PlayerScript := preload("res://scripts/player.gd")
const SlopesScript := preload("res://scripts/slopes.gd")
const Pad := preload("res://scripts/pad.gd")
## The letter for each press of Rotate, for tools that rotate.
const ROTATIONS := {
	"^": ["^", ">", "v", "<"],  # spike: up, right, down, left
	"/": ["/", "\\", "F", "7"],  # slope: going up, going down, and the upside-down two
	"j": ["j", "J"],  # yellow pad: on the floor, on a ceiling
	"g": ["g", "G"],  # blue pad: on the floor, on a ceiling
}
## How many tools go on the top row of the tool bar (the rest go on the second row).
const TOP_ROW_TOOLS := 7
const SPIKE_ANGLES := {"^": 0.0, ">": PI / 2.0, "v": PI, "<": -PI / 2.0}
const TILE := 64.0
const ROWS := 30  # rows you can build in, counted up from the ground
const MAX_COLUMNS := 1000
const SCROLL_SPEED := 900.0
const CAMERA_GROUND_Y := -200.0  # lowest view: ground just above the tool bar
const CAMERA_TOP_Y := -ROWS * 64.0 + 290.0  # highest view: top row just under the top bar
const MIN_CAMERA_X := 640.0  # left edge of the view at x = 0, so the start is visible
const OUTLINE := Color(0.95, 0.95, 1)
const SPIKE_FILL := Color(0.1, 0.1, 0.16)

## [letter, button text, hint]. The letters are the same as in levels.gd.
const TOOLS := [
	["#", "Block", "Solid block: land on top, don't hit the side"],
	["^", "Spike", "Spike. Press R (or Rotate) to point it another way"],
	["/", "Slope", "Slope: cube and ship can run up it, the wave crashes. R rotates it"],
	["j", "Yellow pad", "Bounces you higher than a jump on touch (not the wave). R: floor / ceiling"],
	["g", "Blue pad", "Flips gravity on touch. R: floor / ceiling"],
	["o", "Yellow orb", "Tap jump while touching it to jump again (kicks the ship up)"],
	["b", "Blue orb", "Tap jump while touching it to flip gravity. Give them a ceiling to land on!"],
	["S", "Ship portal", "Turns you into the ship. Stack them for a taller portal"],
	["W", "Wave portal", "Turns you into the wave: hold to go up at 45 degrees, let go to go down"],
	["C", "Cube portal", "Turns you back into the cube. Stack them for a taller portal"],
	["U", "Flip portal", "Yellow: turns gravity upside down (any mode). Stack for a taller portal"],
	["N", "Normal portal", "Blue: makes gravity normal again (any mode). Stack for a taller portal"],
	["", "Eraser", "Removes whatever is in the square"],
]

var _tool := 0
var _rotation := 0  # quarter turns clockwise, for spikes and slopes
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
	camera.position = Vector2(maxf(Game.editor_scroll.x, MIN_CAMERA_X),
		clampf(Game.editor_scroll.y, CAMERA_TOP_Y, CAMERA_GROUND_Y))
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
	top_row.add_child(_make_button("⟳ Rotate (R)", _rotate))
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
	var group := ButtonGroup.new()
	var tool_row: HBoxContainer
	for i in TOOLS.size():
		if i == 0 or i == TOP_ROW_TOOLS:
			tool_row = HBoxContainer.new()
			tool_row.alignment = BoxContainer.ALIGNMENT_CENTER
			tool_row.add_theme_constant_override("separation", 8)
			bottom_col.add_child(tool_row)
		# Keys 1-9 and 0 pick the first ten tools; show the key on those.
		var label: String = TOOLS[i][1] if i >= 10 else "%d  %s" % [(i + 1) % 10, TOOLS[i][1]]
		var b := _make_button(label, _select_tool.bind(i))
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(118, 34)
		b.add_theme_font_size_override("font_size", 14)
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
	hint_label.text = "%s   ·   Left click: place   ·   Right click: erase   ·   A/D or wheel: sideways   ·   W/S or Shift+wheel: up/down" % TOOLS[index][2]
	queue_redraw()


## Turn spikes and slopes a quarter turn clockwise.
func _rotate() -> void:
	_rotation = (_rotation + 1) % 4
	queue_redraw()


## The letter the current tool places, with the current rotation.
func _tool_letter() -> String:
	var letter: String = TOOLS[_tool][0]
	if ROTATIONS.has(letter):
		var turns: Array = ROTATIONS[letter]
		return turns[_rotation % turns.size()]
	return letter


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
	Game.editor_scroll = camera.position
	Game.play_custom()


func _on_back() -> void:
	Game.editor_scroll = camera.position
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
		# Keys 1-9 pick tools 1-9, and 0 picks the 10th.
		var n: int = 9 if event.physical_keycode == KEY_0 else event.physical_keycode - KEY_1
		if n >= 0 and n < TOOLS.size():
			_select_tool(n)
		elif event.physical_keycode == KEY_ESCAPE:
			_on_back()
		elif event.physical_keycode == KEY_R:
			_rotate()
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if not event.pressed:
					return
				var step := 3 * TILE * (-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
				if event.shift_pressed:
					_scroll(Vector2(0, step))  # Shift + wheel: up and down
				else:
					_scroll(Vector2(step, 0))
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_paint_button = event.button_index
					_paint(_cell_at(make_input_local(event).position))
				elif event.button_index == _paint_button:
					_paint_button = MOUSE_BUTTON_NONE
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_scroll(-event.relative)
		elif _paint_button != MOUSE_BUTTON_NONE:
			_paint(_cell_at(make_input_local(event).position))


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if dir != Vector2.ZERO:
		var fast := 2.5 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
		_scroll(dir * SCROLL_SPEED * fast * delta)
	var cell := _cell_at(get_global_mouse_position())
	if cell != _hover:
		_hover = cell
		queue_redraw()


func _scroll(amount: Vector2) -> void:
	var max_x := Levels.START_X + MAX_COLUMNS * TILE
	camera.position.x = clampf(camera.position.x + amount.x, MIN_CAMERA_X, max_x)
	camera.position.y = clampf(camera.position.y + amount.y, CAMERA_TOP_Y, CAMERA_GROUND_Y)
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
	var letter := _tool_letter()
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
	var view_top := maxf(top, camera.position.y - 400.0)
	var view_bottom := minf(0.0, camera.position.y + 400.0)

	# Ground.
	draw_rect(Rect2(left, 0, right - left, 800), Levels.CUSTOM_LEVEL.ground)
	draw_rect(Rect2(left, 0, right - left, 4), OUTLINE)

	# Grid over the building area (only the part on screen).
	var first_col := maxi(0, floori((left - Levels.START_X) / TILE))
	var last_col := ceili((right - Levels.START_X) / TILE)
	var grid := Color(1, 1, 1, 0.07)
	var area_left := maxf(Levels.START_X, left)
	for c in range(first_col, last_col + 1):
		var x := Levels.START_X + c * TILE
		draw_line(Vector2(x, view_top), Vector2(x, view_bottom), grid if c % 4 else Color(1, 1, 1, 0.14))
	for r in range(floori(-view_bottom / TILE), ceili(-view_top / TILE) + 1):
		draw_line(Vector2(area_left, -r * TILE), Vector2(right, -r * TILE), grid if r % 4 else Color(1, 1, 1, 0.14))
	# Top of the building area.
	if top > camera.position.y - 400.0:
		_dashed(Vector2(area_left, top), Vector2(right, top), Color(1, 1, 1, 0.5))
		draw_string(font, Vector2(area_left + 8, top - 8), "Top of the level",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.6))
	# Height markers every 4 rows, so you can tell how high you are.
	for r in range(4, ROWS + 1, 4):
		var y := -r * TILE
		if y > view_top and y < view_bottom:
			draw_string(font, Vector2(area_left + 6, y + 18), str(r), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				Color(1, 1, 1, 0.35))
	_draw_ship_lanes(left, right)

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
		draw_rect(Rect2(finish_x - 6, view_top - 40, 12, -view_top + 40), Color(0.4, 1, 0.5, 0.9))
		draw_string(font, Vector2(finish_x + 12, -20), "Finish", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.5, 1, 0.6))

	# Preview of what a click would do.
	if _hover.x >= 0:
		var letter := _tool_letter()
		var rect := _cell_rect(_hover)
		if letter == "":
			draw_rect(rect, Color(1, 0.3, 0.3, 0.9), false, 3.0)
		else:
			_draw_piece(_hover, letter, 0.45)
			draw_rect(rect, Color(1, 1, 1, 0.5), false, 2.0)


## Shows where each ship / wave lane's roof and floor will be: from a ship or wave portal
## until the mode changes again (or the finish), the same way the game works it out.
func _draw_ship_lanes(left: float, right: float) -> void:
	# Each stack of portal squares is one portal: [column, centre y, mode it gives].
	var portals := []
	for cell: Vector2i in Game.custom_cells:
		var letter: String = Game.custom_cells[cell]
		if letter not in ["S", "C", "W"] or Game.custom_cells.get(cell + Vector2i(0, 1), "") == letter:
			continue  # only start from the top square of each stack
		var n := 1
		while Game.custom_cells.get(cell - Vector2i(0, n), "") == letter:
			n += 1
		var top_y := -(cell.y + 1) * TILE
		portals.append([cell.x, top_y + n * TILE / 2.0, Portal.mode_for_letter(letter)])
	portals.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	var mode := 0  # starts as the cube
	var lane := Vector2.ZERO
	var start_x := 0.0
	var finish_x := Levels.START_X + _level_width() * TILE
	for p in portals + [[-1, 0.0, -1]]:  # the extra entry closes a lane at the finish
		var new_mode: int = p[2]
		if new_mode == mode:
			continue  # same mode: the game ignores this portal
		var x: float = finish_x if p[0] < 0 else Levels.START_X + p[0] * TILE + TILE / 2.0
		if mode != 0:
			_draw_lane(mode, lane, maxf(start_x, left), minf(x, right))
		mode = new_mode
		if mode > 0:
			lane = PlayerScript.lane_for_portal(p[1])
			start_x = x


func _draw_lane(mode: int, lane: Vector2, a: float, b: float) -> void:
	if a >= b:
		return
	var color := Color(Portal.color_for_mode(mode), 0.85)
	_dashed(Vector2(a, lane.x), Vector2(b, lane.x), color, 4.0)
	if lane.y < 0.0:
		_dashed(Vector2(a, lane.y), Vector2(b, lane.y), color, 4.0)
	draw_string(font, Vector2(a + 8, lane.x + 20), "Ship roof" if mode == 1 else "Wave roof",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Levels.START_X + cell.x * TILE, -(cell.y + 1) * TILE, TILE, TILE)


func _draw_piece(cell: Vector2i, letter: String, alpha: float) -> void:
	var r := _cell_rect(cell)
	match letter:
		"#":
			draw_rect(r, Color(OUTLINE, alpha))
			draw_rect(r.grow(-3), Color(_block_color.darkened(0.55), alpha))
			draw_rect(r.grow(-16), Color(_block_color, alpha))
		"^", "v", ">", "<":
			# Drawn pointing up, then turned to face the right way.
			var angle: float = SPIKE_ANGLES[letter]
			var c := r.get_center()
			var outer := PackedVector2Array([Vector2(-32, 32), Vector2(0, -32), Vector2(32, 32)])
			var inner := PackedVector2Array([Vector2(-25, 29), Vector2(0, -21), Vector2(25, 29)])
			for i in 3:
				outer[i] = c + outer[i].rotated(angle)
				inner[i] = c + inner[i].rotated(angle)
			draw_colored_polygon(outer, Color(OUTLINE, alpha))
			draw_colored_polygon(inner, Color(SPIKE_FILL, alpha))
		"/", "\\", "7", "F":
			SlopesScript.draw_slope(self, [r.position.x, r.position.y, letter], _block_color, alpha)
		"o", "b":
			var color := Orb.YELLOW if letter == "o" else Orb.BLUE
			var c := r.get_center()
			draw_circle(c, 34.0, Color(color, 0.18 * alpha))
			draw_arc(c, 26.0, 0, TAU, 32, Color(color.darkened(0.5), alpha), 10.0)
			draw_arc(c, 26.0, 0, TAU, 32, Color(color, alpha), 6.0)
			draw_circle(c, 15.0, Color(color.lightened(0.5), 0.9 * alpha))
			if letter == "b":
				var dark := Color(color.darkened(0.6), alpha)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -3), c + Vector2(0, -11), c + Vector2(6, -3)]), dark)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 3), c + Vector2(0, 11), c + Vector2(6, 3)]), dark)
		"j", "J", "g", "G":
			Pad.draw_pad(self, letter, r.position, alpha)
		"S", "C", "W", "U", "N":
			# Each square is drawn as a slice of the gate, so stacked squares join up.
			var color := Portal.color_for_letter(letter)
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


func _dashed(a: Vector2, b: Vector2, color: Color, width := 2.0) -> void:
	var x := a.x - fposmod(a.x, 32.0)
	while x < b.x:
		draw_line(Vector2(maxf(x, a.x), a.y), Vector2(minf(x + 18, b.x), a.y), color, width)
		x += 32.0
