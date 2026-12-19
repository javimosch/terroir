# terroir Godot reader (draft 0): reads a world folder and its scene.json (docs/SCENE.md) and flies over it.
#   godot --path tools/godot -s terroir_reader.gd -- WORLD [--preset NAME] [--cam X,Y,ALT,YAW,PITCH] [--shot FILE] [--frames N] [--novsync]
# Terrain is streamed: 1 km chunks (32 cells) built as the camera comes within lod.far_m, at a step of 1, 2, 4 ... 32 cells by distance, with
# skirts so levels do not crack. Lots are one box mesh around the map centre, props are the world's GLB files placed as in props.json (real
# models inside lod.near_m, a bounding-box stand-in beyond). The 3D view is drawn into a SubViewport of render_scale times the window and
# stretched with the preset's filter (nearest gives the pixel look). Not done: cell meshes for the lots, trees, rain, texture_max_px.
# What the file asks for and this does not draw is printed once.
extends SceneTree

var world := ""
var n := 0
var cell := 32.0
var size_m := 0.0
var heights := PackedFloat32Array()
var landcover := PackedByteArray()
var world3d: Node3D
var sub_vp: SubViewport
var vp_box: SubViewportContainer
var chunk_mi := {}
var chunk_lv := {}
var nch := 0
var far_range := 30000.0
var cam: Camera3D
var yaw := 0.0
var pitch := 0.0
var speed := 400.0
var label: Label
var shot := ""
var frames_limit := 0
var frame := 0
var captured := false
var scene := {}
var preset := "full"

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty():
		push_error("usage: -- WORLD [--preset NAME] [--cam X,Y,ALT,YAW,PITCH] [--shot FILE] [--frames N]")
		quit(2); return
	world = a[0]
	var cam_arg := ""
	var i := 1
	while i < a.size():
		if a[i] == "--preset" and i + 1 < a.size(): preset = a[i + 1]; i += 1
		elif a[i] == "--cam" and i + 1 < a.size(): cam_arg = a[i + 1]; i += 1
		elif a[i] == "--shot" and i + 1 < a.size(): shot = a[i + 1]; i += 1
		elif a[i] == "--frames" and i + 1 < a.size(): frames_limit = int(a[i + 1]); i += 1
		elif a[i] == "--novsync": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0
		i += 1
	var wj = JSON.parse_string(FileAccess.get_file_as_string(world + "/world.json"))
	if wj == null: push_error("no world.json in " + world); quit(3); return
	n = int(wj["n"]); cell = float(wj["cell_m"]); size_m = float(wj["size_m"])
	var hmin := float(wj["h_min"]); var hmax := float(wj["h_max"])
	var sj = JSON.parse_string(FileAccess.get_file_as_string(world + "/scene.json"))
	scene = sj if sj != null else {}
	_load_heights(hmin, hmax)
	_make_view()
	var env := _environment()
	var we := WorldEnvironment.new(); we.environment = env; world3d.add_child(we)
	var sun := DirectionalLight3D.new()
	var s = dig(scene, ["fx", "sun"], {})
	sun.rotation_degrees = Vector3(-float(s.get("elevation", 35.0)), float(s.get("azimuth", 155.0)), 0)
	var sc = s.get("colour", [1.0, 0.9, 0.8]); sun.light_color = Color(sc[0], sc[1], sc[2])
	sun.light_energy = float(s.get("energy", 1.0))
	world3d.add_child(sun)
	var near_m := _lod("near_m", 500.0)
	var mid_m := _lod("mid_m", 5000.0)
	var far_m := _lod("far_m", 30000.0)
	far_range = far_m
	_load_landcover()
	_coarse()
	var props := _props(near_m)
	_lots(props, mid_m, far_m)
	cam = Camera3D.new(); cam.far = far_m + 2000.0; cam.fov = 70.0; world3d.add_child(cam); cam.make_current()
	var sx := size_m / 2.0; var sy := size_m / 2.0; var alt := 400.0; yaw = 180.0; pitch = -20.0
	if cam_arg != "":
		var p := cam_arg.split(",")
		if p.size() == 5: sx = float(p[0]); sy = float(p[1]); alt = float(p[2]); yaw = float(p[3]); pitch = float(p[4])
	cam.position = Vector3(sx, _ground(sx, sy) + alt, sy)
	cam.rotation_degrees = Vector3(pitch, yaw + 180.0, 0)
	_hud()
	_apply_preset(preset)
	_report_skipped()
	if shot == "":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		root.window_input.connect(_on_input)
	process_frame.connect(_tick)

