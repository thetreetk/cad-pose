extends Node3D
## Walk mode: walk through any glTF/GLB model as a person, then hop into its pipes and ride them.
##
## Desktop: godot --path viewer res://walk.tscn -- --model=PATH [--zones=ZONES.json] [--title=TEXT]
## Web:     walk.html?model=URL&zones=URL&title=TEXT  (export the "Web" preset with walk.tscn as main)
##
## WASD walk · click + mouse to look (Esc lets go) · Shift run · E what is this?
## R hop into the nearest pipe. In the pipe you walk it: hold W forward, S back (Shift hurries),
## N / B next / previous stop, 1-3 pick a branch at a junction, J jump out, T next run · M map · Q quit
##
## Pipes are found from the model itself: meshes named tube/pipe, or long thin straight meshes.
## Optional zones file colours the air by where it is (see docs/walk-mode.md):
##   {"zones": [{"name": "Raw air", "color": "#e1251b", "min": [x,y,z], "max": [x,y,z]}, ...]}
## First matching box wins. A see-through pane is drawn wherever a pipe crosses into a new zone,
## and the helper bulb next to you takes the colour of the pipe you are near.

const TECH_FACE := 0.0              # extra turn so the walker faces where it walks
# Real-scale people, so the CAD reads at true size. Heights are US adult averages
# (CDC NHANES 2015-2018: men 175.4 cm, women 161.3 cm). G switches between them.
const AVATARS := [
	{"name": "Average US man", "height": 1.754, "scene": "res://characters/quaternius/Superhero_Male_FullBody.gltf", "anims": "res://characters/quaternius/UAL1_Standard.glb", "dress": true, "hair": "res://characters/quaternius/Hair_SimpleParted.gltf"},
	{"name": "Average US woman", "height": 1.613, "scene": "res://characters/quaternius/Superhero_Female_FullBody.gltf", "anims": "res://characters/quaternius/UAL1_Standard.glb", "dress": true, "hair": "res://characters/quaternius/Hair_Buns.gltf"},
	{"name": "Generic person", "height": 1.754, "scene": "res://characters/mannequiny/mannequiny.glb", "anims": ""},
]
# Godot's importer strips "_Loop" ("Idle_Loop" -> "Idle"), so both spellings are listed.
# Exact names are tried before partial ones: "idle" must not pick "Crouch_Idle".
const ANIM_NAMES := {"idle": ["idle_loop", "idle"], "walk": ["walk_loop", "walk", "run"], "run": ["jog_fwd_loop", "jog_fwd", "sprint_loop", "sprint", "run"]}
const WALK := 1.6
const RUN := 3.2
const RIDE := 0.35                  # meters per second inside a pipe
const JOIN := 0.22                  # pipe ends closer than this are treated as joined (fittings)
const PIPE_WORDS := ["tube", "pipe", "rohr"]
const CONDENSATE_WORDS := ["kondensat", "condensate", "drain", "hose", "schlauch"]
const MIN_PIPE_MM := 15.0           # thinner lines are condensate/control lines: drawn, not ridden (1/2" pipe is 21.3 mm)
const MIN_RUN := 0.15               # metres: shorter chains are not offered as rides
const VESSEL_WORDS := ["tank", "vessel", "receiver", "behälter", "kessel"]  # shells, not pipes
const PART_MESHES := 8              # a node with more meshes than this is an assembly, not a part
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
var run_od: Array = []              # pipe OD of each run, metres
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
var segs_all: Array = []            # {a, b, od} straight air pipe pieces
var stops: Array = []               # per run: [{off, name}] parts the pipe passes through
var next_stop := 0
var stop_hold := 0.0
var ride_vel := 0.0                 # m/s along the pipe, eased toward what W/S ask for
var speed := 1.0                    # +1 forward, -1 back, 0 stopped
var branches: Array = []            # [[run, offset]] you can switch to at the current spot
var anim: AnimationPlayer
var avatar_i := 0
var height := 1.754
var workwear: Array = []            # ShaderMaterials that dress the person; feet height updated each frame
var map_marker: MeshInstance3D
var map_box: Control
var card: Label
var walk_test := "--walk-test" in OS.get_cmdline_user_args()   # for recordings: keep walking forward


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
		zones.append({"name": str(z.name), "color": Color(str(z.get("color", "#e9f2ff"))), "box": AABB(lo, hi - lo),
			"scfm": float(z.get("scfm", 0)), "psig": float(z.get("psig", 100)), "t_f": float(z.get("T_F", 68))})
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
	_minimap()
	_set_mode("walk")
	if "--ride" in OS.get_cmdline_user_args() and runs.size() > 0:
		_set_mode("ride")
	print("walk: model %s, %d pipe runs" % [box.size, runs.size()])
	if "--list-parts" in OS.get_cmdline_user_args():
		# for checking part names: node name, mesh name, and what the cards will say
		for m in model.find_children("*", "MeshInstance3D", true, false):
			print("part: %s | mesh %s | %s" % [m.name, m.mesh.resource_name if m.mesh else "", _part_label(m)])
		for i in stops.size():
			print("run %d stops: %s" % [i + 1, ", ".join(stops[i].map(func(x): return x.name))])
	var shot := _arg("screenshot", "")
	if not shot.is_empty():
		_save_frame(shot)


