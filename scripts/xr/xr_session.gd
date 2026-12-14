extends Node3D

const LAUNCHER := preload("res://scenes/launcher/boot.tscn")
const Keyboard := preload("res://scripts/xr/xr_keyboard.gd")
const UI_SIZE := Vector2i(1280, 720)
const PANEL_SIZE := Vector2(1.92, 1.08)
const PANEL_DISTANCE := 1.65
const UI_LAYER := 1 << 19
const MOVE_ACTIONS := ["move_left", "move_right", "move_forward", "move_back"]

var _launcher: Node
var _ui: SubViewport
var _keyboard: CanvasLayer
var _origin: XROrigin3D
var _eyes: XRCamera3D
var _left: XRController3D
var _right: XRController3D
var _panel: MeshInstance3D
var _marker: MeshInstance3D
var _tracking_started := false
var _last_player: CharacterBody3D
var _was_modal := false
var _reanchor := true
var _turn_locked := false
var _actions: Dictionary = {}
var _buttons: Dictionary = {}
var _pointer := Vector2(-1, -1)
var _mouse_down := false
var _scroll_delay := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().use_xr = DisplayServer.get_name() != "headless"
	_build_rig()
	_ui = SubViewport.new()
	_ui.name = "HeadsetUI"
	_ui.size = UI_SIZE
	_ui.world_3d = get_viewport().find_world_3d()
	_ui.disable_3d = true
	_ui.transparent_bg = true
	_ui.gui_embed_subwindows = true
	_ui.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_ui)
	_launcher = LAUNCHER.instantiate()
	_launcher.xr_active = true
	_ui.add_child(_launcher)
	var keyboard := Keyboard.new()
	keyboard.viewport = _ui
	_keyboard = keyboard
	_ui.add_child(_keyboard)
	_build_panel()

func _build_rig() -> void:
	_origin = XROrigin3D.new()
	add_child(_origin)
	_eyes = XRCamera3D.new()
	_eyes.near = 0.04
	_eyes.current = true
	_origin.add_child(_eyes)
	_left = _controller(&"left_hand")
	_right = _controller(&"right_hand")
	var listener := AudioListener3D.new()
	_eyes.add_child(listener)
	listener.make_current()
	var openxr := XRServer.find_interface("OpenXR") as OpenXRInterface
	if openxr != null: openxr.pose_recentered.connect(func(): _reanchor = true)

func _controller(hand: StringName) -> XRController3D:
	var controller := XRController3D.new()
	controller.tracker = hand
	controller.pose = &"aim"
	_origin.add_child(controller)
	return controller

func _build_panel() -> void:
	var quad := QuadMesh.new()
	quad.size = PANEL_SIZE
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	screen.no_depth_test = true
	screen.albedo_texture = _ui.get_texture()
	_panel = MeshInstance3D.new()
	_panel.mesh = quad
	_panel.layers = UI_LAYER
	_panel.material_override = screen
	add_child(_panel)

	var dot := SphereMesh.new()
	dot.radius = 0.008
	dot.height = 0.016
	var marker_ink := StandardMaterial3D.new()
	marker_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_ink.albedo_color = Color("56f6cf")
	marker_ink.no_depth_test = true
	_marker = MeshInstance3D.new()
	_marker.mesh = dot
	_marker.material_override = marker_ink
	_marker.layers = UI_LAYER
	add_child(_marker)
	_marker.hide()

