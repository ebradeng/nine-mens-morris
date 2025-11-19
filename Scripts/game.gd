extends Node

@onready var points: Node = %Points
@onready var pieces_root: Node2D = %Pieces
@onready var highlights_root: Node2D = %Highlights
@onready var board_lines_root: Node2D = %BoardLines
@onready var net := $Net as JsonRpcClient
var js_bridge : JSBridge

const TEX_HIGHLIGHT := preload("res://Assets/empty_tile_flash.png")

var _highlight_nodes: Array[Node2D] = []
var _highlight_tweens: Array[Tween] = []

# --- basic online flags (no matchmaking) ---
var online_enabled: bool = true
var online_ready: bool = false

enum Phase { PLACING, MOVING }
const EMPTY := -1
const P1 := 0
const P2 := 1

var piece_nodes: Array[Node2D] = []

# 24 points labelled 0–23 in reading order
const ADJ := {
	0: [1, 9],         1: [0, 2, 4],      2: [1, 14],
	3: [4, 10],        4: [1, 3, 5, 7],   5: [4, 13],
	6: [7, 11],        7: [4, 6, 8],      8: [7, 12],
	9: [0, 10, 21],    10: [3, 9, 11, 18],11: [6, 10, 15],
	12: [8, 13, 17],   13: [5, 12, 14, 20],14:[2, 13, 23],
	15:[11, 16],       16:[15, 17, 19],   17:[12, 16],
	18:[10, 19],       19:[16, 18, 20, 22],20:[13, 19],
	21:[9, 22],        22:[19, 21, 23],   23:[14, 22]
}

# All mill combinations (triplets)
const MILLS := [
	[0,1,2],[3,4,5],[6,7,8],[15,16,17],[18,19,20],[21,22,23],
	[0,9,21],[3,10,18],[6,11,15],[8,12,17],[5,13,20],[2,14,23],
	[1,4,7],[16,19,22],[9,10,11],[12,13,14]
]

# colors for mill lines
const P1_MILL := Color(1.0, 0.55, 0.0)	# orange
const P2_MILL := Color(0.122, 0.416, 0.678, 1.0)	# blue

var _mill_lines: Array[CanvasItem] = []	# 16 entries, same order as MILLS

var cells: Array[int] = []		# length 24, values EMPTY/P1/P2
var to_place := { P1: 9, P2: 9 }	# track how many pieces each player has left to place
var phase := Phase.PLACING
var current := P1
var selected := -1		# currently selected piece index (during moving)
var removing := false	# true when a mill was just formed and we must remove

## Connects to Browser Window
func _ready() -> void:
	# board state
	cells.resize(24)
	for i in cells.size():
		cells[i] = EMPTY

	piece_nodes.resize(24)
	for i in range(piece_nodes.size()):
		piece_nodes[i] = null

	_bind_mill_lines()
	_refresh_mill_lines()

	# wire point signals
	for p in points.get_children():
		if p.has_signal("point_clicked"):
			p.point_clicked.connect(_on_point_clicked)

	_update_ui("Local/online play – Player 1 to place (9 left)")
	
	#region Create and attach subsystems
	js_bridge = JSBridge.new()
	add_child(js_bridge)
	#endregion
	# networking setup
	_setup_network()
	print("Bridge node:", js_bridge, " valid:", js_bridge != null and is_instance_valid(js_bridge))
	print("Has signal message_received: ", "message_received" in js_bridge)
	print("Method exists: ", self.has_method("_on_message_from_browser"))
	var ok := js_bridge.message_received.connect(self._on_message_from_browser)
	print("Connected message_received? -> ", ok)