func _solid() -> void:
	# Equipment and walls stop you; pipes and fittings don't (you ride those). One simplified
	# convex hull per part: a capsule against a dense CAD trimesh drops to 5 fps.
	for m in model.find_children("*", "MeshInstance3D", true, false):
		# walls are see-through glass and their hulls would fill the doorways, so you can walk in
		if not see_through.has(m) and not String(m.name).to_lower().begins_with("wall"):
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


func _avatar(i: int) -> void:
	# swap in person i, scaled to its real height, with idle/walk/run animations
	if tech:
		tech.queue_free()
	var a: Dictionary = AVATARS[i]
	height = a.height
	tech = load(a.scene).instantiate()
	player.add_child(tech)
	if a.anims != "":
		# the animation library shares the 65 bone names, so its clips play as-is
		var lib_src: Node = load(a.anims).instantiate()
		var src: AnimationPlayer = lib_src.find_child("AnimationPlayer", true, false)
		var ap := AnimationPlayer.new()
		tech.add_child(ap)
		ap.root_node = NodePath("..")
		ap.add_animation_library("", src.get_animation_library("").duplicate(true))
		lib_src.free()
		anim = ap
	else:
		anim = tech.find_child("AnimationPlayer", true, false)
	tech.scale = Vector3.ONE
	var h := _rest_height(tech)
	if h > 0.01:
		tech.scale = Vector3.ONE * (height / h)
	_dress(tech, a.get("dress", false))
	if a.has("hair"):
		_hair(tech, a.hair)
	var cs: CollisionShape3D = player.get_child(0)
	(cs.shape as CapsuleShape3D).height = height
	cs.position.y = height * 0.5
	if info:
		info.text = "You are: %s, %s" % [a.name, _feet(height)]


func _hair(n: Node3D, path: String) -> void:
	# hair is skinned to the same rig, so its mesh moves into the person's skeleton as-is
	# (tied back on the woman: loose long hair near running machinery is a shop-floor hazard)
	var skel: Skeleton3D = null
	for sk in n.find_children("*", "Skeleton3D", true, false):
		skel = sk
	if skel == null:
		return
	var src: Node = load(path).instantiate()
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		mi.get_parent().remove_child(mi)
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		# the free pack's hair texture is grey, made to be tinted: give it a natural brown
		for k in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(k)
			if m is StandardMaterial3D:
				var t: StandardMaterial3D = m.duplicate()
				t.albedo_color = Color("#5a3d27")
				mi.set_surface_override_material(k, t)
	src.free()


func _dress(n: Node3D, on: bool) -> void:
	# work coveralls and boots over the base body (these are learning CADs: dress for the shop floor)
	workwear.clear()
	if not on:
		return
	var sh: Shader = load("res://characters/workwear.gdshader")
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name).to_lower()
		if nm.contains("eye") or nm.contains("brow"):
			continue
		for k in mi.mesh.get_surface_count():
			var old: Material = mi.get_active_material(k)
			var m := ShaderMaterial.new()
			m.shader = sh
			if old is StandardMaterial3D and old.albedo_texture:
				m.set_shader_parameter("skin_tex", old.albedo_texture)
				m.set_shader_parameter("skin_tint", old.albedo_color)
			m.set_shader_parameter("collar", height * 0.815)
			m.set_shader_parameter("boot_top", height * 0.07)
			mi.set_surface_override_material(k, m)
			workwear.append(m)


