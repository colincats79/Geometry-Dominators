extends SceneTree
## Autopilot that plays every level in the real game to prove each one can be beaten.
## It predicts the cube's motion with a small copy of the physics and, whenever a jump
## is needed, jumps in the middle of the safe window. Your saved progress is not touched.
##
## Run from the project folder:
##   Godot_console.exe --headless --path . --fixed-fps 60 --script res://tools/verify_levels.gd

const Levels := preload("res://scripts/levels.gd")
const DT := 1.0 / 60.0
const HALF := 32.0
const HORIZON := 150  # frames to look ahead (2.5 s)
const GROUND := Rect2(-100000, 0, 1000000, 800)

# Read from player.gd once the game is running (it uses the Game autoload).
var speed: float
var gravity: float
var jump_v: float
var corner: float

var main: Node = null
var player: CharacterBody2D = null
var level_index := 0
var level_frame := 0
var scheduled_frame := -1
var failures := 0
var finish_x := 0.0
var rect_cols := {}
var tri_cols := {}
var memo := {}
var game: Node


func _initialize() -> void:
	game = root.get_node("Game")
	game.save_enabled = false
	var player_script: GDScript = load("res://scripts/player.gd")
	speed = player_script.SPEED
	gravity = player_script.GRAVITY
	jump_v = player_script.JUMP_VELOCITY
	corner = player_script.CORNER_FORGIVENESS
	_load_level(0)


func _load_level(i: int) -> void:
	level_index = i
	game.current_level = i
	game.attempt = 1
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child.call_deferred(main)
	player = null
	level_frame = 0
	scheduled_frame = -1


func _physics_process(_delta: float) -> bool:
	if main == null or not main.is_node_ready():
		return false
	if player == null:
		_collect_geometry()
	level_frame += 1

	var menu: CanvasLayer = main.get_node("GameOverMenu")
	var timed_out := level_frame > 60 * 90
	if menu.visible or timed_out:
		var title: String = menu.get_node("Center/Panel/Margin/VBox/Title").text
		var ok := menu.visible and title == "Level complete!"
		if not ok:
			failures += 1
		print("Level %d %-12s %s  (x=%d, %.1fs)" % [level_index + 1, Levels.LEVELS[level_index].name,
			"PASS" if ok else "FAIL: " + ("timeout" if timed_out else title), player.position.x, level_frame / 60.0])
		Input.action_release("jump")
		main.queue_free()
		main = null
		if level_index + 1 < Levels.LEVELS.size():
			_load_level(level_index + 1)
			return false
		print("ALL LEVELS BEATABLE" if failures == 0 else "%d LEVEL(S) FAILED" % failures)
		return true

	_drive()
	return false


func _collect_geometry() -> void:
	player = main.get_node("Player")
	rect_cols.clear()
	tri_cols.clear()
	for r: Rect2 in main.get_node("Blocks").rects:
		for c in range(floori(r.position.x / 64.0), floori((r.end.x - 0.01) / 64.0) + 1):
			rect_cols.get_or_add(c, []).append(r)
	for spike in main.get_node("Spikes").get_children():
		var poly: PackedVector2Array = spike.transform * spike.get_node("CollisionPolygon2D").polygon
		var min_x := INF
		var max_x := -INF
		for p in poly:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
		for c in range(floori(min_x / 64.0), floori(max_x / 64.0) + 1):
			tri_cols.get_or_add(c, []).append(poly)
	finish_x = main.get_node("Finish").position.x


# --- Deciding when to jump -----------------------------------------------------

func _drive() -> void:
	var s := [player.position.x, player.position.y, player.velocity.y, player.is_on_floor()]
	if player.is_dead or not s[3]:
		Input.action_release("jump")
		return
	if scheduled_frame >= 0:
		if level_frame >= scheduled_frame:
			scheduled_frame = -1
			Input.action_press("jump")
		else:
			Input.action_release("jump")
		return

	Input.action_release("jump")
	if not _survives(_step(s, true), HORIZON):
		return  # jumping now would be fatal: keep running

	# Jumping now works. How many more frames would it still work?
	var waiting := s
	var window := 1
	while window < 40:
		waiting = _step(waiting, false)
		if waiting.is_empty() or not waiting[3]:
			break
		if not _survives(_step(waiting, true), HORIZON - window):
			break
		window += 1
	# Could we skip this window entirely and still live?
	if not waiting.is_empty() and _survives(waiting, HORIZON - window):
		return
	var delay := window / 2
	if delay == 0:
		Input.action_press("jump")
	else:
		scheduled_frame = level_frame + delay


