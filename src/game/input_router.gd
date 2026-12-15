class_name InputRouter
extends RefCounted
## Polls every input device into InputFrames. Devices: "kb1", "kb2", "joy0".."joy3",
## "touch" (on-screen controls / tilt), "mouse" and "remote0".."remote3" (phones over Wi-Fi).
## Stick values are screen-space (x right, y down); the match converts them with the camera.

const DEVICES := ["kb1", "kb2", "joy0", "joy1", "joy2", "joy3", "touch", "mouse", "remote0", "remote1", "remote2", "remote3"]
const DEVICE_NAMES := {"kb1": "Teclado (WASD)", "kb2": "Teclado (setas)", "joy0": "Controle 1", "joy1": "Controle 2", "joy2": "Controle 3", "joy3": "Controle 4",
	"touch": "Tela de toque", "mouse": "Mouse", "remote0": "Celular 1", "remote1": "Celular 2", "remote2": "Celular 3", "remote3": "Celular 4"}

const KB := {
	"kb1": {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D,
		"pass": [KEY_E, KEY_J], "shoot": [KEY_K, KEY_SPACE], "lob": [KEY_X, KEY_L], "aerial": [KEY_V, KEY_I], "switch": [KEY_Q, KEY_U]},
	"kb2": {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT,
		"pass": [KEY_COMMA, KEY_KP_1], "shoot": [KEY_PERIOD, KEY_KP_2], "lob": [KEY_SLASH, KEY_KP_3], "aerial": [KEY_SEMICOLON, KEY_KP_5], "switch": [KEY_APOSTROPHE, KEY_KP_0]},
}

var _prev := {}     # device -> {button: bool}
var _pending := {}  # device -> edges accumulated since the last consume
var _blocked := {}  # action buttons held across a pause, until physically released
var _joy_sources := {}  # device -> action -> bitmask of physical bindings
const JOY_PRIMARY := 1
const JOY_ALTERNATE := 2
const ACTION_BUTTONS := ["pass", "shoot", "lob", "aerial", "switch", "attack", "block", "power", "skill"]
const JOY_BUTTON_ACTIONS := {
	JOY_BUTTON_A: "pass", JOY_BUTTON_B: "shoot", JOY_BUTTON_X: "aerial",
	JOY_BUTTON_Y: "lob", JOY_BUTTON_LEFT_SHOULDER: "skill",
	JOY_BUTTON_RIGHT_SHOULDER: "switch", JOY_BUTTON_TOUCHPAD: "switch",
	JOY_BUTTON_START: "pause", JOY_BUTTON_RIGHT_STICK: "attack",
	JOY_BUTTON_LEFT_STICK: "power",
}


const REMAPPABLE := ["pass", "shoot", "lob", "aerial", "switch", "skill", "attack", "power"]
const REMAP_BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK]
const BUTTON_NAMES := {
	JOY_BUTTON_A: "A / Cruz", JOY_BUTTON_B: "B / Círculo",
	JOY_BUTTON_X: "X / Quadrado", JOY_BUTTON_Y: "Y / Triângulo",
	JOY_BUTTON_LEFT_SHOULDER: "LB / L1", JOY_BUTTON_RIGHT_SHOULDER: "RB / R1",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
}


static func default_pad_bindings() -> Dictionary:
	var bindings := {}
	for button in REMAP_BUTTONS:
		bindings[JOY_BUTTON_ACTIONS[button]] = button
	return bindings


static func pad_bindings(saved: Variant = {}) -> Dictionary:
	# Validate saved JSON as a complete permutation. Corrupt or old settings
	# must never disable any gameplay action.
	var defaults := default_pad_bindings()
	if not saved is Dictionary or saved.is_empty():
		return defaults
	var out := {}
	var used := []
	for action in REMAPPABLE:
		var value: Variant = saved.get(action)
		if not (value is int or value is float):
			return defaults
		var button := int(value)
		if float(value) != float(button) or not REMAP_BUTTONS.has(button) or used.has(button):
			return defaults
		out[action] = button
		used.append(button)
	return out