func _rest_height(n: Node3D) -> float:
	# Height as loaded. The skeleton is the reliable measure (skinned mesh boxes can be off by
	# the armature scale); the mesh box is used when it agrees with it, since it includes the crown.
	var lo := 1e9
	var hi := -1e9
	for sk in n.find_children("*", "Skeleton3D", true, false):
		for b in sk.get_bone_count():
			var y: float = (sk.global_transform * sk.get_bone_global_pose(b)).origin.y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	var bones := (hi - lo) * 1.12 if hi > lo else 0.0
	lo = 1e9
	hi = -1e9
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.global_transform * mi.get_aabb()
		lo = minf(lo, b.position.y)
		hi = maxf(hi, b.end.y)
	var mesh := hi - lo if hi > lo else 0.0
	if bones > 0.0 and mesh > bones * 0.85 and mesh < bones * 1.3:
		return mesh
	return bones if bones > 0.0 else mesh


func _feet(m: float) -> String:
	var inches := roundi(m / 0.0254)
	return "%d'%d\" (%.2f m)" % [inches / 12, inches % 12, m]


func _player() -> void:
	player = CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	player.add_child(cs)
	add_child(player)
	avatar_i = clampi(int(_arg("avatar", "0")), 0, AVATARS.size() - 1)
	_avatar(avatar_i)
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
		var own := (_part_label(m) + "/" + String(m.name)).to_lower()  # the part's own names, not the kit's ("tank_drain")
		if _has_any(own, CONDENSATE_WORDS) or _has_any(own, VESSEL_WORDS):
			continue
		if others.min() < min_d:
			continue
		# Pipes, nipples and fittings alike: small pieces chained end to end make a run.
		if thick >= 0.15 or s[ax] < 0.02:
			continue
		var c := b.get_center()
		var h := Vector3.ZERO
		h[ax] = s[ax] * 0.5
		segs.append({"a": c - h, "b": c + h, "used": false, "od": thick})
	segs_all = segs
	var min_run: float = min(MIN_RUN, 0.4 * box.get_longest_axis_size())  # small kits still get a run
	var made: Array = []
	for start in segs:
		if start.used:
			continue
		start.used = true
		var pts: Array = [start.a, start.b]
		_grow(segs, pts, true)
		_grow(segs, pts, false)
		if _len(pts) > min_run:
			made.append(pts)
	made.sort_custom(func(x, y): return _len(x) > _len(y))
	for pts in made:
		var c := Curve3D.new()
		var last := Vector3.INF
		for p in pts:
			if last != Vector3.INF and p.distance_to(last) < 0.002:
				continue                  # fittings can add back-to-back duplicate points
			c.add_point(p)
			last = p
		c.bake_interval = 0.01
		runs.append(c)
	_find_stops()


func _part_path(m: Node) -> String:
	# The names that belong to this part: the mesh and its ancestors up to the first one
	# that holds a whole assembly (more than PART_MESHES meshes).
	var out := String(m.name)
	var n := m.get_parent()
	while n and n != model:
		if n.find_children("*", "MeshInstance3D", true, false).size() > PART_MESHES:
			break
		out += "/" + String(n.name)
		n = n.get_parent()
	return out.to_lower()


