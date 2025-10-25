extends Sprite2D

const TEX_P1 := preload("res://Assets/player_one_piece.png")
const TEX_P2 := preload("res://Assets/player_two_piece.png")

func set_team(player:int) -> void:
	var tex := (TEX_P1 if player == 0 else TEX_P2)
	if tex == null:
		push_error("[Piece] Missing texture for player %d" % [player])
		return
	texture = tex
	
