@tool
extends ConfirmationDialog
## "Connect a Signal" popup for a map connect-drag (v0.7.1): pick one of the
## source's signals and the receiving method on the target (existing, or a
## new one that gets a stub). Like Godot's own Connect dialog, cut down.

const MethodStub := preload("../core/method_stub.gd")

## OK pressed with a valid choice.
signal connection_chosen(signal_name: String, method_name: String, flags: int, go_to: bool)

var _source: Node = null
var _target: Node = null
var _header: Label
var _filter: LineEdit
var _signals: ItemList
var _method: LineEdit
var _pick: Button
var _status: Label
var _deferred: CheckBox
var _one_shot: CheckBox
var _go_to: CheckBox
# The method name still follows the selected signal until the user types.
var _method_auto: bool = true
# Edit mode (v0.7.3): the connection being edited ({} = a new connection).
var _editing: Dictionary = {}


func _init() -> void:
	title = "Connect a Signal"
	ok_button_text = "Connect"
	min_size = Vector2i(760, 440)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	_header = Label.new()
	root.add_child(_header)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	root.add_child(cols)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.4
	cols.add_child(left)
	var sig_label := Label.new()
	sig_label.text = "Signal"
	left.add_child(sig_label)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Filter signals"
	_filter.clear_button_enabled = true
	_filter.text_changed.connect(_on_filter_changed)
	left.add_child(_filter)
	_signals = ItemList.new()
	_signals.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_signals.item_selected.connect(_on_signal_selected)
	_signals.item_activated.connect(_on_signal_activated)
	left.add_child(_signals)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var m_label := Label.new()
	m_label.text = "Receiver method"
	right.add_child(m_label)
	var m_row := HBoxContainer.new()
	right.add_child(m_row)
	_method = LineEdit.new()
	_method.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_method.text_changed.connect(_on_method_typed)
	_method.text_submitted.connect(_on_method_submitted)
	m_row.add_child(_method)
	_pick = Button.new()
	_pick.text = "Pick…"
	_pick.tooltip_text = "Choose an existing method of the receiver"
	_pick.pressed.connect(_on_pick_pressed)
	m_row.add_child(_pick)
	right.add_child(HSeparator.new())
	_deferred = CheckBox.new()
	_deferred.text = "Deferred"
	_deferred.tooltip_text = "Call the method at idle time (CONNECT_DEFERRED)"
	right.add_child(_deferred)
	_one_shot = CheckBox.new()
	_one_shot.text = "One Shot"
	_one_shot.tooltip_text = "Disconnect after the first emission (CONNECT_ONE_SHOT)"
	right.add_child(_one_shot)
	_deferred.toggled.connect(_on_option_toggled)
	_one_shot.toggled.connect(_on_option_toggled)
	_go_to = CheckBox.new()
	_go_to.text = "Go to method after connecting"
	right.add_child(_go_to)
	# Why Connect is (or isn't) available, full width under the lists.
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 44)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(_status)
	confirmed.connect(_on_confirmed)


## Fill the dialog for a connection from [param source] to [param target].
## With [param existing] ({signal, method, flags}) it edits that connection.
func open_for(source: Node, target: Node, existing: Dictionary = {}) -> void:
	_source = source
	_target = target
	_editing = existing
	var editing: bool = not existing.is_empty()
	title = "Edit Connection" if editing else "Connect a Signal"
	ok_button_text = "Save" if editing else "Connect"
	_header.text = "From  %s  →  to  %s" % [source.name, target.name]
	_filter.text = ""
	_method.text = String(existing.get("method", ""))
	_method_auto = not editing
	# v0.9.2: new connections start with the options used last time (per
	# project); edits show the connection's own flags.
	var flags: int = int(existing.get("flags", 0)) if editing else int(_pref("flags", 0))
	_deferred.button_pressed = (flags & Object.CONNECT_DEFERRED) != 0
	_one_shot.button_pressed = (flags & Object.CONNECT_ONE_SHOT) != 0
	_go_to.button_pressed = bool(_pref("go_to", _go_to.button_pressed))
	_fill_signals()
	if editing:
		for k: int in _signals.item_count:
			var meta: Variant = _signals.get_item_metadata(k)
			if meta is Dictionary and String((meta as Dictionary)["name"]) == String(existing["signal"]):
				_signals.select(k)
				_signals.ensure_current_is_visible()
	_validate()
	popup_centered()
	# Focus a button, not a text field or the list: C is usually still held
	# from the drag and would type into them (or jump the list's search).
	get_cancel_button().grab_focus.call_deferred()


