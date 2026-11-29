extends CanvasLayer
## Pop-up shown when you crash (or finish). Restart with the button, R, or Enter.

signal restart_requested

@onready var title_label: Label = $Center/Panel/Margin/VBox/Title
@onready var subtitle_label: Label = $Center/Panel/Margin/VBox/Subtitle
@onready var restart_button: Button = $Center/Panel/Margin/VBox/RestartButton


func _ready() -> void:
	hide()
	restart_button.pressed.connect(_request_restart)


func open(title: String, subtitle: String, button_text := "Restart") -> void:
	title_label.text = title
	subtitle_label.text = subtitle
	restart_button.text = button_text
	show()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("restart"):
		_request_restart()


func _request_restart() -> void:
	restart_requested.emit()
