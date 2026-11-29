@tool
extends VBoxContainer
## Main-screen panel: a small toolbar above the map canvas.
## Remembers the view (pan/zoom) per scene for this editor session.

signal refresh_requested

const SceneModel := preload("../core/scene_model.gd")
const LayoutEngine := preload("../core/layout_engine.gd")
const MapCanvas := preload("map_canvas.gd")
const MapStyle := preload("map_style.gd")

var _canvas: MapCanvas
var _status: Label
var _style: MapStyle
var _model: SceneModel = null
var _scene_key: String = ""
var _views: Dictionary = {}


func _init() -> void:
	name = "MindMapPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style = MapStyle.new()

	var bar := HBoxContainer.new()
	add_child(bar)
	var frame_btn := Button.new()
	frame_btn.text = "Frame All"
	frame_btn.tooltip_text = "Fit the whole map in view (F)"
	frame_btn.flat = true
	frame_btn.pressed.connect(_on_frame_pressed)
	bar.add_child(frame_btn)
	var refresh_btn := Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.tooltip_text = "Rebuild the map from the scene"
	refresh_btn.flat = true
	refresh_btn.pressed.connect(_on_refresh_pressed)
	bar.add_child(refresh_btn)
	bar.add_child(VSeparator.new())
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	bar.add_child(_status)

	_canvas = MapCanvas.new()
	_canvas.hovered_changed.connect(_on_hovered_changed)
	add_child(_canvas)


func apply_theme(theme: Theme) -> void:
	_style.load_from_theme(theme)
	_canvas.queue_redraw()


## Show [param model] (already built). Restores the scene's last view, or frames it.
func show_model(model: SceneModel, scene_key: String) -> void:
	if scene_key != _scene_key and _scene_key != "":
		_views[_scene_key] = _canvas.get_view()
	var is_new_scene: bool = scene_key != _scene_key
	_scene_key = scene_key
	_model = model
	var layout: Dictionary = LayoutEngine.compute(model.children)
	_canvas.set_data(model, layout, _style)
	if is_new_scene:
		if _views.has(scene_key):
			_canvas.set_view(_views[scene_key])
		else:
			_canvas.frame_all()
	_update_status(-1)


func show_empty(message: String) -> void:
	if _scene_key != "":
		_views[_scene_key] = _canvas.get_view()
	_scene_key = ""
	_model = null
	_canvas.clear()
	_status.text = message


func _update_status(hovered: int) -> void:
	if _model == null or _model.size() == 0:
		return
	if hovered >= 0 and hovered < _model.size() and is_instance_valid(_model.nodes[hovered]):
		var node: Node = _model.nodes[hovered]
		var path: String = "." if hovered == 0 else String(_model.root.get_path_to(node))
		var extra: String = ""
		if _model.is_instance[hovered] == 1:
			extra += "  ·  instance of " + node.scene_file_path.get_file()
		if _model.has_script[hovered] == 1:
			var node_script: Script = node.get_script()
			extra += "  ·  script " + node_script.resource_path.get_file()
		_status.text = "%s (%s)  ·  %s%s" % [node.name, node.get_class(), path, extra]
	else:
		_status.text = "%s  ·  %d nodes  ·  drag to pan, wheel to zoom, F to frame" % [
				_model.root.name, _model.size()]


func _on_hovered_changed(index: int) -> void:
	_update_status(index)


func _on_frame_pressed() -> void:
	_canvas.frame_all()


func _on_refresh_pressed() -> void:
	refresh_requested.emit()
