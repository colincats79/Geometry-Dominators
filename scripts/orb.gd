extends Area2D
## A floating ring. Tap jump while touching it:
##   yellow ("o" in level text) = jump again in mid-air (the ship gets kicked upward),
##   blue   ("b")               = flip gravity.
## Each orb works once per attempt. Placed by main.gd.

const YELLOW := Color(1, 0.85, 0.2)
const BLUE := Color(0.3, 0.7, 1)
## Touch radius. A bit bigger than the drawn ring so it feels fair.
const RADIUS := 36.0

## "o" (yellow) or "b" (blue).
var kind := "o"
var used := false

var _time := 0.0
var _pop := 0.0  # 0..1 animation after being used


func _ready() -> void:
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body.bind(true))
	body_exited.connect(_on_body.bind(false))


func _on_body(body: Node2D, touching: bool) -> void:
	if body.has_method("touch_orb"):
		body.touch_orb(self, touching)


func use() -> void:
	used = true


func _process(delta: float) -> void:
	_time += delta
	if used:
		_pop = minf(1.0, _pop + delta * 3.0)
	queue_redraw()


func _draw() -> void:
	var color := YELLOW if kind == "o" else BLUE
	var pulse := 0.5 + 0.5 * sin(_time * 6.0)
	if used:
		# Burst outward and fade.
		var a := 1.0 - _pop
		draw_arc(Vector2.ZERO, 28.0 + 30.0 * _pop, 0, TAU, 32, Color(color, a), 4.0)
		draw_circle(Vector2.ZERO, 14.0 * a, Color(1, 1, 1, a * 0.6))
		return
	draw_circle(Vector2.ZERO, 34.0 + 3.0 * pulse, Color(color, 0.18))
	draw_arc(Vector2.ZERO, 26.0, 0, TAU, 32, color.darkened(0.5), 10.0)
	draw_arc(Vector2.ZERO, 26.0, 0, TAU, 32, color, 6.0)
	draw_circle(Vector2.ZERO, 15.0, Color(color.lightened(0.5), 0.9))
	draw_circle(Vector2(-5, -5), 5.0, Color(1, 1, 1, 0.8))
	if kind == "b":
		# Up/down arrows: this one flips gravity.
		var c := color.darkened(0.6)
		draw_colored_polygon(PackedVector2Array([Vector2(-6, -3), Vector2(0, -11), Vector2(6, -3)]), c)
		draw_colored_polygon(PackedVector2Array([Vector2(-6, 3), Vector2(0, 11), Vector2(6, 3)]), c)
