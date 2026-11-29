extends CharacterBody2D
## The cube. Runs right on its own; jump with Space / Up / W / left click.
## Holding jump keeps bouncing as soon as you land.

signal died

const SPEED := 600.0
const GRAVITY := 4200.0
const JUMP_VELOCITY := -1200.0

var is_dead := false
var _active := true
var _spin_speed := 0.0

@onready var visual: Node2D = $Visual
@onready var explosion: CPUParticles2D = $Explosion


func _ready() -> void:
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

	# Running face-first into something solid also kills you.
	if is_on_wall():
		die()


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
