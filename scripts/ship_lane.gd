extends Node2D
## Draws the ship lane's roof and floor from where you entered the ship to where you
## turned back into a cube. main.gd tells it when those happen.

const LINE := Color(1, 0.5, 0.9)
const SHADE := Color(0, 0, 0, 0.35)
const BAND := 800.0  # how far the shading reaches outside the lane

var camera: Camera2D
var _segments := []  # [start_x, end_x (INF while flying), top, bottom]


func start(x: float, top: float, bottom: float) -> void:
	_segments.append([x, INF, top, bottom])


func stop(x: float) -> void:
	if not _segments.is_empty() and _segments[-1][1] == INF:
		_segments[-1][1] = x


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var left := camera.position.x - 700.0
	var right := camera.position.x + 700.0
	for seg in _segments:
		var a := maxf(seg[0], left)
		var b := minf(seg[1], right)
		if a >= b:
			continue
		var top: float = seg[2]
		var bottom: float = seg[3]
		draw_rect(Rect2(a, top - BAND, b - a, BAND), SHADE)
		draw_rect(Rect2(a, top - 4, b - a, 4), LINE)
		if bottom < 0.0:  # a lane resting on the ground just uses the ground
			draw_rect(Rect2(a, bottom, b - a, minf(BAND, -bottom)), SHADE)
			draw_rect(Rect2(a, bottom, b - a, 4), LINE)
