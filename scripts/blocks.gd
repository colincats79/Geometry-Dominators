extends StaticBody2D
## Solid blocks you can land on. main.gd adds them from the level rows.

const TILE := 64.0

var color := Color(0.35, 0.55, 1.0)
## Collision rectangles, one per horizontal run of blocks (used by the level checker too).
var rects: Array[Rect2] = []
var _tiles: Array[Vector2] = []


## Adds `count` blocks in a row starting at `top_left`, as one smooth collision shape
## (separate shapes side by side would make the cube snag on the seams).
func add_run(top_left: Vector2, count: int) -> void:
	var rect := Rect2(top_left, Vector2(TILE * count, TILE))
	rects.append(rect)
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = rect.get_center()
	add_child(collision)
	for i in count:
		_tiles.append(top_left + Vector2(TILE * i, 0))
	queue_redraw()


func _draw() -> void:
	var edge := Color(0.95, 0.95, 1.0)
	var dark := color.darkened(0.55)
	for t in _tiles:
		draw_rect(Rect2(t, Vector2(TILE, TILE)), edge)
		draw_rect(Rect2(t + Vector2(3, 3), Vector2(TILE - 6, TILE - 6)), dark)
		draw_rect(Rect2(t + Vector2(16, 16), Vector2(TILE - 32, TILE - 32)), color)