## Browser Handler
func _on_message_from_browser(data: Variant) -> void:
	print("Message frorm Broeser")
	var rpc_msg = JSON.parse_string(data)
	if rpc_msg == null:
		print("Failed to parse data from browser: %s." % data)
		return
		
	# Safety check, determine if JSON is an Object before checking it's an RPC.
	if typeof(rpc_msg) != TYPE_DICTIONARY:
		print("[GODOT] Message data type was: %s."%type_string(typeof(rpc_msg)))
		return
		
	# Check if the parsed JSON has the expected structure
	if not rpc_msg.has("method"):
		print("[GODOT] Invalid message format: missing `method`.")
		return
		
	var method = rpc_msg["method"]	
	# Check if params exist before accessing payload
	if not rpc_msg.has("params") or not rpc_msg["params"].has("payload"):
		print("[GODOT] Invalid message format: missing `params.payload`.")
		return
		
	var payload = rpc_msg["params"]["payload"]
	
	if method == "socket_url":
		print('[GODOT] Received socket url: %s'%payload)
		if net == null or not is_instance_valid(net):
			print("Error, net is not set up")
			return
		net.connect_to_server(str(payload))

# --- networking helpers ----------------------------------------------------
func _setup_network() -> void:
	print("setupn net")
	if net == null or not is_instance_valid(net):
		online_enabled = false
		_on_net_local_only()
		return

	# Connect JsonRpcClient signals that actually exist
	net.connected.connect(_on_net_connected)
	net.disconnected.connect(_on_net_disconnected)
	net.notification.connect(_on_net_notification)



func _on_net_connected() -> void:
	print("Net: connected to server")
	online_ready = true
	# Optional hello so backend knows we’re a Godot client
	net.send_notification("hello", { "client": "godot" })


func _on_net_disconnected() -> void:
	print("Net: disconnected from server")
	online_ready = false


func _on_net_local_only() -> void:
	print("Net: running in local-only mode (no server)")


func _rpc_send_place(idx: int, player: int) -> void:
	if not online_enabled or not online_ready:
		return
	net.send_notification("place", { "idx": idx, "player": player })


func _rpc_send_move(from_idx: int, to_idx: int, player: int) -> void:
	if not online_enabled or not online_ready:
		return
	net.send_notification("move", {
		"from": from_idx,
		"to": to_idx,
		"player": player
	})


func _rpc_send_remove(idx: int, player: int) -> void:
	if not online_enabled or not online_ready:
		return
	net.send_notification("remove", { "idx": idx, "player": player })


func _on_net_notification(method: String, params: Variant) -> void:
	# This is called when SOME OTHER browser sends a notification.
	if typeof(params) != TYPE_DICTIONARY:
		return
	var p: Dictionary = params

	match method:
		"place":
			_apply_remote_place(
				int(p.get("idx", -1)),
				int(p.get("player", P2))
			)
		"move":
			_apply_remote_move(
				int(p.get("from", -1)),
				int(p.get("to", -1)),
				int(p.get("player", P2))
			)
		"remove":
			_apply_remote_remove(
				int(p.get("idx", -1)),
				int(p.get("player", P2))
			)
		_:
			pass


# --- board drawing / mills --------------------------------------------------

func _bind_mill_lines() -> void:
	_mill_lines.clear()
	for i in range(MILLS.size()):
		var n := board_lines_root.get_node_or_null("mill_line%s" % (i + 1))
		_mill_lines.append(n as CanvasItem)
		if n:
			n.visible = false
			n.z_index = 50


func _refresh_mill_lines() -> void:
	for i in range(MILLS.size()):
		var line := _mill_lines[i]
		if line == null:
			continue

		var t: Array = MILLS[i]
		var a := cells[t[0]]
		var b := cells[t[1]]
		var c := cells[t[2]]

		if a != EMPTY and a == b and b == c:
			_pulse_line(line)
			line.visible = true
			line.z_index = 20
			line.modulate = (P1_MILL if a == P1 else P2_MILL)
		else:
			line.visible = false


