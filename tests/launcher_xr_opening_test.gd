extends SceneTree

const XRSession := preload("res://scripts/xr/xr_session.gd")
const Settings := preload("res://scripts/launcher/settings_store.gd")
const CampusQuality := preload("res://scripts/launcher/campus_quality.gd")

var _checks := 0
var _failures: Array[String] = []
var _fixture := "res://tmp/xr-opening-%d" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition: _failures.append(description)

func _wait_for(condition: Callable, timeout_msec: int = 15000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_msec
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return condition.call()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tmp"))
	var old_file := ConfigFile.new()
	old_file.set_value("meta", "version", 1)
	old_file.set_value("preferences", "graphics_preset", "high")
	old_file.save(_fixture + ".cfg")
	var session := XRSession.new()
	root.add_child(session)
	var app: Node = session._launcher
	app.test_preferences_path = _fixture + ".cfg"
	app.test_save_path = _fixture + ".json"
	var initialized := await _wait_for(func(): return app.initialized)
	_expect(initialized, "Headset launcher initializes inside the shared-world viewport")
	if not initialized:
		_finish()
		return

	_expect(session._ui.find_world_3d() == root.find_world_3d(), "Headset and game share one 3D world")
	_expect(session._ui.disable_3d, "The UI texture renders independently of the headset's 3D world")
	_expect(app.settings.saved.graphics_preset == "high", "An existing desktop graphics preset loads")
	_expect(root.msaa_3d == Viewport.MSAA_DISABLED and CampusQuality.requested_preset() == "low", "Separate headset quality defaults to Low and applies")
	app._on_view_intent(&"show_settings", {})
	var page: Node = app.view._pages.settings
	_expect(page._preset_option.selected == 0, "The headset Settings menu shows headset graphics quality")
	page._preset_option.item_selected.emit(1)
	page._story_option.item_selected.emit(1)
	app._on_view_intent(&"apply_settings", {})
	_expect(root.msaa_3d == Viewport.MSAA_2X, "Applying Medium updates real headset MSAA")
	var reread := Settings.new()
	reread.path = _fixture + ".cfg"
	reread.initialize(false)
	_expect(reread.saved.get("opening_story") == "manual", "Opening Story is saved and read back")
	_expect(reread.saved.get("vr_graphics_preset") == "medium" and reread.saved.graphics_preset == "high", "Desktop and headset quality save independently")

	session._panel.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, -2))
	session._right.global_transform = Transform3D.IDENTITY
	_expect(session._panel_point().is_equal_approx(Vector2(640, 360)), "The tracked pointer projects to the middle of the UI texture")
	session._right.global_position.x = 4
	_expect(session._panel_point().x < 0, "Pointers outside the VR panel miss the controls")
	var field := LineEdit.new()
	session._ui.add_child(field)
	field.grab_focus()
	session._keyboard.update_visibility(true)
	session._keyboard._show_keys()
	session._keyboard._insert("a")
	_expect(field.text == "a", "The virtual keyboard enters text into the focused game UI")
	field.queue_free()

	var action_map := load("res://openxr_action_map.tres") as OpenXRActionMap
	_expect(action_map != null and action_map.action_sets[0].actions.size() == 7, "The shipped Touch action map loads")
	_expect(action_map.interaction_profiles[0].bindings[0].get_path_count() == 2, "Right and left Touch bindings are present")
	var plus: OpenXRInteractionProfile = action_map.interaction_profiles[1]
	_expect(plus.interaction_profile_path == "/interaction_profiles/meta/touch_controller_plus" and plus.bindings == action_map.interaction_profiles[0].bindings,
		"Quest 3S Touch Plus has every movement, pointer and button binding")

	app._on_view_intent(&"back", {})
	app._on_view_intent(&"start_mission", {"mode_id":"zombie_rpg", "mission_id":"ZB-2026-001"})
	var story: Control = app._storyboard
	var opening_available := is_instance_valid(story)
	_expect(opening_available, "Starting After Hours opens its illustrated story")
	if opening_available:
		story._process(60.0)
		_expect(story._panel == 0, "Manual mode waits for the player")
		story._next.pressed.emit()
		_expect(story._panel == 1, "Next shows the next scene")
		story._previous.pressed.emit()
		_expect(story._panel == 0, "Previous goes back one scene")
		app.loader.test_frame_gate = true
		story._finish()
		_expect(app.state.value == "LOADING_GAME", "Finishing the story enters real mission loading")
		app._on_view_intent(&"cancel_loading", {"request_id":app.current_request})
	app._on_view_intent(&"start_mission", {"mode_id":"incident_response", "mission_id":"IR-2026-001", "skip_briefing":true})
	_expect(app.state.value == "LOADING_GAME" and app._storyboard == null, "Skip Opening Story goes straight to loading")
	app._on_view_intent(&"cancel_loading", {"request_id":app.current_request})
	await _wait_for(func(): return not app.loader._worker_busy)
	app.loader.test_frame_gate = false
	await _test_mission(app, "incident_response", "IR-2026-001")
	await _test_mission(app, "zombie_rpg", "ZB-2026-001")
	session.queue_free()
	await process_frame
	_finish()

func _test_mission(app: Node, mode: String, mission: String) -> void:
	app._on_view_intent(&"start_mission", {"mode_id":mode, "mission_id":mission, "skip_briefing":true})
	await _wait_for(func(): return app.state.value in ["READY", "ERROR"], 90000)
	_expect(app.state.value == "READY", mission + " loads inside the headset world")
	if app.state.value != "READY":
		if app.state.value == "LOADING_GAME":
			app._on_view_intent(&"cancel_loading", {"request_id":app.current_request})
		else:
			app._on_view_intent(&"return_to_menu", {})
		return
	app._on_view_intent(&"enter_game", {"request_id":app.current_request})
	await process_frame
	await process_frame
	var game: Node3D = app.game
	var player: CharacterBody3D = game.get("player")
	var xr_part: Node = player if mode == "zombie_rpg" else game
	_expect(app.state.value == "PLAYING" and xr_part.get("xr_active"), mission + " enters the game and activates VR input")
	var before := player.global_position
	Input.action_press("move_forward", 0.65)
	for frame: int in range(10): await physics_frame
	Input.action_release("move_forward")
	var travelled := player.global_position - before
	_expect(Vector2(travelled.x, travelled.z).length() > 0.03, mission + " accepts analog movement on its real campus")
	app._return_home()
	await process_frame

func _finish() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_fixture + ".cfg"))
	print("XR_OPENING_TEST ", JSON.stringify({"checks":_checks, "failures":_failures}))
	quit(0 if _failures.is_empty() else 1)