func dig(d, path: Array, def):
	var cur = d
	for k in path:
		if typeof(cur) == TYPE_DICTIONARY and cur.has(k): cur = cur[k]
		else: return def
	return cur

func _lod(key: String, def: float) -> float:
	var v = dig(scene, ["presets", preset, "lod", key], null)
	if v == null: v = dig(scene, ["lod", key], def)
	return float(v)

func _load_heights(hmin: float, hmax: float) -> void:
	var raw := FileAccess.get_file_as_bytes(world + "/layers/height.u16.z")
	var bytes := raw.decompress(n * n * 2, FileAccess.COMPRESSION_DEFLATE)
	heights.resize(n * n)
	var sc := (hmax - hmin) / 65535.0
	for k in n * n: heights[k] = hmin + float(bytes.decode_u16(k * 2)) * sc

func _h(ix: int, iy: int) -> float:
	return heights[clampi(iy, 0, n - 1) * n + clampi(ix, 0, n - 1)]

func _ground(x: float, y: float) -> float:
	var fx := x / cell - 0.5; var fy := y / cell - 0.5
	var ix := int(floor(fx)); var iy := int(floor(fy)); var tx := fx - ix; var ty := fy - iy
	var a := _h(ix, iy) * (1 - tx) + _h(ix + 1, iy) * tx
	var b := _h(ix, iy + 1) * (1 - tx) + _h(ix + 1, iy + 1) * tx
	return a * (1 - ty) + b * ty

const LC := [[28, 70, 110], [40, 100, 150], [240, 244, 248], [128, 120, 112], [150, 160, 100], [40, 84, 52], [74, 116, 56], [58, 100, 54], [128, 150, 78], [126, 130, 84], [196, 176, 124], [86, 120, 100]]

func _load_landcover() -> void:
	var lraw := FileAccess.get_file_as_bytes(world + "/layers/landcover.u8.z")
	landcover = lraw.decompress(n * n, FileAccess.COMPRESSION_DEFLATE)
	nch = (n + 31) / 32

const FINE_RANGE := 4500.0   # fine chunks (1 km) exist only this close; beyond it the coarse layer is all there is
const COARSE_TILE := 256     # cells; the coarse layer is built once for the whole world, one draw call per tile
const COARSE_STEP := 8
const COARSE_DROP := 22.0    # the coarse layer sits this far below the true ground, so fine chunks always stand above it

func _level_for(d: float) -> int:
	if d < 1000.0: return 1
	if d < 2000.0: return 2
	return 4

var terrain_mat: StandardMaterial3D

# a square of size x size cells from cell (x0, y0) at a step of s cells, lowered by yoff, with a skirt round the edge
func _tile_mesh(x0: int, y0: int, size: int, s: int, yoff: float, drop: float) -> ArrayMesh:
	var nv := size / s + 1
	var verts := PackedVector3Array(); var cols := PackedColorArray(); var idx := PackedInt32Array()
	var light := Vector3(-0.45, 0.78, -0.45).normalized()
	for j in nv:
		for i in nv:
			var ix := clampi(x0 + i * s, 0, n - 1); var iy := clampi(y0 + j * s, 0, n - 1)
			var h := _h(ix, iy) - yoff
			verts.append(Vector3((ix + 0.5) * cell, h, (iy + 0.5) * cell))
			var nx := (_h(ix - s, iy) - _h(ix + s, iy)) / (2.0 * cell * s); var nz := (_h(ix, iy - s) - _h(ix, iy + s)) / (2.0 * cell * s)
			var nrm := Vector3(nx, 1.0, nz).normalized()
			var lcv: int = landcover[iy * n + ix]
			var c: Array = LC[clampi(lcv, 0, 11)]
			var f := clampf(0.42 + 0.78 * nrm.dot(light), 0.3, 1.25)
			if lcv <= 1: f = 1.0
			cols.append(Color(c[0] / 255.0 * f, c[1] / 255.0 * f, c[2] / 255.0 * f))
	for j in nv - 1:
		for i in nv - 1:
			var a := j * nv + i; var b := a + 1; var c2 := a + nv; var d := c2 + 1
			idx.append_array([a, b, c2, b, d, c2])
	# skirts: each edge vertex gets a copy hanging down, joined to its neighbour's
	var edges := []
	for k in nv: edges.append(k)
	for k in nv: edges.append((nv - 1) * nv + k)
	for k in nv: edges.append(k * nv)
	for k in nv: edges.append(k * nv + nv - 1)
	var base := verts.size()
	var pos := {}
	for e in edges:
		if not pos.has(e):
			pos[e] = verts.size()
			verts.append(verts[e] - Vector3(0, drop, 0)); cols.append(cols[e])
	for k in nv - 1:
		for pair in [[k, k + 1], [(nv - 1) * nv + k, (nv - 1) * nv + k + 1], [k * nv, (k + 1) * nv], [k * nv + nv - 1, (k + 1) * nv + nv - 1]]:
			var p0: int = pair[0]; var p1: int = pair[1]
			idx.append_array([p0, p1, pos[p0], p1, pos[p1], pos[p0]])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_COLOR] = cols; arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

