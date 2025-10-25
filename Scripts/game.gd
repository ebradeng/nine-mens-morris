extends Node

@onready var points: Node = $"../Points"
@onready var pieces_root: Node2D = $"../Pieces"


enum Phase {PLACING, MOVING}
const EMPTY := -1
const P1 := 0
const P2 := 1

var piece_nodes: Array[Node2D] = []

#24 Point labelled 0-23 in order of left-right, top-bottom
const ADJ := {
	0: [1,9],          1: [0,2,4],       2: [1,14],
	3: [4,10],         4: [1,3,5,7],     5: [4,13],
	6: [7,11],         7: [4,6,8],       8: [7,12],
	9: [0,10,21],      10:[3,9,11,18],   11:[6,10,15],
	12:[8,13,17],      13:[5,12,14,20],  14:[2,13,23],
	15:[11,16],        16:[15,17,19],    17:[12,16],
	18:[10,19],        19:[16,18,20,22], 20:[13,19],
	21:[9,22],         22:[19,21,23],    23:[14,22]
}

# All mill combinations (triplets)
const MILLS := [
	[0,1,2],[3,4,5],[6,7,8],[15,16,17],[18,19,20],[21,22,23],
	[0,9,21],[3,10,18],[6,11,15],[8,12,17],[5,13,20],[2,14,23],
	[1,4,7],[16,19,22],[9,10,11],[12,13,14]
]

var cells: Array[int] = [] #Length of 24, values EMPTY/P1/P2
var to_place := {P1: 9, P2: 9} #Track how many piece each player has left to place
var phase := Phase.PLACING
var current := P1
var selected := -1      # currently selected piece index (during moving)
var removing := false   # true when a mill was just formed and we must remove



# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	cells.resize(24)
	for i in cells.size():
		cells[i] = EMPTY
	
	piece_nodes.resize(24)
	for i in range(piece_nodes.size()):
		piece_nodes[i] = null
	
	#wire signals
	for p in points.get_children():
		if p.has_signal("point_clicked"):
			p.point_clicked.connect(_on_point_clicked)


func _on_point_clicked(idx:int) -> void:
	if removing:
		_try_remove(idx)
		return

	if phase == Phase.PLACING:
		_try_place(idx)
	else:
		_handle_move_click(idx)

func _try_place(idx:int) -> void:
	print("Placing for player:", current)
	if cells[idx] != EMPTY: 
		return
	if to_place[current] <= 0: 
		return

	cells[idx] = current
	_spawn_piece(idx, current)
	to_place[current] -= 1

	if is_mill_at(idx, current):
		removing = true
		_update_ui("Mill! Player %d remove an opponent piece" % (current+1))
		return

	_next_turn_or_advance()

func _handle_move_click(idx:int) -> void:
	# first click: select one of your pieces
	if selected == -1:
		if cells[idx] == current:
			selected = idx
			_highlight_moves(legal_moves_from(idx, current))
		return

	# second click on same cell: deselect
	if idx == selected:
		selected = -1
		_clear_highlights()
		return

	# try moving to a legal destination
	var moves := legal_moves_from(selected, current)
	if idx in moves:
		_move_piece(selected, idx, current)
		selected = -1
		_clear_highlights()

		if is_mill_at(idx, current):
			removing = true
			_update_ui("Mill! Player %d remove an opponent piece" % (current+1))
			return

		_next_turn_or_advance()


func _try_remove(idx:int) -> void:
	var victim := other(current)
	if not can_remove_target(idx, victim):
		_update_ui("Illegal remove. Choose an opponent piece (not in a mill unless all are).")
		return

	cells[idx] = EMPTY
	_remove_piece_node(idx)
	removing = false
	_next_turn_or_advance()



func other(p:int) -> int:
	return P2 if p == P1 else P1



func legal_moves_from(idx: int, player: int) -> Array[int]:
	if cells[idx] != player: return[]
	if piece_count(player) == 3:
		#Can fly anywhere empty
		var result: Array[int] = []
		for i in range(cells.size()):
			if cells[i] == EMPTY:
				result.append(i)
		return result
	else:
		var result: Array[int] = []
		for n in ADJ[idx]:
			if cells[n] == EMPTY:
				result.append(n)
		return result



func piece_count(player: int) -> int:
	var c := 0
	for v in cells:
		if v == player: 
			c += 1
	return c


func is_mill_at(idx: int, player: int) -> bool:
	#true if any mill triplet containing the idx is filled by the player
	for triplet in MILLS:
		if idx in triplet:
			var ok := true
			for t in triplet:
				if cells[t] != player:
					ok = false; break
			if ok: return true
	return false

func has_any_legal_move(player: int)->bool:
	if phase == Phase.PLACING and to_place[player] > 0:
		#legal if any empty cell exists
		return EMPTY in cells
	#MOVING/FLYING
	for i in cells.size():
		if cells[i] == player and legal_moves_from(i, player).size() > 0:
			return true
	return false

func can_remove_target(target:int, victim: int)->bool:
	#You can't remove from a mill unless all victim pieces are in mills
	if cells[target] != victim: return false
	if not is_mill_at(target, victim):
		return true
	#check if there exists any piece not in a mill
	for i in cells.size():
		if cells[i] == victim and not is_mill_at(i, victim):
			return false
	return true

func _point_pos(idx:int) -> Vector2:
	return points.get_node(str(idx)).global_position
	

func _spawn_piece(idx:int, player:int):
	var piece := preload("res://Scenes/Piece.tscn").instantiate()
	pieces_root.add_child(piece)
	piece.global_position = _point_pos(idx)       
	piece.set_team(player)
	piece_nodes[idx] = piece

func _move_piece(from_idx:int, to_idx:int, player:int) -> void:
	cells[from_idx] = EMPTY
	cells[to_idx] = player

	var piece := piece_nodes[from_idx]
	piece_nodes[from_idx] = null
	piece_nodes[to_idx] = piece

	var tw := create_tween()
	tw.tween_property(piece, "global_position", _point_pos(to_idx), 0.12)

func _remove_piece_node(idx:int) -> void:
	if piece_nodes[idx]:
		piece_nodes[idx].queue_free()
		piece_nodes[idx] = null

func _next_turn_or_advance() -> void:
	# Switch from PLACING to MOVING once both are done
	if phase == Phase.PLACING and to_place[P1] == 0 and to_place[P2] == 0:
		phase = Phase.MOVING
		print("Phase switched to MOVING")

	var opp := other(current)

	# check for win AFTER placement phase
	if phase == Phase.MOVING:
		if piece_count(opp) <= 2:
			_game_over("Player %d wins (opponent has 2 pieces)" % [current + 1])
			return
		if not has_any_legal_move(opp):
			_game_over("Player %d wins (opponent has no moves)" % [current + 1])
			return

	# Swap turn
	current = opp
	print("Next turn -> Player", current)

	if phase == Phase.PLACING:
		_update_ui("Player %d to place (%d left)" % [current + 1, to_place[current]])
	else:
		_update_ui("Player %d to move" % [current + 1])



func _game_over(msg:String) -> void:
	_update_ui(msg)
	# TODO: disable inputs or show restart UI
	
func _highlight_moves(indices:Array[int]) -> void:
	# TODO: draw outlines/markers on allowed points
	pass

func _clear_highlights() -> void:
	# TODO: clear those markers
	pass

func _update_ui(text:String) -> void:
	print(text)   # later connect to Label nodes



# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
