extends Node
class_name JsonRpcClient

signal connected
signal disconnected
signal notification(method: String, params: Variant)

var _peer: WebSocketPeer = WebSocketPeer.new()
var _url: String = ""
var _was_open: bool = false


func connect_to_server(url: String) -> void:
	print("connecting to server")
	_url = url
	var err := _peer.connect_to_url(url)
	if err != OK:
		push_error("[JsonRpcClient] Failed to connect to %s, error %s" % [url, err])


func disconnect_from_server() -> void:
	if _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peer.close(1000, "client closing")


func _process(delta: float) -> void:
	var state := _peer.get_ready_state()

	if state == WebSocketPeer.STATE_CONNECTING or state == WebSocketPeer.STATE_OPEN:
		_peer.poll()

	state = _peer.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			connected.emit()
		# read all incoming packets
		while _peer.get_available_packet_count() > 0:
			var raw: String = _peer.get_packet().get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(raw)
			if typeof(parsed) == TYPE_DICTIONARY and parsed.has("method"):
				var method: String = parsed["method"]
				var params: Variant = parsed.get("params", null)
				notification.emit(method, params)
	elif state == WebSocketPeer.STATE_CLOSING or state == WebSocketPeer.STATE_CLOSED:
		if _was_open:
			_was_open = false
			disconnected.emit()


func send_notification(method: String, params: Variant = null) -> void:
	if _peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var msg: Dictionary = {
		"jsonrpc": "2.0",
		"method": method
	}
	if params != null:
		msg["params"] = params
	var text := JSON.stringify(msg)
	_peer.send_text(text)
