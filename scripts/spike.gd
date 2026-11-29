extends Area2D
## A deadly spike. Its origin is the middle of its base, so place it on the ground line.


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("die"):
		body.die()