func _part_label(m: Node) -> String:
	# "07_item7_ELBOW-050:1" -> "ELBOW-050"; Godot's "TANK-A (11)2" -> "TANK-A".
	# The mesh keeps the name the CAD gave it ("<file>_06_item6_<pn> (2)"); Godot only renames
	# the node of a duplicate ("06_item6_<pn>2"), so read the mesh name first.
	if m is MeshInstance3D and m.mesh and m.mesh.resource_name != "":
		var hit_mesh := RegEx.create_from_string("(?:^|_)\\d+_item\\d+_(.+)$").search(m.mesh.resource_name)
		if hit_mesh:
			return _strip_copies(hit_mesh.get_string(1)).replace("_", " ")
	var re := RegEx.create_from_string("^\\d+_item\\d+_(.+?)([:_]\\d+)?$")
	var n := m
	while n and n != model:
		var hit := re.search(String(n.name))
		if hit:
			return _base_name(hit.get_string(1)).replace("_", " ")
		n = n.get_parent()
	var t := _base_name(String(m.name))
	# Godot renames a duplicate node ("X" -> "X2") but not its mesh: trust the mesh's own name
	# when the node name is just that plus a copy digit.
	if m is MeshInstance3D and m.mesh and m.mesh.resource_name != "":
		var r := _base_name(m.mesh.resource_name)
		if r != "" and t.begins_with(r) and t.length() - r.length() <= 2 and (t == r or t.substr(r.length()).is_valid_int()):
			t = r
	return t.replace("_", " ").strip_edges()


var _names := {}


func _base_name(raw: String) -> String:
	# Drop the copy numbers that CAD and Godot add, again and again until none is left:
	# "VALVE-B (2)2" -> "VALVE-B", "X (4)" -> "X", ":1" / "_1" / ".001", and Godot's glued
	# digit "NIP-A2" -> "NIP-A" when "NIP-A" is also a (cleaned) name in the model.
	if _names.is_empty():
		for n in model.find_children("*", "", true, false):
			_names[_strip_copies(String(n.name))] = true
	var t := _strip_copies(raw)
	for k in [1, 2]:
		if t.length() > k + 2 and t.right(k).is_valid_int():
			var base := _strip_copies(t.left(t.length() - k))
			if _names.has(base):
				return base
	return t


func _strip_copies(raw: String) -> String:
	var re := RegEx.create_from_string("\\s*\\(\\d+\\)\\s*\\d*\\s*$|[:_.]\\d+\\s*$|\\s+\\d+\\s*$")
	var t := raw.strip_edges()
	while true:
		var u := re.sub(t, "", false).strip_edges()
		if u == t or u == "":
			return t
		t = u
	return t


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


# ---------- what you pass on a ride ----------
const NOMINAL := [[0.0213, "1/2\""], [0.0269, "3/4\""], [0.0337, "1\""], [0.0424, "1-1/4\""],
	[0.0483, "1-1/2\""], [0.0603, "2\""], [0.0761, "2-1/2\""], [0.0889, "3\""], [0.1143, "4\""]]
const DIN_FITTINGS := {"A1": "90° elbow", "A4": "90° street elbow", "B1": "tee", "C1": "cross",
	"M2": "socket", "N8": "hex nipple", "N4": "reducing nipple", "N2": "close nipple", "P4": "bushing",
	"T1": "cap", "T9": "plug", "U1": "union", "U2": "union", "U11": "union elbow", "G1": "45° elbow"}


func pipe_size(od: float) -> String:
	for n in NOMINAL:
		if absf(od - n[0]) < 0.0035:
			return "%s pipe (%.1f mm OD)" % [n[1], od * 1000.0]
	return "%.0f mm OD pipe" % (od * 1000.0)


func part_label(node: Node) -> String:
	# Readable name for a CAD part. DIN EN 10242 malleable fittings are decoded (A1 = 90° elbow ...).
	var raw := String(node.name)
	var up := raw.to_upper()
	var i := up.find("10242")
	if i >= 0:
		var bits := raw.substr(i).split("_", false)
		# bits: 10242, year, code, size parts..., v
		if bits.size() >= 3:
			var code: String = bits[2].to_upper()
			var size_txt := ""
			if bits.size() >= 5:
				size_txt = "%s.%s" % [bits[3], bits[4].split("x")[0]]
			var inch := _inch(float(size_txt)) if size_txt != "" else ""
			return "%s %s (DIN EN 10242 %s)" % [inch, DIN_FITTINGS.get(code, "fitting"), code]
	if RegEx.create_from_string("^\\d+_item\\d+_").search(raw):
		return _part_label(node)  # "07_item7_ELBOW-050:1" -> "ELBOW-050"
	var t := raw.replace("_", " ").replace("-", " ").strip_edges()
	while t.length() > 0 and (t[-1].is_valid_int() or t[-1] == " " or t[-1] == "."):
		t = t.substr(0, t.length() - 1)
	return t if t != "" else String(node.get_parent().name)


