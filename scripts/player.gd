extends CharacterBody2D
## The cube. Runs right on its own; jump with Space / Up / W / left click.
## Holding jump keeps bouncing as soon as you land.

signal died

const Skins := preload("res://scripts/skins.gd")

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
## If you hit a block's side with your bottom edge this close to its top,
## you get bumped up onto the block instead of crashing.
const CORNER_FORGIVENESS := 20.0

var is_dead := false
var _active := true
var _spin_speed := 0.0

@onready var visual: Node2D = $Visual
@onready var explosion: CPUParticles2D = $Explosion


func _ready() -> void:
	visual.skin = Game.selected_skin
	explosion.color = Skins.SKINS[Game.selected_skin].body
	# Spin exactly half a turn per jump: air time = 2 * |v| / g.
	_spin_speed = PI / (2.0 * -JUMP_VELOCITY / GRAVITY)


func _physics_process(delta: float) -> void:
	if not _active:
		return

	velocity.x = SPEED
	velocity.y += GRAVITY * delta
	if is_on_floor() and Input.is_action_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	move_and_slide()

	if is_on_floor():
		# Settle onto the nearest flat side.
		var target := snappedf(visual.rotation, PI / 2.0)
		visual.rotation = lerp_angle(visual.rotation, target, 0.5)
	else:
		visual.rotation = wrapf(visual.rotation + _spin_speed * delta, -PI, PI)

	# Running face-first into something solid kills you, unless you only clipped the corner.
	if is_on_wall() and not _try_corner_save():
		die()


## If the cube just caught the top corner of a block, pop it up onto the block.
## Returns false if it's a real wall hit.
func _try_corner_save() -> bool:
	var lift := Vector2(0, -CORNER_FORGIVENESS)
	if test_move(global_transform, lift):
		return false  # no room above
	if test_move(global_transform.translated(lift), Vector2(4, 0)):
		return false  # still blocked when raised: we hit the wall too low
	global_position += lift + Vector2(4, 0)
	move_and_collide(Vector2(0, CORNER_FORGIVENESS + 2))  # settle onto the top
	velocity.y = 0.0
	return true


func die() -> void:
	if is_dead:
		return
	is_dead = true
	_active = false
	velocity = Vector2.ZERO
	visual.hide()
	explosion.emitting = true
	print("Player crashed at x=%d" % position.x)
	died.emit()


## Stop moving without dying (used at the finish line).
func stop() -> void:
	_active = false
	velocity = Vector2.ZERO
