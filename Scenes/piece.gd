extends Sprite2D

const TEX_P1      := preload("res://Assets/player_one_piece.png")
const TEX_P2      := preload("res://Assets/player_two_piece.png")
const TEX_P1_SEL  := preload("res://Assets/player_one_piece_selected.png")
const TEX_P2_SEL  := preload("res://Assets/player_two_piece_selected.png")

var _team: int = 0
var _selected: bool = false

func set_team(player: int) -> void:
	_team = player
	_apply_look()

func set_selected(on: bool) -> void:
	_selected = on
	_apply_look()

func _apply_look() -> void:
	if _selected:
		texture = TEX_P1_SEL if _team == 0 else TEX_P2_SEL
	else:
		texture = TEX_P1     if _team == 0 else TEX_P2
