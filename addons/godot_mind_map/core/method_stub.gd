@tool
extends RefCounted
## Pure text helpers for connecting signals: default receiver names, method
## signatures from signal info, and the stub text to append to a script.
## Nothing here touches the editor or files.


## Default receiver name from Godot's naming template
## ("_on_{node_name}_{signal_name}"); the node name is snake_cased.
static func default_method_name(template: String, node_name: String, signal_name: String) -> String:
	var clean: String = _identifier(node_name.replace(" ", "_"))
	var out: String = template.replace("{node_name}", clean.to_snake_case())
	out = out.replace("{NodeName}", clean.to_pascal_case()).replace("{nodeName}", clean.to_camel_case())
	return out.replace("{signal_name}", signal_name)


static func _identifier(text: String) -> String:
	var re := RegEx.new()
	re.compile("[^A-Za-z0-9_]")
	return re.sub(text, "", true)


## Type hint for one signal argument (from get_signal_list()'s "args").
static func arg_type(arg: Dictionary) -> String:
	var t: int = int(arg.get("type", TYPE_NIL))
	if t == TYPE_NIL:
		return "Variant"
	if t == TYPE_OBJECT:
		var cls: String = String(arg.get("class_name", ""))
		return cls if cls != "" else "Object"
	return type_string(t)


## "viewport: Node, event: InputEvent, shape_idx: int" for a signal's args.
static func params_text(args: Array) -> String:
	var parts: PackedStringArray = []
	for k: int in args.size():
		var arg: Dictionary = args[k]
		var arg_name: String = String(arg.get("name", ""))
		if arg_name == "":
			arg_name = "arg%d" % k
		parts.append("%s: %s" % [arg_name, arg_type(arg)])
	return ", ".join(parts)


## How the script indents: a tab unless its first indented line uses spaces.
static func indent_of(source: String) -> String:
	for line: String in source.split("\n"):
		if line.begins_with("\t"):
			return "\t"
		if line.begins_with(" "):
			var n: int = 0
			while n < line.length() and line[n] == " ":
				n += 1
			return " ".repeat(n)
	return "\t"


## True when [param source] already defines func [param method_name].
static func has_function(source: String, method_name: String) -> bool:
	var re := RegEx.new()
	re.compile("(?m)^\\s*(static\\s+)?func\\s+" + method_name + "\\s*\\(")
	return re.search(source) != null


## Text to append to [param source] (as it is now) to add a stub method,
## leaving two blank lines before it, like Godot's Connect dialog.
static func stub_suffix(source: String, method_name: String, params: String) -> String:
	var lead: String = ""
	var trimmed: String = source.rstrip("\n")
	var trailing: int = source.length() - trimmed.length()
	if trimmed != "":
		lead = "\n".repeat(maxi(0, 3 - trailing))
	return "%sfunc %s(%s) -> void:\n%spass # Replace with function body.\n" % [
			lead, method_name, params, indent_of(source)]


## Where the Scene dock would suggest a new script for a node: next to the
## scene, named after the node in snake_case ("res://" for an unsaved scene).
static func default_script_path(scene_path: String, node_name: String) -> String:
	var folder: String = scene_path.get_base_dir() if scene_path != "" else "res://"
	if folder == "" or folder == "res:":
		folder = "res://"
	return folder.path_join(_identifier(node_name.replace(" ", "_")).to_snake_case() + ".gd")


# --- Connection labels (v0.8.4) --------------------------------------------

## Label text drawn along an arrow: "signal → method()".
static func connection_text(signal_name: String, method_name: String) -> String:
	return "%s → %s()" % [signal_name, method_name]


## Readable connection options ("Deferred, One Shot"), or "—" for none.
static func flags_text(flags: int) -> String:
	var parts := PackedStringArray()
	if flags & Object.CONNECT_DEFERRED:
		parts.append("Deferred")
	if flags & Object.CONNECT_ONE_SHOT:
		parts.append("One Shot")
	if flags & Object.CONNECT_REFERENCE_COUNTED:
		parts.append("Reference Counted")
	return "—" if parts.is_empty() else ", ".join(parts)