func _terrain_mat() -> StandardMaterial3D:
	if terrain_mat == null:
		terrain_mat = StandardMaterial3D.new(); terrain_mat.vertex_color_use_as_albedo = true
		terrain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; terrain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return terrain_mat

# the coarse layer: tiles of 256 cells at a step of 8, for the whole world, built once
func _coarse() -> void:
	var tiles := (n + COARSE_TILE - 1) / COARSE_TILE
	for ty in tiles:
		for tx in tiles:
			var mi := MeshInstance3D.new(); mi.material_override = _terrain_mat()
			mi.mesh = _tile_mesh(tx * COARSE_TILE, ty * COARSE_TILE, COARSE_TILE, COARSE_STEP, COARSE_DROP, 40.0)
			world3d.add_child(mi)
	print("terrain: ", tiles * tiles, " coarse tiles")

# the fine chunks within FINE_RANGE: build or rebuild those whose level is wrong, nearest first (at most budget), free those that left
func _stream(budget: int) -> int:
	var todo := []
	var wanted := {}
	var cp := Vector2(cam.position.x, cam.position.z)
	var span := 32.0 * cell
	var r := int(FINE_RANGE / span) + 1
	var ccx := int(cp.x / span); var ccy := int(cp.y / span)
	for cy in range(maxi(0, ccy - r), mini(nch, ccy + r + 1)):
		for cx in range(maxi(0, ccx - r), mini(nch, ccx + r + 1)):
			var d := cp.distance_to(Vector2((cx + 0.5) * span, (cy + 0.5) * span))
			if d > FINE_RANGE: continue
			var key := cy * nch + cx
			wanted[key] = true
			var want := _level_for(d)
			if chunk_lv.get(key, 0) != want: todo.append([d, cx, cy, want])
	for key in chunk_mi.keys():
		if not wanted.has(key):
			chunk_mi[key].queue_free(); chunk_mi.erase(key); chunk_lv.erase(key)
	todo.sort_custom(func(a, b): return a[0] < b[0])
	var built := 0
	for t in todo:
		if built >= budget: break
		var key: int = t[2] * nch + t[1]
		var mi: MeshInstance3D = chunk_mi.get(key)
		if mi == null:
			mi = MeshInstance3D.new(); mi.material_override = _terrain_mat(); world3d.add_child(mi); chunk_mi[key] = mi
		mi.mesh = _tile_mesh(t[1] * 32, t[2] * 32, 32, t[3], 0.0, 24.0 + 14.0 * t[3])
		chunk_lv[key] = t[3]
		built += 1
	return todo.size() - built

func _props(near_m: float) -> Dictionary:
	var covered := {}
	var pj = JSON.parse_string(FileAccess.get_file_as_string(world + "/" + str(dig(scene, ["props", "file"], "props.json"))))
	if pj == null: return covered
	var models := str(dig(scene, ["props", "models"], pj.get("models", "props")))
	var templates := {}
	var stand := StandardMaterial3D.new(); stand.albedo_color = Color(0.18, 0.15, 0.16); stand.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var box_aabb := {}
	var count := 0
	for pl in pj["places"]:
		var nm: String = pl["name"]
		if not templates.has(nm):
			var path := world + "/" + models + "/" + nm + ".glb"
			if FileAccess.file_exists(path):
				var doc := GLTFDocument.new(); var st := GLTFState.new()
				if doc.append_from_file(path, st) == OK:
					var node: Node3D = doc.generate_scene(st)
					templates[nm] = node
					box_aabb[nm] = _aabb(node)
			if not templates.has(nm):
				templates[nm] = null; push_error("props: no model " + path)
		if templates[nm] == null: continue
		var x := float(pl["x"]); var y := float(pl["y"])
		var g := _ground(x, y)
		var inst: Node3D = templates[nm].duplicate()
		inst.position = Vector3(x, g, y); inst.rotation_degrees.y = -float(pl["yaw"])
		_range(inst, 0.0, near_m)
		world3d.add_child(inst)
		var bb: AABB = box_aabb[nm]
		var bm := MeshInstance3D.new(); var bx := BoxMesh.new(); bx.size = bb.size; bm.mesh = bx; bm.material_override = stand
		bm.position = Vector3(x, g, y) + Basis(Vector3.UP, deg_to_rad(-float(pl["yaw"]))) * (bb.position + bb.size / 2.0)
		bm.rotation_degrees.y = -float(pl["yaw"])
		bm.visibility_range_begin = near_m; bm.visibility_range_end = 4000.0
		world3d.add_child(bm)
		covered[Vector2i(int(x / 4.0), int(y / 4.0))] = true
		count += 1
	print("props: ", count, " placed, ", templates.size(), " model files")
	return covered

