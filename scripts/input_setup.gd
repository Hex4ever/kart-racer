extends RefCounted
## Registers keyboard and gamepad controls at startup, so project.godot
## doesn't need a hand-written input map. Edit the bindings here.


static func setup() -> void:
	_add("accelerate", [KEY_W, KEY_UP], [JOY_BUTTON_A], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_add("brake", [KEY_S, KEY_DOWN], [JOY_BUTTON_B], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_add("steer_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_add("steer_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_add("drift", [KEY_SPACE, KEY_SHIFT], [JOY_BUTTON_RIGHT_SHOULDER], [])
	_add("use_item", [KEY_E, KEY_CTRL], [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_X], [])
	_add("respawn", [KEY_R], [JOY_BUTTON_Y], [])
	_add("restart", [KEY_ENTER], [JOY_BUTTON_START], [])


static func _add(action: String, keys: Array, buttons: Array, axes: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	for b in buttons:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		InputMap.action_add_event(action, ev)
	for a in axes:
		var ev := InputEventJoypadMotion.new()
		ev.axis = a[0]
		ev.axis_value = a[1]
		InputMap.action_add_event(action, ev)