## Is there any sequence of jumps from state `s` that stays alive for `frames` frames?
func _survives(s: Array, frames: int) -> bool:
	memo.clear()
	return _search(s, frames)


func _search(s: Array, frames: int) -> bool:
	var st := s
	var f := frames
	while true:
		if st.is_empty():
			return false
		if f <= 0 or st[0] >= finish_x:
			return true
		if st[3]:
			var key := Vector2i(roundi(st[0]), roundi(st[1]))
			if memo.has(key):
				return false
			if _search(_step(st, false), f - 1) or _search(_step(st, true), f - 1):
				return true
			memo[key] = true
			return false
		st = _step(st, false)
		f -= 1
	return false


# --- Copy of the cube's physics --------------------------------------------------

## One physics frame. State is [x, y, velocity_y, on_floor]; returns [] if the cube dies.
func _step(s: Array, jump: bool) -> Array:
	var x: float = s[0]
	var y: float = s[1]
	var vy: float = s[2] + gravity * DT
	if s[3] and jump:
		vy = jump_v
	var dx := speed * DT
	var dy := vy * DT
	var on_floor := false

	for _i in 3:
		if dx == 0.0 and dy == 0.0:
			break
		var best_t := 2.0
		var best_hit := 0  # 1 wall, 2 floor, 3 ceiling
		var best_rect := Rect2()
		var cands: Array = _rects_near(x - HALF - 2.0, x + dx + HALF + 2.0)
		cands.append(GROUND)
		for r: Rect2 in cands:
			var l := r.position.x - HALF
			var rr := r.end.x + HALF
			var top := r.position.y - HALF
			var bot := r.end.y + HALF
			var tx0: float
			var tx1: float
			if dx > 0.0:
				tx0 = (l - x) / dx
				tx1 = (rr - x) / dx
			elif x > l and x < rr:
				tx0 = -INF
				tx1 = INF
			else:
				continue
			var ty0: float
			var ty1: float
			if dy > 0.0:
				ty0 = (top - y) / dy
				ty1 = (bot - y) / dy
			elif dy < 0.0:
				ty0 = (bot - y) / dy
				ty1 = (top - y) / dy
			elif y > top and y < bot:
				ty0 = -INF
				ty1 = INF
			else:
				continue
			var t_in := maxf(tx0, ty0)
			var t_out := minf(tx1, ty1)
			if t_in >= t_out or t_in < -0.0001 or t_in > 1.0 or t_in >= best_t:
				continue
			best_t = t_in
			best_rect = r
			if tx0 > ty0:
				best_hit = 1
			else:
				best_hit = 2 if dy > 0.0 else 3
		if best_hit == 0:
			x += dx
			y += dy
			break
		x += dx * best_t
		y += dy * best_t
		if best_hit == 1:
			# The game slides down the wall for the rest of the frame, then checks
			# whether only the corner was clipped.
			var slid_y := y + dy * (1.0 - best_t)
			if slid_y + HALF - best_rect.position.y <= corner:
				x += 4.0
				y = best_rect.position.y - HALF
				vy = 0.0
				on_floor = false
				break
			return []  # ran into the side of a block
		if best_hit == 2:
			on_floor = true
		vy = 0.0
		dx *= 1.0 - best_t
		dy = 0.0

	var cube := PackedVector2Array([
		Vector2(x - HALF, y - HALF), Vector2(x + HALF, y - HALF),
		Vector2(x + HALF, y + HALF), Vector2(x - HALF, y + HALF)])
	for c in range(floori((x - HALF) / 64.0), floori((x + HALF) / 64.0) + 1):
		for tri: PackedVector2Array in tri_cols.get(c, []):
			if not Geometry2D.intersect_polygons(cube, tri).is_empty():
				return []
	return [x, y, vy, on_floor]


func _rects_near(x0: float, x1: float) -> Array:
	var out := []
	for c in range(floori(x0 / 64.0), floori(x1 / 64.0) + 1):
		out.append_array(rect_cols.get(c, []))
	return out