func _pulse_line(line: CanvasItem) -> void:
	var tw := create_tween().set_loops(0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(line, "modulate:a", 1.0, 0.5)
	tw.tween_property(line, "modulate:a", 0.6, 0.5)


# --- input / main game flow -------------------------------------------------

func _on_point_clicked(idx: int) -> void:
	if removing:
		_try_remove(idx)
		return

	if phase == Phase.PLACING:
		_try_place(idx)
	else:
		_handle_move_click(idx)


func _try_place(idx: int) -> void:
	print("Placing for player:", current)
	if cells[idx] != EMPTY:
		return
	if to_place[current] <= 0:
		return

	cells[idx] = current
	_spawn_piece(idx, current)
	to_place[current] -= 1

	_refresh_mill_lines()

	if is_mill_at(idx, current):
		removing = true
		_update_ui("Mill! Player %d remove an opponent piece" % (current + 1))
	else:
		_next_turn_or_advance()

	# Tell other browsers
	_rpc_send_place(idx, current)


func _handle_move_click(idx: int) -> void:
	if selected == -1:
		if cells[idx] == current:
			selected = idx
			_set_piece_selected(selected, true)
			_highlight_moves(legal_moves_from(idx, current))
		return
	else:
		if idx == selected:
			_set_piece_selected(selected, false)
			selected = -1
			_clear_highlights()
			return
		if cells[idx] == current:
			_set_piece_selected(selected, false)
			selected = idx
			_set_piece_selected(selected, true)
			_highlight_moves(legal_moves_from(idx, current))
			return

	var moves := legal_moves_from(selected, current)
	if idx in moves:
		var from_idx := selected

		_set_piece_selected(from_idx, false)

		_move_piece(from_idx, idx, current)

		selected = -1
		_clear_highlights()

		if is_mill_at(idx, current):
			removing = true
			_update_ui("Mill! Player %d remove an opponent piece" % (current + 1))
		else:
			_next_turn_or_advance()

		_rpc_send_move(from_idx, idx, current)


func _try_remove(idx: int) -> void:
	var victim := other(current)
	if not can_remove_target(idx, victim):
		_update_ui("Illegal remove. Choose an opponent piece (not in a mill unless all are).")
		return

	cells[idx] = EMPTY
	_remove_piece_node(idx)
	removing = false
	_refresh_mill_lines()
	_next_turn_or_advance()

	# Tell other browsers
	_rpc_send_remove(idx, current)


# --- remote application helpers ---------------------------------------------

func _apply_remote_place(idx: int, player: int) -> void:
	if idx < 0 or idx >= cells.size():
		return
	if cells[idx] != EMPTY:
		return
	cells[idx] = player
	_spawn_piece(idx, player)
	if to_place.has(player):
		to_place[player] = max(0, to_place[player] - 1)
	_refresh_mill_lines()


func _apply_remote_move(from_idx: int, to_idx: int, player: int) -> void:
	if from_idx < 0 or to_idx < 0:
		return
	if cells[from_idx] != player or cells[to_idx] != EMPTY:
		return
	_move_piece(from_idx, to_idx, player)


func _apply_remote_remove(idx: int, player: int) -> void:
	if idx < 0 or idx >= cells.size():
		return
	if cells[idx] == other(player):
		cells[idx] = EMPTY
		_remove_piece_node(idx)
		_refresh_mill_lines()


# --- game rules / utilities -------------------------------------------------

func other(p: int) -> int:
	return P2 if p == P1 else P1


func legal_moves_from(idx: int, player: int) -> Array[int]:
	if cells[idx] != player:
		return []
	if piece_count(player) == 3:
		var result: Array[int] = []
		for i in range(cells.size()):
			if cells[i] == EMPTY:
				result.append(i)
		return result
	else:
		var result2: Array[int] = []
		for n in ADJ[idx]:
			if cells[n] == EMPTY:
				result2.append(n)
		return result2


func piece_count(player: int) -> int:
	var c := 0
	for v in cells:
		if v == player:
			c += 1
	return c


func is_mill_at(idx: int, player: int) -> bool:
	for triplet in MILLS:
		if idx in triplet:
			var ok := true
			for t in triplet:
				if cells[t] != player:
					ok = false
					break
			if ok:
				return true
	return false


func has_any_legal_move(player: int) -> bool:
	if phase == Phase.PLACING and to_place[player] > 0:
		return EMPTY in cells
	for i in cells.size():
		if cells[i] == player and legal_moves_from(i, player).size() > 0:
			return true
	return false


func can_remove_target(target: int, victim: int) -> bool:
	if cells[target] != victim:
		return false
	if not is_mill_at(target, victim):
		return true
	for i in cells.size():
		if cells[i] == victim and not is_mill_at(i, victim):
			return false
	return true


func _point_pos(idx: int) -> Vector2:
	return points.get_node(str(idx)).global_position


func _spawn_piece(idx: int, player: int) -> void:
	var piece := preload("res://Scenes/Piece.tscn").instantiate()
	pieces_root.add_child(piece)
	piece.global_position = _point_pos(idx)
	piece.set_team(player)
	piece.z_index = 100
	piece_nodes[idx] = piece


func _move_piece(from_idx: int, to_idx: int, player: int) -> void:
	cells[from_idx] = EMPTY
	cells[to_idx] = player

	var piece := piece_nodes[from_idx]
	piece_nodes[from_idx] = null
	piece_nodes[to_idx] = piece

	var tw := create_tween()
	tw.tween_property(piece, "global_position", _point_pos(to_idx), 0.12)

	_refresh_mill_lines()


func _remove_piece_node(idx: int) -> void:
	if piece_nodes[idx]:
		piece_nodes[idx].queue_free()
		piece_nodes[idx] = null


func _next_turn_or_advance() -> void:
	_clear_current_selection()

	if phase == Phase.PLACING and to_place[P1] == 0 and to_place[P2] == 0:
		phase = Phase.MOVING
		print("Phase switched to MOVING")

	var opp := other(current)

	if phase == Phase.MOVING:
		if piece_count(opp) <= 2:
			_game_over("Player %d wins (opponent has 2 pieces)" % [current + 1])
			return
		if not has_any_legal_move(opp):
			_game_over("Player %d wins (opponent has no moves)" % [current + 1])
			return

	current = opp
	print("Next turn -> Player", current)

	if phase == Phase.PLACING:
		_update_ui("Player %d to place (%d left)" % [current + 1, to_place[current]])
	else:
		_update_ui("Player %d to move" % [current + 1])


func _game_over(msg: String) -> void:
	_update_ui(msg)
	# TODO: disable inputs or show restart UI


# --- visual helpers ---------------------------------------------------------

func _make_marker(pos: Vector2) -> Node2D:
	var n := Node2D.new()
	n.z_index = 100

	var s := Sprite2D.new()
	s.texture = TEX_HIGHLIGHT
	s.centered = true
	s.modulate = Color(1, 1, 1, 0.25)

	if s.texture:
		s.scale = Vector2.ONE * 1.8

	n.add_child(s)
	n.global_position = pos
	return n


func _highlight_moves(indices: Array[int]) -> void:
	_clear_highlights()

	for i in indices:
		var m := _make_marker(_point_pos(i))
		highlights_root.add_child(m)
		_highlight_nodes.append(m)

		var sprite := m.get_child(0) as Sprite2D
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.set_loops(0)
		tw.tween_property(sprite, "modulate:a", 0.95, 0.45)
		tw.tween_property(sprite, "modulate:a", 0.25, 0.45)
		_highlight_tweens.append(tw)


func _clear_highlights() -> void:
	for t in _highlight_tweens:
		if is_instance_valid(t):
			t.kill()
	_highlight_tweens.clear()

	for n in _highlight_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_highlight_nodes.clear()


func _set_piece_selected(idx: int, on: bool) -> void:
	var p := piece_nodes[idx]
	if p and p.has_method("set_selected"):
		p.set_selected(on)


func _clear_current_selection() -> void:
	if selected != -1:
		_set_piece_selected(selected, false)
		selected = -1


func _update_ui(text: String) -> void:
	print(text)


func _process(delta: float) -> void:
	pass