static func remap_pad(saved: Variant, action: String, button: int) -> Dictionary:
	var out := pad_bindings(saved)
	if not out.has(action) or not REMAP_BUTTONS.has(button):
		return out
	var old: int = out[action]
	for other in REMAPPABLE:
		if other != action and out[other] == button:
			out[other] = old
			break
	out[action] = button
	return out


static func active_button_map() -> Dictionary:
	var out := {JOY_BUTTON_START: "pause", JOY_BUTTON_TOUCHPAD: "switch"}
	var bindings := pad_bindings(Game.settings.get("pad_buttons", {}))
	for action in bindings:
		out[bindings[action]] = action
	return out


func read_device(dev: String) -> Dictionary:
	return _held(dev)


static func install_menu_bindings() -> void:
	# Explicit bindings for menu focus on both platforms. Keep existing
	# keyboard, mouse and engine defaults, without duplicate mappings.
	var buttons := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B,
		"ui_up": JOY_BUTTON_DPAD_UP, "ui_down": JOY_BUTTON_DPAD_DOWN,
		"ui_left": JOY_BUTTON_DPAD_LEFT, "ui_right": JOY_BUTTON_DPAD_RIGHT}
	for action in buttons:
		var ev := InputEventJoypadButton.new()
		ev.device = -1
		ev.button_index = buttons[action]
		if not InputMap.action_has_event(action, ev):
			InputMap.action_add_event(action, ev)
	var axes := {"ui_left": [JOY_AXIS_LEFT_X, -1.0], "ui_right": [JOY_AXIS_LEFT_X, 1.0],
		"ui_up": [JOY_AXIS_LEFT_Y, -1.0], "ui_down": [JOY_AXIS_LEFT_Y, 1.0]}
	for action in axes:
		var ev := InputEventJoypadMotion.new()
		ev.device = -1
		ev.axis = axes[action][0]
		ev.axis_value = axes[action][1]
		if not InputMap.action_has_event(action, ev):
			InputMap.action_add_event(action, ev)


static func controller_stick(raw: Vector2, deadzone: float = 0.20) -> Vector2:
	# Radial deadzone removes stick drift and preserves the full usable range.
	var dead := clampf(deadzone, 0.05, 0.40)
	var length := raw.length()
	if length <= dead:
		return Vector2.ZERO
	return raw.normalized() * clampf((length - dead) / (1.0 - dead), 0.0, 1.0)


static func replacement_device(available: Array, occupied: Array, mobile: bool) -> String:
	var order: Array = ["touch", "kb1", "kb2"] if mobile else ["kb1", "kb2", "touch"]
	for dev in available:
		if not order.has(dev):
			order.append(dev)
	for dev in order:
		if available.has(dev) and not occupied.has(dev):
			return str(dev)
	return ""


func forget_device(dev: String) -> void:
	_prev.erase(dev)
	_pending.erase(dev)
	_blocked.erase(dev)
	_joy_sources.erase(dev)
	VirtualPads.take_edges(dev)
	if dev.begins_with("joy"):
		_tilt_on.erase(int(dev.substr(3)))


func queue_joy_button(dev: String, button: int, pressed: bool, gameplay: bool = true) -> void:
	# The mapped button and auxiliary touchpad may both select the same athlete.
	var action: String = active_button_map().get(button, "")
	if action == "":
		return
	_queue_joy_source(dev, action, JOY_ALTERNATE if button == JOY_BUTTON_TOUCHPAD else JOY_PRIMARY, pressed, gameplay)