## Signals of the source, grouped like the Node dock: its script's, then each
## engine class from the most derived up.
func _fill_signals() -> void:
	_signals.clear()
	var needle: String = _filter.text.strip_edges().to_lower()
	var groups: Array = []
	var script: Script = _source.get_script() as Script
	if script != null:
		var label: String = script.resource_path.get_file()
		groups.append([label if label != "" else "Script", script.get_script_signal_list()])
	var cls: String = _source.get_class()
	while cls != "":
		groups.append([cls, ClassDB.class_get_signal_list(cls, true)])
		cls = ClassDB.get_parent_class(cls)
	for group: Array in groups:
		var shown: Array[Dictionary] = []
		for sig: Dictionary in group[1]:
			if needle == "" or String(sig["name"]).to_lower().contains(needle):
				shown.append(sig)
		if shown.is_empty():
			continue
		var h: int = _signals.add_item(String(group[0]))
		_signals.set_item_disabled(h, true)
		_signals.set_item_selectable(h, false)
		_signals.set_item_custom_fg_color(h, Color(1, 1, 1, 0.5))
		for sig: Dictionary in shown:
			var text: String = "    %s(%s)" % [sig["name"], MethodStub.params_text(sig.get("args", []))]
			var k: int = _signals.add_item(text)
			_signals.set_item_metadata(k, sig)
	_validate()


func _selected_signal() -> Dictionary:
	var picked: PackedInt32Array = _signals.get_selected_items()
	if picked.is_empty():
		return {}
	var meta: Variant = _signals.get_item_metadata(picked[0])
	return meta if meta is Dictionary else {}


func _on_filter_changed(_text: String) -> void:
	var keep: String = String(_selected_signal().get("name", ""))
	_fill_signals()
	for k: int in _signals.item_count:
		var meta: Variant = _signals.get_item_metadata(k)
		if meta is Dictionary and String((meta as Dictionary)["name"]) == keep:
			_signals.select(k)
	_validate()


func _on_signal_selected(_index: int) -> void:
	if _method_auto:
		_method.text = _default_name()
	_validate()


func _on_signal_activated(_index: int) -> void:
	_on_signal_selected(_index)
	if not get_ok_button().disabled:
		_on_confirmed()
		hide()


func _on_option_toggled(_on: bool) -> void:
	_validate()


func _on_method_typed(_text: String) -> void:
	_method_auto = false
	_validate()


func _on_method_submitted(_text: String) -> void:
	if not get_ok_button().disabled:
		_on_confirmed()
		hide()


func _on_pick_pressed() -> void:
	EditorInterface.popup_method_selector(_target, _on_method_picked, _method.text)


func _on_method_picked(method_name: String) -> void:
	if method_name == "":
		return
	_method.text = method_name
	_method_auto = false
	_validate()


func _default_name() -> String:
	var sig: String = String(_selected_signal().get("name", ""))
	if sig == "":
		return ""
	if _source == _target:
		var self_template: String = String(ProjectSettings.get_setting(
				"editor/naming/default_signal_callback_to_self_name", "_on_{signal_name}"))
		return MethodStub.default_method_name(self_template, String(_source.name), sig)
	var template: String = String(ProjectSettings.get_setting(
			"editor/naming/default_signal_callback_name", "_on_{node_name}_{signal_name}"))
	return MethodStub.default_method_name(template, String(_source.name), sig)


## True when the receiver already has [param method_name] (script or engine).
func target_has_method(method_name: String) -> bool:
	var script: Script = _target.get_script() as Script
	if script is GDScript and MethodStub.has_function((script as GDScript).source_code, method_name):
		return true
	return _target.has_method(method_name)


