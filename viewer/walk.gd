extends Node3D
## Walk mode: walk through any glTF/GLB model as a person, then hop into its pipes and ride them.
##
## Desktop: godot --path viewer res://walk.tscn -- --model=PATH [--zones=ZONES.json] [--title=TEXT]
## Web:     walk.html?model=URL&zones=URL&title=TEXT  (export the "Web" preset with walk.tscn as main)
##
## WASD walk · click + mouse to look (Esc lets go) · Shift run · E what is this?
## R hop into the nearest pipe · while riding: J or R jump out, T next pipe run, Space pause · Q quit
##
## Pipes are found from the model itself: meshes named tube/pipe, or long thin straight meshes.
## Optional zones file colours the air by where it is (see docs/walk-mode.md):
##   {"zones": [{"name": "Raw air", "color": "#e1251b", "min": [x,y,z], "max": [x,y,z]}, ...]}
## First matching box wins. A see-through pane is drawn wherever a pipe crosses into a new zone,
## and the helper bulb next to you takes the colour of the pipe you are near.

const TECH := "res://characters/kenney/character.glb"
const WALK := 1.6
const RUN := 3.2
const RIDE := 0.35                  # meters per second inside a pipe
const JOIN := 0.22                  # pipe ends closer than this are treated as joined (fittings)
const PIPE_WORDS := ["tube", "pipe", "rohr"]
const CONDENSATE_WORDS := ["kondensat", "condensate", "drain", "hose", "schlauch"]
const MIN_PIPE_MM := 25.0           # thinner lines are condensate/control lines: drawn, not ridden
const FITTING_WORDS := ["din_en_10242", "fitting", "elbow", "tee", "union", "nipple", "coupling", "bushing", "valve", "layout_pipe", "layout_duct"]

var model: Node3D
var player: CharacterBody3D
var tech: Node3D
var cam: Camera3D
var hud: Label
var info: Label
var box := AABB()
var title := "cad-pose walk"
var yaw := 0.0                     # face the model from the front
var pitch := -0.3
var mode := "load"
var parts: Array = []               # [MeshInstance3D, center]
var see_through: Array = []         # pipes and fittings, see-through while riding
var solid_mats := {}
var glass: StandardMaterial3D
var runs: Array = []                # Curve3D per pipe run, longest first
var run_i := 0
var ride_off := 0.0
var paused := false
var puff: MeshInstance3D
var helper: MeshInstance3D
var zones: Array = []               # [{name, color, box: AABB}]
var trail: Array = []               # [point, zone index] along every run
var zone_now := -2


func _ready() -> void:
	_world()
	_ui()
	title = _arg("title", title)
	var src := _arg("model", "")
	if src.is_empty():
		info.text = "No model given. Use -- --model=PATH (desktop) or ?model=URL (web)."
		return
	var zsrc := _arg("zones", "")
	if not zsrc.is_empty():
		_read(zsrc, func(b: PackedByteArray): _parse_zones(b.get_string_from_utf8()))
	_read(src, _load_model)


# ---------- input arguments and loading ----------
func _arg(name: String, fallback: String) -> String:
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('%s') || ''" % name, true)
		return str(q) if str(q) != "" else fallback
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _read(src: String, done: Callable) -> void:
	if src.begins_with("http://") or src.begins_with("https://"):
		var http := HTTPRequest.new()
		add_child(http)
		http.request_completed.connect(
			func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
				http.queue_free()
				if result != HTTPRequest.RESULT_SUCCESS or code != 200:
					info.text = "Could not fetch %s (HTTP %d)" % [src, code]
					return
				done.call(body))
		http.request(src)
	else:
		done.call(FileAccess.get_file_as_bytes(src))


