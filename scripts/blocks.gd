extends StaticBody2D
## Solid blocks you can land on. main.gd adds them from the level rows.
## Blocks are on their own physics layer (BLOCK_LAYER) so the wave can fly through their
## edges: it only crashes when its small inner hitbox touches one (see player.gd).

const TILE := 64.0
## Physics layer bit for blocks (the ground is on layer 1).
const BLOCK_LAYER := 2

var color := Color(0.35, 0.55, 1.0)
## Collision rectangles, one per horizontal run of blocks (used by the level checker too).
var rects: Array[Rect2] = []
## The same rectangles looked up by column (floor(x / 64)), for quick nearby checks.
var cols := {}
var _tiles: Array[Vector2] = []


func _ready() -> void:
	collision_layer = BLOCK_LAYER


## Adds `count` blocks in a row starting at `top_left`, as one smooth collision shape
## (separate shapes side by side would make the cube snag on the seams).
func add_run(top_left: Vector2, count: int) -> void:
	var rect := Rect2(top_left, Vector2(TILE * count, TILE))
	rects.append(rect)
	for c in range(floori(rect.position.x / TILE), floori((rect.end.x - 0.01) / TILE) + 1):
		cols.get_or_add(c, []).append(rect)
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