func _process(delta: float) -> void:
	var game: Node3D = _launcher.game if _launcher.state.value == "PLAYING" else null
	var player: CharacterBody3D = game.get("player") if is_instance_valid(game) else null
	var zombie: bool = is_instance_valid(game) and _launcher.selected_mode == "zombie_rpg"
	var modal := _is_modal(game, zombie)
	var tracking := _right.get_is_active()
	if tracking and not _tracking_started:
		_tracking_started = true
		_reanchor = true
	_eyes.cull_mask = 1048575 if player != null else UI_LAYER
	if player != _last_player:
		_last_player = player
		_reanchor = true
	if player != null:
		var floor_offset := 0.0 if zombie else 0.9
		_origin.global_transform = player.global_transform.translated(Vector3.DOWN * floor_offset)
		var aim := _right.global_transform if tracking else _eyes.global_transform
		var heading := _flat_basis(_eyes.global_basis)
		if zombie:
			player.set("xr_active", true)
			player.set("xr_locomotion_basis", heading)
			player.set("xr_aim_transform", aim)
			player.get("camera").global_transform = aim
		else:
			game.set("xr_active", true)
			game.set("xr_locomotion_basis", heading)
			game.get("camera").global_transform = aim
		var preferences: Dictionary = _launcher.settings.saved
		_eyes.far = {"low":100.0, "medium":170.0, "high":220.0}.get(preferences.vr_graphics_preset, 170.0)
	else:
		_origin.transform = Transform3D.IDENTITY
	if modal != _was_modal:
		_reanchor = true
		_was_modal = modal
	if not modal or _reanchor:
		_place_panel(modal)
		_reanchor = false

	_keyboard.update_visibility(modal)
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_pointer(modal, tracking, delta)
	_update_input(player, game, zombie, modal, tracking)

func _is_modal(game: Node3D, zombie: bool) -> bool:
	if not is_instance_valid(game) or _launcher.page == "settings":
		return true
	if zombie:
		return get_tree().paused or game.hud.is_any_menu_open() or game.player.is_dead or game.mission_state.extracted
	return not game.moving or game.training.is_plan_open()

func _flat_basis(basis: Basis) -> Basis:
	var forward := -basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001: return _origin.global_basis
	return Basis.looking_at(forward.normalized())

func _place_panel(modal: bool) -> void:
	var heading := _flat_basis(_eyes.global_basis)
	var offset := -heading.z * PANEL_DISTANCE
	if not modal: offset.y = -0.23
	if not _tracking_started and _eyes.position.is_zero_approx():
		offset.y += 1.6
	_panel.global_transform = Transform3D(heading, _eyes.global_position + offset)

func _update_pointer(modal: bool, tracking: bool, delta: float) -> void:
	var hit := Vector2(-1, -1)
	_marker.hide()
	if tracking:
		if modal:
			hit = _panel_point()
		else:
			_marker.global_position = _right.global_position - _right.global_basis.z * 2.0
			_marker.show()
	if hit.x < 0:
		if _mouse_down: _mouse_button(_pointer, MOUSE_BUTTON_LEFT, false)
		if _pointer.x >= 0: _ui.notify_mouse_exited()
	else:
		var local := Vector3((hit.x / UI_SIZE.x - 0.5) * PANEL_SIZE.x, (0.5 - hit.y / UI_SIZE.y) * PANEL_SIZE.y, 0.02)
		_marker.global_position = _panel.to_global(local)
		_marker.show()
		if _pointer.x < 0: _ui.notify_mouse_entered()
		var motion := InputEventMouseMotion.new()
		motion.position = hit
		motion.global_position = hit
		motion.relative = hit - _pointer if _pointer.x >= 0 else Vector2.ZERO
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _mouse_down else 0
		_ui.push_input(motion, true)
		_scroll_delay -= delta
		var wheel := _right.get_vector2(&"stick").y
		if absf(wheel) > 0.55 and _scroll_delay <= 0.0:
			var direction := MOUSE_BUTTON_WHEEL_UP if wheel > 0.0 else MOUSE_BUTTON_WHEEL_DOWN
			_mouse_button(hit, direction, true)
			_mouse_button(hit, direction, false)
			_scroll_delay = 0.10
	_pointer = hit

func _panel_point() -> Vector2:
	var start := _panel.to_local(_right.global_position)
	var direction := _panel.global_basis.inverse() * -_right.global_basis.z
	if direction.z >= -0.001: return Vector2(-1, -1)
	var distance := -start.z / direction.z
	if distance <= 0.0: return Vector2(-1, -1)
	var point := start + direction * distance
	var uv := Vector2(point.x / PANEL_SIZE.x + 0.5, 0.5 - point.y / PANEL_SIZE.y)
	if not Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv): return Vector2(-1, -1)
	return uv * Vector2(UI_SIZE)