func _parse_zones(text: String) -> void:
	var d: Variant = JSON.parse_string(text)
	if typeof(d) != TYPE_DICTIONARY or not d.has("zones"):
		push_warning("Zones file is not {\"zones\": [...]}; ignoring it.")
		return
	for z in d.zones:
		var lo := Vector3(z.min[0], z.min[1], z.min[2])
		var hi := Vector3(z.max[0], z.max[1], z.max[2])
		zones.append({"name": str(z.name), "color": Color(str(z.get("color", "#e9f2ff"))), "box": AABB(lo, hi - lo)})
	if mode != "load":
		_trail_and_panes()


func _load_model(bytes: PackedByteArray) -> void:
	if bytes.is_empty():
		info.text = "Model file is empty or missing."
		return
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(bytes, "", state) != OK:
		info.text = "Not a readable glTF/GLB file."
		return
	model = doc.generate_scene(state)
	add_child(model)
	var size := Vector3.ZERO
	for m in model.find_children("*", "MeshInstance3D", true, false):
		size = size.max((m.global_transform * m.get_aabb()).size)
	if maxf(size.x, maxf(size.y, size.z)) > 200.0:  # millimetres in a metres format: a person needs metres
		model.scale = Vector3.ONE * 0.001
	_setup()


# ---------- build the walkable scene from the model ----------
func _setup() -> void:
	var first := true
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
		parts.append([m, b.get_center()])
		var path := String(model.get_path_to(m)).to_lower()
		if _has_any(path, PIPE_WORDS) or _has_any(path, FITTING_WORDS):
			see_through.append(m)
	var wall := StandardMaterial3D.new()
	wall.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wall.albedo_color = Color(0.85, 0.87, 0.9, 0.12)
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).to_lower().begins_with("wall"):
			m.material_override = wall
	glass = StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.85, 0.6, 0.35, 0.14)
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_floor()
	_solid()
	_player()
	_runs()
	_trail_and_panes()
	_set_mode("walk")
	print("walk: model %s, %d pipe runs" % [box.size, runs.size()])
	var shot := _arg("screenshot", "")
	if not shot.is_empty():
		_save_frame(shot)


func _solid() -> void:
	# Equipment and walls stop you; pipes and fittings don't (you ride those). One simplified
	# convex hull per part: a capsule against a dense CAD trimesh drops to 5 fps.
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if not see_through.has(m):
			(m as MeshInstance3D).create_convex_collision(true, true)


func _has_any(s: String, words: Array) -> bool:
	for w in words:
		if s.contains(w):
			return true
	return false


func _world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#3d6fd1")
	sm.sky_horizon_color = Color("#f2dcb0")
	sm.ground_horizon_color = Color("#8d949b")
	sm.ground_bottom_color = Color("#5d646b")
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 210, 0)
	fill.light_energy = 0.45
	add_child(fill)


func _floor() -> void:
	var y := box.position.y
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	body.position.y = y
	add_child(body)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1) * maxf(60.0, box.size.length() * 4.0)
	mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("#6b737b")
	fm.roughness = 1.0
	fm.metallic_specular = 0.0
	mi.material_override = fm
	mi.position = Vector3(box.get_center().x, y - 0.002, box.get_center().z)
	add_child(mi)


