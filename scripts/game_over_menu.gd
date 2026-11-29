extends CanvasLayer
## Pop-up shown when you crash or finish a level.
## The main button (Restart / Next level) also triggers on R or Enter.

signal primary_pressed
signal back_pressed

@onready var title_label: Label = $Center/Panel/Margin/VBox/Title
@onready var subtitle_label: Label = $Center/Panel/Margin/VBox/Subtitle
@onready var primary_button: Button = $Center/Panel/Margin/VBox/PrimaryButton
@onready var back_button: Button = $Center/Panel/Margin/VBox/BackButton


func _ready() -> void:
	hide()
	primary_button.pressed.connect(primary_pressed.emit)
	back_button.pressed.connect(back_pressed.emit)


func open(title: String, subtitle: String, primary_text: String) -> void:
	title_label.text = title
	subtitle_label.text = subtitle
	primary_button.text = primary_text
	show()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		primary_pressed.emit()
