extends Area2D
## A tall glowing gate. Passing through it either switches the player's mode:
##   pink = ship ("S" in level text), cyan = wave ("W"), green = back to cube ("C")
## or sets gravity, whatever the mode:
##   yellow = upside down ("U"), blue = normal ("N") (nothing happens if it already is).
## Placed by main.gd.

const SHIP_COLOR := Color(1, 0.35, 0.8)
const CUBE_COLOR := Color(0.3, 1, 0.55)
const WAVE_COLOR := Color(0.25, 0.9, 1)
const FLIP_COLOR := Color(1, 0.85, 0.2)
const NORMAL_COLOR := Color(0.3, 0.5, 1)
const WIDTH := 36.0

## Which mode it gives you: player.gd's MODE_CUBE (0), MODE_SHIP (1) or MODE_WAVE (2).
var to_mode := 1
## For gravity portals: 1 = normal, -1 = upside down. 0 = it's a mode portal.
var sets_gravity := 0
## Height of the gate in pixels (set before adding it to the scene).
var height := 192.0

var _time := 0.0


## The level-text letters for portals.
static func is_portal_letter(letter: String) -> bool:
	return letter in ["S", "C", "W", "U", "N"]


static func mode_for_letter(letter: String) -> int:
	return {"C": 0, "S": 1, "W": 2}.get(letter, 0)


static func gravity_for_letter(letter: String) -> int:
	return {"N": 1, "U": -1}.get(letter, 0)


static func color_for_mode(m: int) -> Color:
	return [CUBE_COLOR, SHIP_COLOR, WAVE_COLOR][m]


static func color_for_letter(letter: String) -> Color:
	match letter:
		"U":
			return FLIP_COLOR
		"N":
			return NORMAL_COLOR
	return color_for_mode(mode_for_letter(letter))


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(WIDTH, height)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	# Gravity portals are checked by the player itself each frame (see player.gd).
	if sets_gravity == 0 and body.has_method("set_mode"):
		body.set_mode(to_mode, global_position.y)


## The gate's area in world space.
func rect() -> Rect2:
	return Rect2(position - Vector2(WIDTH, height) / 2.0, Vector2(WIDTH, height))


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var color := color_for_mode(to_mode)
	if sets_gravity == 1:
		color = NORMAL_COLOR
	elif sets_gravity == -1:
		color = FLIP_COLOR
	var rx := 24.0
	var ry := height / 2.0
	var ring := PackedVector2Array()
	for i in 41:
		var a := i * TAU / 40.0
		ring.append(Vector2(cos(a) * rx, sin(a) * ry))

	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	draw_colored_polygon(ring, Color(color, 0.15 + 0.1 * pulse))
	draw_polyline(ring, color.darkened(0.5), 14.0)
	draw_polyline(ring, color, 7.0)
	draw_polyline(ring, color.lightened(0.6), 2.0)

	# Sparks running around the rim.
	for k in 5:
		var a := _time * 2.5 + k * TAU / 5.0
		draw_circle(Vector2(cos(a) * rx, sin(a) * ry), 4.0, Color(1, 1, 1, 0.9))

	# Arrows: through the gate for mode portals, the way gravity will pull for gravity ones.
	var arrow_color := Color(1, 1, 1, 0.55 + 0.3 * pulse)
	for y in [-ry * 0.45, 0.0, ry * 0.45]:
		if sets_gravity == 0:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-6, y - 9), Vector2(8, y), Vector2(-6, y + 9)]), arrow_color)
		else:
			var d := 8.0 * sets_gravity  # down for normal, up for upside down
			draw_colored_polygon(PackedVector2Array([
				Vector2(-9, y - d), Vector2(0, y + d), Vector2(9, y - d)]), arrow_color)