func _glow(r: float, col: Color, energy: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = r
	sp.height = r * 2.0
	mi.mesh = sp
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	mi.material_override = m
	add_child(mi)
	return mi


func _player() -> void:
	player = CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	player.add_child(cs)
	tech = load(TECH).instantiate()
	tech.scale = Vector3.ONE * 1.55
	player.add_child(tech)
	add_child(player)
	player.global_position = Vector3(box.get_center().x, box.position.y, box.end.z + 1.6)
	cam = Camera3D.new()
	cam.near = 0.003
	cam.far = 1000.0
	add_child(cam)
	cam.make_current()
	puff = _glow(0.006, Color("#e9f2ff"), 1.2)
	puff.visible = false
	helper = _glow(0.1, Color("#e9f2ff"), 0.8)
	helper.global_position = player.global_position + Vector3(0.5, 1.25, 0)


# ---------- pipe runs: chain straight pipe pieces end to end ----------
func _runs() -> void:
	# Air pipes only. Condensate lines (water) stay in the model but are not ridden for now:
	# skipped by name (drain, hose, condensate) or by being thinner than --min-pipe-mm.
	var min_d := float(_arg("min-pipe-mm", str(MIN_PIPE_MM))) / 1000.0
	var segs: Array = []
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.get_aabb()
		var s := [b.size.x, b.size.y, b.size.z]
		var ax := 0
		for i in 3:
			if s[i] > s[ax]:
				ax = i
		var others: Array = []
		for i in 3:
			if i != ax:
				others.append(s[i])
		var thick: float = others.max()
		if _has_any(String(model.get_path_to(m)).to_lower(), CONDENSATE_WORDS):
			continue
		if others.min() < min_d:
			continue
		var named := _has_any(String(m.name).to_lower(), PIPE_WORDS)
		var thin_straight: bool = thick < 0.15 and s[ax] > thick * 5.0
		if not (thin_straight and (named or s[ax] > 0.1)):
			continue
		var c := b.get_center()
		var h := Vector3.ZERO
		h[ax] = s[ax] * 0.5
		segs.append({"a": c - h, "b": c + h, "used": false})
	var made: Array = []
	for start in segs:
		if start.used:
			continue
		start.used = true
		var pts: Array = [start.a, start.b]
		_grow(segs, pts, true)
		_grow(segs, pts, false)
		if _len(pts) > 0.5:
			made.append(pts)
	made.sort_custom(func(x, y): return _len(x) > _len(y))
	for pts in made:
		var c := Curve3D.new()
		for p in pts:
			c.add_point(p)
		c.bake_interval = 0.01
		runs.append(c)


func _grow(segs: Array, pts: Array, at_end: bool) -> void:
	while true:
		var tip: Vector3 = pts[-1] if at_end else pts[0]
		var best = null
		var best_d := JOIN
		var flip := false
		for s in segs:
			if s.used:
				continue
			for k in 2:
				var d: float = tip.distance_to(s.a if k == 0 else s.b)
				if d < best_d:
					best_d = d
					best = s
					flip = k == 1
		if best == null:
			return
		best.used = true
		var near: Vector3 = best.b if flip else best.a
		var far: Vector3 = best.a if flip else best.b
		if at_end:
			pts.append(near)
			pts.append(far)
		else:
			pts.push_front(near)
			pts.push_front(far)


func _len(pts: Array) -> float:
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l


# ---------- zones: panes where the air changes, helper colour ----------
func zone_of(p: Vector3) -> int:
	for i in zones.size():
		if zones[i].box.has_point(p):
			return i
	return -1


func _trail_and_panes() -> void:
	trail.clear()
	for c in runs:
		var L: float = c.get_baked_length()
		var last := -2
		var off := 0.0
		while off <= L:
			var p: Vector3 = c.sample_baked(off)
			var z := zone_of(p)
			trail.append([p, z])
			if last != -2 and z != last and z >= 0:
				_pane(c, off, z)
			last = z
			off += 0.02


func _pane(c: Curve3D, off: float, z: int) -> void:
	var p: Vector3 = c.sample_baked(off)
	var q: Vector3 = c.sample_baked(minf(off + 0.03, c.get_baked_length()))
	var col: Color = zones[z].color
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.34, 0.34)
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, 0.38)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	add_child(mi)
	var dir := q - p
	if dir.length() < 0.0001:
		dir = Vector3.FORWARD
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	mi.global_transform = Transform3D(Basis(), p).looking_at(p + dir, up)
	var l := Label3D.new()
	l.text = zones[z].name
	l.font_size = 22
	l.pixel_size = 0.002
	l.outline_size = 6
	l.modulate = col.lightened(0.3)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = p + Vector3(0, 0.24, 0)
	add_child(l)


