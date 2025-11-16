extends Node

## [b]Initializes the JavaScript message listener.[/b]
## [br][br]
## When running in a web environment, it injects a listener that saves incoming
## messages into `window.godotMessage`. The bridge then polls that variable
## every frame and emits [b]message_received[/b] when new data arrives.
class_name JSBridge
## Fired when messages are received from JS Layer
signal message_received(data)

func _ready() -> void:
	if Engine.has_singleton("JavaScriptBridge"):
		var js = Engine.get_singleton("JavaScriptBridge")
		js.eval("""
			// Initialize message queue if it doesn't exist
			if (!window.godotMessageQueue) {
				window.godotMessageQueue = [];
			}
			
			window.addEventListener("message", (event) => {
				// Push messages to queue instead of overwriting
				window.godotMessageQueue.push(event.data);
			});
		""")
		print("[JSBridge] Listening for messages from browser with queue.")
		set_process(true)
	else:
		push_error("JS Bridge did not connect")

func _process(_delta: float) -> void:
	# Poll for new messages from JS queue
	if not Engine.has_singleton("JavaScriptBridge"):
		push_error("Engine has no JavaScriptBridge singleton")
		return
		
	var js = Engine.get_singleton("JavaScriptBridge")
	var msg_array = js.eval("window.godotMessageQueue")
	
	# Check if queue exists and has messages
	if msg_array == null or str(msg_array) == "undefined":
		return
		
	if msg_array is Array and msg_array.size() > 0:
		# Make a copy of the array to process
		var messages_to_process = msg_array.duplicate()
		
		# Process each message in order
		for msg in messages_to_process:
			if msg != null and msg != "":
				#region fire message_received signal!
				emit_signal("message_received", msg)
				#endregion
		
		# Remove only the processed messages from the queue
		# This handles the case where new messages arrived while processing
		var remove_count = messages_to_process.size()
		js.eval("window.godotMessageQueue = window.godotMessageQueue.slice(%d);" % remove_count)

func get_websocket_url() -> String:
	# This function is only used when running in a browser.
	# It retrieves the WebSocket URL from JavaScript.
	if Engine.has_method("js_eval"):
		var js = """
			if (window && window.SERVER_WS_URL) {
				window.SERVER_WS_URL;
			} else {
				"";
			}
		"""
		var result = JavaScriptBridge.eval(js)
		return str(result)
	return ""

## [b]Sends a JSON-compatible object to the browser window.[/b]
func send_to_browser(data: Variant) -> void:
	if not Engine.has_singleton("JavaScriptBridge"):
		push_error("[JSBridge] Engine has no JavaScriptBridge singleton")
		return

	if data == null:
		push_error("[JSBridge] Cannot send null data to browser")
		return

	if data == "":
		push_error("[JSBridge] Cannot send empty string to browser")
		return

	var json_text = JSON.stringify(data)
	if json_text == null or json_text == "":
		push_error("[JSBridge] JSON.stringify failed for data: %s" % str(data))
		return
		
	var js = Engine.get_singleton("JavaScriptBridge")
	
	# Use a safer approach to send the message
	var js_code = """
		try {
			var messageData = %s;
			window.parent.postMessage(messageData, '*');
		} catch(e) {
			console.error('JSBridge send error:', e);
		}
	""" % json_text
	
	js.eval(js_code)
	
	