func _inch(v: float) -> String:
	var whole := int(v)
	var frac := v - whole
	var f := ""
	for pair in [[0.25, "1/4"], [0.375, "3/8"], [0.5, "1/2"], [0.75, "3/4"]]:
		if absf(frac - pair[0]) < 0.01:
			f = pair[1]
	if whole > 0 and f != "":
		return "%d-%s\"" % [whole, f]
	if whole > 0:
		return "%d\"" % whole
	return f + "\""


func _find_stops() -> void:
	stops.clear()
	run_od.clear()
	_names.clear()  # every node is loaded by now
	for c in runs:
		var list: Array = []
		var items := {}
		for p in parts:
			var m: MeshInstance3D = p[0]
			var own := (_part_label(m) + "/" + String(m.name)).to_lower()
			if _has_any(own, CONDENSATE_WORDS) or _has_any(own, VESSEL_WORDS):
				continue
			var b: AABB = m.global_transform * m.get_aabb()
			if b.size.length() > 0.6 or b.size.length() < 0.01:
				continue
			var nm := String(m.name).to_lower()
			if nm.begins_with("aux") or nm.begins_with("wall") or nm.begins_with("floor"):
				continue
			if _has_any(nm, PIPE_WORDS) and not nm.contains("10242"):
				continue
			var off: float = c.get_closest_offset(p[1])
			if c.sample_baked(off).distance_to(p[1]) > 0.06:
				continue
			var label := part_label(m) if String(m.name).contains("10242") else _part_label(m)
			# one stop per item instance: all meshes of one item share the stop nearest the run
			var key := _item_of(m)
			var d: float = c.sample_baked(off).distance_to(p[1])
			if items.has(key):
				if d < items[key].d:
					items[key].off = off
					items[key].d = d
				continue
			items[key] = {"off": off, "name": label, "d": d}
		for k in items:
			list.append(items[k])
		list.sort_custom(func(x, y): return x.off < y.off)
		# one part, one stop: a valve's body, handle and caps are the same valve
		var merged: Array = []
		for st in list:
			if merged.is_empty() or merged[-1].name != st.name:
				merged.append(st)
		stops.append(merged)
		run_od.append(_run_od(c))


func _item_of(m: Node) -> Node:
	# the outermost "NN_itemN_..." node above a mesh: one placed copy of one part
	var re := RegEx.create_from_string("^\\d+_item\\d+_")
	var best: Node = m
	var n := m
	while n and n != model:
		if re.search(String(n.name)):
			best = n
		n = n.get_parent()
	return best


func _run_od(c: Curve3D) -> float:
	# the pipe a run is made of: the diameter covering most of its length (fittings are short)
	var by_od := {}
	for sg in segs_all:
		var mid: Vector3 = (sg.a + sg.b) * 0.5
		if c.sample_baked(c.get_closest_offset(mid)).distance_to(mid) < 0.03:
			var key := snappedf(sg.od, 0.0005)
			by_od[key] = by_od.get(key, 0.0) + sg.a.distance_to(sg.b)
	var best := 0.0
	var most := 0.0
	for k in by_od:
		if by_od[k] > most:
			most = by_od[k]
			best = k
	return best


func _od_at(p: Vector3) -> float:
	var best := 0.0
	var bd := 1e9
	for s in segs_all:
		var q := Geometry3D.get_closest_point_to_segment(p, s.a, s.b)
		var d := q.distance_to(p)
		if d < bd:
			bd = d
			best = s.od
	return best


# Sch 40 steel pipe, outside -> inside diameter in inches (ASME B36.10 NPS 1/4 to 6).
const SCH40 := [[0.540, 0.364], [0.675, 0.493], [0.840, 0.622], [1.050, 0.824], [1.315, 1.049],
	[1.660, 1.380], [1.900, 1.610], [2.375, 2.067], [2.875, 2.469], [3.500, 3.068],
	[4.500, 4.026], [5.563, 5.047], [6.625, 6.065]]