func _zone_near(p: Vector3, reach: float) -> int:
	var best := -1
	var bd := reach
	for t in trail:
		var d: float = p.distance_to(t[0])
		if d < bd:
			bd = d
			best = t[1]
	return best


func _paint(mi: MeshInstance3D, z: int) -> void:
	var col: Color = Color("#e9f2ff") if z < 0 else zones[z].color
	var m: StandardMaterial3D = mi.material_override
	m.albedo_color = m.albedo_color.lerp(col, 0.15)
	m.emission = m.albedo_color


func _zone_hud(z: int) -> void:
	if z == zone_now or zones.is_empty():
		return
	zone_now = z
	info.text = "Your helper: " + ("air" if z < 0 else zones[z].name)
	info.add_theme_color_override("font_color", Color("#f2c230") if z < 0 else zones[z].color.lightened(0.25))


# ---------- modes ----------
func _set_mode(m: String) -> void:
	mode = m
	var riding := m == "ride"
	tech.visible = not riding
	helper.visible = not riding
	puff.visible = riding
	for mi in see_through:
		if riding:
			if not solid_mats.has(mi):
				solid_mats[mi] = mi.material_override
			mi.material_override = glass
		elif solid_mats.has(mi):
			mi.material_override = solid_mats[mi]
	if riding:
		paused = false
		_board_nearest()
	_hud_text()


func _board_nearest() -> void:
	var at := player.global_position + Vector3(0, 1.0, 0)
	var bd := 1e9
	for i in runs.size():
		var c: Curve3D = runs[i]
		var off := c.get_closest_offset(at)
		var d := at.distance_to(c.sample_baked(off))
		if d < bd:
			bd = d
			run_i = i
			ride_off = off


func _jump_out() -> void:
	var c: Curve3D = runs[run_i]
	var p := c.sample_baked(ride_off)
	var q := c.sample_baked(minf(ride_off + 0.05, c.get_baked_length()))
	var side := (q - p).cross(Vector3.UP)
	side = side.normalized() * 0.5 if side.length() > 0.001 else Vector3(0.5, 0, 0)
	player.global_position = Vector3(p.x + side.x, box.position.y + 0.05, p.z + side.z)
	player.velocity = Vector3(0, 2.5, 0)
	if Vector2(q.x - p.x, q.z - p.z).length() > 0.001:
		yaw = atan2(-(q - p).x, -(q - p).z)
	helper.global_position = p
	_set_mode("walk")


func _hud_text() -> void:
	if mode == "walk":
		var hop := " · R hop in the nearest pipe" if runs.size() > 0 else ""
		hud.text = "WALK  ·  %s\nWASD walk · click + mouse look · Shift run · E what is this?%s · Q quit" % [title, hop]
	elif mode == "ride":
		var c: Curve3D = runs[run_i]
		hud.text = "RIDE  ·  pipe run %d of %d  ·  %.1f m of pipe\nSpace pause · J jump out · T next run · Q quit" % [run_i + 1, runs.size(), c.get_baked_length()]


# ---------- input ----------
func _unhandled_input(e: InputEvent) -> void:
	if mode == "load":
		return
	if e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * 0.004
		pitch = clampf(pitch - e.relative.y * 0.004, -1.2, 0.9)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_Q:
				get_tree().quit()
			KEY_R:
				if mode == "ride":
					_jump_out()
				elif runs.size() > 0:
					_set_mode("ride")
			KEY_J:
				if mode == "ride":
					_jump_out()
			KEY_T:
				if mode == "ride":
					run_i = (run_i + 1) % runs.size()
					ride_off = 0.0
					_hud_text()
			KEY_SPACE:
				paused = not paused
			KEY_E:
				_what_is_this()


