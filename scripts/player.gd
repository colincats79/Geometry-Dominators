extends CharacterBody2D
## The player. Runs right on its own and has two modes:
##   Cube: jump with Space / Up / W / left click. Holding jump keeps bouncing as you land.
##   Ship: hold jump to fly up, let go to fall. Touching floors and ceilings is fine.
## Portals in the level switch between the two (see portal.gd).

signal died

const Skins := preload("res://scripts/skins.gd")

const MODE_CUBE := 0
const MODE_SHIP := 1

const SPEED := 600.0
## How high the jump goes (pixels at the peak). Lower = flatter arc.
## Must stay above ~110 or 2-block-high platforms become unreachable.
const JUMP_HEIGHT := 135.0
## How far one jump travels on flat ground (pixels). Levels are designed around this.
const JUMP_DISTANCE := 343.0
## Gravity and jump speed are worked out from the two numbers above.
const AIR_TIME := JUMP_DISTANCE / SPEED
const JUMP_VELOCITY := -4.0 * JUMP_HEIGHT / AIR_TIME
const GRAVITY := 8.0 * JUMP_HEIGHT / (AIR_TIME * AIR_TIME)
## If you hit a block's side this close to its top corner (or, in the ship, its bottom
## corner), you get bumped past the corner instead of crashing.
const CORNER_FORGIVENESS := 20.0

## Ship handling (px/s²): how hard it pushes up while you hold, and how hard it sinks
## when you let go. Lift is stronger than fall so the ship feels light.
const SHIP_LIFT := 2600.0
const SHIP_FALL := 1700.0
## Extra push while turning around (e.g. holding while still falling), so the ship
## starts climbing almost the moment you click instead of gliding flat first.
const SHIP_TURN_BOOST := 2.0
## Top speeds going up and going down (px/s).
const SHIP_MAX_RISE := 520.0
const SHIP_MAX_FALL := 440.0
## The ship can't fly higher than this (8 tiles up), so it never leaves the screen.
const SHIP_TOP := -8 * 64.0 + 32.0

## How many physics frames the trail behind the player lasts.
const TRAIL_LENGTH := 14
## Where the ship's trail comes out (its exhaust), relative to the ship's center.
const SHIP_EXHAUST := Vector2(-38, 11)

var mode := MODE_CUBE
var is_dead := false
var _active := true
var _spin_speed := 0.0
var _trail: Line2D

@onready var visual: Node2D = $Visual
@onready var explosion: CPUParticles2D = $Explosion


func _ready() -> void:
	visual.skin = Game.selected_skin
	explosion.color = Skins.SKINS[Game.selected_skin].body
	# Spin exactly half a turn per jump: air time = 2 * |v| / g.
	_spin_speed = PI / (2.0 * -JUMP_VELOCITY / GRAVITY)
	_make_trail()


func _make_trail() -> void:
	var skin: Dictionary = Skins.SKINS[Game.selected_skin]
	_trail = Line2D.new()
	_trail.top_level = true  # points are in world space, so the trail stays behind
	_trail.z_index = -1  # drawn under the player
	_trail.width = 22.0
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	# Thin and see-through at the old end, full width at the player.
	var taper := Curve.new()
	taper.add_point(Vector2(0, 0.15))
	taper.add_point(Vector2(1, 1))
	_trail.width_curve = taper
	var fade := Gradient.new()
	fade.set_color(0, Color(skin.detail, 0.0))
	fade.set_color(1, Color(skin.body.lightened(0.25), 0.8))
	_trail.gradient = fade
	add_child(_trail)


func _update_trail() -> void:
	var source := global_position
	if mode == MODE_SHIP:
		source += SHIP_EXHAUST.rotated(visual.rotation)
	_trail.add_point(source)
	while _trail.get_point_count() > TRAIL_LENGTH:
		_trail.remove_point(0)


## Switch between cube and ship (called by portals).
func set_mode(new_mode: int) -> void:
	if new_mode == mode or is_dead:
		return
	mode = new_mode
	_trail.clear_points()  # start fresh from the new shape's exhaust / center
	visual.ship = mode == MODE_SHIP
	visual.rotation = 0.0
	if mode == MODE_SHIP:
		velocity.y *= 0.5  # soften a jump that's still going when you enter


func _physics_process(delta: float) -> void:
	if not _active:
		return

	velocity.x = SPEED
	var holding := Input.is_action_pressed("jump")
	if mode == MODE_SHIP:
		velocity.y = ship_velocity(velocity.y, holding, delta)
	else:
		velocity.y += GRAVITY * delta
		if is_on_floor() and holding:
			velocity.y = JUMP_VELOCITY

	move_and_slide()

	if mode == MODE_SHIP and position.y < SHIP_TOP:
		# Invisible ceiling for levels without one (built-in levels never reach it).
		position.y = SHIP_TOP
		velocity.y = maxf(velocity.y, 0.0)

	if mode == MODE_SHIP:
		# Nose follows the direction of travel.
		var tilt := atan2(velocity.y, SPEED) * 0.8
		visual.rotation = lerp_angle(visual.rotation, tilt, 0.35)
	elif is_on_floor():
		# Settle onto the nearest flat side.
		var target := snappedf(visual.rotation, PI / 2.0)
		visual.rotation = lerp_angle(visual.rotation, target, 0.5)
	else:
		visual.rotation = wrapf(visual.rotation + _spin_speed * delta, -PI, PI)

	# Running face-first into something solid kills you, unless you only clipped a corner.
	if is_on_wall() and not _try_corner_save():
		die()
		return
	_update_trail()


## The ship's new vertical speed after one frame (also used by tools/verify_levels.gd).
static func ship_velocity(vy: float, holding: bool, delta: float) -> float:
	var accel := -SHIP_LIFT if holding else SHIP_FALL
	if (holding and vy > 0.0) or (not holding and vy < 0.0):
		accel *= SHIP_TURN_BOOST
	return clampf(vy + accel * delta, -SHIP_MAX_RISE, SHIP_MAX_FALL)


## If we just caught a block's corner, pop past it. Returns false if it's a real wall hit.
## The cube can only be bumped up; the ship can also be bumped down under a corner.
func _try_corner_save() -> bool:
	if _corner_hop(-1.0):
		return true
	return mode == MODE_SHIP and _corner_hop(1.0)


func _corner_hop(dir: float) -> bool:
	var shift := Vector2(0, dir * CORNER_FORGIVENESS)
	if test_move(global_transform, shift):
		return false  # no room to move that way
	if test_move(global_transform.translated(shift), Vector2(4, 0)):
		return false  # still blocked after moving: we hit the wall square on
	global_position += shift + Vector2(4, 0)
	move_and_collide(Vector2(0, -dir * (CORNER_FORGIVENESS + 2)))  # settle against the block
	velocity.y = 0.0
	return true


func die() -> void:
	if is_dead:
		return
	is_dead = true
	_active = false
	velocity = Vector2.ZERO
	visual.hide()
	_trail.hide()
	explosion.emitting = true
	print("Player crashed at x=%d" % position.x)
	died.emit()


## Stop moving without dying (used at the finish line).
func stop() -> void:
	_active = false
	velocity = Vector2.ZERO