func _air_fts(p: Vector3) -> float:
	# How fast the air moves here, from the zone's flow ("scfm", "psig", "T_F" in the zones
	# file) and the pipe's Sch 40 bore. Free air is squeezed by pressure and grows with heat.
	var z := zone_of(p)
	if z < 0 or zones[z].scfm <= 0.0:
		return 0.0
	var od_in: float = (run_od[run_i] if run_i < run_od.size() and run_od[run_i] > 0.0 else _od_at(p)) / 0.0254
	var id_in: float = SCH40[0][1]
	var best := 1e9
	for row in SCH40:
		if absf(row[0] - od_in) < best:
			best = absf(row[0] - od_in)
			id_in = row[1]
	var acfm: float = zones[z].scfm * 14.7 / (zones[z].psig + 14.7) * (zones[z].t_f + 460.0) / 528.0
	var area := PI * pow(id_in / 12.0, 2) / 4.0
	return acfm / area / 60.0


func _branch_label(k: int) -> String:
	# where a branch leads: the air zone at its far end, else the run number
	var i: int = branches[k][0]
	var off: float = branches[k][1]
	var c: Curve3D = runs[i]
	var L := c.get_baked_length()
	var far := c.sample_baked(L if L - off > off else 0.0)
	var z := zone_of(far)
	var dest: String = zones[z].name.split(" · ")[0] if z >= 0 else "pipe run %d" % (i + 1)
	return "%d: take the branch toward %s (%.1f m)" % [k + 1, dest, maxf(L - off, off)]


func _branches_here() -> void:
	# other pipe runs that start or pass within 30 cm of where you are
	branches.clear()
	var here: Vector3 = runs[run_i].sample_baked(ride_off)
	for i in runs.size():
		if i == run_i:
			continue
		var c: Curve3D = runs[i]
		var off := c.get_closest_offset(here)
		if c.sample_baked(off).distance_to(here) < 0.18:
			branches.append([i, off])
		if branches.size() >= 3:
			return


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
	ride_vel = 0.0
	_card_run = -1  # a fresh ride starts without the last card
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
		speed = 1.0
		_board_nearest()
		_sync_stop()
	if map_marker:
		map_marker.visible = true
	_hud_text()


func _sync_stop() -> void:
	next_stop = 0
	var list: Array = stops[run_i] if run_i < stops.size() else []
	while next_stop < list.size() and list[next_stop].off <= ride_off:
		next_stop += 1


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
		hud.text = "WALK  ·  %s  ·  you: %s, %s\nWASD walk · click + mouse look · Shift run · E what is this?%s · G change person · Q quit" % [title, AVATARS[avatar_i].name, _feet(height), hop]
	elif mode == "ride":
		var c: Curve3D = runs[run_i]
		var air := _air_fts(c.sample_baked(ride_off))
		var air_txt := ("  ·  air rushing past %.0f ft/s" % air) if air > 0.0 else ""
		hud.text = "RIDE  ·  pipe run %d of %d  ·  %.1f of %.1f m%s\nhold W to walk the pipe, S back (Shift hurries) · 1-3 take a branch where it splits · N/B next/previous stop · J jump out · M map" % [run_i + 1, runs.size(), ride_off, c.get_baked_length(), air_txt]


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
					_sync_stop()
					_hud_text()
			KEY_G:
				if mode == "walk":
					avatar_i = (avatar_i + 1) % AVATARS.size()
					_avatar(avatar_i)
					_hud_text()
			KEY_N:
				_jump_stop(1)
			KEY_B:
				_jump_stop(-1)
			KEY_M:
				if map_box:
					map_box.visible = not map_box.visible
			KEY_1, KEY_2, KEY_3:
				var k: int = e.keycode - KEY_1
				if mode == "ride" and k < branches.size():
					run_i = branches[k][0]
					ride_off = branches[k][1]
					speed = 1.0
					paused = false
					_sync_stop()
					_hud_text()
			KEY_E:
				_what_is_this()


