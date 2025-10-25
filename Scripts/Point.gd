extends Area2D

signal point_clicked(index:int)
@export var index:int = -1

func _input_event(_vp, event, _shape_idx):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		print("[Point] click", index)
		point_clicked.emit(index)
