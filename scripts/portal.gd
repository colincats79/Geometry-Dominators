extends Area2D
## A tall glowing gate. Passing through it turns the player into a ship (pink gate)
## or back into a cube (green gate). Placed by main.gd from "S" / "C" in the level text.

const SHIP_COLOR := Color(1, 0.35, 0.8)
const CUBE_COLOR := Color(0.3, 1, 0.55)
const WIDTH := 36.0

## true = turns you into the ship, false = back into the cube.
var to_ship := true
## Height of the gate in pixels (set before adding it to the scene).
var height := 192.0

var _time := 0.0


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(WIDTH, height)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_mode"):
		body.set_mode(body.MODE_SHIP if to_ship else body.MODE_CUBE, global_position.y)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var color := SHIP_COLOR if to_ship else CUBE_COLOR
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
