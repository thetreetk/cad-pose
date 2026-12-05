extends Node3D
## Loads one glTF/GLB model at run time and frames it.
## Web build: pass ?model=URL in the page address.
## Desktop: pass --model=PATH_OR_URL after `--` on the command line.
## Add --screenshot=PNG_PATH to save one frame and quit (for docs and tests).

@onready var model_root: Node3D = $Model
# Untyped on purpose: works on a fresh checkout before Godot builds its class cache.
@onready var camera = $Camera


func _ready() -> void:
	var src := _model_source()
	if src.is_empty():
		push_warning("No model given. Use ?model=URL (web) or -- --model=PATH (desktop).")
		return
	if src.begins_with("http://") or src.begins_with("https://"):
		_fetch(src)
	else:
		_load_bytes(FileAccess.get_file_as_bytes(src))


func _user_arg(name: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.trim_prefix("--%s=" % name)
	return ""


func _model_source() -> String:
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('model') || ''", true)
		return str(q)
	return _user_arg("model")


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
	var shot := _user_arg("screenshot")
	if not shot.is_empty():
		_save_frame(shot)


func _save_frame(path: String) -> void:
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("Saved %s" % path)
	get_tree().quit()


func _bounds(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mesh.global_transform * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
