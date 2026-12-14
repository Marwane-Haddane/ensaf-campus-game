extends "res://scripts/launcher/zombie_storyboard.gd"
## Opening adapted from design/incident.json: a paused, fictional response case.

func _init() -> void:
	heading = "THE BORROWED SESSION    /    OPENING STORY"
	art_directory = "res://assets/launcher/cyber-story/"
	panels = [
		["01-signout.webp", "ENSA Fès · Computer lab", "LAST STUDENT OUT", "AT THE LAB DESK", "“I signed out,” the student tells lab support as she leaves. A few minutes later, the portal shows her session is still active.", Color("ffbe45")],
		["02-alert.webp", "lab-ws-07 · Campus alert", "THE SESSION RETURNS", "CASE IR-2026-001", "Lab support gets a second alert. The same session has appeared from another source, and an unknown app ran on the workstation earlier.", Color("ff7b95")],
		["03-evidence.webp", "Response console · Evidence snapshot", "THE FIRST CLUE", "CAMPUS RESPONSE LEAD", "“I've paused the case for you. Read the timeline and preserve the evidence before you change the workstation.”", Color("5af5d1")],
		["04-contain.webp", "Workstation · Identity service", "TWO PLACES TO CHECK", "CAMPUS RESPONSE LEAD", "“We've got a workstation to isolate and a live session to revoke. Check both before you bring the lab back online.”", Color("ffae59")],
		["05-recover.webp", "Campus lab · Approved recovery image", "A CLEAN START", "LAB SUPPORT", "“The next class needs this lab. Verify the approved image and make sure the old session fails before you reconnect the machine.”", Color("78d8ff")],
		["06-handover.webp", "Campus reception · Response desk", "THE CASE IS YOURS", "FIRST OBJECTIVE", "Find a marked response workstation. Open Help to read the case file and record what you can prove.", Color("defb55")],
	]