func queue_joy_axis(dev: String, axis: int, value: float, gameplay: bool = true) -> void:
	# Capture trigger taps between frames, just like physical buttons.
	if axis == JOY_AXIS_TRIGGER_RIGHT:
		_queue_joy_source(dev, "shoot", JOY_ALTERNATE, value > 0.5, gameplay)
	elif axis == JOY_AXIS_TRIGGER_LEFT:
		_queue_joy_source(dev, "block", JOY_ALTERNATE, value > 0.5, gameplay)


func _queue_joy_source(dev: String, action: String, source: int, pressed: bool, gameplay: bool) -> void:
	var sources: Dictionary = _joy_sources.get(dev, {})
	var before: int = sources.get(action, 0)
	var after: int = (before | source) if pressed else (before & ~source)
	if before == after:
		return
	sources[action] = after
	_joy_sources[dev] = sources
	# Only the first binding pressed and last binding released produce edges.
	if (before != 0) == (after != 0):
		return
	if not gameplay and action != "pause":
		return
	if (_blocked.get(dev, {}) as Dictionary).has(action):
		return
	var held_now := after != 0
	var pending: Dictionary = _pending.get(dev, {})
	pending[action + ("_p" if held_now else "_r")] = true
	# Physics can consume an event before the next render poll. Keep both the
	# cached held state and edge baseline current so polling cannot repeat it.
	var held: Dictionary = pending.get("held", {})
	if not held.is_empty():
		held[action] = held_now
	var prev: Dictionary = _prev.get(dev, {})
	if not prev.is_empty():
		prev[action] = held_now
	_pending[dev] = pending


static func connected_devices() -> Array:
	var out: Array = []
	if not OS.has_feature("mobile") or DisplayServer.has_hardware_keyboard():
		out.append_array(["kb1", "kb2"])
	for j in Input.get_connected_joypads():
		out.append("joy%d" % j)
	if VirtualPads.touch_available():
		out.append("touch")
	if not OS.has_feature("mobile"):
		out.append("mouse")
	for i in 4:
		if VirtualPads.remote_connected("remote%d" % i):
			out.append("remote%d" % i)
	return out


static func default_device() -> String:
	## What player 1 uses when nobody chose: a gamepad if one is plugged in, otherwise
	## the touch screen on phones and the keyboard on computers.
	if not Input.get_connected_joypads().is_empty():
		return "joy%d" % Input.get_connected_joypads()[0]
	if OS.has_feature("mobile") or (VirtualPads.touch_available() and not DisplayServer.has_hardware_keyboard()):
		return "touch"
	return "kb1"


static func device_label(dev: String) -> String:
	if dev.begins_with("joy"):
		var id := int(dev.substr(3))
		var n := Input.get_joy_name(id)
		return "Controle %d%s" % [id + 1, (" (" + n + ")") if n != "" else ""]
	return DEVICE_NAMES.get(dev, dev)


