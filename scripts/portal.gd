extends Area2D
## A tall glowing gate. Passing through it switches the player's mode:
## pink = ship ("S" in level text), cyan = wave ("W"), green = back to cube ("C").
## Placed by main.gd.

const SHIP_COLOR := Color(1, 0.35, 0.8)
const CUBE_COLOR := Color(0.3, 1, 0.55)
const WAVE_COLOR := Color(0.25, 0.9, 1)
const WIDTH := 36.0

## Which mode it gives you: player.gd's MODE_CUBE (0), MODE_SHIP (1) or MODE_WAVE (2).
var to_mode := 1
## Height of the gate in pixels (set before adding it to the scene).
var height := 192.0

var _time := 0.0


## The level-text letter for each mode.
static func mode_for_letter(letter: String) -> int:
	return {"C": 0, "S": 1, "W": 2}.get(letter, 0)


static func color_for_mode(m: int) -> Color:
	return [CUBE_COLOR, SHIP_COLOR, WAVE_COLOR][m]


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(WIDTH, height)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_mode"):
		body.set_mode(to_mode, global_position.y)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var color := color_for_mode(to_mode)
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

	# Arrows pointing through the gate.
	for y in [-ry * 0.45, 0.0, ry * 0.45]:
		draw_colored_polygon(PackedVector2Array([
			Vector2(-6, y - 9), Vector2(8, y), Vector2(-6, y + 9)]), Color(1, 1, 1, 0.55 + 0.3 * pulse))