func _jump_stop(step: int) -> void:
	if mode != "ride":
		return
	var list: Array = stops[run_i]
	if list.is_empty():
		return
	if step > 0:
		_sync_stop()
		if next_stop < list.size():
			ride_off = list[next_stop].off
	else:
		var i := list.size() - 1
		while i >= 0 and list[i].off >= ride_off - 0.02:
			i -= 1
		ride_off = list[maxi(i, 0)].off
	_sync_stop()
	_show_stop(next_stop - 1)


func _show_stop(i: int) -> void:
	var list: Array = stops[run_i]
	if i < 0 or i >= list.size():
		return
	var p: Vector3 = runs[run_i].sample_baked(list[i].off)
	var z := zone_of(p)
	card.text = "%s\non %s%s" % [list[i].name, pipe_size(run_od[run_i]), ("  ·  " + zones[z].name) if z >= 0 else ""]
	card.visible = true
	stop_hold = 1.6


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
	info.text = "%s  ·  %.1f m away" % [_part_label(best[0]), best_d]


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
	if Input.is_key_pressed(KEY_W) or walk_test: dir += f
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
		tech.rotation.y = lerp_angle(tech.rotation.y, atan2(dir.x, dir.z) + TECH_FACE, 10 * dt)
	_play("idle" if dir.length() < 0.1 else ("run" if spd == RUN else "walk"), 1.0)
	var side := player.global_position + r * 0.55 + Vector3(0, 1.25 + sin(Time.get_ticks_msec() / 280.0) * 0.05, 0)
	helper.global_position = helper.global_position.lerp(side, 1.0 - exp(-6 * dt))
	if map_marker:
		map_marker.global_position = player.global_position + Vector3(0, 1.0, 0)
	var hz := _zone_near(helper.global_position, 1.6)
	_paint(helper, hz)
	_zone_hud(hz)
	for m in workwear:
		m.set_shader_parameter("feet_y", player.global_position.y)
	var pivot := player.global_position + Vector3(0, height * 0.86, 0)
	var back := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	cam.global_position = cam.global_position.lerp(pivot + back * 2.6, 1.0 - exp(-10 * dt))
	cam.look_at(pivot, Vector3.UP)


func _play(word: String, rate: float) -> void:
	if anim == null:
		return
	var names := anim.get_animation_list()
	var pick := ""
	for want in ANIM_NAMES.get(word, [word]):
		for a in names:
			if String(a).to_lower() == want:
				pick = a
				break
		if pick != "":
			break
	if pick == "":
		for want in ANIM_NAMES.get(word, [word]):
			for a in names:
				if String(a).to_lower().contains(want) and not String(a).to_lower().contains("crouch"):
					pick = a
					break
			if pick != "":
				break
	if pick == "":
		return
	if anim.current_animation != pick:
		anim.get_animation(pick).loop_mode = Animation.LOOP_LINEAR
		anim.play(pick, 0.25)
	anim.speed_scale = rate


var _card_run := -1


