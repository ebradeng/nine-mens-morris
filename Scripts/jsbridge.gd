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
	print("JSBridge instance is: ", self)
	if Engine.has_singleton("JavaScriptBridge"):
		var js = Engine.get_singleton("JavaScriptBridge")
		js.eval("""
			window.addEventListener("message", (event) => {
				// Push messages to queue instead of overwriting
				window.godotMessage = event.data;
			});
		""")
		print("[JSBridge] Listening for messages from browser.")
		set_process(true)
	else:
		push_error("JS Bridge did not connect")

func _process(_delta: float) -> void:
	# Safety check:
	if not Engine.has_singleton("JavaScriptBridge"):
		push_error("Engine has no JavaScriptBridge singleton")
		return
	# Poll browser
	var js = Engine.get_singleton("JavaScriptBridge")
	var msg = js.eval("window.godotMessage")
	if msg != null and msg != "undefined":
		#region fire message_received signal!
		print("Fire Signal!")
		emit_signal("message_received", msg)
		#endregion
		# clear after reading
		js.eval("window.godotMessage = undefined")

## [b]Sends a JSON-compatible object to the browser window.[/b]
func send_to_browser(data: Variant) -> void:
	# Check if data is JSON-compatible
	var json_text = JSON.stringify(data)
	if json_text == null or json_text == "":
		push_error("[JSBridge] JSON.stringify failed for data: %s" % str(data))
		return
	# Send to browser
	if Engine.has_singleton("JavaScriptBridge"):
		var js = Engine.get_singleton("JavaScriptBridge")
		js.eval("window.parent.postMessage(" + json_text + ", '*');")
	else:
		push_error("Engine has no JavaScriptBridge singleton")