func _aabb(node: Node) -> AABB:
	var out := AABB(); var first := true
	for c in _meshes(node):
		var t := Transform3D.IDENTITY
		var cur: Node = c
		while cur != node and cur != null:
			t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var a: AABB = t * c.get_aabb()
		if first: out = a; first = false
		else: out = out.merge(a)
	return out

func _meshes(node: Node) -> Array:
	var r := []
	if node is MeshInstance3D: r.append(node)
	for c in node.get_children(): r.append_array(_meshes(c))
	return r

func _range(node: Node, begin: float, end: float) -> void:
	if node is GeometryInstance3D:
		node.visibility_range_begin = begin; node.visibility_range_end = end
	for c in node.get_children(): _range(c, begin, end)

const PT_R := [205, 176, 232, 90, 120, 150, 190, 160, 245, 60]
const PT_G := [170, 118, 190, 112, 120, 150, 162, 130, 245, 172]
const PT_B := [120, 108, 60, 176, 132, 140, 100, 80, 245, 110]

func _lots(covered: Dictionary, mid_m: float, far_m: float) -> void:
	var lj = JSON.parse_string(FileAccess.get_file_as_string(world + "/vectors/lots.json"))
	if lj == null: return
	var verts := PackedVector3Array(); var cols := PackedColorArray()
	var cx := size_m / 2.0; var cy := size_m / 2.0
	var lots := 0
	for st in lj["settlements"]:
		for l in st["lots"]:
			var x := float(l[0]) / 10.0; var y := float(l[1]) / 10.0
			if absf(x - cx) > mid_m or absf(y - cy) > mid_m: continue
			if covered.has(Vector2i(int(x / 4.0), int(y / 4.0))): continue
			_box(verts, cols, x, y, float(l[2]) / 10.0, float(l[3]) / 10.0, float(l[4]), int(l[5]), int(l[6]))
			lots += 1
	if lots == 0: return
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; world3d.add_child(mi)
	print("lots: ", lots, " boxes in one mesh")

func _box(verts: PackedVector3Array, cols: PackedColorArray, x: float, y: float, w: float, d: float, rot: float, floors: int, prog: int) -> void:
	var gy := _ground(x, y); var hh := floors * 3.0 + 1.5
	var hw := w * 0.4; var hd := d * 0.4; var th := -deg_to_rad(rot); var c := cos(th); var s := sin(th)
	var cr: float = PT_R[clampi(prog, 0, 9)] / 255.0
	var cg: float = PT_G[clampi(prog, 0, 9)] / 255.0
	var cb: float = PT_B[clampi(prog, 0, 9)] / 255.0
	var pts := []
	for q in [[-hw, -hd], [hw, -hd], [hw, hd], [-hw, hd]]:
		pts.append(Vector2(x + q[0] * c + q[1] * s, y - q[0] * s + q[1] * c))
	var y1 := gy + hh
	for t in [0, 3, 2, 0, 2, 1]:
		verts.append(Vector3(pts[t].x, y1, pts[t].y)); cols.append(Color(cr, cg, cb))
	var shade := [0.8, 0.62, 0.72, 0.55]
	for k in 4:
		var p1: Vector2 = pts[k]; var p2: Vector2 = pts[(k + 1) % 4]; var sh: float = shade[k]
		var col := Color(cr * sh, cg * sh, cb * sh)
		for v in [[p1, gy], [p2, gy], [p2, y1], [p1, gy], [p2, y1], [p1, y1]]:
			verts.append(Vector3(v[0].x, v[1], v[0].y)); cols.append(col)