func _update_input(player: CharacterBody3D, game: Node3D, zombie: bool, modal: bool, tracking: bool) -> void:
	var trigger := tracking and _right.get_float(&"trigger") > 0.55
	var trigger_edge := _rising("trigger", trigger)
	if _mouse_down and (not trigger or not modal):
		_mouse_button(_pointer, MOUSE_BUTTON_LEFT, false)
	if modal and trigger_edge and _pointer.x >= 0.0:
		_mouse_button(_pointer, MOUSE_BUTTON_LEFT, true)

	if _rising("back", tracking and _right.is_button_pressed(&"secondary")):
		if is_instance_valid(_launcher.get("_storyboard")):
			_launcher.get("_storyboard").call("_finish")
		else:
			_key(KEY_ESCAPE)
	var move := _left.get_vector2(&"stick").limit_length() if player != null and not modal else Vector2.ZERO
	if move.length() < 0.24: move = Vector2.ZERO
	var strengths := [-move.x, move.x, move.y, -move.y]
	for index: int in range(MOVE_ACTIONS.size()):
		_hold(MOVE_ACTIONS[index], strengths[index])
	_hold("run", float(not modal and _left.get_float(&"grip") > 0.6))
	_hold("jump", float(not modal and tracking and _right.is_button_pressed(&"primary")))
	var turn := _right.get_vector2(&"stick").x if tracking and not modal else 0.0
	if absf(turn) < 0.32:
		_turn_locked = false
	elif absf(turn) > 0.7 and not _turn_locked and player != null:
		player.rotate_y(-signf(turn) * deg_to_rad(30.0))
		_turn_locked = true

	var grip_edge := _rising("grip", tracking and _right.get_float(&"grip") > 0.6)
	var map_edge := _rising("map", _left.is_button_pressed(&"primary"))
	var journal_edge := _rising("journal", _left.is_button_pressed(&"secondary"))
	var reload_edge := _rising("reload", tracking and _right.is_button_pressed(&"stick_click"))
	var slot_edge := _rising("slot", _left.get_float(&"trigger") > 0.6)
	if player == null or modal: return
	if grip_edge or (trigger_edge and not zombie): _bound_key("interact")
	if map_edge:
		if zombie: _key(KEY_I)
		else: _bound_key("destinations")
	if journal_edge:
		if zombie: _key(KEY_TAB)
		else: _bound_key("response_plan")
	if zombie:
		var equipped: Node3D = player.get("weapon_controller")
		if is_instance_valid(equipped) and player.get("input_enabled"):
			if reload_edge: equipped.call("start_reload")
			if slot_edge:
				var slots: Array = game.get("inventory").get_weapon_slots()
				var ids := slots.map(func(slot: Dictionary): return slot.id)
				var active := ids.find(equipped.get("current_weapon_id"))
				if not ids.is_empty(): player.call("switch_weapon_slot", (active + 1) % ids.size())
			if trigger and (trigger_edge or equipped.call("is_automatic")):
				equipped.call("trigger_fire")

func _rising(action: String, pressed: bool) -> bool:
	var result := pressed and not bool(_buttons.get(action, false))
	_buttons[action] = pressed
	return result

func _hold(action: String, strength: float) -> void:
	if strength > 0.0 and InputMap.has_action(action):
		Input.action_press(action, strength)
		_actions[action] = true
	elif _actions.erase(action):
		Input.action_release(action)

func _bound_key(action: String) -> void:
	var keys: Array = _launcher.settings.saved.bindings.get(action, [])
	if not keys.is_empty(): _key(keys[0])

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	_ui.push_input(event, true)

func _mouse_button(point: Vector2, button: MouseButton, pressed: bool) -> void:
	if button == MOUSE_BUTTON_LEFT: _mouse_down = pressed
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if _mouse_down else 0
	event.pressed = pressed
	_ui.push_input(event, true)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and is_instance_valid(_ui):
		_ui.push_input(event, true)
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	for action: String in _actions: Input.action_release(action)
	if is_instance_valid(_panel): _panel.mesh = null
	if is_instance_valid(_marker): _marker.mesh = null