func _held(dev: String) -> Dictionary:
	var h := {"pass": false, "shoot": false, "lob": false, "aerial": false, "switch": false, "pause": false, "attack": false, "block": false, "power": false, "skill": false}
	var mv := Vector2.ZERO
	if KB.has(dev):
		var k: Dictionary = KB[dev]
		if Input.is_physical_key_pressed(k["left"]):
			mv.x -= 1
		if Input.is_physical_key_pressed(k["right"]):
			mv.x += 1
		if Input.is_physical_key_pressed(k["up"]):
			mv.y -= 1
		if Input.is_physical_key_pressed(k["down"]):
			mv.y += 1
		for b in ["pass", "shoot", "lob", "aerial", "switch"]:
			for key in k[b]:
				if Input.is_physical_key_pressed(key):
					h[b] = true
		h["pause"] = Input.is_physical_key_pressed(KEY_ESCAPE) if dev == "kb1" else false
		h["attack"] = Input.is_physical_key_pressed(KEY_F if dev == "kb1" else KEY_KP_4)
		h["block"] = Input.is_physical_key_pressed(KEY_G if dev == "kb1" else KEY_KP_6)
		h["power"] = Input.is_physical_key_pressed(KEY_R if dev == "kb1" else KEY_KP_7)
		h["skill"] = Input.is_physical_key_pressed(KEY_SHIFT if dev == "kb1" else KEY_KP_8)
	elif dev == "touch" or dev.begins_with("remote"):
		if dev.begins_with("remote") and not VirtualPads.remote_input_available(dev):
			h["move"] = Vector2.ZERO
			return h
		var pad := VirtualPads.get_pad(dev)
		mv = pad["move"]
		for b in ["pass", "shoot", "lob", "aerial", "switch", "pause"]:
			h[b] = pad[b]
		h["attack"] = pad.get("attack", false)
		h["block"] = pad.get("block", false)
		h["power"] = pad.get("power", false)
		h["skill"] = pad.get("skill", false)
	elif dev == "mouse":
		# run towards the cursor; LMB pass, RMB shoot (hold for power), wheel click lob,
		# side buttons volley / switch
		var anchor := VirtualPads.mouse_anchor
		var vp := Engine.get_main_loop() as SceneTree
		if anchor.x >= 0.0 and vp:
			var d := vp.root.get_mouse_position() - anchor
			var full := 160.0
			if d.length() > 24.0:
				mv = d / full
		h["pass"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		h["shoot"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		h["lob"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
		h["aerial"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_XBUTTON1) or Input.is_physical_key_pressed(KEY_SHIFT)
		h["switch"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_XBUTTON2) or Input.is_physical_key_pressed(KEY_TAB)
		h["attack"] = Input.is_physical_key_pressed(KEY_F)
		h["block"] = Input.is_physical_key_pressed(KEY_G)
		h["power"] = Input.is_physical_key_pressed(KEY_R)
		h["skill"] = Input.is_physical_key_pressed(KEY_E)
	elif dev.begins_with("joy"):
		var id := int(dev.substr(3))
		if not Input.get_connected_joypads().has(id):
			_joy_sources.erase(dev)
			h["move"] = Vector2.ZERO
			return h
		var dead := float(Game.settings.get("pad_deadzone", 0.20))
		mv = controller_stick(Vector2(Input.get_joy_axis(id, JOY_AXIS_LEFT_X), Input.get_joy_axis(id, JOY_AXIS_LEFT_Y)), dead)
		var dpad := Vector2(float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_LEFT)),
			float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_UP)))
		if dpad != Vector2.ZERO:
			mv = dpad.normalized()
		var actions := active_button_map()
		var sources := {}
		for button in actions:
			if Input.is_joy_button_pressed(id, button):
				var action: String = actions[button]
				var source := JOY_ALTERNATE if button == JOY_BUTTON_TOUCHPAD else JOY_PRIMARY
				sources[action] = int(sources.get(action, 0)) | source
		if Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT) > 0.5:
			sources["shoot"] = int(sources.get("shoot", 0)) | JOY_ALTERNATE
		if Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT) > 0.5:
			sources["block"] = JOY_ALTERNATE
		for action in sources:
			h[action] = true
		_joy_sources[dev] = sources
		# motion sensors (DualSense, DualShock 4, Switch Pro, Joy-Con): optional tilt steering
		if Game.settings.get("pad_tilt", false) and mv == Vector2.ZERO:
			mv = _joy_tilt(id)
	h["move"] = mv.limit_length(1.0)
	return h


