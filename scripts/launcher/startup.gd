extends Node

const LAUNCHER := preload("res://scenes/launcher/boot.tscn")
const XR_SESSION := "res://scripts/xr/xr_session.gd"

func _ready() -> void:
	var standalone_quest := OS.has_feature("quest")
	var wants_xr := standalone_quest or "--vr" in OS.get_cmdline_user_args()
	if wants_xr:
		var openxr := XRServer.find_interface("OpenXR")
		if DisplayServer.get_name() != "headless" and openxr != null and (openxr.is_initialized() or openxr.initialize()):
			var session := (load(XR_SESSION) as Script).new() as Node
			add_child(session)
			return
	var launcher := LAUNCHER.instantiate()
	if standalone_quest:
		launcher.startup_message = "OpenXR could not start on this headset. Check the Meta Quest APK and relaunch from the headset library."
	elif wants_xr:
		launcher.startup_message = "OpenXR unavailable. Connect your headset and start its PC VR runtime."
	add_child(launcher)
