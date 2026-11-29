extends Node2D
## Draws a 64x64 cube (centered on this node) in one of the skins from skins.gd.
## Used for the player and for the previews in the cube picker.

const Skins := preload("res://scripts/skins.gd")
const DARK := Color(0.08, 0.08, 0.12)

var skin := 0:
	set(value):
		skin = value
		queue_redraw()
## Draws the cube dimmed (for cubes you haven't unlocked yet).
var locked := false:
	set(value):
		locked = value
		queue_redraw()


func _draw() -> void:
	var s: Dictionary = Skins.SKINS[skin]
	var body: Color = s.body
	var detail: Color = s.detail
	if locked:
		body = body.darkened(0.75)
		detail = detail.darkened(0.75)

	draw_rect(Rect2(-32, -32, 64, 64), DARK)
	draw_rect(Rect2(-28, -28, 56, 56), body)

	match s.pattern:
		"square":
			draw_rect(Rect2(-16, -16, 32, 32), DARK)
			draw_rect(Rect2(-12, -12, 24, 24), detail)
		"face":
			draw_rect(Rect2(-16, -14, 9, 12), detail)
			draw_rect(Rect2(7, -14, 9, 12), detail)
			draw_rect(Rect2(-14, 8, 28, 6), detail)
		"diamond":
			draw_colored_polygon(_diamond(20), DARK)
			draw_colored_polygon(_diamond(14), detail)
		"stripes":
			for y in [-18, -4, 10]:
				draw_rect(Rect2(-28, y, 56, 8), detail)
		"ring":
			draw_circle(Vector2.ZERO, 18, DARK)
			draw_circle(Vector2.ZERO, 14, detail)
			draw_circle(Vector2.ZERO, 6, body)
		"cross":
			draw_rect(Rect2(-24, -24, 48, 48), detail, false, 3.0)
			draw_line(Vector2(-14, -14), Vector2(14, 14), detail, 7.0)
			draw_line(Vector2(14, -14), Vector2(-14, 14), detail, 7.0)
		"flame":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-18, 20), Vector2(-20, 0), Vector2(-10, 6), Vector2(-8, -20),
				Vector2(1, -4), Vector2(9, -18), Vector2(20, 2), Vector2(18, 20)]), detail)
			draw_rect(Rect2(-10, 6, 6, 8), DARK)
			draw_rect(Rect2(4, 6, 6, 8), DARK)

	if locked:
		# Simple padlock.
		draw_rect(Rect2(-12, -2, 24, 18), Color(0.85, 0.85, 0.9))
		draw_arc(Vector2(0, -4), 8, PI, TAU, 12, Color(0.85, 0.85, 0.9), 4.0)


func _diamond(r: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)])