func _what_is_this() -> void:
	var head := player.global_position + Vector3(0, 1.4, 0)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var best = null
	var best_d := 1e9
	for p in parts:
		var to: Vector3 = p[1] - head
		var d := to.length()
		if d < 2.5 and to.normalized().dot(fwd) > 0.3 and d < best_d:
			best_d = d
			best = p
	if best == null:
		info.text = "Nothing close. Walk up to a part and look at it."
		return
	var n := String(best[0].name).replace("_", " ").strip_edges()
	var parent := String(best[0].get_parent().name).replace("_", " ")
	info.text = "%s\n%s  ·  %.1f m away" % [n, parent, best_d]


# ---------- every frame ----------
func _physics_process(dt: float) -> void:
	if mode == "walk":
		_walk(dt)
	elif mode == "ride":
		_ride(dt)


func _walk(dt: float) -> void:
	var dir := Vector3.ZERO
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var r := Vector3(cos(yaw), 0, -sin(yaw))
	if Input.is_key_pressed(KEY_W): dir += f
	if Input.is_key_pressed(KEY_S): dir -= f
	if Input.is_key_pressed(KEY_D): dir += r
	if Input.is_key_pressed(KEY_A): dir -= r
	var spd := RUN if Input.is_key_pressed(KEY_SHIFT) else WALK
	dir = dir.normalized() * spd
	player.velocity.x = dir.x
	player.velocity.z = dir.z
	player.velocity.y -= 9.8 * dt
	player.move_and_slide()
	if dir.length() > 0.1:
		tech.rotation.y = lerp_angle(tech.rotation.y, atan2(dir.x, dir.z), 10 * dt)
	var ap: AnimationPlayer = tech.find_child("AnimationPlayer", true, false)
	if ap:
		var want := "walk" if dir.length() > 0.1 else "idle"
		if ap.has_animation(want) and ap.current_animation != want:
			ap.play(want, 0.2)
	var side := player.global_position + r * 0.55 + Vector3(0, 1.25 + sin(Time.get_ticks_msec() / 280.0) * 0.05, 0)
	helper.global_position = helper.global_position.lerp(side, 1.0 - exp(-6 * dt))
	var hz := _zone_near(helper.global_position, 1.6)
	_paint(helper, hz)
	_zone_hud(hz)
	var pivot := player.global_position + Vector3(0, 1.5, 0)
	var back := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	cam.global_position = cam.global_position.lerp(pivot + back * 2.6, 1.0 - exp(-10 * dt))
	cam.look_at(pivot, Vector3.UP)


func _ride(dt: float) -> void:
	var c: Curve3D = runs[run_i]
	var L := c.get_baked_length()
	if not paused:
		ride_off = minf(ride_off + RIDE * dt, L)
	var p := c.sample_baked(ride_off)
	if ride_off >= L and not paused:
		info.text = "End of the line. Press J to jump out."
	var ahead := c.sample_baked(minf(ride_off + 0.06, L))
	var behind := c.sample_baked(maxf(ride_off - 0.05, 0.0))
	puff.global_position = ahead
	var pz := zone_of(p)
	_paint(puff, pz)
	_zone_hud(pz)
	var dirv := ahead - behind
	if dirv.length() < 0.0001:
		return
	var up := Vector3.UP if absf(dirv.normalized().dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var t := Transform3D(Basis(), behind).looking_at(ahead + dirv.normalized() * 0.05, up)
	cam.global_transform = cam.global_transform.interpolate_with(t, 1.0 - exp(-12 * dt))


# ---------- overlay ----------
func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(20, 16)
	hud.add_theme_font_size_override("font_size", 22)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 8)
	layer.add_child(hud)
	info = Label.new()
	info.anchor_top = 1.0
	info.anchor_bottom = 1.0
	info.offset_top = -110
	info.offset_left = 20
	info.add_theme_font_size_override("font_size", 26)
	info.add_theme_color_override("font_color", Color("#f2c230"))
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 8)
	layer.add_child(info)


func _save_frame(path: String) -> void:
	for i in 30:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("Saved %s" % path)
	get_tree().quit()