func _ride(dt: float) -> void:
	var c: Curve3D = runs[run_i]
	if _card_run != run_i:
		# a new run: the last run's card does not belong here
		_card_run = run_i
		card.visible = false
		stop_hold = 0.0
	var L := c.get_baked_length()
	if stop_hold > 0.0:
		stop_hold -= dt
		if stop_hold <= 0.0:
			card.visible = false
	# you walk the pipe yourself: it only moves while W/S (or the arrows) are held
	var step := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		step += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		step -= 1.0
	var hurry := 3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	# ease in and out like a person walking: speed up gently, stop a little quicker
	var target := RIDE * step * hurry
	ride_vel = move_toward(ride_vel, target, dt * (1.5 if absf(target) > absf(ride_vel) else 2.5))
	if absf(ride_vel) > 0.001:
		speed = signf(ride_vel)
	ride_off = clampf(ride_off + ride_vel * dt, 0.0, L)
	if ride_off <= 0.0 or ride_off >= L:
		ride_vel = 0.0
	# reaching a stop going forward: hold a moment and show what it is
	var list: Array = stops[run_i]
	if speed > 0 and next_stop < list.size() and ride_off >= list[next_stop].off:
		_show_stop(next_stop)
		next_stop += 1
	elif speed < 0:
		_sync_stop()
	var p := c.sample_baked(ride_off)
	_hud_text()
	_branches_here()
	if ride_off >= L - 0.02 or ride_off <= 0.0:
		var txt := "End of the line. J jumps out."
		for k in branches.size():
			txt += "\n" + _branch_label(k)
		info.text = txt
		zone_now = -3
	elif not branches.is_empty():
		# the pipe splits here: keep walking straight on, or press a number to take the branch
		var txt := "The pipe splits here. Keep walking to stay on this line, or:"
		for k in branches.size():
			txt += "\n" + _branch_label(k)
		info.text = txt
		zone_now = -3
	elif not card.visible:
		var nxt := ""
		if next_stop < list.size() and list[next_stop].off < L - 0.02:
			nxt = "Next: %s in %.2f m" % [list[next_stop].name, list[next_stop].off - ride_off]
		var zz := zone_of(p)
		info.text = "%s%s\n%s" % [pipe_size(run_od[run_i]), ("  ·  " + zones[zz].name) if zz >= 0 else "", nxt]
		zone_now = -3
	var fwd_sign := 1.0 if speed >= 0 else -1.0
	var ahead := c.sample_baked(clampf(ride_off + 0.06 * fwd_sign, 0.0, L))
	var behind := c.sample_baked(clampf(ride_off - 0.05 * fwd_sign, 0.0, L))
	puff.global_position = ahead
	if map_marker:
		map_marker.global_position = p
	var pz := zone_of(p)
	_paint(puff, pz)
	var dirv := ahead - behind
	if dirv.length() < 0.0001:
		return
	var up := Vector3.UP if absf(dirv.normalized().dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var t := Transform3D(Basis(), behind).looking_at(ahead + dirv.normalized() * 0.05, up)
	cam.global_transform = cam.global_transform.interpolate_with(t, 1.0 - exp(-12 * dt))


# ---------- overlay ----------
func _ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Overlay"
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


func _minimap() -> void:
	# top-down map in the corner: the model, every pipe run, and a dot for you (M hides it)
	var sv := SubViewport.new()
	sv.size = Vector2i(360, 270)
	sv.world_3d = get_viewport().world_3d
	sv.transparent_bg = false
	map_box = SubViewportContainer.new()
	map_box.stretch = true
	map_box.anchor_left = 1.0
	map_box.anchor_right = 1.0
	map_box.offset_left = -380
	map_box.offset_right = -20
	map_box.offset_top = 20
	map_box.offset_bottom = 290
	map_box.add_child(sv)
	$Overlay.add_child(map_box)
	var mc := Camera3D.new()
	mc.projection = Camera3D.PROJECTION_ORTHOGONAL
	mc.size = maxf(box.size.x, box.size.z) * 1.15
	mc.position = box.get_center() + Vector3(0, box.size.y + 5.0, 0)
	mc.rotation_degrees = Vector3(-90, 0, 0)
	mc.cull_mask = 1 | 2
	mc.far = box.size.y + 20.0
	sv.add_child(mc)
	cam.cull_mask = 1
	var lines := ImmediateMesh.new()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	for c in runs:
		lines.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, lm)
		var L: float = c.get_baked_length()
		var off := 0.0
		while off <= L:
			var q: Vector3 = c.sample_baked(off)
			var z := zone_of(q)
			lines.surface_set_color(Color("#ffffff") if z < 0 else zones[z].color)
			lines.surface_add_vertex(q + Vector3(0, 0.5, 0))
			off += 0.05
		lines.surface_end()
	var li := MeshInstance3D.new()
	li.mesh = lines
	li.layers = 2
	add_child(li)
	map_marker = _glow(maxf(box.size.x, box.size.z) * 0.025, Color("#ff2d55"), 2.0)
	map_marker.layers = 2
	card = Label.new()
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.offset_left = -420
	card.offset_right = 420
	card.offset_top = 140
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_theme_font_size_override("font_size", 30)
	card.add_theme_color_override("font_color", Color("#ffffff"))
	card.add_theme_color_override("font_outline_color", Color.BLACK)
	card.add_theme_constant_override("outline_size", 10)
	card.visible = false
	$Overlay.add_child(card)


func _save_frame(path: String) -> void:
	for i in 30:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("Saved %s" % path)
	get_tree().quit()