## Call once per rendered frame: records edges so a quick tap between ticks is not lost.
func poll(devices: Array) -> void:
	for dev in devices:
		var h := _held(dev)
		var prev: Dictionary = _prev.get(dev, {})
		var pend: Dictionary = _pending.get(dev, {})
		# Preserve touch/remote taps that begin and end between rendered frames.
		if dev == "touch" or str(dev).begins_with("remote"):
			var edges := VirtualPads.take_edges(dev)
			if dev == "touch" or VirtualPads.remote_input_available(dev):
				pend.merge(edges, true)
		var blocked: Dictionary = _blocked.get(dev, {})
		for b in ACTION_BUTTONS:
			if blocked.has(b):
				if not h[b]:
					blocked.erase(b)
				h[b] = false
				pend.erase(b + "_p")
				pend.erase(b + "_r")
		_blocked[dev] = blocked
		for b in ["pass", "shoot", "lob", "aerial", "switch", "pause", "attack", "block", "power", "skill"]:
			if h[b] and not prev.get(b, false):
				pend[b + "_p"] = true
			if not h[b] and prev.get(b, false):
				pend[b + "_r"] = true
		pend["held"] = h
		_pending[dev] = pend
		_prev[dev] = h


## Clear action edges and suppress currently held actions until released.
## Pause is deliberately not suppressed; it remains a separate UI command.
func discard_actions(devices: Array) -> void:
	for dev in devices:
		var held := _held(dev)
		var blocked: Dictionary = {}
		for b in ACTION_BUTTONS:
			if held[b]:
				blocked[b] = true
			held[b] = false
		_blocked[dev] = blocked
		_pending[dev] = {"held": held}
		_prev[dev] = held
		VirtualPads.take_edges(dev)


## Builds the frame for one tick and clears the edges. `to_world` converts the stick.
func consume(dev: String, to_world: Callable) -> InputFrame:
	var f := InputFrame.new()
	var pend: Dictionary = _pending.get(dev, {})
	var h: Dictionary = pend.get("held", {})
	if h.is_empty():
		return f
	var mv: Vector2 = h["move"]
	if mv.length() > 0.0:
		var w: Vector2 = to_world.call(mv)
		f.move = w.normalized() * mv.length() if w.length() > 0.001 else Vector2.ZERO
	f.pass_held = h["pass"]
	f.shoot_held = h["shoot"]
	f.lob_held = h["lob"]
	f.aerial_held = h["aerial"]
	f.switch_held = h["switch"]
	f.pass_pressed = pend.get("pass_p", false)
	f.shoot_pressed = pend.get("shoot_p", false)
	f.lob_pressed = pend.get("lob_p", false)
	f.aerial_pressed = pend.get("aerial_p", false)
	f.switch_pressed = pend.get("switch_p", false)
	f.shoot_released = pend.get("shoot_r", false)
	f.attack_pressed = pend.get("attack_p", false)
	f.skill_pressed = pend.get("skill_p", false)
	f.power_pressed = pend.get("power_p", false)
	f.block_held = h.get("block", false)
	f.any_pressed = f.pass_pressed or f.shoot_pressed or f.lob_pressed or f.aerial_pressed
	_pending[dev] = {"held": h}
	return f


func pause_pressed(dev: String) -> bool:
	var pend: Dictionary = _pending.get(dev, {})
	if pend.get("pause_p", false):
		pend.erase("pause_p")
		return true
	return false


func any_button_pressed(devices: Array) -> bool:
	for dev in devices:
		var pend: Dictionary = _pending.get(dev, {})
		for b in ["pass_p", "shoot_p", "lob_p", "aerial_p"]:
			if pend.get(b, false):
				return true
	return false


func peek_button(dev: String, b: String) -> bool:
	return (_pending.get(dev, {}) as Dictionary).get(b + "_p", false)


static var _tilt_on := {}


static func _joy_tilt(id: int) -> Vector2:
	if not _tilt_on.get(id, false):
		if Input.has_joy_motion_sensors(id):
			Input.set_joy_motion_sensors_enabled(id, true)
			_tilt_on[id] = true
		else:
			return Vector2.ZERO
	var g := Input.get_joy_gravity(id)
	if g.length() < 0.1:
		return Vector2.ZERO
	g = g.normalized()
	var v := Vector2(-g.x, -g.z)
	return Vector2.ZERO if v.length() < 0.1 else (v * 2.2).limit_length(1.0)
