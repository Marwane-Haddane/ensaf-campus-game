extends CanvasLayer

var viewport: SubViewport
var _toggle: Button
var _keys: PanelContainer
var _target: Control

func _ready() -> void:
	layer = 200
	_toggle = Button.new()
	_toggle.text = "Keyboard"
	_toggle.position = Vector2(1150, 10)
	_toggle.size = Vector2(120, 42)
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.pressed.connect(_show_keys)
	add_child(_toggle)
	_toggle.hide()

	_keys = PanelContainer.new()
	_keys.position = Vector2(348, 465)
	add_child(_keys)
	var column := VBoxContainer.new()
	_keys.add_child(column)
	for letters: String in ["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm.,-/"]:
		var row := HBoxContainer.new()
		column.add_child(row)
		for glyph: String in letters:
			_add_key(row, glyph, func(): _insert(glyph))
	var tools := HBoxContainer.new()
	column.add_child(tools)
	_add_key(tools, "Shift", _shift)
	_add_key(tools, "Space", func(): _insert(" "))
	_add_key(tools, "Backspace", func(): _press(KEY_BACKSPACE))
	_add_key(tools, "Enter", func(): _press(KEY_ENTER))
	_add_key(tools, "Done", _keys.hide)
	_keys.hide()

func update_visibility(modal: bool) -> void:
	var focused := viewport.gui_get_focus_owner()
	var editable: bool = (focused is LineEdit and focused.editable) or (focused is TextEdit and focused.editable)
	_toggle.visible = modal and editable
	if not _toggle.visible:
		_keys.hide()
		_target = null

func _add_key(row: HBoxContainer, caption: String, callback: Callable) -> void:
	var key := Button.new()
	key.text = caption
	key.focus_mode = Control.FOCUS_NONE
	key.custom_minimum_size = Vector2(48, 42)
	key.pressed.connect(callback)
	row.add_child(key)

var _uppercase := false

func _shift() -> void:
	_uppercase = not _uppercase
	var column := _keys.get_child(0)
	for row_index: int in range(column.get_child_count() - 1):
		for key: Button in column.get_child(row_index).get_children():
			key.text = key.text.to_upper() if _uppercase else key.text.to_lower()

func _show_keys() -> void:
	_target = viewport.gui_get_focus_owner()
	_keys.visible = not _keys.visible

func _insert(glyph: String) -> void:
	if _uppercase: glyph = glyph.to_upper()
	_press(KEY_NONE, glyph.unicode_at(0))

func _press(code: Key, unicode: int = 0) -> void:
	if not is_instance_valid(_target): return
	var event := InputEventKey.new()
	event.keycode = code
	event.unicode = unicode
	event.pressed = true
	viewport.push_input(event, true)
