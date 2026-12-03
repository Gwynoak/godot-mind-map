@tool
extends RefCounted
## Colours, fonts and icons for the map, taken from the editor theme so the
## map follows dark and light editor themes. Every lookup has a fallback.

var background := Color(0.13, 0.14, 0.17)
var node_fill := Color(0.21, 0.23, 0.28)
var node_outline := Color(0.45, 0.48, 0.55)
var root_outline := Color(0.44, 0.73, 0.98)
var instance_outline := Color(0.95, 0.75, 0.35)
var hover_outline := Color(1.0, 1.0, 1.0)
var link_color := Color(0.55, 0.58, 0.65, 0.8)
var label_color := Color(0.88, 0.89, 0.92)
var selected_color := Color(0.42, 0.85, 0.45)
## Signal cross-links: a violet that stands apart from the accent (root),
## warning (instances) and success (selection) colours.
var signal_color := Color(0.74, 0.56, 1.0)
var font: Font = null

var _theme: Theme = null
var _icon_cache: Dictionary = {}


func load_from_theme(theme: Theme) -> void:
	_theme = theme
	_icon_cache.clear()
	font = ThemeDB.fallback_font
	if theme == null:
		return
	var base: Color = _color("base_color", background)
	var accent: Color = _color("accent_color", root_outline)
	var text: Color = _color("font_color", label_color)
	var dark: bool = base.get_luminance() < 0.5
	background = base.darkened(0.25) if dark else base.darkened(0.05)
	node_fill = base.lightened(0.08) if dark else base.lightened(0.6)
	node_outline = text.lerp(base, 0.55)
	root_outline = accent
	hover_outline = text
	link_color = Color(text.lerp(base, 0.4), 0.8)
	label_color = text
	instance_outline = _color("warning_color", instance_outline)
	selected_color = _color("success_color", selected_color)
	signal_color = Color(0.74, 0.56, 1.0) if dark else Color(0.5, 0.28, 0.85)
	if theme.has_font("main", "EditorFonts"):
		font = theme.get_font("main", "EditorFonts")


## Editor icon for a class name (falls back to the "Node" icon, then null).
func icon_for(class_name_str: String) -> Texture2D:
	if _icon_cache.has(class_name_str):
		return _icon_cache[class_name_str]
	var tex: Texture2D = null
	if _theme != null:
		if _theme.has_icon(class_name_str, "EditorIcons"):
			tex = _theme.get_icon(class_name_str, "EditorIcons")
		elif _theme.has_icon("Node", "EditorIcons"):
			tex = _theme.get_icon("Node", "EditorIcons")
	_icon_cache[class_name_str] = tex
	return tex


func _color(color_name: String, fallback: Color) -> Color:
	if _theme != null and _theme.has_color(color_name, "Editor"):
		return _theme.get_color(color_name, "Editor")
	return fallback


## A clockwise circular-arrow (↻) mouse cursor, [param px] square: white with
## a dark outline so it reads on any background. Built pixel by pixel so it
## needs no image file.
static func rotate_cursor_image(px: int) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(px, px) * 0.5
	var r: float = float(px) * 0.30
	var half_w: float = maxf(1.0, float(px) * 0.06)
	var outline: float = maxf(1.0, float(px) * 0.05)
	var a0: float = deg_to_rad(-30.0)
	var a1: float = deg_to_rad(215.0)
	# Arrowhead triangle at the arc's end, pointing clockwise.
	var tip: Vector2 = c + Vector2.from_angle(a1) * r
	var tangent: Vector2 = Vector2.from_angle(a1 + PI * 0.5)
	var normal: Vector2 = Vector2.from_angle(a1)
	var head: float = float(px) * 0.20
	var tri := PackedVector2Array([tip + tangent * head * 1.3, tip - normal * head * 0.8, tip + normal * head * 0.8])
	for y: int in px:
		for x: int in px:
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var d: float = INF
			var ang: float = wrapf((p - c).angle(), a0, a0 + TAU)
			if ang <= a1:
				d = absf(p.distance_to(c) - r) - half_w
			var in_tri: bool = Geometry2D.is_point_in_polygon(p, tri)
			if in_tri:
				d = minf(d, -1.0)
			else:
				var edge: float = INF
				for k: int in 3:
					var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, tri[k], tri[(k + 1) % 3])
					edge = minf(edge, p.distance_to(q))
				d = minf(d, edge)
			if d <= 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
			elif d <= outline:
				img.set_pixel(x, y, Color(0.08, 0.08, 0.1, 1))
	return img
