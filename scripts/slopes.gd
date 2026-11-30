extends Node2D
## Holds and draws the level's slope tiles (half blocks cut along the diagonal).
## main.gd adds them from the level text; the player (and tools/verify_levels.gd) read
## `cols` to run along them. See player.gd's resolve_slopes for how they behave.

const PlayerScript := preload("res://scripts/player.gd")
const TILE := 64.0

var color := Color(0.35, 0.55, 1.0)
## Every tile, as [left x, top y, letter].
var tiles := []
## The same tiles looked up by column (floor(x / 64)); a tile sits in two columns
## because the level starts half a column in.
var cols := {}


func add(x0: float, top_y: float, letter: String) -> void:
	var t := [x0, top_y, letter]
	tiles.append(t)
	for c in range(floori(x0 / TILE), floori((x0 + TILE - 0.01) / TILE) + 1):
		cols.get_or_add(c, []).append(t)
	queue_redraw()


func _draw() -> void:
	for t in tiles:
		draw_slope(self, t, color, 1.0)


## Draws one slope tile like a block: white edge, dark fill, coloured middle.
## (Also used by the level maker.)
static func draw_slope(canvas: CanvasItem, t: Array, block_color: Color, alpha: float) -> void:
	var poly := PlayerScript.slope_polygon(t)
	canvas.draw_colored_polygon(poly, Color(0.95, 0.95, 1.0, alpha))
	for inset in [[3.0, block_color.darkened(0.55)], [12.0, block_color]]:
		# The same triangle moved in evenly from every edge.
		for inner in Geometry2D.offset_polygon(poly, -inset[0], Geometry2D.JOIN_MITER):
			canvas.draw_colored_polygon(inner, Color(inset[1], alpha))