func _environment() -> Environment:
	var env := Environment.new()
	var fog = dig(scene, ["fx", "fog"], null)
	var sky = dig(scene, ["fx", "sky"], {})
	var hz = sky.get("horizon", [0.55, 0.65, 0.78])
	env.background_mode = Environment.BG_COLOR; env.background_color = Color(hz[0], hz[1], hz[2])
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.45, 0.5, 0.55); env.ambient_light_energy = 0.8
	if fog != null:
		var fc = fog.get("colour", [0.2, 0.13, 0.09])
		env.fog_enabled = true; env.fog_light_color = Color(fc[0], fc[1], fc[2]); env.fog_density = float(fog.get("density", 0.001))
	if bool(dig(scene, ["fx", "emissive"], true)):
		env.glow_enabled = false
	return env

func _make_view() -> void:
	vp_box = SubViewportContainer.new(); vp_box.stretch = true; vp_box.anchor_right = 1.0; vp_box.anchor_bottom = 1.0
	sub_vp = SubViewport.new(); vp_box.add_child(sub_vp)
	world3d = Node3D.new(); sub_vp.add_child(world3d)
	var layer := CanvasLayer.new(); layer.layer = -1; layer.add_child(vp_box); root.add_child(layer)

func _hud() -> void:
	var layer := CanvasLayer.new(); layer.layer = 10; label = Label.new(); label.position = Vector2(10, 8)
	label.add_theme_color_override("font_color", Color.WHITE); layer.add_child(label); root.add_child(layer)

func _apply_preset(name: String) -> void:
	var rs := float(dig(scene, ["presets", name, "render_scale"], 1.0))
	# the container shrinks the 3D view by a whole number: 1 / render_scale rounded (0.25 draws a quarter of the width and height)
	vp_box.stretch_shrink = maxi(1, roundi(1.0 / maxf(rs, 0.05)))
	var f := str(dig(scene, ["presets", name, "filter"], "linear"))
	vp_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if f == "nearest" else CanvasItem.TEXTURE_FILTER_LINEAR
	preset = name

func _report_skipped() -> void:
	var skipped := []
	if dig(scene, ["fx", "rain"], null) != null: skipped.append("fx.rain")
	if dig(scene, ["trees"], null) != null: skipped.append("trees")
	if dig(scene, ["presets", preset, "texture_max_px"], null) != null: skipped.append("texture_max_px")
	if not skipped.is_empty(): printerr("scene.json: not drawn by the Godot reader: " + ", ".join(skipped))

func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		yaw -= e.relative.x * 0.15; pitch = clampf(pitch - e.relative.y * 0.15, -89.0, 89.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE: quit()
		elif e.keycode == KEY_1: _apply_preset("full")
		elif e.keycode == KEY_2: _apply_preset("balanced")
		elif e.keycode == KEY_3: _apply_preset("pixel")
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: speed *= 1.25
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: speed /= 1.25

func _tick() -> void:
	frame += 1
	var pending := _stream(100000 if frame < 3 or shot != "" else 3)
	var dt := 1.0 / maxf(1.0, Engine.get_frames_per_second())
	if shot == "":
		var sp := speed * (8.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0) * (5.0 if Input.is_key_pressed(KEY_CTRL) else 1.0)
		var b := cam.global_transform.basis
		var mv := Vector3.ZERO
		if Input.is_key_pressed(KEY_W): mv -= b.z
		if Input.is_key_pressed(KEY_S): mv += b.z
		if Input.is_key_pressed(KEY_A): mv -= b.x
		if Input.is_key_pressed(KEY_D): mv += b.x
		if Input.is_key_pressed(KEY_E): mv += Vector3.UP
		if Input.is_key_pressed(KEY_Q): mv -= Vector3.UP
		cam.position += mv * sp * dt
		cam.rotation_degrees = Vector3(pitch, yaw + 180.0, 0)
	label.text = "terroir Godot reader   %d fps   preset %s   alt %d m\n1 full  2 balanced  3 pixel   WASD QE   Esc" % [Engine.get_frames_per_second(), preset, int(cam.position.y - _ground(cam.position.x, cam.position.z))]
	if shot != "" and frame == 20:
		get_root().get_viewport().get_texture().get_image().save_png(shot)
	if frames_limit > 0 and frame >= frames_limit:
		print("fps ", Engine.get_frames_per_second())
		quit()