func _validate() -> void:
	var ok: bool = false
	var sig: Dictionary = _selected_signal()
	var method_name: String = _method.text.strip_edges()
	var script: Script = null if _target == null else _target.get_script() as Script
	if _source == null or _target == null:
		_status.text = ""
	elif sig.is_empty():
		_status.text = "Pick a signal of %s." % _source.name
	elif method_name == "" or not method_name.is_valid_identifier():
		_status.text = "Enter a valid method name."
	elif _is_unchanged(String(sig["name"]), method_name):
		ok = _flags_changed()
		_status.text = "Saves the new options." if ok \
				else "No changes yet: pick another signal or method, or change the options."
	elif _source.is_connected(String(sig["name"]), Callable(_target, method_name)):
		_status.text = "Already connected: %s.%s → %s.%s()." % [_source.name, sig["name"], _target.name, method_name]
	elif target_has_method(method_name):
		_status.text = "Uses the existing method %s() on %s." % [method_name, _target.name]
		ok = true
	elif script is GDScript:
		var where: String = script.resource_path.get_file() if script.resource_path != "" else "the built-in script"
		_status.text = "%s() doesn't exist yet: a stub will be added to %s." % [method_name, where]
		ok = true
	elif script == null:
		_status.text = "%s has no script. Attach one, or pick an existing method with Pick…." % _target.name
	else:
		_status.text = "%s() doesn't exist, and stubs can only be added to GDScript." % method_name
	get_ok_button().disabled = not ok
	var theme: Theme = EditorInterface.get_editor_theme()
	var good := Color(0.45, 0.85, 0.5)
	var bad := Color(1.0, 0.7, 0.3)
	if theme != null:
		good = theme.get_color("success_color", "Editor")
		bad = theme.get_color("warning_color", "Editor")
	if _status.text != "":
		_status.text = ("✔ " if ok else "⚠ ") + _status.text
	_status.add_theme_color_override("font_color", good if ok else bad)
	get_ok_button().tooltip_text = "" if ok else _status.text


func _on_confirmed() -> void:
	var sig: Dictionary = _selected_signal()
	var method_name: String = _method.text.strip_edges()
	if sig.is_empty() or method_name == "" or get_ok_button().disabled:
		return
	var flags: int = 0
	if _deferred.button_pressed:
		flags |= Object.CONNECT_DEFERRED
	if _one_shot.button_pressed:
		flags |= Object.CONNECT_ONE_SHOT
	if _editing.is_empty():
		_set_pref("flags", flags)
	_set_pref("go_to", _go_to.button_pressed)
	connection_chosen.emit(String(sig["name"]), method_name, flags, _go_to.button_pressed)


## True in edit mode when the signal and method are the edited connection's.
func _is_unchanged(signal_name: String, method_name: String) -> bool:
	return not _editing.is_empty() and signal_name == String(_editing["signal"]) \
			and method_name == String(_editing["method"])


func _flags_changed() -> bool:
	var old: int = int(_editing.get("flags", 0)) & (Object.CONNECT_DEFERRED | Object.CONNECT_ONE_SHOT)
	var now: int = 0
	if _deferred.button_pressed:
		now |= Object.CONNECT_DEFERRED
	if _one_shot.button_pressed:
		now |= Object.CONNECT_ONE_SHOT
	return old != now


## The connection being edited ({} when connecting a new one).
func editing() -> Dictionary:
	return _editing


## Signal info (name, args) of [param signal_name] on the source.
func signal_info(signal_name: String) -> Dictionary:
	for sig: Dictionary in _source.get_signal_list():
		if String(sig["name"]) == signal_name:
			return sig
	return {}


## Connect dialog options remembered per project (v0.9.2), in the editor's
## project metadata like the toolbar toggles.
func _pref(key: String, fallback: Variant) -> Variant:
	return EditorInterface.get_editor_settings().get_project_metadata("godot_mind_map", "connect_" + key, fallback)


func _set_pref(key: String, value: Variant) -> void:
	EditorInterface.get_editor_settings().set_project_metadata("godot_mind_map", "connect_" + key, value)
