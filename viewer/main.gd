extends Node3D
## Loads one glTF/GLB model at run time and frames it.
## Web build: pass ?model=URL in the page address.
## Desktop: pass --model=PATH_OR_URL after `--` on the command line.

@onready var model_root: Node3D = $Model
@onready var camera: OrbitCamera = $Camera


func _ready() -> void:
	var src := _model_source()
	if src.is_empty():
		push_warning("No model given. Use ?model=URL (web) or -- --model=PATH (desktop).")
		return
	if src.begins_with("http://") or src.begins_with("https://"):
		_fetch(src)
	else:
		_load_bytes(FileAccess.get_file_as_bytes(src))


func _model_source() -> String:
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('model') || ''", true)
		return str(q)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model="):
			return arg.trim_prefix("--model=")
	return ""


func _fetch(url: String) -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(
		func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
			http.queue_free()
			if result != HTTPRequest.RESULT_SUCCESS or code != 200:
				push_error("Could not fetch %s (HTTP %d)" % [url, code])
				return
			_load_bytes(body))
	http.request(url)


func _load_bytes(bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		push_error("Model file is empty or missing.")
		return
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(bytes, "", state) != OK:
		push_error("Not a readable glTF/GLB file.")
		return
	var scene := doc.generate_scene(state)
	model_root.add_child(scene)
	var box := _bounds(scene)
	camera.frame(box)
	print("Loaded model, size %s" % box.size)


func _bounds(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mesh.global_transform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
