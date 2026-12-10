extends Node3D
## Scène test « Royaumes » — style Quaternius : village assemblé, nature, villageois qui travaillent, patrouille.

const V := "res://assets/q/village/%s.gltf"
const N := "res://assets/q/nature/%s.gltf"
const C := "res://assets/q/chars/%s.gltf"

var rig: CamRig
var hud: Hud
var sun: DirectionalLight3D
var rng := RandomNumberGenerator.new()
var lib: AnimationLibrary
var _mesh := {}
var _scatter := {}          # nom -> Array[Transform3D]
var blocked: Array[Rect2] = []   # emprises au sol (maisons) à éviter
var walkers: Array[Dictionary] = []
var perf_t := 0.0
var path_img: Image

func _ready() -> void:
	rng.seed = 11
	_env()
	hud = Hud.new()
	add_child(hud)
	get_viewport().disable_3d = true
	hud.set_loading(0.05, "Construction du village…")
	await get_tree().process_frame
	_ground()
	_village()
	hud.set_loading(0.35, "Pousse de la forêt…")
	await get_tree().process_frame
	var camp_rect := Rect2(CAMP.x - 9, CAMP.z - 9, 18, 18)
	blocked.append(camp_rect)
	_nature()
	blocked.erase(camp_rect)
	_camp_props()
	hud.set_loading(0.6, "Réveil des villageois…")
	await get_tree().process_frame
	_anims()
	_people()
	_flush()
	rig = CamRig.new()
	rig.MIN_D = 14.0; rig.MAX_D = 95.0; rig.BOUND = 55.0; rig.NEAR_D = 27.0; rig.FAR_D = 78.0
	rig.dist = 21.0; rig.target_dist = 21.0
	add_child(rig)
	rig.setup(COURT + Vector3(-2, 0, 2))
	rig.sun = sun
	hud.overview_pressed.connect(rig.overview)
	_make_icons()
	_game_ready()
	_online_ready()
	hud.hide_unit_buttons()
	get_viewport().disable_3d = false
	hud.hide_loading()

# ------------------------------------------------------------------ lumière
func _env() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.28, 0.52, 0.86)
	sm.sky_horizon_color = Color(0.86, 0.84, 0.78)
	sm.ground_horizon_color = Color(0.7, 0.72, 0.62)
	sm.ground_bottom_color = Color(0.3, 0.36, 0.25)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.02
	env.tonemap_white = 5.0
	env.glow_enabled = false
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.84, 0.76)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.95
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -42, 0)
	sun.light_color = Color(1.0, 0.88, 0.72)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 48.0
	sun.directional_shadow_split_1 = 0.25
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)

# ------------------------------------------------------------------ sol peint
func _path_mask() -> void:
	## Masque des chemins de terre (blanc = terre) sur 160 m × 160 m.
	path_img = Image.create(512, 512, false, Image.FORMAT_L8)
	path_img.fill(Color.BLACK)
	var roads := [
		[Vector2(0, 0), Vector2(0, 70)], [Vector2(0, 0), Vector2(-70, -18)],
		[Vector2(0, 0), Vector2(55, -45)], [Vector2(0, 0), Vector2(30, 32)],
	]
	for r in roads:
		_stroke(r[0], r[1], 2.2)
	_disc(Vector2.ZERO, 9.5)
	path_img.resize(512, 512, Image.INTERPOLATE_BILINEAR)

func _px(w: Vector2) -> Vector2:
	return (w + Vector2(80, 80)) / 160.0 * 512.0

func _disc(c: Vector2, r: float) -> void:
	var p := _px(c)
	var rp := r / 160.0 * 512.0
	for y in range(int(p.y - rp - 3), int(p.y + rp + 4)):
		for x in range(int(p.x - rp - 3), int(p.x + rp + 4)):
			if x < 0 or y < 0 or x >= 512 or y >= 512:
				continue
			var d := Vector2(x, y).distance_to(p)
			var v := clampf((rp - d) / 3.0 + 0.5, 0.0, 1.0)
			if v > path_img.get_pixel(x, y).r:
				path_img.set_pixel(x, y, Color(v, v, v))

func _soft_rect(r: Rect2) -> void:
	var p0 := _px(r.position)
	var p1 := _px(r.end)
	var lo := Vector2(minf(p0.x, p1.x), minf(p0.y, p1.y))
	var hi := Vector2(maxf(p0.x, p1.x), maxf(p0.y, p1.y))
	for y in range(int(lo.y) - 3, int(hi.y) + 4):
		for x in range(int(lo.x) - 3, int(hi.x) + 4):
			if x < 0 or y < 0 or x >= 512 or y >= 512:
				continue
			var dx := maxf(lo.x - x, x - hi.x)
			var dy := maxf(lo.y - y, y - hi.y)
			var d := maxf(dx, dy) + sin(x * 1.3 + y * 0.7) * 0.8
			var v := clampf(0.5 - d / 3.0, 0.0, 0.85)
			if v > path_img.get_pixel(x, y).r:
				path_img.set_pixel(x, y, Color(v, v, v))

func _stroke(a: Vector2, b: Vector2, r: float) -> void:
	var n := int(a.distance_to(b) / 0.8)
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t) + Vector2(sin(t * 9.0) * 1.6, cos(t * 7.0) * 1.2)
		_disc(p, r + sin(t * 23.0) * 0.4)

func on_path(x: float, z: float) -> float:
	var p := _px(Vector2(x, z))
	if p.x < 0 or p.y < 0 or p.x >= 512 or p.y >= 512:
		return 0.0
	return path_img.get_pixel(int(p.x), int(p.y)).r

var _mask_tex: ImageTexture

func _ground() -> void:
	_path_mask()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D mask : filter_linear;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec3 grass_a : source_color = vec3(0.33, 0.45, 0.17);
uniform vec3 grass_b : source_color = vec3(0.52, 0.55, 0.24);
uniform vec3 grass_c : source_color = vec3(0.22, 0.33, 0.13);
uniform vec3 dirt : source_color = vec3(0.46, 0.34, 0.22);
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 uv = (wp.xz + 80.0) / 160.0;
	float m = texture(mask, uv).r;
	float n1 = texture(noise, wp.xz * 0.018).r;
	float n2 = texture(noise, wp.xz * 0.11 + 0.37).r;
	float n3 = texture(noise, wp.xz * 0.6 + 0.13).r;
	float n4 = texture(noise, wp.xz * 2.3 + 0.51).r;
	// herbe : grandes nappes de teinte + grain fin façon brins
	vec3 g = mix(grass_c, mix(grass_a, grass_b, smoothstep(0.35, 0.75, n1)), smoothstep(0.2, 0.6, n2));
	g *= 0.9 + 0.2 * n3;
	g *= 0.93 + 0.14 * smoothstep(0.3, 0.7, n4);
	float dry = smoothstep(0.62, 0.8, texture(noise, wp.xz * 0.009 + 0.71).r);
	g = mix(g, vec3(0.6, 0.55, 0.32), dry * 0.5);
	// terre battue : deux tons, ornières plus sombres, petits cailloux clairs
	float edge = smoothstep(0.25, 0.75, m + (n2 - 0.5) * 0.45);
	vec3 d = mix(dirt * 0.78, dirt * 1.12 + vec3(0.03, 0.02, 0.0), smoothstep(0.3, 0.7, n3));
	d *= 0.95 + 0.08 * n4;
	float rut = smoothstep(0.55, 0.6, texture(noise, vec2(wp.x * 0.05, wp.z * 0.9)).r) * (1.0 - smoothstep(0.55, 0.62, texture(noise, vec2(wp.x * 0.05, wp.z * 0.9)).r));
	d *= 1.0 - rut * 0.12;
	float peb = smoothstep(0.78, 0.82, texture(noise, wp.xz * 3.1 + 0.29).r);
	d = mix(d, vec3(0.62, 0.58, 0.5), peb * 0.35 * edge);
	// bordure : terre plus sombre et humide là où l'herbe s'arrête
	float rim = edge * (1.0 - edge) * 4.0;
	vec3 c = mix(g, d, edge);
	c *= 1.0 - rim * 0.16;
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_mask_tex = ImageTexture.create_from_image(path_img)
	mat.set_shader_parameter("mask", _mask_tex)
	var nt := NoiseTexture2D.new()
	nt.width = 256; nt.height = 256; nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	nt.noise = fn
	mat.set_shader_parameter("noise", nt)
	var pl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	pm.subdivide_width = 4; pm.subdivide_depth = 4
	pl.mesh = pm
	pl.material_override = mat
	pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pl)

# ------------------------------------------------------------------ utilitaires
func mesh(path: String) -> Mesh:
	if _mesh.has(path):
		return _mesh[path]
	var m: Mesh = null
	var ps: PackedScene = load(path)
	if ps:
		var inst := ps.instantiate()
		var mis := inst.find_children("*", "MeshInstance3D", true, false)
		if inst is MeshInstance3D:
			m = (inst as MeshInstance3D).mesh
		elif mis.size() > 0:
			m = (mis[0] as MeshInstance3D).mesh
		inst.free()
	_mesh[path] = m
	return m

var _capturing := false
var _cap: Array = []

func put(path: String, xf: Transform3D) -> void:
	if _capturing:
		_cap.append([path, xf])
		return
	if not _scatter.has(path):
		_scatter[path] = []
	_scatter[path].append(xf)

var _decor_mm: Array[MultiMesh] = []

# un chantier nettoie le terrain : rochers, buissons et herbes sous l'emprise disparaissent
func clear_decor(r: Rect2) -> void:
	for mm in _decor_mm:
		for k in mm.instance_count:
			var o := mm.get_instance_transform(k).origin
			if r.has_point(Vector2(o.x, o.z)):
				mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * 0.001), o - Vector3(0, 5, 0)))

var _mm_idx := {}

func _flush() -> void:
	## Décor statique en MultiMesh découpés en carrés de 24 m : le moteur n'affiche que les carrés visibles.
	for path in _scatter.keys():
		var m := mesh(path)
		if m == null:
			continue
		var xs: Array = _scatter[path]
		var big: bool = path.contains("/village/") or path.contains("Tree") or path.contains("Pine") or path.contains("Rock_")
		var decor: bool = not (path.contains("/village/") or path.contains("Tree") or path.contains("Pine"))
		var cells := {}
		for k in xs.size():
			var o: Vector3 = (xs[k] as Transform3D).origin
			var key := Vector2i(floori(o.x / 48.0), floori(o.z / 48.0))
			if not cells.has(key):
				cells[key] = []
			(cells[key] as Array).append(k)
		var map: Array = []
		map.resize(xs.size())
		var mat: Material = null
		if path.contains("Bush_Common") and m.get_surface_count() > 0 and m.surface_get_material(0) is StandardMaterial3D:
			# le buisson du pack utilise le feuillage rouge d'automne : on lui donne le feuillage vert des arbres
			var bm: StandardMaterial3D = (m.surface_get_material(0) as StandardMaterial3D).duplicate()
			bm.albedo_texture = load("res://assets/q/nature/Leaves_NormalTree_C.png")
			mat = bm
		for key in cells.keys():
			var ids: Array = cells[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m
			mm.instance_count = ids.size()
			for j in ids.size():
				mm.set_instance_transform(j, xs[ids[j]])
				map[ids[j]] = [mm, j]
			if decor:
				_decor_mm.append(mm)
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not big:
				# herbes et fleurs : invisibles de loin, personne ne les voit à cette distance
				mi.visibility_range_end = 70.0
			if mat:
				mi.material_override = mat
			add_child(mi)
		_mm_idx[path] = map
		_mm_of[path] = true

func free_spot(x: float, z: float, margin := 0.0) -> bool:
	for r in blocked:
		if r.grow(margin).has_point(Vector2(x, z)):
			return false
	return true

# ------------------------------------------------------------------ maisons modulaires
func _village() -> void:
	# [x, z, largeur(m), profondeur(m), étages]
	var houses := [
		[-17.0, -7.0, 6, 8, 2], [-5.0, -17.0, 8, 8, 2], [10.0, -16.0, 6, 6, 1],
		[16.0, 14.0, 4, 6, 1], [-16.0, 11.0, 6, 6, 2],
		[-27.0, 2.0, 4, 4, 1], [-4.0, 19.0, 4, 6, 1],
	]
	for h in houses:
		var pos := Vector3(h[0], 0, h[1])
		var a := atan2(-pos.x, -pos.z)        # façade (+z local) tournée vers la place
		a = roundf(a / (PI / 2.0)) * (PI / 2.0)
		_house(pos, a, int(h[2]), int(h[3]), int(h[4]))
		homes.append(_new_home(pos, int(h[2]), int(h[3]), int(h[4]), a))
	_barracks()
	# vie sur la place
	put(V % "Prop_Wagon", Transform3D(Basis(Vector3.UP, 0.7), Vector3(5.5, 0, 3.5)))
	for k in 7:
		var p := Vector3(rng.randf_range(-7, 7), 0, rng.randf_range(-7, 7))
		if p.length() > 4.5 and free_spot(p.x, p.z, 1.0):
			put(V % "Prop_Crate", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 0.85)), p))
	# clôtures du potager
	for i in 7:
		put(V % "Prop_WoodenFence_Single", Transform3D(Basis(Vector3.UP, 0.0), Vector3(22 + i * 2.06, 0, 22)))
		put(V % "Prop_WoodenFence_Single", Transform3D(Basis(Vector3.UP, 0.0), Vector3(22 + i * 2.06, 0, 36)))
	for i in 7:
		put(V % "Prop_WoodenFence_Single", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(21, 0, 23 + i * 2.0)))
	blocked.append(Rect2(21, 22, 15, 14))

func _house(o: Vector3, rot: float, w: int, d: int, floors: int, style := "") -> void:
	var B := Basis(Vector3.UP, rot)
	var W := w / 2.0
	var D := d / 2.0
	var top := floors * 3.0
	# emprise au sol (axe-aligné car rotation multiple de 90°)
	var ext := (B * Vector3(W, 0, D)).abs()
	blocked.append(Rect2(o.x - ext.x - 1.2, o.z - ext.z - 1.2, ext.x * 2 + 2.4, ext.z * 2 + 2.4))
	var sides := [[Vector3(0, 0, D), 0.0, w], [Vector3(0, 0, -D), PI, w], [Vector3(W, 0, 0), PI / 2, d], [Vector3(-W, 0, 0), -PI / 2, d]]
	var door_done := false
	for f in floors:
		var y := f * 3.0
		for s in sides:
			var cells: int = int(s[2]) / 2
			var sb := Basis(Vector3.UP, float(s[1]))
			for c in cells:
				var lx := -float(s[2]) / 2.0 + 1.0 + c * 2.0
				var lp: Vector3 = s[0] + sb * Vector3(lx, y, 0)
				var xf := Transform3D(B * sb, o + B * lp)
				var piece := ""
				var win := false
				if style == "caserne":
					if not door_done and float(s[1]) == 0.0 and c == cells / 2 and f == 0:
						piece = "Wall_UnevenBrick_Door_Round"
						door_done = true
					elif rng.randf() < 0.4:
						piece = "Wall_UnevenBrick_Window_Thin_Round"
						put(V % "Window_Thin_Round1", xf)
					else:
						piece = "Wall_UnevenBrick_Straight"
				elif style == "ecurie":
					if float(s[1]) == 0.0 and c % 2 == 0:
						piece = "Wall_Plaster_Door_Flat"
					else:
						piece = "Wall_Plaster_WoodGrid"
				elif f == 0:
					if not door_done and float(s[1]) == 0.0 and c == cells / 2:
						piece = "Wall_UnevenBrick_Door_Round"
						door_done = true
					elif rng.randf() < 0.45:
						piece = "Wall_UnevenBrick_Window_Wide_Round"
						win = true
					else:
						piece = "Wall_UnevenBrick_Straight"
				else:
					var r := rng.randf()
					if r < 0.5:
						piece = "Wall_Plaster_Window_Wide_Round"
						win = true
					elif r < 0.75:
						piece = "Wall_Plaster_WoodGrid"
					else:
						piece = "Wall_Plaster_Straight"
				put(V % piece, xf)
				if win:
					put(V % "Window_Wide_Round1", xf)
					put(V % ("WindowShutters_Wide_Round_Open" if rng.randf() < 0.6 else "WindowShutters_Wide_Round_Closed"), xf)
				if f == floors - 1 and rng.randf() < 0.12:
					put(V % ("Prop_Vine%d" % [1, 2, 4, 5, 6][rng.randi_range(0, 4)]), Transform3D(B * sb, o + B * (s[0] + sb * Vector3(lx, top - 0.1, 0.12))))
		for cx in [-1, 1]:
			for cz in [-1, 1]:
				var cp := Vector3(cx * W, y, cz * D)
				put(V % ("Corner_Exterior_Brick" if f == 0 or style == "caserne" else "Corner_Exterior_Wood"), Transform3D(B * Basis(Vector3.UP, atan2(float(cx), float(cz)) - PI / 4), o + B * cp))
	# toit
	var roof := "Roof_RoundTiles_%dx%d" % [w, d]
	if mesh(V % roof) == null:
		roof = "Roof_RoundTiles_%dx%d" % [d, w]
		B = B * Basis(Vector3.UP, PI / 2)
		var t := W
		W = D
		D = t
	put(V % roof, Transform3D(B, o + Vector3(0, top, 0)))
	var gable := "Roof_Front_Brick%d" % int(W * 2)
	put(V % gable, Transform3D(B, o + B * Vector3(0, top, D)))
	put(V % gable, Transform3D(B * Basis(Vector3.UP, PI), o + B * Vector3(0, top, -D)))
	if rng.randf() < 0.75:
		put(V % "Prop_Chimney", Transform3D(B, o + B * Vector3(W * 0.45, top + 0.6, D * 0.35)))

const P := "res://assets/q/props/%s.gltf"
const COURT := Vector3(20, 0, -4)

func _barracks() -> void:
	## Caserne : long bâtiment de pierre, cour clôturée, mannequins, râteliers, bannières.
	_house(Vector3(31, 0, -4), -PI / 2, 6, 10, 2, "caserne")
	casernes.append({"nom": "Caserne royale", "rect": Rect2(25.5, -7.5, 11, 7), "door": Vector3(24.2, 0, -4.0), "rally": Vector3(18.5, 0, -6.5), "queue": [], "t": 0.0, "label": null})
	for i in 4:
		put(V % "Prop_WoodenFence_Single", Transform3D(Basis(), Vector3(16.5 + i * 2.06, 0, -11.5)))
		put(V % "Prop_WoodenFence_Single", Transform3D(Basis(), Vector3(16.5 + i * 2.06, 0, 3.5)))
	for i in 7:
		if i == 3:
			continue
		put(V % "Prop_WoodenFence_Single", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(15.4, 0, -10.5 + i * 2.06)))
	blocked.append(Rect2(15, -12, 11, 16))
	for k in 3:
		put(P % "Dummy", Transform3D(Basis(Vector3.UP, PI), Vector3(18.0 + k * 2.4, 0, 1.2)))
	put(P % "WeaponStand", Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(24.2, 0, -9.5)))
	put(P % "WeaponStand", Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(24.2, 0, 1.8)))
	put(P % "Barrel", Transform3D(Basis(), Vector3(24.3, 0, -1.6)))
	put(P % "Crate_Wooden", Transform3D(Basis(Vector3.UP, 0.4), Vector3(24.1, 0, -3.0)))
	put(P % "Anvil", Transform3D(Basis(Vector3.UP, 0.8), Vector3(16.6, 0, -10.3)))
	for z in [-8.0, 0.0]:
		put(P % "Banner_1", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(25.15, 5.4, z)))
		put(P % "Banner_1_Cloth", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(25.15, 5.4, z - 0.8)))

func _tint_outfit(root: Node3D, col: Color, metal_acc: bool, hide_hood: bool) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		if hide_hood and nm.contains("Hood"):
			mi.visible = false
			continue
		if not (nm.contains("Ranger") or nm.contains("Peasant")):
			continue
		for s2 in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s2)
			if not (m is StandardMaterial3D):
				continue
			var mn := String(m.resource_name)
			if mn.contains("Regular") or mn.contains("Superhero"):
				continue
			var d: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
			if metal_acc and (nm.contains("Pauldron") or nm.contains("Bracer")):
				d.albedo_color = Color(0.72, 0.74, 0.8)
				d.metallic = 0.85
				d.roughness = 0.3
			else:
				d.albedo_color = col
			mi.set_surface_override_material(s2, d)

func _grip(sk: Skeleton3D, bone: String, m: Mesh, xf: Transform3D) -> void:
	if m == null or sk.find_bone(bone) < 0:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	sk.add_child(ba)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.transform = xf
	ba.add_child(mi)

func _spear_mesh() -> Mesh:
	if _mesh.has("spear"):
		return _mesh["spear"]
	var am := ArrayMesh.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.022; cy.bottom_radius = 0.026; cy.height = 2.6; cy.radial_segments = 6; cy.rings = 1
	var a := cy.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		vs[i] += Vector3(0, 0.75, 0)
	a[Mesh.ARRAY_VERTEX] = vs
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.28, 0.16)
	wood.roughness = 0.8
	am.surface_set_material(0, wood)
	var tip := mesh(P % "Sword_Bronze")
	if tip:
		for s3 in tip.get_surface_count():
			var ta: Array = tip.surface_get_arrays(s3)
			var tv: PackedVector3Array = ta[Mesh.ARRAY_VERTEX]
			for i in tv.size():
				tv[i] = tv[i] * Vector3(0.55, 0.38, 0.55) + Vector3(0, 2.1, 0)
			ta[Mesh.ARRAY_VERTEX] = tv
			for k in [Mesh.ARRAY_TANGENT]:
				ta[k] = null
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ta)
			am.surface_set_material(am.get_surface_count() - 1, tip.surface_get_material(s3))
	_mesh["spear"] = am
	return am

const TEAM := Color(0.62, 0.74, 1.15)
var GRIP := Transform3D(Basis.from_euler(Vector3(PI / 2, 0, 0)), Vector3(0, 0.09, 0.03))

func make_soldier(kind: String) -> Node3D:
	var male := rng.randf() < 0.75
	var outfit := ("Male_" if male else "Female_") + ("Peasant" if kind == "piquier" else "Ranger")
	var p := make_person(outfit, male, 1 if kind == "guerrier" else -1)
	_tint_outfit(p, TEAM, true, kind == "guerrier")
	var sk: Skeleton3D = p.find_children("*", "Skeleton3D", true, false)[0]
	match kind:
		"guerrier":
			_grip(sk, "hand_r", mesh(P % "Sword_Bronze"), GRIP)
			_grip(sk, "lowerarm_l", mesh(P % "Shield_Wooden"), Transform3D(Basis.from_euler(Vector3(0, -PI / 2, 0)), Vector3(0.08, 0.14, 0)))
		"piquier":
			# lance dressée : pointe vers le haut quand le bras pend
			_grip(sk, "hand_r", _spear_mesh(), Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, 0.06, 0.03)))
	_slim_shadows(p)
	return p

func _soldiers() -> void:
	# piquiers en rang
	for r in 2:
		for c in 3:
			var u := _make_unit(0, "piquier", Vector3(18.2 + c * 1.6, 0, -9.6 + r * 1.4))
			soldats.append({"node": u, "kind": "piquier", "nom": "Piquier", "unit": u})
	# duels d'entraînement
	var duels := [[Vector3(17.6, 0, -4.0), Vector3(19.0, 0, -4.0)], [Vector3(21.4, 0, -3.2), Vector3(22.8, 0, -3.2)]]
	for d in duels:
		var a := make_soldier("guerrier")
		add_child(a)
		a.position = d[0]
		a.rotation.y = PI / 2
		_play(a, "Sword_Regular_Combo")
		var b := make_soldier("guerrier")
		add_child(b)
		b.position = d[1]
		b.rotation.y = -PI / 2
		_play(b, "Sword_Block")
	# frappe sur les mannequins
	for k in 3:
		var w := make_soldier("guerrier")
		add_child(w)
		w.position = Vector3(18.0 + k * 2.4, 0, 0.2)
		w.rotation.y = 0.0
		_play(w, ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C"][k])

# ------------------------------------------------------------------ icônes 3D de l'interface
func _node_of(items: Array) -> Node3D:
	var root := Node3D.new()
	for it in items:
		var m: Mesh = it[0] if it[0] is Mesh else mesh(String(it[0]))
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.transform = it[1]
		root.add_child(mi)
	return root

func _trunk_log() -> Mesh:
	## Bûche : cylindre habillé de l'écorce du pack (Bark_NormalTree) + faces de coupe claires aux deux bouts. Axe Y.
	if _mesh.has("log"):
		return _mesh["log"]
	var bark: Material = null
	var src := mesh(N % "CommonTree_1")
	if src:
		for si in src.get_surface_count():
			var m := src.surface_get_material(si)
			if m and String(m.resource_name).to_lower().contains("bark"):
				bark = m
	var out := ArrayMesh.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.21; cy.bottom_radius = 0.23; cy.height = 1.0; cy.radial_segments = 14; cy.rings = 1
	cy.cap_top = false; cy.cap_bottom = false
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cy.get_mesh_arrays())
	if bark is StandardMaterial3D:
		var bm: StandardMaterial3D = (bark as StandardMaterial3D).duplicate()
		bm.uv1_scale = Vector3(2.0, 1.0, 1.0)
		out.surface_set_material(0, bm)
	var cut := StandardMaterial3D.new()
	cut.albedo_color = Color(0.86, 0.68, 0.45)
	cut.roughness = 0.85
	for e in [-1.0, 1.0]:
		var cap := CylinderMesh.new()
		cap.top_radius = 0.205 if e > 0 else 0.225; cap.bottom_radius = cap.top_radius; cap.height = 0.01; cap.radial_segments = 14; cap.rings = 1
		var ca := cap.get_mesh_arrays()
		var cv: PackedVector3Array = ca[Mesh.ARRAY_VERTEX]
		for k in cv.size():
			cv[k] += Vector3(0, e * 0.5, 0)
		ca[Mesh.ARRAY_VERTEX] = cv
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ca)
		out.surface_set_material(out.get_surface_count() - 1, cut)
	_mesh["log"] = out
	return out

func _make_icons() -> void:
	# Village : une vraie maison du jeu en miniature
	_capturing = true
	_cap.clear()
	var keep_blocked := blocked.size()
	_house(Vector3.ZERO, 0.0, 4, 4, 2)
	blocked.resize(keep_blocked)
	_capturing = false
	hud.set_icon("village", hud.icon3d(_node_of(_cap), 0.65, -0.42))
	# Armée : un guerrier en garde (animé)
	var w := make_soldier("guerrier")
	hud.set_icon("armee", hud.icon3d(w, 0.75, -0.08, true, true))
	_play(w, "Idle_Loop")
	# Peuple : une villageoise (animée)
	var v := make_person("Female_Peasant", false)
	hud.set_icon("peuple", hud.icon3d(v, 0.3, -0.08, true, true))
	_play(v, "Idle_Loop")
	# Savoir : livres et bougie
	hud.set_icon("savoir", hud.icon3d(_node_of([[P % "Book_Stack_1", Transform3D()], [P % "Candle_1", Transform3D(Basis(), Vector3(0.28, 0, 0.1))]]), 0.6, -0.4))
	# Carte : parchemin
	hud.set_icon("carte", hud.icon3d(_node_of([[P % "Scroll_1", Transform3D()], [P % "Scroll_2", Transform3D(Basis(Vector3.UP, 0.9), Vector3(0.12, 0, 0.12))]]), 0.5, -0.55))
	hud.set_icon("vue", hud.icon3d(_node_of([[N % "Pine_1", Transform3D(Basis(), Vector3(-2.2, 0, 0))], [N % "CommonTree_2", Transform3D(Basis(), Vector3(1.8, 0, -1))], [N % "Rock_Medium_2", Transform3D(Basis(), Vector3(0.5, 0, 2.2))]]), 0.5, -0.5))
	# ressources
	# bûches : tronçons d'écorce découpés dans le tronc d'un vrai arbre, empilés en pyramide
	var lg := _trunk_log()
	var lx := Basis(Vector3.FORWARD, PI / 2)
	var th := maxf(lg.get_aabb().size.z, 0.1) if lg.get_surface_count() > 0 else 0.5
	hud.set_icon("bois", hud.icon3d(_node_of([
		[lg, Transform3D(lx, Vector3(0, 0, -th * 0.52))],
		[lg, Transform3D(lx, Vector3(0, 0, th * 0.52))],
		[lg, Transform3D(lx, Vector3(0.08, th * 0.88, 0))]]), 1.2, -0.32))
	hud.set_icon("nourriture", hud.icon3d(_node_of([[P % "Barrel_Apples", Transform3D()]]), 0.6, -0.5))
	var rk := mesh(N % "Rock_Medium_1")
	var rs := 0.45 / maxf(rk.get_aabb().size.y, 0.01) if rk else 1.0
	hud.set_icon("pierre", hud.icon3d(_node_of([[N % "Rock_Medium_1", Transform3D(Basis().scaled(Vector3.ONE * rs), Vector3.ZERO)], [P % "Pickaxe_Bronze", Transform3D(Basis.from_euler(Vector3(0, 0.4, -0.7)).scaled(Vector3.ONE * 0.42), Vector3(0.32, 0.22, 0.25))]]), 0.6, -0.3))
	var gold := _node_of([[P % "Coin_Pile_2", Transform3D()]])
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.78, 0.25)
	gm.metallic = 0.7
	gm.roughness = 0.3
	gm.emission_enabled = true
	gm.emission = Color(0.35, 0.22, 0.02)
	for c in gold.get_children():
		(c as MeshInstance3D).material_override = gm
	hud.set_icon("or", hud.icon3d(gold, 0.6, -0.3))
	_unit_icon("piquier")
	_unit_icon("guerrier")
	var hab := make_person("Male_Peasant", true)
	hud.set_icon("pieces", hud.icon3d(hab, 0.3, -0.08, true, true))
	_play(hab, "Idle_Loop")
	if _autotest():
		_debug_dump()

func _debug_dump() -> void:
	## Contrôle qualité : enregistre les icônes et des portraits de test dans user://controle/ (récupérés par le test émulateur).
	var extra := {}
	for k in 2:
		var f := make_person("Female_Peasant", false)
		extra["femme_%d" % k] = hud.icon3d(f, 0.0, -0.05, true, true)
		_play(f, "Idle_Loop")
	var m := make_person("Male_Peasant", true)
	extra["homme"] = hud.icon3d(m, 0.0, -0.05, true, true)
	_play(m, "Idle_Loop")
	for i in 8:
		await get_tree().process_frame
	var dir := "user://controle"
	if OS.get_name() == "Android":
		dir = "/storage/emulated/0/Android/data/fr.thomas.royaumes/files/controle"
	DirAccess.make_dir_recursive_absolute(dir)
	for k in hud._icons.keys():
		var tr: TextureRect = hud._icons[k]
		if tr.texture:
			var im := tr.texture.get_image()
			if im:
				im.save_png(dir + "/icone_%s.png" % k)
	for k in extra.keys():
		var im2 := (extra[k] as Texture2D).get_image()
		if im2:
			im2.save_png(dir + "/portrait_%s.png" % k)
	print("CONTROLE icones enregistrees")

# ------------------------------------------------------------------ nature
func _nature() -> void:
	# forêt au nord-ouest et à l'est
	var forests := [[Vector2(-42, -36), 26.0, 95], [Vector2(48, -8), 18.0, 45], [Vector2(-50, 30), 16.0, 35]]
	for fo in forests:
		var c: Vector2 = fo[0]
		for i in int(fo[2]):
			var p := c + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * float(fo[1])
			if on_path(p.x, p.y) > 0.2 or not free_spot(p.x, p.y, 2.0):
				continue
			var kind := "CommonTree_%d" % rng.randi_range(1, 5) if rng.randf() < 0.55 else "Pine_%d" % rng.randi_range(1, 5)
			put_tree(N % kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.3)), Vector3(p.x, 0, p.y)))
	# arbres isolés et quelques arbres tordus près du village
	for i in 26:
		var p := Vector2(rng.randf_range(-60, 60), rng.randf_range(-60, 60))
		if p.length() < 14.0 or on_path(p.x, p.y) > 0.1 or not free_spot(p.x, p.y, 3.0):
			continue
		var kind2 := "CommonTree_%d" % rng.randi_range(1, 5)   # arbres tordus exclus : feuillage rouge hors palette
		put_tree(N % kind2, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)), Vector3(p.x, 0, p.y)))
	# rochers
	for i in 18:
		var p := Vector2(rng.randf_range(-65, 65), rng.randf_range(-65, 65))
		if p.length() < 16.0 or on_path(p.x, p.y) > 0.1 or not free_spot(p.x, p.y, 2.0):
			continue
		put(N % ("Rock_Medium_%d" % rng.randi_range(1, 3)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.4)), Vector3(p.x, 0, p.y)))
	# herbes, fleurs, buissons, cailloux (densité forte près du village)
	var small := [["Grass_Common_Short", 0.5, 900], ["Grass_Wispy_Short", 0.55, 500], ["Grass_Common_Tall", 0.5, 250],
		["Flower_3_Group", 0.45, 220], ["Clover_1", 0.6, 160], ["Clover_2", 0.6, 160],
		["Bush_Common", 0.8, 90], ["Fern_1", 0.6, 80],
		["Pebble_Round_2", 0.5, 70], ["Pebble_Round_4", 0.5, 70], ["Plant_1", 0.6, 50]]
	for s in small:
		for i in int(s[2]):
			var p := Vector2(rng.randf_range(-48, 48), rng.randf_range(-48, 48))
			var pm := on_path(p.x, p.y)
			if pm > 0.35 or not free_spot(p.x, p.y, -0.6):
				continue
			if String(s[0]).begins_with("Pebble") and pm < 0.05 and rng.randf() < 0.6:
				continue
			put(N % s[0], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * float(s[1]) * rng.randf_range(0.75, 1.25)), Vector3(p.x, 0, p.y)))
	# pierres plates le long des chemins
	for i in 110:
		var p := Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 40))
		if on_path(p.x, p.y) < 0.75 or not free_spot(p.x, p.y, -0.5):
			continue
		put(N % ("RockPath_Round_Small_%d" % rng.randi_range(1, 3)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)), Vector3(p.x, 0.01, p.y)))
	# potager : rangées de légumes
	for r in 6:
		for k in 11:
			var x := 23.5 + k * 1.15
			var z := 24.0 + r * 2.0
			put(N % ("Plant_7" if r % 2 == 0 else "Plant_1"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.8), Vector3(x, 0, z)))

# ------------------------------------------------------------------ personnages
func _anims() -> void:
	lib = AnimationLibrary.new()
	for f in ["res://assets/q/anim/UAL1_Standard.glb", "res://assets/q/anim/UAL2_Standard.glb"]:
		var ps: PackedScene = load(f)
		if ps == null:
			continue
		var inst := ps.instantiate()
		var aps := inst.find_children("*", "AnimationPlayer", true, false)
		if aps.size() > 0:
			var ap: AnimationPlayer = aps[0]
			for n in ap.get_animation_list():
				if lib.has_animation(n) or n == "RESET":
					continue
				var a: Animation = ap.get_animation(n).duplicate(true)
				for t in range(a.get_track_count() - 1, -1, -1):
					var p := String(a.track_get_path(t))
					var bone := p.get_slice(":", 1)
					if bone == "":
						a.remove_track(t)
						continue
					# pas de déplacement du bassin hors place (sauf hauteur)
					a.track_set_path(t, NodePath("Skeleton3D:" + bone))
				a.loop_mode = Animation.LOOP_NONE if (n.begins_with("Death") or n.begins_with("Hit")) else Animation.LOOP_LINEAR
				lib.add_animation(n, a)
		inst.free()

var _head_cache := {}

func _head_mesh(src: MeshInstance3D, sk: Skeleton3D) -> ArrayMesh:
	## Découpe la tête dans le corps de base (le pack gratuit n'a pas de tête séparée).
	var key := String(src.mesh.resource_path) + String(src.name)
	if _head_cache.has(key):
		return _head_cache[key]
	var keep := {}
	var skin: Skin = src.skin
	for b in skin.get_bind_count():
		var nm := String(skin.get_bind_name(b))
		if nm == "":
			nm = sk.get_bone_name(skin.get_bind_bone(b))
		var l := nm.to_lower()
		if l.contains("head") or l.contains("neck") or l.contains("eye") or l.contains("jaw"):
			keep[b] = true
	var out := ArrayMesh.new()
	for s in src.mesh.get_surface_count():
		var a: Array = src.mesh.surface_get_arrays(s)
		if a.is_empty():
			continue
		# découpe par position (pose de repos) : tout ce qui est au-dessus des épaules et près de l'axe du corps
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var vn: int = vs.size()
		var top := -INF
		var bot := INF
		for v in vn:
			top = maxf(top, vs[v].y)
			bot = minf(bot, vs[v].y)
		var hgt := maxf(top - bot, 0.001)
		var cut := top - hgt * 0.165        # la tête fait environ 1/6 de la hauteur
		var xmax := hgt * 0.12
		var ok := PackedByteArray()
		ok.resize(vn)
		for v in vn:
			ok[v] = 1 if (vs[v].y > cut and absf(vs[v].x) < xmax) else 0
		var bo = a[Mesh.ARRAY_BONES]
		var per := 4
		if bo != null and vn > 0:
			per = (bo as PackedInt32Array).size() / vn
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var ni := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if ok[idx[t]] == 1 and ok[idx[t + 1]] == 1 and ok[idx[t + 2]] == 1:
				ni.append(idx[t]); ni.append(idx[t + 1]); ni.append(idx[t + 2])
		if ni.size() < 3:
			continue
		a[Mesh.ARRAY_INDEX] = ni
		# canaux personnalisés (UV3+, couleurs 2+) : ils exigent des drapeaux de format, on les retire
		for ck in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			a[ck] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		out.surface_set_material(out.get_surface_count() - 1, src.get_active_material(s))
	_head_cache[key] = out
	return out

func _attach(sk: Skeleton3D, m: Mesh, skin: Skin, mat: Material = null) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.skin = skin
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	if mat:
		mi.material_override = mat

func make_person(outfit: String, male: bool, hair := -1) -> Node3D:
	var ps: PackedScene = load(C % outfit)
	var root: Node3D = ps.instantiate()
	for a in root.find_children("*", "AnimationPlayer", true, false):
		a.free()
	var sks := root.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return root
	var sk: Skeleton3D = sks[0]
	sk.name = "Skeleton3D"
	# tête + yeux + sourcils depuis le corps de base
	var base: Node3D = (load(C % ("Superhero_Male_FullBody" if male else "Superhero_Female_FullBody")) as PackedScene).instantiate()
	add_child(base)
	var bsk: Skeleton3D = base.find_children("*", "Skeleton3D", true, false)[0]
	for n in base.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name).to_lower()
		if nm.contains("superhero"):
			_attach(sk, _head_mesh(mi, bsk), mi.skin)
		else:
			_attach(sk, mi.mesh, mi.skin)
	base.queue_free()
	# cheveux / barbe (sauf capuche du rôdeur)
	if hair == 1 or (hair == -1 and not outfit.contains("Ranger")):
		var hairs := ["Hair_SimpleParted", "Hair_Buzzed", "Hair_Beard"] if male else ["Hair_Long", "Hair_Buns", "Hair_BuzzedFemale"]
		var hn: String = hairs[rng.randi_range(0, hairs.size() - 1)]
		var hp: PackedScene = load(C % hn)
		if hp:
			var hi := hp.instantiate()
			for n in hi.find_children("*", "MeshInstance3D", true, false):
				var tint := StandardMaterial3D.new()
				var src := (n as MeshInstance3D).get_active_material(0)
				if src is StandardMaterial3D:
					tint = (src as StandardMaterial3D).duplicate()
					tint.albedo_color = [Color(0.25, 0.16, 0.1), Color(0.55, 0.35, 0.18), Color(0.12, 0.1, 0.08), Color(0.8, 0.62, 0.35)][rng.randi_range(0, 3)]
				_attach(sk, (n as MeshInstance3D).mesh, (n as MeshInstance3D).skin, tint)
			hi.free()
	var ap := AnimationPlayer.new()
	ap.name = "AP"
	ap.add_animation_library("", lib)
	sk.get_parent().add_child(ap)
	ap.root_node = ap.get_path_to(sk.get_parent())
	root.set_meta("ap", ap)
	for mi2 in root.find_children("*", "MeshInstance3D", true, false):
		(mi2 as MeshInstance3D).visibility_range_end = 120.0
	_slim_shadows(root)
	return root

func _play(p: Node3D, anim: String, speed := 1.0, rand_seek := true) -> void:
	if not lib.has_animation(anim) and lib.has_animation(anim.trim_suffix("_Loop")):
		anim = anim.trim_suffix("_Loop")   # l'importeur Godot retire le suffixe _Loop
	var ap: AnimationPlayer = p.get_meta("ap")
	if ap and lib.has_animation(anim):
		ap.play(anim, 0.25, speed)
		if rand_seek:
			ap.seek(rng.randf() * lib.get_animation(anim).length, true)

func _spawn(outfit: String, male: bool, pos: Vector3, face: float, anim: String) -> Node3D:
	var p := make_person(outfit, male)
	add_child(p)
	p.position = pos
	p.rotation.y = face
	_play(p, anim)
	return p

const NOMS_H := ["Jehan", "Gautier", "Perceval", "Thibaut", "Guillaume", "Arnaud", "Bertrand", "Enguerrand"]
const NOMS_F := ["Mathilde", "Aude", "Isabeau", "Héloïse", "Blanche", "Clémence", "Ysabel", "Margot"]

func _people() -> void:
	# villageois libres : ils choisissent eux-mêmes leur travail (bois, potager, chantiers)
	for i in 10:
		var male := i % 2 == 0
		var m := make_person("Male_Peasant" if male else "Female_Peasant", male)
		var v := Villager.new()
		add_child(v)
		v.setup(self, m, (NOMS_H if male else NOMS_F)[i / 2], male)
		v.bourse = rng.randi_range(4, 18)
		v.global_position = Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-4, 6))
		v.pref = ["chop", "farm", "build"][i % 3]
		v.humeur = rng.randi_range(55, 80)
		villagers.append(v)
		_loger(v)
	_soldiers()
	_bandits()

func _process(dt: float) -> void:
	_tick_day(dt)
	_tour_process(dt)
	_caserne_process(dt)
	_field_process(dt)
	_online_process(dt)
	for w in walkers:
		var n: Node3D = w["n"]
		var pause: float = w["pause"]
		if pause > 0:
			w["pause"] = pause - dt
			if pause - dt <= 0:
				_play(n, String(w["anim"]))
			continue
		var path: Array = w["path"]
		var i: int = w["i"]
		var target: Vector3 = path[i]
		var off: Vector3 = w.get("off", Vector3.ZERO)
		var fwd := (target - n.position)
		fwd.y = 0
		if w.has("loop"):
			var nxt: Vector3 = path[(i + 1) % path.size()]
			var dirv := (nxt - target).normalized()
			var side := Vector3(-dirv.z, 0, dirv.x)
			target = target + side * off.x + dirv * off.z
			fwd = target - n.position
			fwd.y = 0
		if fwd.length() < 0.5:
			if w.has("loop"):
				w["i"] = (i + 1) % path.size()
			else:
				var ni: int = i + int(w["dir"])
				if ni < 0 or ni >= path.size():
					w["dir"] = -int(w["dir"])
					ni = i + int(w["dir"])
					w["pause"] = 3.0
					_play(n, "Idle_Loop")
				w["i"] = ni
			continue
		var sp: float = w["speed"]
		n.position += fwd.normalized() * minf(sp * dt, fwd.length())
		n.rotation.y = lerp_angle(n.rotation.y, atan2(fwd.x, fwd.z), 1.0 - exp(-6.0 * dt))
	perf_t += dt
	if perf_t > 0.5 and hud:
		perf_t = 0.0
		var fps := int(Engine.get_frames_per_second())
		hud.set_info("%d images/s" % fps)
		print("PERF fps=%d cpu_ms=%.1f appels=%d objets=%d noeuds=%d" % [fps, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])

# ================================================================== JEU : ressources, construction, ordres
const BUILDS := {
	"maison": {"label": "Maison", "w": 4, "d": 4, "f": 2, "style": "", "cost": {"bois": 60, "pierre": 20}, "work": 30.0},
	"grande": {"label": "Grande maison", "w": 6, "d": 8, "f": 2, "style": "", "cost": {"bois": 120, "pierre": 50}, "work": 55.0},
	"archerie": {"label": "Archerie", "w": 7, "d": 11, "recipe": true, "cost": {"bois": 120, "pierre": 30}, "work": 45.0},
	"ecurie": {"label": "Écurie", "w": 10, "d": 9, "recipe": true, "cost": {"bois": 140, "pierre": 20}, "work": 50.0},
	"scierie": {"label": "Scierie", "w": 7, "d": 9, "recipe": true, "cost": {"bois": 80, "pierre": 20}, "work": 35.0},
	"taverne": {"label": "Taverne", "w": 8, "d": 9, "recipe": true, "cost": {"bois": 120, "pierre": 40}, "work": 50.0},
	"marche": {"label": "Marché", "w": 11, "d": 9, "recipe": true, "cost": {"bois": 90, "pierre": 10}, "work": 30.0},
	"arene": {"label": "Arène", "w": 17, "d": 17, "recipe": true, "cost": {"bois": 150, "pierre": 60}, "work": 60.0},
	"champ": {"label": "Champ de blé", "w": 8, "d": 6, "recipe": true, "cost": {"bois": 20}, "work": 6.0},
	"route": {"label": "Route", "trace": true, "cost": {"pierre": 2}, "work": 0.0},
	"palissade": {"label": "Palissade", "trace": true, "cost": {"bois": 6}, "work": 3.0},
	"mur": {"label": "Mur de pierre", "trace": true, "cost": {"pierre": 10}, "work": 5.0},
	"portail": {"label": "Grand portail", "gate": true, "cost": {"pierre": 40, "bois": 20}, "work": 0.0},
	"mine": {"label": "Mine d'or", "w": 4, "d": 4, "f": 1, "style": "caserne", "cost": {"bois": 100, "pierre": 60}, "work": 40.0},
	"caserne": {"label": "Caserne", "w": 6, "d": 10, "f": 2, "style": "caserne", "cost": {"bois": 150, "pierre": 80}, "work": 75.0},
}
const RES_NAMES := {"bois": "bois", "pierre": "pierre", "nourriture": "nourriture", "or": "or", "pieces": "pièces"}
const GARDEN := Rect2(21, 22, 15, 14)

var res := {"bois": 200, "nourriture": 200, "pierre": 100, "or": 200, "pieces": 0}
var villagers: Array[Villager] = []
var sites: Array[Site] = []
var trees: Array[Dictionary] = []
var _mm_of := {}
var selected: Villager = null
var sel_ring: MeshInstance3D
var ghost: Node3D
var ghost_kind := ""
var ghost_items: Array = []
var ghost_ok := false
var _icon_tex := {}
var _press_pos := Vector2.ZERO
var _press_t := 0
var _press_n := 0

func put_tree(path: String, xf: Transform3D) -> void:
	put(path, xf)
	trees.append({"path": path, "idx": (_scatter[path] as Array).size() - 1, "pos": xf.origin, "wood": 40})

func _autotest() -> bool:
	return FileAccess.file_exists("/storage/emulated/0/Android/data/fr.thomas.royaumes/files/autotest") or FileAccess.file_exists("user://autotest") or OS.get_environment("ROYAUMES_AUTOTEST") == "1"

func _game_ready() -> void:
	for k in res.keys():
		if k != "pieces":
			hud.set_res(k, int(res[k]))
	_icon_tex["chop"] = load("res://assets/ui/039_axe.png")
	_icon_tex["log"] = load("res://assets/ui/030_Wood_Log_A.png")
	_icon_tex["build"] = load("res://assets/ui/041_hammer.png")
	_icon_tex["attack"] = load("res://assets/ui/013_sword_1handed.png")
	_icon_tex["move"] = hud.icon3d(_node_of([[P % "Banner_1", Transform3D()], [P % "Banner_1_Cloth", Transform3D()]]), 0.5, -0.2)
	var car := _node_of([[P % "FarmCrate_Apple", Transform3D()]])
	_icon_tex["farm"] = hud.icon3d(car, 0.6, -0.5)
	sel_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42; tm.outer_radius = 0.56; tm.rings = 24; tm.ring_segments = 6
	sel_ring.mesh = tm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.82, 0.25)
	sel_ring.material_override = sm
	sel_ring.scale = Vector3(1, 0.15, 1)
	sel_ring.position.y = 0.04
	sel_ring.visible = false
	add_child(sel_ring)
	hud.bar_pressed.connect(_on_bar)
	hud.build_pick.connect(_on_build_pick)
	hud.place_ok.connect(_on_place_ok)
	hud.place_cancel.connect(_cancel_place)
	hud.card_closed.connect(_deselect)
	# un tas de bois devant la charrette de la place = dépôt
	put(V % "Prop_Crate", Transform3D(Basis(), stock_point() + Vector3(1.2, 0, 0.6)))
	_update_pop()
	if _autotest():
		_autotest_lot1()

# ---------------------------------------------------------------- services pour les villageois
func play_anim(model: Node3D, n: String) -> void:
	_play(model, n, 1.0, false)

func task_icon(t: String) -> Texture2D:
	return _icon_tex.get(t, null)

func stock_point() -> Vector3:
	return Vector3(4.0, 0, 2.2)

func deposit(slot: String, n: int) -> void:
	if n <= 0:
		return
	res[slot] = int(res[slot]) + n
	hud.set_res(slot, int(res[slot]))
	var g := GARDEN.get_center()
	var at := stock_point() if slot == "bois" else Vector3(g.x, 0, g.y)
	_float_text("+%d %s" % [n, RES_NAMES[slot]], at + Vector3(0, 2.2, 0), Color(0.6, 1.0, 0.5))

func _float_text(t: String, at: Vector3, col: Color) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = 64
	l.outline_size = 14
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.012
	l.position = at
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", at.y + 1.6, 1.4)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.4).set_delay(0.6)
	tw.tween_callback(l.queue_free)

func chop_tree(t: Dictionary, n: int) -> int:
	if t.is_empty() or int(t["wood"]) <= 0:
		return 0
	var take := mini(n, int(t["wood"]))
	t["wood"] = int(t["wood"]) - take
	if int(t["wood"]) <= 0 and _mm_idx.has(t["path"]):
		var ref: Array = (_mm_idx[t["path"]] as Array)[int(t["idx"])]
		(ref[0] as MultiMesh).set_instance_transform(int(ref[1]), Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
		put_stump(t["pos"])
	return take

func put_stump(p: Vector3) -> void:
	var st := MeshInstance3D.new()
	st.mesh = _trunk_log()
	st.scale = Vector3(1.1, 0.35, 1.1)
	st.position = p + Vector3(0, 0.17, 0)
	add_child(st)

func nearest_tree(p: Vector3) -> Variant:
	var best = null
	var bd := 1e9
	for t in trees:
		if int(t["wood"]) <= 0:
			continue
		var d := p.distance_squared_to(t["pos"])
		if d < bd:
			bd = d
			best = t
	return best

func auto_task(v: Villager) -> void:
	## Liberté : chaque villageois choisit son travail selon les besoins du village.
	for s in sites:
		if not s.done and _workers(s) < 3:
			v.order("build", s, false)
			return
	for m in mines:
		var n := 0
		for o in villagers:
			if o.task == "mine":
				n += 1
		if n < 3 * mines.size() and (v.pref == "build" or int(res["or"]) < 150):
			v.order("mine", (m as Vector3) + Vector3(rng.randf_range(-1.5, 1.5), 0, 2.6), false)
			return
	var farmers := 0
	for o in villagers:
		if o.task == "farm":
			farmers += 1
	# liberté : chacun suit son métier préféré tant que le village n'a pas un besoin urgent
	var veut_ferme := v.pref == "farm" or farmers < 2
	if int(res["nourriture"]) < villagers.size() * 4:
		veut_ferme = farmers < 5
	if veut_ferme:
		var fd = _field_for(v)
		if fd != null:
			v.set_meta("field", fd)
			var r: Rect2 = fd["rect"]
			v.order("farm", Vector3(rng.randf_range(r.position.x + 1, r.end.x - 1), 0, rng.randf_range(r.position.y + 1, r.end.y - 1)), false)
			return
	v.set_meta("field", null)
	if veut_ferme and farmers < 5:
		v.order("farm", Vector3(rng.randf_range(GARDEN.position.x + 1.5, GARDEN.end.x - 1.5), 0, rng.randf_range(GARDEN.position.y + 1.5, GARDEN.end.y - 1.5)), false)
		return
	var t = nearest_tree(v.global_position)
	if t != null:
		v.order("chop", t, false)

func _workers(s: Site) -> int:
	var n := 0
	for o in villagers:
		if o.task == "build" and o.target is Site and o.target == s:
			n += 1
	return n

# ---------------------------------------------------------------- déplacements : contournement des bâtiments
func _first_block(a: Vector3, b: Vector3) -> Variant:
	var A := Vector2(a.x, a.z)
	var B := Vector2(b.x, b.z)
	var L := A.distance_to(B)
	var n := int(L / 0.4) + 1
	for k in range(1, n):
		var p := A.lerp(B, float(k) / n)
		for r in blocked:
			if r.has_point(p) and not r.has_point(A) and not r.has_point(B):
				return r
	return null

func route(a: Vector3, b: Vector3, depth := 0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var hit = _first_block(a, b)
	if hit == null or depth > 3:
		out.append(b)
		return out
	var r: Rect2 = (hit as Rect2).grow(0.7)
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	var best := Vector3.ZERO
	var bd := 1e9
	for c in corners:
		var cv := Vector3(c.x, 0, c.y)
		var d := a.distance_to(cv) + cv.distance_to(b)
		if d < bd:
			bd = d
			best = cv
	out.append_array(route(a, best, depth + 1))
	out.append_array(route(best, b, depth + 1))
	return out

# ---------------------------------------------------------------- construction
func _on_bar(slot: String) -> void:
	match slot:
		"village":
			var items := []
			for k in BUILDS.keys():
				var b: Dictionary = BUILDS[k]
				var cost := ""
				var ok := true
				for r in b["cost"].keys():
					cost += "%d %s  " % [int(b["cost"][r]), RES_NAMES[r]]
					if int(res[r]) < int(b["cost"][r]):
						ok = false
				items.append({"id": k, "label": b["label"], "cost": cost.strip_edges(), "icon": _build_icon(k), "ok": ok})
			hud.show_build_menu(items)
		"armee":
			_select_army()
			return
		"carte":
			shop.open("conquete", "adversaires")
			return
			var np := 0
			var ng := 0
			for so in soldats:
				if so["kind"] == "piquier": np += 1
				else: ng += 1
			hud.toast("Armée : %d piquiers, %d guerriers · solde 4 à 6 or/jour · touche une caserne pour recruter" % [np, ng])
		_:
			hud.toast("Bientôt : " + slot.capitalize())

var _bicons := {}

func _build_icon(kind: String) -> Texture2D:
	if _bicons.has(kind):
		return _bicons[kind]
	var items := _capture_building(kind)
	var t := hud.icon3d(_node_of(items), 0.65, -0.4)
	_bicons[kind] = t
	return t

func _capture_building(kind: String) -> Array:
	var b: Dictionary = BUILDS[kind]
	_capturing = true
	_cap = []
	var keep := blocked.size()
	if b.get("recipe", false):
		_recipe(kind)
	elif b.get("trace", false) or b.get("gate", false):
		_trace_icon(kind)
	else:
		_house(Vector3.ZERO, 0.0, int(b["w"]), int(b["d"]), int(b["f"]), String(b["style"]))
	blocked.resize(keep)
	_capturing = false
	return _cap

func _on_build_pick(kind: String) -> void:
	if kind.begins_with("former_"):
		_train(kind.trim_prefix("former_"))
		return
	var b: Dictionary = BUILDS[kind]
	for r in b["cost"].keys():
		if int(res[r]) < int(b["cost"][r]):
			hud.toast("Pas assez de %s" % RES_NAMES[r])
			return
	hud.close_build_menu()
	_cancel_place()
	if b.get("trace", false) or b.get("gate", false):
		_start_trace(kind)
		return
	ghost_kind = kind
	ghost_items = _capture_building(kind)
	ghost = Node3D.new()
	add_child(ghost)
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.3, 1.0, 0.4, 0.38)
	ghost.set_meta("mat", gm)
	for it in ghost_items:
		var m: Mesh = it[0] if it[0] is Mesh else mesh(String(it[0]))
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.transform = it[1]
		mi.material_override = gm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(mi)
	var gp := rig.focus
	_move_ghost(Vector3(roundf(gp.x), 0, roundf(gp.z)))
	hud.show_place(true)
	hud.toast("Touche le sol pour placer, puis Valider")

func _ghost_rect(at: Vector3) -> Rect2:
	var b: Dictionary = BUILDS[ghost_kind]
	var w := float(b["w"]) * 0.5
	var d := float(b["d"]) * 0.5
	return Rect2(at.x - w - 1.2, at.z - d - 1.2, w * 2 + 2.4, d * 2 + 2.4)

func _move_ghost(at: Vector3) -> void:
	ghost.position = at
	var r := _ghost_rect(at)
	ghost_ok = true
	for bl in blocked:
		if bl.intersects(r):
			ghost_ok = false
	for t in trees:
		if int(t["wood"]) > 0 and r.has_point(Vector2(t["pos"].x, t["pos"].z)):
			ghost_ok = false
	(ghost.get_meta("mat") as StandardMaterial3D).albedo_color = Color(0.3, 1.0, 0.4, 0.38) if ghost_ok else Color(1.0, 0.25, 0.2, 0.42)

func _cancel_place() -> void:
	_clear_trace()
	if ghost:
		ghost.queue_free()
		ghost = null
	hud.show_place(false)

func _on_place_ok() -> void:
	if trace_kind != "":
		_trace_ok()
		return
	if ghost == null:
		return
	if not ghost_ok:
		hud.toast("Emplacement occupé")
		return
	place_site(ghost_kind, ghost.position)
	_cancel_place()

func place_site(kind: String, at: Vector3) -> Site:
	var b: Dictionary = BUILDS[kind]
	for r in b["cost"].keys():
		res[r] = int(res[r]) - int(b["cost"][r])
		hud.set_res(r, int(res[r]))
	var items := []
	var src: Array = ghost_items if (ghost != null and ghost_kind == kind) else _capture_building(kind)
	for it in src:
		var xf: Transform3D = it[1]
		items.append([it[0], Transform3D(xf.basis, xf.origin + at)])
	var s := Site.new()
	s.kind = kind
	s.label = String(b["label"])
	s.work_needed = float(b["work"])
	var w := float(b["w"]) * 0.5
	var d := float(b["d"]) * 0.5
	s.footprint = Rect2(at.x - w, at.z - d, w * 2, d * 2)
	add_child(s)
	s.build_from(items, self, at)
	s.finished.connect(_on_site_done)
	sites.append(s)
	blocked.append(_ghost_rect_for(kind, at))
	clear_decor(_ghost_rect_for(kind, at))
	# les villageois libres les plus proches viennent construire
	var free := villagers.filter(func(v): return not v.ordered and v.task != "build")
	free.sort_custom(func(a, c): return a.global_position.distance_to(at) < c.global_position.distance_to(at))
	for k in mini(3, free.size()):
		(free[k] as Villager).order("build", s, false)
	return s

func _ghost_rect_for(kind: String, at: Vector3) -> Rect2:
	var b: Dictionary = BUILDS[kind]
	var w := float(b["w"]) * 0.5
	var d := float(b["d"]) * 0.5
	return Rect2(at.x - w - 1.0, at.z - d - 1.0, w * 2 + 2.0, d * 2 + 2.0)

func _on_site_done(s: Site) -> void:
	hud.toast("%s terminée !" % s.label)
	if s.kind == "mine":
		_open_mine(s.global_position)
	if s.kind == "champ":
		_new_field(s)
	elif s.pad and not BUILDS[s.kind].has("trace"):
		# la terre battue du chantier devient un sol tassé aux bords doux, fondu dans l'herbe
		s.pad.visible = false
		_soft_rect(s.footprint.grow(0.6))
		_mask_tex.update(path_img)
	if s.kind == "caserne":
		var p := s.global_position
		casernes.append({"nom": "Caserne %d" % (casernes.size() + 1), "rect": s.footprint.grow(0.5), "door": p + Vector3(0, 0, 6.5), "rally": p + Vector3(0, 0, 10.0), "queue": [], "t": 0.0, "label": null})
	if s.kind == "maison" or s.kind == "grande":
		var b: Dictionary = BUILDS[s.kind]
		homes.append(_new_home(s.global_position, int(b["w"]), int(b["d"]), int(b["f"]), 0.0))
		_update_pop()
	_float_text("Terminé !", s.global_position + Vector3(0, 8, 0), Color(1.0, 0.85, 0.3))

# ---------------------------------------------------------------- sélection et ordres
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_press_n += 1
			if _press_n == 1:
				_press_pos = e.position
				_press_t = Time.get_ticks_msec()
		else:
			_press_n = maxi(_press_n - 1, 0)
			if _press_n == 0 and e.position.distance_to(_press_pos) < 18.0 and Time.get_ticks_msec() - _press_t < 350:
				tap(e.position)
	elif e is InputEventScreenDrag and e.position.distance_to(_press_pos) > 18.0:
		_press_t = -100000

func _ground_at(sp: Vector2) -> Vector3:
	var o := rig.cam.project_ray_origin(sp)
	var d := rig.cam.project_ray_normal(sp)
	if absf(d.y) < 0.0001:
		return Vector3.ZERO
	var t := -o.y / d.y
	return o + d * t

func tap(sp: Vector2) -> void:
	var gp := _ground_at(sp)
	if trace_kind != "":
		_trace_tap(gp)
		return
	if ghost:
		_move_ghost(Vector3(roundf(gp.x), 0, roundf(gp.z)))
		return
	# unité sous le doigt ?
	var ub: Unit = _unit_at(sp, gp)
	if ub != null and ub.team == 0:
		_deselect()
		_set_army([ub])
		return
	if not army_sel.is_empty():
		if ub != null and ub.team == 1:
			for u in army_sel:
				if is_instance_valid(u) and not u.dead:
					u.order_attack(ub)
			_bubble(ub.global_position + Vector3(0, 3.0, 0), ["attack"])
			return
		_army_move(gp)
		return
	# villageois sous le doigt ?
	var best: Villager = null
	var bd := 60.0
	for v in villagers:
		var c := v.global_position + Vector3(0, 0.9, 0)
		if rig.cam.is_position_behind(c):
			continue
		var d := rig.cam.unproject_position(c).distance_to(sp)
		if d < bd:
			bd = d
			best = v
	if best:
		select(best)
		return
	if selected == null:
		for c in casernes:
			if (c["rect"] as Rect2).has_point(Vector2(gp.x, gp.z)):
				_open_caserne(c)
				return
		for h in homes:
			if (h["rect"] as Rect2).has_point(Vector2(gp.x, gp.z)):
				_house_card(h)
				return
		for s in sites:
			if s.footprint.grow(1.0).has_point(Vector2(gp.x, gp.z)):
				hud.toast("%s : %d %%" % [s.label, int(s.progress() * 100)] if not s.done else s.label)
				return
		return
	order_at(selected, gp)

func order_at(v: Villager, gp: Vector3) -> void:
	# arbre ?
	var tbest = null
	var td := 2.2
	for t in trees:
		if int(t["wood"]) <= 0:
			continue
		var d := Vector2(gp.x, gp.z).distance_to(Vector2(t["pos"].x, t["pos"].z))
		if d < td:
			td = d
			tbest = t
	if tbest != null:
		v.order("chop", tbest)
		_bubble(tbest["pos"] + Vector3(0, 4.5, 0), ["chop", "log"])
		_refresh_card()
		return
	for s in sites:
		if not s.done and s.footprint.grow(1.2).has_point(Vector2(gp.x, gp.z)):
			v.order("build", s)
			_bubble(s.global_position + Vector3(0, 5.5, 0), ["build"])
			_refresh_card()
			return
	if GARDEN.has_point(Vector2(gp.x, gp.z)):
		v.order("farm", gp)
		_bubble(gp + Vector3(0, 2.2, 0), ["farm"])
		_refresh_card()
		return
	v.order("move", gp)
	_refresh_card()

func _bubble(at: Vector3, icons: Array) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var bg := Sprite3D.new()
	bg.texture = _badge_tex()
	bg.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bg.no_depth_test = true
	bg.render_priority = 5
	bg.pixel_size = 0.012 * (1.0 + 0.55 * (icons.size() - 1))
	root.add_child(bg)
	for k in icons.size():
		var ic := Sprite3D.new()
		ic.texture = task_icon(String(icons[k]))
		ic.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ic.no_depth_test = true
		ic.render_priority = 6
		ic.pixel_size = 0.85 / maxf(float(ic.texture.get_width()), 1.0) if ic.texture else 0.01
		ic.position = Vector3((k - (icons.size() - 1) * 0.5) * 0.95, 0, 0)
		root.add_child(ic)
	root.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.3)
	tw.tween_property(root, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(root.queue_free)

var _badge: Texture2D

func _badge_tex() -> Texture2D:
	if _badge:
		return _badge
	var im := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	for y in 128:
		for x in 128:
			var d := Vector2(x - 63.5, y - 63.5).length()
			if d < 62.0:
				im.set_pixel(x, y, Color(0.97, 0.78, 0.33) if d > 55.0 else Color(0.11, 0.13, 0.22, 0.92))
	_badge = ImageTexture.create_from_image(im)
	return _badge

func select(v: Villager) -> void:
	_set_army([])
	if selected and is_instance_valid(selected):
		selected.badge.visible = false
	selected = v
	sel_ring.reparent(v, false)
	sel_ring.position = Vector3(0, 0.04, 0)
	sel_ring.visible = true
	v._update_badge()
	_refresh_card()

func _deselect() -> void:
	if selected and is_instance_valid(selected):
		selected._update_badge()
		selected.badge.visible = selected.ordered and selected.badge.texture != null
	selected = null
	sel_ring.visible = false
	hud.hide_card()

func _refresh_card() -> void:
	if selected == null:
		return
	var v := selected
	var job := v.job_label() + (" (ordre)" if v.ordered else " (libre)")
	var loge := "Sans logis"
	var envie := "Trouver un toit"
	if v.home != null:
		var h: Dictionary = v.home
		if h["proprio"] == v:
			loge = "%s (propriétaire)" % h["nom"]
			envie = "Épargner pour sa famille (%d or)" % v.bourse
		else:
			loge = "%s (locataire, %d or/jour)" % [h["nom"], int(h["loyer"])]
			envie = "Acheter sa maison (%d / %d or)" % [v.bourse, int(h["prix"])]
	hud.show_card(v.nom, "Tâche : %s\nSalaire : %d or/jour\nBourse : %d or\nLogement : %s\nHumeur : %s\nEnvie : %s\nPorte : %s" % [job, v.salaire(), v.bourse, loge, v.humeur_txt(), envie, ("%d bois" % v.carry) if v.carry > 0 else "rien"])

var _card_t := 0.0

func _physics_process(dt: float) -> void:
	_card_t -= dt
	if _card_t <= 0:
		_card_t = 0.5
		_refresh_card()

# ---------------------------------------------------------------- test automatique (émulateur)
func _autotest_run() -> void:
	# l'émulateur rend ~0,2 image/s et Godot plafonne le pas de temps : on accélère le temps du jeu pour le test
	Engine.time_scale = 8.0
	DAY_LEN = 90.0
	await get_tree().create_timer(2.0).timeout
	_on_bar("village")
	print("AUTOTEST menu ouvert")
	await get_tree().create_timer(40.0).timeout
	hud.close_build_menu()
	var spots := [Vector3(-8, 0, 28), Vector3(8, 0, 28), Vector3(-6, 0, 9), Vector3(8, 0, 9)]
	var at: Vector3 = spots[0]
	_on_build_pick("maison")
	for sp in spots:
		_move_ghost(sp)
		if ghost_ok:
			at = sp
			break
	print("AUTOTEST fantome ok=", ghost_ok, " at=", at)
	await get_tree().create_timer(3.0).timeout
	_on_place_ok()
	rig.focus_on(at + Vector3(0, 0, 1))
	rig.target_dist = 26.0
	if villagers.size() > 1:
		select(villagers[1])
		var t = nearest_tree(villagers[1].global_position)
		if t != null:
			order_at(villagers[1], t["pos"])
	print("AUTOTEST chantier pose, ordres donnes")
	var it := 0
	while true:
		await get_tree().create_timer(6.0).timeout
		it += 1
		if it == 3:
			_open_caserne(casernes[0])
			print("AUTOTEST menu caserne")
		if it == 5:
			_train("piquier")
			_train("guerrier")
			rig.focus_on(casernes[0]["door"])
		if it == 9 and int(res["bois"]) >= 100 and int(res["pierre"]) >= 60:
			place_site("mine", Vector3(10, 0, 30))
			print("AUTOTEST mine posee")
		if it == 11:
			_select_army()
			var tgt := nearest_enemy(army_sel[0], 999.0) if army_sel.size() > 0 else null
			if tgt:
				for u in army_sel:
					u.order_attack(tgt)
			print("AUTOTEST armee en marche %d soldats" % army_sel.size())
		if it > 11 and not camp_cleared and army_sel.size() > 0:
			var cc := Vector3.ZERO
			var nn := 0
			for u in army_sel:
				if is_instance_valid(u) and not u.dead:
					cc += u.global_position
					nn += 1
			if nn > 0:
				rig.focus_on(cc / nn)
				rig.target_dist = 22.0
			var bl := 0
			for o in units:
				if o.team == 1 and not o.dead:
					bl += 1
			print("AUTOTEST bataille armee=%d bandits=%d" % [nn, bl])
		if not tour.is_empty() and intendant and day == 2 and camp_cleared:
			_deselect()
			rig.focus_on(intendant.global_position)
			rig.target_dist = 20.0
		for s in sites:
			print("AUTOTEST site ", s.label, " travail=%.1f/%.0f pieces=%d/%d" % [s.work, s.work_needed, s.shown, s.pieces.size()])
		for v in villagers:
			print("AUTOTEST pnj %s etat=%d tache=%s pos=(%.1f,%.1f) chemin=%d porte=%d" % [v.nom, v.state, v.task, v.global_position.x, v.global_position.z, v.path.size(), v.carry])
		print("AUTOTEST res bois=%d nourriture=%d" % [int(res["bois"]), int(res["nourriture"])])


# ================================================================== ÉCONOMIE VIVANTE
const HOME_NAMES := ["Maison des Tilleuls", "Maison des Glycines", "Maison du Puits", "Maison des Rosiers", "Maison du Moulin",
	"Maison des Lilas", "Maison du Chêne", "Maison des Saules", "Maison du Coq", "Maison des Lavandes", "Maison du Four", "Maison des Hirondelles"]
var DAY_LEN := 120.0
var homes: Array[Dictionary] = []
var day := 1
var day_t := 0.0
var _arrivals := 0

func _new_home(pos: Vector3, w: int, d: int, f: int, rot: float) -> Dictionary:
	var ext := (Basis(Vector3.UP, rot) * Vector3(w * 0.5, 0, d * 0.5)).abs()
	var cap := 2 + f + (2 if w * d >= 24 else 0)
	return {"nom": HOME_NAMES[homes.size() % HOME_NAMES.size()], "pos": pos, "rect": Rect2(pos.x - ext.x - 0.5, pos.z - ext.z - 0.5, ext.x * 2 + 1, ext.z * 2 + 1),
		"cap": cap, "loyer": 2 if cap <= 4 else 3, "prix": cap * 8, "proprio": null, "occupants": []}

func _loger(v: Villager) -> bool:
	for h in homes:
		if (h["occupants"] as Array).size() < int(h["cap"]):
			(h["occupants"] as Array).append(v)
			v.home = h
			return true
	return false

func _capacite() -> int:
	var c := 0
	for h in homes:
		c += int(h["cap"])
	return c

func _update_pop() -> void:
	hud.set_res_text("pieces", "%d/%d" % [villagers.size(), _capacite()])

func _house_card(h: Dictionary) -> void:
	var noms := PackedStringArray()
	for o in h["occupants"]:
		noms.append((o as Villager).nom)
	var prop: String = "la Couronne" if h["proprio"] == null else (h["proprio"] as Villager).nom
	hud.show_card(String(h["nom"]), "Propriétaire : %s\nHabitants : %s\nPlaces : %d / %d\nLoyer : %d or/jour par habitant\nPrix d'achat : %d or" % [prop, ", ".join(noms) if noms.size() > 0 else "personne", (h["occupants"] as Array).size(), int(h["cap"]), int(h["loyer"]), int(h["prix"])])

func _tick_day(dt: float) -> void:
	if hud == null or villagers.is_empty():
		return
	day_t += dt
	var hour := 6 + int(16.0 * day_t / DAY_LEN)
	hud.set_clock("Jour %d · %02dh%s" % [day, mini(hour, 22), "  · nuit" if is_night() else ""])
	_light(day_t / DAY_LEN)
	if is_night() and not _night_logged:
		_night_logged = true
		print("AUTOTEST nuit jour %d" % day)
		if _autotest() and day >= 2:
			_deselect()
			rig.focus_on(Vector3(-6, 0, 4))
			rig.target_dist = 34.0
	elif not is_night():
		_night_logged = false
	if day_t >= DAY_LEN:
		day_t = 0.0
		_new_day()

var _night_logged := false

func is_night() -> bool:
	return day_t / DAY_LEN > 0.84

func home_door(h: Dictionary) -> Vector3:
	return _door(h, Vector3.ZERO) + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))

var _env_ref: Environment

func _light(f: float) -> void:
	## Lumière du jour : matin doré, midi franc, soir orangé, nuit bleutée.
	if sun == null:
		return
	if _env_ref == null:
		for c in get_children():
			if c is WorldEnvironment:
				_env_ref = (c as WorldEnvironment).environment
	var e := 1.15
	var col := Color(1.0, 0.88, 0.72)
	var amb := 0.38
	if f < 0.12:
		var k := f / 0.12
		e = lerpf(0.55, 1.15, k)
		col = Color(1.0, 0.72, 0.5).lerp(col, k)
	elif f > 0.7 and f <= 0.84:
		var k2 := (f - 0.7) / 0.14
		e = lerpf(1.15, 0.6, k2)
		col = col.lerp(Color(1.0, 0.55, 0.3), k2)
	elif f > 0.84:
		e = 0.22
		col = Color(0.55, 0.65, 1.0)
		amb = 0.22
	sun.light_energy = e
	sun.light_color = col
	if _env_ref:
		_env_ref.ambient_light_energy = amb

func _gain(n: int) -> void:
	res["or"] = int(res["or"]) + n

func _new_day() -> void:
	day += 1
	_start_tour()

# ---------------------------------------------------------------- mine d'or
var mines: Array = []

func _open_mine(at: Vector3) -> void:
	mines.append(at)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.78, 0.22)
	gm.metallic = 0.7
	gm.roughness = 0.3
	gm.emission_enabled = true
	gm.emission = Color(0.3, 0.2, 0.02)
	for k in 4:
		var r := MeshInstance3D.new()
		r.mesh = mesh(N % ("Rock_Medium_%d" % (k % 3 + 1)))
		r.material_override = gm
		r.scale = Vector3.ONE * (0.5 + k * 0.12)
		r.position = at + Vector3(-1.5 + k * 1.0, 0, 3.4 + (k % 2) * 0.6)
		add_child(r)

func mine_gold(v: Villager, n: int) -> void:
	_gain(n)
	hud.set_res("or", int(res["or"]))
	_float_text("+%d or" % n, v.global_position + Vector3(0, 2.4, 0), Color(1.0, 0.85, 0.3))

# ---------------------------------------------------------------- tournée de l'intendant
var tour := {}
var intendant: Node3D
var escorte: Node3D
var charrette: Node3D
var cargo: Array[Node3D] = []

func _settle(v: Villager, R: Dictionary, at: Vector3) -> void:
	## Paie, nourrit et encaisse un villageois (appelé quand l'intendant passe à sa maison).
	var sal := v.salaire()
	v.paye_hier = 0
	if sal > 0:
		if int(res["or"]) >= sal:
			res["or"] = int(res["or"]) - sal
			R["salaires"] += sal
			var tax := maxi(1, int(ceil(sal * 0.1)))
			v.bourse += sal - tax
			_gain(tax)
			R["taxes"] += tax
			v.paye_hier = sal - tax
			v.humeur += 3
		else:
			v.humeur -= 15
			R["impayes"] += 1
	if int(res["nourriture"]) >= 2:
		res["nourriture"] = int(res["nourriture"]) - 2
		if v.bourse >= 1:
			v.bourse -= 1
			_gain(1)
			R["vivres"] += 1
		v.humeur += 2
	else:
		v.humeur -= 20
		R["faim"] += 1
	if v.home != null and v.home["proprio"] != v:
		var loyer: int = int(v.home["loyer"])
		if v.bourse >= loyer:
			v.bourse -= loyer
			if v.home["proprio"] == null:
				_gain(loyer)
				R["loyers"] += loyer
			else:
				(v.home["proprio"] as Villager).bourse += loyer
		else:
			v.humeur -= 10
	elif v.home == null:
		v.humeur -= 5
		_loger(v)
	if v.home != null and v.home["proprio"] == null and v.bourse >= int(v.home["prix"]):
		v.bourse -= int(v.home["prix"])
		_gain(int(v.home["prix"]))
		R["ventes"] += int(v.home["prix"])
		v.home["proprio"] = v
		v.humeur += 25
		(R["news"] as Array).append("%s a acheté la %s !" % [v.nom, v.home["nom"]])
		_float_text("Propriétaire !", v.global_position + Vector3(0, 3.2, 0), Color(0.6, 1.0, 0.5))
	v.humeur = clampi(v.humeur, 0, 100)

func _door(h: Dictionary, from: Vector3) -> Vector3:
	var r: Rect2 = (h["rect"] as Rect2).grow(1.3)
	var p := Vector2(clampf(from.x, r.position.x, r.end.x), clampf(from.z, r.position.y, r.end.y))
	# projeter sur le bord le plus proche
	var dl := p.x - r.position.x
	var dr := r.end.x - p.x
	var dt := p.y - r.position.y
	var db := r.end.y - p.y
	var m := minf(minf(dl, dr), minf(dt, db))
	if m == dl: p.x = r.position.x
	elif m == dr: p.x = r.end.x
	elif m == dt: p.y = r.position.y
	else: p.y = r.end.y
	return Vector3(p.x, 0, p.y)

func _start_tour() -> void:
	if not tour.is_empty():
		_finish_tour(true)
	var start := stock_point() + Vector3(-2, 0, 1)
	var stops: Array = []
	var left: Array = homes.filter(func(h): return (h["occupants"] as Array).size() > 0)
	var cur := start
	while left.size() > 0:
		left.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_to(cur) < (b["pos"] as Vector3).distance_to(cur))
		var h: Dictionary = left.pop_front()
		stops.append(h)
		cur = h["pos"]
	if intendant == null:
		intendant = make_person("Male_Peasant", true)
		_tint_outfit(intendant, Color(0.75, 0.55, 1.1), true, false)
		add_child(intendant)
		escorte = make_soldier("guerrier")
		add_child(escorte)
		charrette = Node3D.new()
		var w := MeshInstance3D.new()
		w.mesh = mesh(V % "Prop_Wagon")
		w.rotation.y = PI / 2
		w.scale = Vector3.ONE * 0.62
		charrette.add_child(w)
		add_child(charrette)
	for c in cargo:
		c.queue_free()
	cargo.clear()
	var loads := [P % "Barrel_Apples", P % "Crate_Wooden", P % "Pouch_Large", P % "FarmCrate_Apple", P % "Barrel", P % "Pouch_Large", P % "Crate_Wooden", P % "FarmCrate_Apple"]
	for k in mini(stops.size() + 1, 8):
		var it := MeshInstance3D.new()
		it.mesh = mesh(String(loads[k]))
		it.scale = Vector3.ONE * 0.55
		it.position = Vector3(-0.35 + (k % 2) * 0.7, 0.75 + (k / 4) * 0.45, -0.7 + ((k / 2) % 2) * 0.7)
		charrette.add_child(it)
		cargo.append(it)
	intendant.global_position = start
	escorte.global_position = start + Vector3(-1.5, 0, 0)
	intendant.visible = true
	escorte.visible = true
	charrette.visible = true
	tour = {"stops": stops, "i": 0, "state": "walk", "t": 0.0, "path": route(start, _door(stops[0], start) if stops.size() > 0 else start),
		"R": {"loyers": 0, "taxes": 0, "vivres": 0, "marché": 0, "ventes": 0, "salaires": 0, "faim": 0, "impayes": 0, "news": []}}
	hud.toast("Jour %d : l'intendant de la Couronne commence sa tournée" % day)
	print("AUTOTEST tournee depart %d maisons" % stops.size())

func _tour_process(dt: float) -> void:
	if tour.is_empty():
		return
	var st: String = tour["state"]
	if st == "stop":
		play_anim(intendant, "Interact")
		play_anim(escorte, "Idle_Loop")
		tour["t"] = float(tour["t"]) - dt
		if float(tour["t"]) <= 0:
			tour["i"] = int(tour["i"]) + 1
			var stops: Array = tour["stops"]
			if int(tour["i"]) >= stops.size():
				_finish_tour(false)
				return
			tour["state"] = "walk"
			tour["path"] = route(intendant.global_position, _door(stops[int(tour["i"])], intendant.global_position))
		return
	# marche : l'intendant pousse sa charrette, l'escorte suit
	play_anim(intendant, "Push_Loop")
	play_anim(escorte, "Walk_Loop")
	var path: Array = tour["path"]
	if path.is_empty():
		_arrive_stop()
		return
	var p: Vector3 = path[0]
	var d := p - intendant.global_position
	d.y = 0
	if d.length() < 0.2:
		path.remove_at(0)
		return
	var mv := minf(2.0 * dt, d.length())
	intendant.global_position += d.normalized() * mv
	intendant.rotation.y = lerp_angle(intendant.rotation.y, atan2(d.x, d.z), 1.0 - exp(-8.0 * dt))
	var fwd := Vector3(sin(intendant.rotation.y), 0, cos(intendant.rotation.y))
	charrette.global_position = intendant.global_position + fwd * 1.45
	charrette.rotation.y = intendant.rotation.y
	var back := intendant.global_position - fwd * 1.6 + Vector3(-fwd.z, 0, fwd.x) * 0.7
	escorte.global_position = escorte.global_position.lerp(back, 1.0 - exp(-4.0 * dt))
	var ed := back - escorte.global_position
	if ed.length() > 0.05:
		escorte.rotation.y = lerp_angle(escorte.rotation.y, atan2(fwd.x, fwd.z), 1.0 - exp(-6.0 * dt))

func _arrive_stop() -> void:
	var stops: Array = tour["stops"]
	var h: Dictionary = stops[int(tour["i"])]
	var R: Dictionary = tour["R"]
	var before_or := int(res["or"])
	var paid := 0
	for v in h["occupants"]:
		var b := (v as Villager).bourse
		_settle(v, R, h["pos"])
		paid += maxi((v as Villager).paye_hier, 0)
	var top := (h["pos"] as Vector3) + Vector3(0, 4.8, 0)
	if paid > 0:
		_float_text("+%d or aux habitants" % paid, top, Color(1.0, 0.85, 0.3))
	var net := int(res["or"]) - before_or
	_float_text("Loyers et taxes : %+d or" % (int(R["loyers"]) + int(R["taxes"])), top + Vector3(0, -1.2, 0), Color(0.75, 0.9, 1.0))
	_float_text("Vivres livrés", top + Vector3(0, -2.4, 0), Color(0.6, 1.0, 0.5))
	if cargo.size() > 0:
		var c: Node3D = cargo.pop_back()
		var tw := create_tween()
		tw.tween_property(c, "scale", Vector3.ONE * 0.01, 0.4)
		tw.tween_callback(c.queue_free)
	for k in res.keys():
		if k != "pieces":
			hud.set_res(k, int(res[k]))
	tour["state"] = "stop"
	tour["t"] = 2.5
	print("AUTOTEST tournee arret %s habitants=%d or=%d" % [h["nom"], (h["occupants"] as Array).size(), int(res["or"])])

func _finish_tour(instant: bool) -> void:
	var R: Dictionary = tour["R"]
	if instant:
		var stops: Array = tour["stops"]
		for k in range(int(tour["i"]), stops.size()):
			for v in stops[k]["occupants"]:
				_settle(v, R, Vector3.ZERO)
	# sans-logis : servis sur la place
	for v in villagers:
		if v.home == null:
			_settle(v, R, stock_point())
	# marché : surplus de bois et de nourriture vendus aux marchands
	var surplus := mini(maxi(int(res["bois"]) - 150, 0), 60)
	if surplus >= 2:
		res["bois"] = int(res["bois"]) - surplus
		_gain(surplus / 2)
		R["marché"] += surplus / 2
	var reserve := villagers.size() * 6
	var sf := mini(maxi(int(res["nourriture"]) - reserve, 0), 80)
	if sf >= 2:
		res["nourriture"] = int(res["nourriture"]) - sf
		_gain(sf / 2)
		R["marché"] += sf / 2
	# solde de l'armée
	var solde := 0
	for so in soldats:
		solde += 4 if so["kind"] == "piquier" else 6
	if solde > 0:
		if int(res["or"]) >= solde:
			res["or"] = int(res["or"]) - solde
			R["salaires"] += solde
		else:
			R["impayes"] += soldats.size()
	var news: Array[String] = []
	for n in R["news"]:
		news.append(String(n))
	if villagers.size() < _capacite() and int(res["nourriture"]) > villagers.size() * 3:
		_arrive()
		news.append("Un nouveau villageois arrive au village.")
	for k in res.keys():
		if k != "pieces":
			hud.set_res(k, int(res[k]))
	_update_pop()
	var tot := int(R["loyers"]) + int(R["taxes"]) + int(R["vivres"]) + int(R["marché"]) + int(R["ventes"])
	var msg := "Jour %d — Recettes +%d or · Salaires −%d or" % [day - 1, tot, int(R["salaires"])]
	if int(R["faim"]) > 0:
		msg += " · %d ont faim !" % int(R["faim"])
	if int(R["impayes"]) > 0:
		msg += " · %d impayés !" % int(R["impayes"])
	hud.toast(msg)
	print("AUTOTEST jour %d bilan %s or=%d nourriture=%d bois=%d pop=%d/%d" % [day - 1, str(R), int(res["or"]), int(res["nourriture"]), int(res["bois"]), villagers.size(), _capacite()])
	for n in news:
		print("AUTOTEST nouvelle ", n)
	if news.size() > 0:
		_news_queue(news)
	tour = {}
	if intendant:
		intendant.visible = false
		escorte.visible = false
		charrette.visible = false
	_refresh_card()

func _news_queue(news: Array[String]) -> void:
	await get_tree().create_timer(2.6).timeout
	for n in news:
		hud.toast(n)
		await get_tree().create_timer(2.6).timeout

func _arrive() -> void:
	var male := rng.randf() < 0.5
	var m := make_person("Male_Peasant" if male else "Female_Peasant", male)
	var v := Villager.new()
	add_child(v)
	_arrivals += 1
	var nom: String = (NOMS_H if male else NOMS_F)[(5 + _arrivals) % 8]
	v.setup(self, m, nom, male)
	v.bourse = rng.randi_range(3, 8)
	v.pref = ["chop", "farm", "build"][_arrivals % 3]
	v.global_position = Vector3(0, 0, 62)
	villagers.append(v)
	_loger(v)
	v.order("move", Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(2, 6)), false)


# ================================================================== CASERNE : recrutement
const UNITS := {
	"piquier": {"label": "Piquier", "cost": {"nourriture": 20, "or": 15}, "time": 10.0},
	"guerrier": {"label": "Guerrier", "cost": {"nourriture": 30, "or": 25}, "time": 14.0},
}
var casernes: Array[Dictionary] = []
var soldats: Array[Dictionary] = []
var caserne_ouverte: Dictionary = {}
var _uicons := {}

func _unit_icon(kind: String) -> Texture2D:
	if _uicons.has(kind):
		return _uicons[kind]
	var s := make_soldier(kind)
	var t := hud.icon3d(s, 0.6, -0.08, true, true)
	_play(s, "Idle_Loop")
	_uicons[kind] = t
	return t

func _open_caserne(c: Dictionary) -> void:
	caserne_ouverte = c
	var items := []
	for k in UNITS.keys():
		var u: Dictionary = UNITS[k]
		var cost := ""
		var ok := _free_recruit() != null
		for r in u["cost"].keys():
			cost += "%d %s  " % [int(u["cost"][r]), RES_NAMES[r]]
			if int(res[r]) < int(u["cost"][r]):
				ok = false
		items.append({"id": "former_" + k, "label": "Former : " + String(u["label"]), "cost": cost.strip_edges(), "icon": _unit_icon(k), "ok": ok})
	hud.close_build_menu()
	hud.show_build_menu(items)
	var q: Array = c["queue"]
	hud.toast("%s — %d en formation · un villageois libre devient soldat" % [c["nom"], q.size()])

func _free_recruit() -> Villager:
	var best: Villager = null
	for v in villagers:
		if v.task in ["build", "recrue"] or v.ordered:
			continue
		if best == null or v.task == "" or v.task == "move":
			best = v
	return best

func _train(kind: String) -> void:
	var c := caserne_ouverte
	if c.is_empty():
		return
	var u: Dictionary = UNITS[kind]
	for r in u["cost"].keys():
		if int(res[r]) < int(u["cost"][r]):
			hud.toast("Pas assez de %s" % RES_NAMES[r])
			return
	var v := _free_recruit()
	if v == null:
		hud.toast("Aucun villageois disponible pour s'engager")
		return
	for r in u["cost"].keys():
		res[r] = int(res[r]) - int(u["cost"][r])
		hud.set_res(r, int(res[r]))
	hud.close_build_menu()
	v.set_meta("recrue", {"kind": kind, "caserne": c})
	v.order("recrue", c["door"], false)
	_float_text("%s s'engage !" % v.nom, v.global_position + Vector3(0, 2.6, 0), Color(0.75, 0.85, 1.0))
	hud.toast("%s se rend à la %s pour devenir %s" % [v.nom, c["nom"], String(u["label"]).to_lower()])
	print("AUTOTEST recrue %s -> %s" % [v.nom, kind])

func enlist(v: Villager) -> void:
	## Le villageois entre à la caserne : il quitte la population active et rejoint la file de formation.
	var m: Dictionary = v.get_meta("recrue")
	var c: Dictionary = m["caserne"]
	(c["queue"] as Array).append({"kind": m["kind"], "nom": v.nom, "male": v.male})
	if v.home != null:
		(v.home["occupants"] as Array).erase(v)
	villagers.erase(v)
	if selected == v:
		_deselect()
	v.queue_free()
	_update_pop()

func _caserne_process(dt: float) -> void:
	for c in casernes:
		var q: Array = c["queue"]
		if c["label"] == null:
			var l := Label3D.new()
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.font_size = 56
			l.outline_size = 12
			l.pixel_size = 0.012
			l.modulate = Color(1.0, 0.88, 0.5)
			l.position = (c["door"] as Vector3) + Vector3(0, 6.5, 0)
			add_child(l)
			c["label"] = l
		var lab: Label3D = c["label"]
		if q.is_empty():
			lab.visible = false
			c["t"] = 0.0
			continue
		var cur: Dictionary = q[0]
		var u: Dictionary = UNITS[cur["kind"]]
		c["t"] = float(c["t"]) + dt
		var pct := int(100.0 * float(c["t"]) / float(u["time"]))
		lab.visible = true
		lab.text = "Formation : %s %d %%%s" % [cur["nom"], mini(pct, 100), ("  (+%d)" % (q.size() - 1)) if q.size() > 1 else ""]
		if float(c["t"]) >= float(u["time"]):
			c["t"] = 0.0
			q.pop_front()
			_spawn_soldier(c, cur)

func _spawn_soldier(c: Dictionary, cur: Dictionary) -> void:
	var u := _make_unit(0, String(cur["kind"]), c["door"])
	u.nom = String(cur["nom"])
	var n := soldats.size()
	var rally: Vector3 = c["rally"]
	soldats.append({"node": u, "kind": cur["kind"], "nom": cur["nom"], "unit": u})
	u.order_move(rally + Vector3((n % 5) * 1.2, 0, -(n / 5) * 1.4))
	_float_text("%s est %s !" % [cur["nom"], "piquier" if cur["kind"] == "piquier" else "guerrier"], (c["door"] as Vector3) + Vector3(0, 3.0, 0), Color(0.75, 0.85, 1.0))
	hud.toast("Nouveau %s : %s" % ["piquier" if cur["kind"] == "piquier" else "guerrier", cur["nom"]])
	print("AUTOTEST soldat forme %s %s" % [cur["nom"], cur["kind"]])
	if _autotest() and tour.is_empty():
		rig.focus_on((c["rally"] as Vector3) + Vector3(1, 0, 2))
		rig.target_dist = 16.0

func _soldier_arrived(s: Node3D) -> void:
	s.rotation.y = 0.0
	_play(s, "Idle_Loop", 1.0, false)


# ================================================================== ARMÉE ET BANDITS
const CAMP := Vector3(44, 0, -38)
const STATS := {
	"piquier": {"hp": 110.0, "atk": 11.0, "reach": 1.9, "speed": 2.2},
	"guerrier": {"hp": 130.0, "atk": 14.0, "reach": 1.5, "speed": 2.2},
	"bandit": {"hp": 85.0, "atk": 9.0, "reach": 1.5, "speed": 2.0},
}
var units: Array[Unit] = []
var army_sel: Array[Unit] = []
var camp_cleared := false

func _make_unit(team: int, kind: String, at: Vector3) -> Unit:
	var m: Node3D
	if team == 0 or kind != "bandit":
		m = make_soldier(kind)
	else:
		m = make_person("Male_Ranger", true)
		_tint_outfit(m, Color(0.5, 0.22, 0.2), false, false)
		var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
		_grip(sk, "hand_r", mesh(P % "Axe_Bronze"), Transform3D(Basis.from_euler(Vector3(PI / 2, 0, PI / 2)), Vector3(0, 0.1, 0.02)))
	var u := Unit.new()
	add_child(u)
	u.setup(self, m, team, kind, STATS[kind])
	u.global_position = at
	u.home_pos = at
	units.append(u)
	return u

func _camp_props() -> void:
	var items := [["Banner_2", Vector3(0, 0, -3), 0.0], ["Banner_2_Cloth", Vector3(0, 0, -3), 0.0], ["Barrel", Vector3(2.5, 0, -1.5), 0.3], ["Barrel", Vector3(3.1, 0, -0.9), 1.0],
		["Crate_Wooden", Vector3(-2.8, 0, -1.2), 0.5], ["Crate_Wooden", Vector3(-3.2, 0, 0.4), 1.2], ["Torch_Metal", Vector3(1.6, 0, 2.2), 0.0], ["Torch_Metal", Vector3(-1.8, 0, 2.4), 0.0], ["Chest_Wood", Vector3(0.4, 0, -1.6), 0.0]]
	for it in items:
		var m := mesh(P % String(it[0]))
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = CAMP + (it[1] as Vector3)
		mi.rotation.y = float(it[2])
		add_child(mi)
	# feu de camp : bûches et flammes
	for k in 4:
		var lg := MeshInstance3D.new()
		lg.mesh = _trunk_log()
		lg.scale = Vector3(0.45, 0.7, 0.45)
		lg.rotation = Vector3(PI / 2, k * PI / 4, 0)
		lg.position = CAMP + Vector3(0, 0.12, 0.6)
		add_child(lg)
	var fire := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0; cone.bottom_radius = 0.35; cone.height = 0.8
	fire.mesh = cone
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.55, 0.15)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.45, 0.1)
	fire.material_override = fm
	fire.position = CAMP + Vector3(0, 0.45, 0.6)
	add_child(fire)
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.6, 0.25)
	fl.omni_range = 7.0
	fl.light_energy = 1.4
	fl.position = CAMP + Vector3(0, 1.2, 0.6)
	add_child(fl)

func _bandits() -> void:
	for k in 7:
		var a := float(k) / 7.0 * TAU
		var u := _make_unit(1, "bandit", CAMP + Vector3(cos(a) * 3.2, 0, sin(a) * 3.2 + 0.6))
		u.nom = "Bandit"
		u.rotation.y = a + PI

func nearest_enemy(u: Unit, r: float) -> Unit:
	var best: Unit = null
	var bd := r
	for o in units:
		if o.dead or o.team == u.team:
			continue
		var d := o.global_position.distance_to(u.global_position)
		if d < bd:
			bd = d
			best = o
	return best

func separation(u: Unit) -> Vector3:
	var f := Vector3.ZERO
	for o in units:
		if o == u or o.dead:
			continue
		var d := u.global_position - o.global_position
		d.y = 0
		var l := d.length()
		if l < 1.1 and l > 0.001:
			f += d / l * (1.1 - l) * 4.0
	return f

func float_damage(u: Unit, n: int) -> void:
	_float_text("-%d" % n, u.global_position + Vector3(randf_range(-0.3, 0.3), 2.5, 0), Color(1.0, 0.35, 0.3) if u.team == 0 else Color(1.0, 0.9, 0.4))

func unit_died(u: Unit) -> void:
	units.erase(u)
	army_sel.erase(u)
	for so in soldats:
		if so.get("unit") == u:
			soldats.erase(so)
			break
	if u.team == 0:
		hud.toast("Un de nos soldats est tombé…")
	print("AUTOTEST mort %s equipe=%d" % [u.kind, u.team])
	if _raid_check():
		return
	if not camp_cleared and u.team == 1:
		var left := 0
		for o in units:
			if o.team == 1 and not o.dead:
				left += 1
		if left == 0:
			camp_cleared = true
			_gain(150)
			res["nourriture"] = int(res["nourriture"]) + 60
			hud.set_res("or", int(res["or"]))
			hud.set_res("nourriture", int(res["nourriture"]))
			_float_text("Camp détruit ! +150 or  +60 nourriture", CAMP + Vector3(0, 4.5, 0), Color(1.0, 0.85, 0.3))
			hud.toast("Victoire ! Le camp de bandits est détruit : +150 or, +60 nourriture")
			print("AUTOTEST camp detruit")

func _unit_at(sp: Vector2, gp: Vector3) -> Unit:
	var best: Unit = null
	var bd := 55.0
	for u in units:
		if u.dead:
			continue
		var c := u.global_position + Vector3(0, 0.9, 0)
		if rig.cam.is_position_behind(c):
			continue
		var d := rig.cam.unproject_position(c).distance_to(sp)
		if d < bd:
			bd = d
			best = u
	return best

func _set_army(list: Array) -> void:
	for u in army_sel:
		if is_instance_valid(u):
			u.set_selected(false)
	army_sel.clear()
	for u in list:
		army_sel.append(u)
		u.set_selected(true)
	if army_sel.is_empty():
		hud.hide_card()
		return
	var np := 0
	var ng := 0
	for u in army_sel:
		if u.kind == "piquier": np += 1
		else: ng += 1
	hud.show_card("Armée", "%d soldat%s sélectionné%s\nPiquiers : %d · Guerriers : %d\nSolde : 4 or (piquier), 6 or (guerrier) par jour\nTouche le sol : déplacer\nTouche un ennemi : attaquer" % [army_sel.size(), "s" if army_sel.size() > 1 else "", "s" if army_sel.size() > 1 else "", np, ng])

func _select_army() -> void:
	_deselect()
	var list := []
	var c := Vector3.ZERO
	for u in units:
		if u.team == 0 and not u.dead:
			list.append(u)
			c += u.global_position
	if list.is_empty():
		hud.toast("Aucun soldat : recrute à la caserne")
		return
	_set_army(list)
	rig.focus_on(c / list.size())

func _army_move(gp: Vector3) -> void:
	var n := army_sel.size()
	if n == 0:
		return
	var cen := Vector3.ZERO
	for u in army_sel:
		cen += u.global_position
	cen /= n
	var fwd := gp - cen
	fwd.y = 0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var side := Vector3(-fwd.z, 0, fwd.x)
	var cols := int(ceil(sqrt(float(n))))
	for k in n:
		var r := k / cols
		var c := k % cols
		var off := side * (c - (cols - 1) * 0.5) * 1.3 - fwd * r * 1.4
		army_sel[k].order_move(gp + off)
	_bubble(gp + Vector3(0, 1.8, 0), ["move"])

# ================================================================== LOT 1 : CATALOGUE DE BÂTIMENTS
func _pp(name: String, at: Vector3, rot := 0.0, sc := 1.0) -> void:
	put(P % name, Transform3D(Basis(Vector3.UP, rot).scaled(Vector3.ONE * sc), at))

func _logpile(at: Vector3, rot: float) -> void:
	var lg := _trunk_log()
	var b := Basis(Vector3.UP, rot) * Basis(Vector3.FORWARD, PI / 2)
	var side := Basis(Vector3.UP, rot) * Vector3(0, 0, 1)
	for k in 3:
		put_mesh(lg, Transform3D(b.scaled(Vector3(1.4, 1.0, 1.0)), at + side * (k - 1) * 0.46 + Vector3(0, 0.23, 0)))
	for k in 2:
		put_mesh(lg, Transform3D(b.scaled(Vector3(1.4, 1.0, 1.0)), at + side * (k - 0.5) * 0.46 + Vector3(0, 0.62, 0)))
	put_mesh(lg, Transform3D(b.scaled(Vector3(1.4, 1.0, 1.0)), at + Vector3(0, 1.0, 0)))

func put_mesh(m: Mesh, xf: Transform3D) -> void:
	if _capturing:
		_cap.append([m, xf])
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.transform = xf
	add_child(mi)

func _recipe(kind: String) -> void:
	match kind:
		"archerie":
			_house(Vector3(0, 0, -2.5), 0.0, 6, 6, 1, "caserne")
			for k in 3:
				_pp("Dummy", Vector3(-2.2 + k * 2.2, 0, 3.8), PI)
			_pp("WeaponStand", Vector3(3.0, 0, 1.4), -PI / 2)
			_pp("Barrel", Vector3(-3.0, 0, 1.2))
			_pp("Crate_Wooden", Vector3(-3.1, 0, 2.2), 0.4)
		"ecurie":
			_house(Vector3(-2.5, 0, 0), 0.0, 4, 8, 1, "ecurie")
			for k in 4:
				put(V % "Prop_WoodenFence_Single", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(4.6, 0, -3.1 + k * 2.06)))
			for k in 2:
				put(V % "Prop_WoodenFence_Single", Transform3D(Basis(), Vector3(0.6 + k * 2.06 + 0.4, 0, -4.15)))
				put(V % "Prop_WoodenFence_Single", Transform3D(Basis(), Vector3(0.6 + k * 2.06 + 0.4, 0, 4.15)))
			_pp("Bucket_Wooden_1", Vector3(1.0, 0, -1.0))
			_pp("Bucket_Wooden_1", Vector3(1.3, 0, 1.6))
			_pp("Cauldron", Vector3(3.6, 0, 0.0), 0.0, 1.1)
			_pp("Barrel", Vector3(0.9, 0, 3.3))
			_logpile(Vector3(2.6, 0, -3.0), 0.0)
		"scierie":
			_house(Vector3(0, 0, -2.5), 0.0, 4, 4, 1, "")
			_pp("Workbench", Vector3(0, 0, 1.4))
			_logpile(Vector3(-2.2, 0, 3.0), 0.0)
			_logpile(Vector3(1.6, 0, 3.2), 0.3)
			put(V % "Prop_Wagon", Transform3D(Basis(Vector3.UP, -0.6), Vector3(2.6, 0, -0.4)))
			_pp("Axe_Bronze", Vector3(-0.6, 0.9, 1.4), 0.4)
		"taverne":
			_house(Vector3(0, 0, -1.2), 0.0, 6, 6, 2, "")
			_pp("Table_Large", Vector3(0, 0, 3.2))
			_pp("Bench", Vector3(0, 0, 2.55))
			_pp("Bench", Vector3(0, 0, 3.85), PI)
			_pp("Mug", Vector3(-0.5, 0.81, 3.2))
			_pp("Mug", Vector3(0.6, 0.81, 3.1))
			_pp("Barrel", Vector3(3.3, 0, 2.3))
			_pp("Barrel", Vector3(3.6, 0, 3.1))
			_pp("Lantern_Wall", Vector3(1.8, 1.2, 1.85))
			_pp("Lantern_Wall", Vector3(-1.8, 1.2, 1.85))
			_pp("Stool", Vector3(-2.6, 0, 3.0))
		"marche":
			_pp("Stall_Empty", Vector3(-3.4, 0, -2.4))
			_pp("Stall_Empty", Vector3(0.0, 0, -2.7))
			_pp("Stall_Empty", Vector3(3.4, 0, -2.4))
			_pp("Stall_Cart_Empty", Vector3(-2.4, 0, 2.4), PI)
			_pp("Stall_Cart_Empty", Vector3(3.6, 0, 2.4), PI)
			_pp("FarmCrate_Apple", Vector3(-3.4, 0.9, -2.4))
			_pp("FarmCrate_Carrot", Vector3(0.0, 0.9, -2.7))
			_pp("Barrel_Apples", Vector3(3.4, 0, -1.5))
			_pp("FarmCrate_Carrot", Vector3(-2.0, 0.9, 2.4))
			_pp("FarmCrate_Apple", Vector3(3.2, 0.9, 2.4))
			_pp("Barrel", Vector3(5.0, 0, 0.2))
			_pp("Crate_Wooden", Vector3(-5.0, 0, 0.4), 0.3)
			_pp("Coin_Pile_2", Vector3(0.4, 0.9, -2.6))
			put(V % "Prop_Wagon", Transform3D(Basis(Vector3.UP, 1.4), Vector3(0.4, 0, 1.0)))
		"arene":
			for k in 20:
				if k == 5 or k == 4:
					continue
				var a := float(k) / 20.0 * TAU
				put(V % "Prop_WoodenFence_Single", Transform3D(Basis(Vector3.UP, -a - PI / 2), Vector3(cos(a), 0, sin(a)) * 6.5))
			for k in 4:
				var a2 := float(k) / 4.0 * TAU + PI / 4
				_pp("Banner_1", Vector3(cos(a2), 0, sin(a2)) * 7.4, -a2 + PI / 2)
				_pp("Banner_1_Cloth", Vector3(cos(a2), 0, sin(a2)) * 7.4, -a2 + PI / 2)
				var a3 := float(k) / 4.0 * TAU
				if k != 1:
					_pp("Bench", Vector3(cos(a3), 0, sin(a3)) * 8.2, -a3 - PI / 2)
				_pp("Torch_Metal", Vector3(cos(a3 + 0.3), 0, sin(a3 + 0.3)) * 7.2)
			_pp("Dummy", Vector3(-1.4, 0, -1.0))
			_pp("Dummy", Vector3(1.4, 0, -1.0))
			_pp("WeaponStand", Vector3(0, 0, -5.2))
		"champ":
			var pm := PlaneMesh.new()
			pm.size = Vector2(8, 6)
			var dm := StandardMaterial3D.new()
			dm.albedo_color = Color(0.38, 0.27, 0.17)
			dm.roughness = 1.0
			pm.material = dm
			put_mesh(pm, Transform3D(Basis(), Vector3(0, 0.02, 0)))
			for k in 4:
				put(V % "Prop_WoodenFence_Single", Transform3D(Basis(), Vector3(-3.0 + k * 2.06, 0, -3.3)))

func _trace_icon(kind: String) -> void:
	match kind:
		"route":
			for k in 4:
				put(N % "RockPath_Square_Wide", Transform3D(Basis(), Vector3(0, 0, -1.5 + k)))
		"palissade":
			_palisade_seg(Vector3(-2, 0, 0), Vector3.RIGHT, 0)
			_palisade_seg(Vector3(0, 0, 0), Vector3.RIGHT, 1)
		"mur":
			_wall_seg(Vector3(-2, 0, 0), Vector3.RIGHT, 0, true)
			_wall_seg(Vector3(0, 0, 0), Vector3.RIGHT, 1, true)
		"portail":
			_gate_items(Vector3.ZERO, Vector3.RIGHT, "mur")

# ---------------------------------------------------------------- champs de blé
var fields: Array[Dictionary] = []

func _new_field(s: Site) -> void:
	var c := s.global_position
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh(N % "Grass_Wispy_Tall")
	var pts: Array[Vector3] = []
	var z := -2.4
	while z <= 2.5:
		var x := -3.6
		while x <= 3.6:
			pts.append(Vector3(x + rng.randf_range(-0.12, 0.12), 0, z + rng.randf_range(-0.08, 0.08)))
			x += 0.42
		z += 0.55
	mm.instance_count = pts.size()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = c
	var wm: StandardMaterial3D = null
	if mm.mesh and mm.mesh.surface_get_material(0) is StandardMaterial3D:
		wm = (mm.mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
		mi.material_override = wm
	add_child(mi)
	var f := {"pos": c, "rect": Rect2(c.x - 4, c.z - 3, 8, 6), "stage": 0, "work": 0.0, "grow": 0.0, "mm": mm, "mi": mi, "mat": wm, "pts": pts, "label": null}
	fields.append(f)
	_field_visual(f)

func _field_visual(f: Dictionary) -> void:
	var mm: MultiMesh = f["mm"]
	var pts: Array[Vector3] = f["pts"]
	var st: int = f["stage"]
	var g := 0.0
	if st == 1:
		g = 0.15 + 0.85 * float(f["grow"])
	elif st == 2:
		g = 1.0
	(f["mi"] as Node3D).visible = st > 0
	for k in pts.size():
		var sc := g * (0.48 + 0.1 * sin(k * 1.7))
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, k * 0.9).scaled(Vector3(sc * 0.9, sc, sc * 0.9)), pts[k]))
	if f["mat"]:
		var green := Color(0.55, 0.9, 0.4)
		var gold := Color(1.25, 0.95, 0.38)
		(f["mat"] as StandardMaterial3D).albedo_color = gold if st == 2 else green.lerp(gold, float(f["grow"]) * 0.8)

var _field_t := 0.0

func _field_process(dt: float) -> void:
	_field_t += dt
	if _field_t < 0.5:
		return
	var step := _field_t
	_field_t = 0.0
	for f in fields:
		if int(f["stage"]) == 1:
			f["grow"] = minf(1.0, float(f["grow"]) + step / 50.0)
			if float(f["grow"]) >= 1.0:
				f["stage"] = 2
			_field_visual(f)

func _field_for(v: Villager) -> Variant:
	var best = null
	var bd := 1e9
	for f in fields:
		var n := 0
		for o in villagers:
			if o.task == "farm" and o.get_meta("field", null) == f:
				n += 1
		if n >= 3:
			continue
		var d := v.global_position.distance_to(f["pos"])
		if d < bd:
			bd = d
			best = f
	return best

func farm_anim(v: Villager) -> String:
	var f = v.get_meta("field", null)
	if f == null:
		return ["Farm_Harvest", "Farm_Watering", "Farm_PlantSeed"][int(v.nom.length()) % 3]
	return ["Farm_PlantSeed", "Farm_Watering", "Farm_Harvest"][int(f["stage"])]

func farm_tick(v: Villager, dt: float) -> void:
	var f = v.get_meta("field", null)
	v.work_t += dt
	if f == null:
		if v.work_t >= 4.0:
			v.work_t = 0.0
			deposit("nourriture", 3)
		return
	match int(f["stage"]):
		0:
			f["work"] = float(f["work"]) + dt
			if float(f["work"]) >= 8.0:
				f["work"] = 0.0
				f["stage"] = 1
				f["grow"] = 0.0
				_float_text("Semé !", (f["pos"] as Vector3) + Vector3(0, 2, 0), Color(0.7, 1.0, 0.5))
				_field_visual(f)
		1:
			f["grow"] = minf(1.0, float(f["grow"]) + dt / 120.0)
			return
		2:
			f["work"] = float(f["work"]) + dt
			if float(f["work"]) >= 8.0:
				f["work"] = 0.0
				f["stage"] = 0
				f["grow"] = 0.0
				deposit("nourriture", 50)
				_float_text("Récolte : +50 nourriture", (f["pos"] as Vector3) + Vector3(0, 2.4, 0), Color(1.0, 0.85, 0.35))
				_field_visual(f)

# ---------------------------------------------------------------- tracés : routes, palissades, murs, portails
var trace_kind := ""
var trace_a = null
var trace_items: Array = []
var trace_marker: Node3D
var wall_segs: Array[Dictionary] = []

func _start_trace(kind: String) -> void:
	_clear_trace()
	trace_kind = kind
	if kind == "portail":
		hud.toast("Touche un mur ou une palissade pour y poser le grand portail")
	else:
		hud.toast("Touche le point de départ, puis le point d'arrivée")
	hud.show_place(true)

func _clear_trace() -> void:
	trace_kind = ""
	trace_a = null
	trace_items.clear()
	if trace_marker:
		trace_marker.queue_free()
		trace_marker = null

func _snap_dir(d: Vector3) -> Vector3:
	var a := atan2(d.z, d.x)
	a = roundf(a / (PI / 4)) * (PI / 4)
	return Vector3(cos(a), 0, sin(a))

func _line_points(a: Vector3, b: Vector3) -> Array[Vector3]:
	var d := b - a
	d.y = 0
	var dir := _snap_dir(d)
	var n := maxi(1, int(round(d.length() / 2.0)))
	var out: Array[Vector3] = []
	for i in n + 1:
		out.append(a + dir * 2.0 * i)
	return out

func _wall_seg(p: Vector3, dir: Vector3, seg: int, post_start: bool) -> void:
	var rot := atan2(-dir.z, dir.x)
	var mid := p + dir
	_cap_or_put(V % "Wall_UnevenBrick_Straight", Transform3D(Basis(Vector3.UP, rot), mid + Vector3(-dir.z, 0, dir.x) * 0.1), seg)
	_cap_or_put(V % "Wall_UnevenBrick_Straight", Transform3D(Basis(Vector3.UP, rot + PI), mid - Vector3(-dir.z, 0, dir.x) * 0.1), seg)
	if post_start:
		_cap_or_put(V % "Corner_Exterior_Brick", Transform3D(Basis(Vector3.UP, rot), p), seg)
	_cap_or_put(V % "Corner_Exterior_Brick", Transform3D(Basis(Vector3.UP, rot), p + dir * 2.0), seg)

func _palisade_seg(p: Vector3, dir: Vector3, seg: int) -> void:
	var lg := _trunk_log()
	for k in 5:
		var h := 2.5 + 0.25 * sin(seg * 3.1 + k * 1.7)
		var at := p + dir * (0.2 + 0.4 * k)
		if _capturing:
			_cap.append([lg, Transform3D(Basis().scaled(Vector3(1.0, h, 1.0)), at + Vector3(0, h * 0.5, 0)), seg])
		else:
			trace_items.append([lg, Transform3D(Basis().scaled(Vector3(1.0, h, 1.0)), at + Vector3(0, h * 0.5, 0)), seg])

func _cap_or_put(path: String, xf: Transform3D, seg: int) -> void:
	if _capturing:
		_cap.append([path, xf, seg])
	else:
		trace_items.append([path, xf, seg])

func _trace_tap(gp: Vector3) -> void:
	var p := Vector3(roundf(gp.x), 0, roundf(gp.z))
	if trace_kind == "portail":
		_place_gate(gp)
		return
	if trace_a == null:
		trace_a = p
		if trace_marker:
			trace_marker.queue_free()
		trace_marker = Node3D.new()
		var fl := MeshInstance3D.new()
		fl.mesh = mesh(P % "Banner_1")
		trace_marker.add_child(fl)
		trace_marker.position = p
		add_child(trace_marker)
		hud.toast("Départ posé : touche maintenant le point d'arrivée")
		return
	_preview_line(trace_a, p)

func _preview_line(a: Vector3, b: Vector3) -> void:
	trace_items.clear()
	if trace_marker:
		trace_marker.queue_free()
	trace_marker = Node3D.new()
	add_child(trace_marker)
	var pts := _line_points(a, b)
	var dir := _snap_dir(b - a)
	var segs := pts.size() - 1
	for i in segs:
		match trace_kind:
			"mur":
				_wall_seg(pts[i], dir, i, i == 0)
			"palissade":
				_palisade_seg(pts[i], dir, i)
			"route":
				for k in 2:
					trace_items.append([N % "RockPath_Square_Wide", Transform3D(Basis(Vector3.UP, atan2(-dir.z, dir.x)), pts[i] + dir * (0.5 + k) + Vector3(0, 0.02, 0)), i])
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.3, 1.0, 0.4, 0.4)
	for it in trace_items:
		var m: Mesh = it[0] if it[0] is Mesh else mesh(String(it[0]))
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.transform = it[1]
		mi.material_override = gm
		trace_marker.add_child(mi)
	var b2: Dictionary = BUILDS[trace_kind]
	var cost := ""
	for r in b2["cost"].keys():
		cost += "%d %s " % [int(b2["cost"][r]) * segs, RES_NAMES[r]]
	trace_marker.set_meta("segs", segs)
	trace_marker.set_meta("a", a)
	trace_marker.set_meta("dir", dir)
	trace_marker.set_meta("pts", pts)
	hud.toast("%s : %d m — coût %s· Valider pour construire" % [b2["label"], segs * 2, cost])

func _trace_ok() -> void:
	if trace_marker == null or not trace_marker.has_meta("segs"):
		hud.toast("Touche d'abord le départ et l'arrivée")
		return
	var segs: int = trace_marker.get_meta("segs")
	var b: Dictionary = BUILDS[trace_kind]
	for r in b["cost"].keys():
		if int(res[r]) < int(b["cost"][r]) * segs:
			hud.toast("Pas assez de %s" % RES_NAMES[r])
			return
	for r in b["cost"].keys():
		res[r] = int(res[r]) - int(b["cost"][r]) * segs
		hud.set_res(r, int(res[r]))
	var pts: Array = trace_marker.get_meta("pts")
	var dir: Vector3 = trace_marker.get_meta("dir")
	build_trace(trace_kind, pts, dir, trace_items.duplicate())
	_cancel_place()

func build_trace(kind: String, pts: Array, dir: Vector3, items: Array) -> void:
	var pp := []
	for p in pts:
		pp.append([snappedf(p.x, 0.01), snappedf(p.z, 0.01)])
	_traces.append({"k": kind, "pts": [pp[0], pp[pp.size() - 1]]})
	if kind == "route":
		for i in pts.size() - 1:
			_stroke(Vector2(pts[i].x, pts[i].z), Vector2(pts[i + 1].x, pts[i + 1].z), 1.4)
		_mask_tex.update(path_img)
		for it in items:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh(String(it[0]))
			mi.transform = it[1]
			add_child(mi)
		hud.toast("Route tracée : on y marche plus vite")
		return
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[pts.size() - 1]
	var c := (a + b) * 0.5
	var s := Site.new()
	s.kind = kind
	s.label = String(BUILDS[kind]["label"])
	s.work_needed = float(BUILDS[kind]["work"]) * (pts.size() - 1)
	s.footprint = Rect2(minf(a.x, b.x), minf(a.z, b.z), maxf(absf(a.x - b.x), 0.6), maxf(absf(a.z - b.z), 0.6))
	add_child(s)
	s.build_from(items, self, c)
	s.finished.connect(_on_site_done)
	sites.append(s)
	for i in pts.size() - 1:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var r := Rect2(minf(p0.x, p1.x) - 0.45, minf(p0.z, p1.z) - 0.45, absf(p0.x - p1.x) + 0.9, absf(p0.z - p1.z) + 0.9)
		blocked.append(r)
		clear_decor(r)
		wall_segs.append({"rect": r, "site": s, "seg": i, "a": p0, "dir": dir, "kind": kind, "gate": false})
	var free := villagers.filter(func(v): return not v.ordered and v.task != "build")
	free.sort_custom(func(x, y): return x.global_position.distance_to(c) < y.global_position.distance_to(c))
	for k in mini(3, free.size()):
		(free[k] as Villager).order("build", s, false)

func _gate_items(p: Vector3, dir: Vector3, kind: String) -> void:
	var rot := atan2(-dir.z, dir.x)
	var mid := p + dir
	var sideN := Vector3(-dir.z, 0, dir.x)
	var B := Basis(Vector3.UP, rot)
	var items := [
		[V % "Wall_Arch", Transform3D(B.scaled(Vector3(1, 1.25, 1)), mid + sideN * 0.12)],
		[V % "Wall_Arch", Transform3D((B * Basis(Vector3.UP, PI)).scaled(Vector3(1, 1.25, 1)), mid - sideN * 0.12)],
		[V % "Corner_Exterior_Brick", Transform3D(B.scaled(Vector3(1.5, 1.45, 1.5)), p)],
		[V % "Corner_Exterior_Brick", Transform3D(B.scaled(Vector3(1.5, 1.45, 1.5)), p + dir * 2.0)],
		[P % "Banner_1", Transform3D(B, p + sideN * 0.5 + Vector3(0, 1.6, 0))],
		[P % "Banner_1_Cloth", Transform3D(B, p + sideN * 0.5 + Vector3(0, 1.6, 0))],
		[P % "Banner_1", Transform3D(B, p + dir * 2.0 + sideN * 0.5 + Vector3(0, 1.6, 0))],
		[P % "Banner_1_Cloth", Transform3D(B, p + dir * 2.0 + sideN * 0.5 + Vector3(0, 1.6, 0))],
		[P % "Torch_Metal", Transform3D(B, p + sideN * 0.9 - dir * 0.4)],
		[P % "Torch_Metal", Transform3D(B, p + dir * 2.4 + sideN * 0.9)],
	]
	for it in items:
		if _capturing:
			_cap.append(it)
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh(String(it[0]))
			mi.transform = it[1]
			add_child(mi)

func _place_gate(gp: Vector3) -> void:
	for w in wall_segs:
		if w["gate"] or not (w["rect"] as Rect2).grow(1.2).has_point(Vector2(gp.x, gp.z)):
			continue
		var s: Site = w["site"]
		if not s.done:
			hud.toast("Le mur doit d'abord être construit")
			return
		var b: Dictionary = BUILDS["portail"]
		for r in b["cost"].keys():
			if int(res[r]) < int(b["cost"][r]):
				hud.toast("Pas assez de %s" % RES_NAMES[r])
				return
		for r in b["cost"].keys():
			res[r] = int(res[r]) - int(b["cost"][r])
			hud.set_res(r, int(res[r]))
		for p in s.pieces:
			if p.has_meta("seg") and int(p.get_meta("seg")) == int(w["seg"]):
				p.visible = false
		blocked.erase(w["rect"])
		w["gate"] = true
		_gate_items(w["a"], w["dir"], String(w["kind"]))
		_float_text("Grand portail !", (w["a"] as Vector3) + (w["dir"] as Vector3) + Vector3(0, 5, 0), Color(1.0, 0.85, 0.35))
		_cancel_place()
		print("AUTOTEST portail pose")
		return
	hud.toast("Touche un mur ou une palissade déjà construits")

# ---------------------------------------------------------------- test automatique du lot 1
func find_free(kind: String, around: Vector3) -> Vector3:
	ghost_kind = kind
	for r in range(0, 40, 2):
		for k in 16:
			var a := float(k) / 16.0 * TAU
			var p := around + Vector3(cos(a), 0, sin(a)) * r
			p = Vector3(roundf(p.x), 0, roundf(p.z))
			var rect := _ghost_rect(p)
			var ok := true
			for bl in blocked:
				if bl.intersects(rect):
					ok = false
					break
			if ok:
				for t in trees:
					if int(t["wood"]) > 0 and rect.has_point(Vector2(t["pos"].x, t["pos"].z)):
						ok = false
						break
			if ok:
				return p
	return around

func _autotest_lot1() -> void:
	pass
	for k in res.keys():
		res[k] = 5000 if k != "pieces" else 0
	await _wt(2.0)
	print("AUTOTEST vue village")
	_count_draws()
	await _wt(30.0)
	_on_bar("village")
	print("AUTOTEST vue menu")
	await _wt(4.0)
	hud.close_build_menu()
	var plan := [["archerie", Vector3(-22, 0, 30)], ["ecurie", Vector3(-36, 0, 32)], ["scierie", Vector3(-24, 0, 46)], ["taverne", Vector3(10, 0, 30)],
		["marche", Vector3(10, 0, 46)], ["arene", Vector3(-6, 0, 58)], ["champ", Vector3(26, 0, 46)], ["champ", Vector3(36, 0, 46)]]
	var made := []
	for it in plan:
		var at := find_free(String(it[0]), it[1])
		var s := place_site(String(it[0]), at)
		made.append([String(it[0]), s])
	# remparts : mur de pierre, palissade, route
	var wa := Vector3(-30, 0, 18)
	var pts := _line_points(wa, Vector3(-14, 0, 18))
	trace_kind = "mur"
	_preview_line(wa, Vector3(-14, 0, 18))
	build_trace("mur", pts, Vector3.RIGHT, trace_items.duplicate())
	_cancel_place()
	trace_kind = "palissade"
	_preview_line(Vector3(-30, 0, 20), Vector3(-30, 0, 34))
	build_trace("palissade", _line_points(Vector3(-30, 0, 20), Vector3(-30, 0, 34)), Vector3(0, 0, 1), trace_items.duplicate())
	_cancel_place()
	trace_kind = "route"
	_preview_line(Vector3(0, 0, 9), Vector3(-22, 0, 24))
	build_trace("route", _line_points(Vector3(0, 0, 9), Vector3(-22, 0, 24)), _snap_dir(Vector3(-22, 0, 15)), trace_items.duplicate())
	_cancel_place()
	# chantier visible un instant, puis achèvement pour la revue
	rig.focus_on(Vector3(-22, 0, 32))
	rig.target_dist = 30.0; rig.dist = 30.0
	print("AUTOTEST vue chantiers")
	await _wt(4.0)
	for s in sites:
		if not s.done:
			s.add_work(9999.0)
	_place_gate(Vector3(-21, 0, 18))
	for f in fields:
		f["stage"] = 1
		f["grow"] = 0.5
		_field_visual(f)
	fields[fields.size() - 1]["stage"] = 2
	_field_visual(fields[fields.size() - 1])
	var views := []
	for v in views:
		for m in made:
			if m[0] == v[0]:
				rig.focus_on((m[1] as Site).global_position + Vector3(0, 0, 1))
				rig.target_dist = float(v[1]); rig.dist = float(v[1])
				break
		await _wt(2.0)
		print("AUTOTEST vue %s" % v[0])
		await _wt(40.0)
	rig.focus_on(Vector3(-22, 0, 19))
	rig.target_dist = 26.0; rig.dist = 26.0
	await _wt(2.0)
	print("AUTOTEST vue remparts")
	await _wt(40.0)
	# boutique et conquête (le compte invité se connecte au démarrage)
	for i in 30:
		if net.online:
			break
		await _wt(2.0)
	print("AUTOTEST en ligne %s gemmes=%s" % [net.online, str(net.me.get("gems", "?"))])
	if not net.online:
		# l'émulateur n'a pas internet : on affiche les vraies réponses du serveur obtenues par le runner
		var dir := "/storage/emulated/0/Android/data/fr.thomas.royaumes/files/"
		var me = {"nom": "Royaume de Valdrune", "trophees": 1020, "rang": 6, "owned": ["ban_vert"], "equip": {}, "pass_premium": false}
		var cat = JSON.parse_string(FileAccess.get_file_as_string(dir + "mock_cat.json"))
		if me is Dictionary and cat is Array:
			me["gems"] = 1460
			me["pass_xp"] = 640
			net.catalog = cat
			net.online = true
			net._set_me(me)
			var opp = JSON.parse_string(FileAccess.get_file_as_string(dir + "mock_opp.json"))
			if opp is Array:
				shop._opponents = opp
			var top = JSON.parse_string(FileAccess.get_file_as_string(dir + "mock_top.json"))
			if top is Array:
				shop._top = top
			print("AUTOTEST maquette chargee")
	shop._opponents = shop._opponents
	for t in ["une", "gemmes", "apparence", "passe", "classement"]:
		shop.open("boutique", t)
		await _wt(3.0)
		print("AUTOTEST vue boutique_%s" % t)
		await _wt(40.0)
	var eq: Dictionary = net.me.get("equip", {}) if net.me.get("equip") is Dictionary else {}
	eq["toit"] = "toit_bleu"
	eq["banniere"] = "ban_bleu"
	net.me["equip"] = eq
	apply_skin()
	shop.open("conquete", "adversaires")
	await _wt(6.0)
	print("AUTOTEST vue conquete")
	await _wt(40.0)
	shop.visible = false
	rig.focus_on(Vector3(-4, 0, 8))
	rig.target_dist = 30.0; rig.dist = 30.0
	await _wt(3.0)
	print("AUTOTEST vue toits_bleus")
	await _wt(40.0)
	if not shop._opponents.is_empty():
		start_raid(shop._opponents[0])
		await _wt(10.0)
		print("AUTOTEST vue raid")

# ================================================================== EN LIGNE : compte, sauvegarde, boutique, apparence, conquête
var net: Net
var shop: Shop
var gem_tex: Texture2D
var gem_small: Texture2D
var pending_session := ""
var _sicons := {}
var _save_t := 0.0
var _sync_t := 0.0
var raid: Dictionary = {}
const SAVE := "user://royaume.json"

func _online_ready() -> void:
	gem_tex = hud.icon3d(_gem_node(1), 0.5, -0.35)
	net = Net.new()
	add_child(net)
	shop = Shop.new(self, net)
	hud.root.add_child(shop)
	hud.add_shop_button()
	hud.set_icon("boutique", gem_tex)
	hud.shop_pressed.connect(func() -> void: shop.open("boutique", "une"))
	_small(gem_tex)
	_load_local()
	go_online()

func _small(t: Texture2D) -> Texture2D:
	# icône de prix : la gemme réduite à 34 px (le rendu 3D arrive à la frame suivante)
	await get_tree().process_frame
	await get_tree().process_frame
	var img := t.get_image()
	if img == null:
		return t
	img.resize(34, 34, Image.INTERPOLATE_LANCZOS)
	gem_small = ImageTexture.create_from_image(img)
	return gem_small

func go_online() -> void:
	var nom := "Royaume de " + String(["Valdrune", "Aldric", "Bréval", "Montclair", "Hautval", "Corbel"][randi() % 6])
	var ok := await net.connect_game(nom)
	if not ok:
		return
	apply_skin()
	if not FileAccess.file_exists(SAVE):
		var cloud = await net.rpc_call("roy_load")
		if cloud is Dictionary and cloud.has("sites"):
			_restore(cloud)
	sync_online()

func power() -> int:
	var p := 0
	for u in units:
		if u.team == 0 and not u.dead:
			p += 40 if u.kind == "piquier" else 55
	for s in sites:
		if s.done:
			p += 20
	return p + homes.size() * 10

func _army_counts() -> Dictionary:
	var a := {"piquier": 0, "guerrier": 0}
	for u in units:
		if u.team == 0 and not u.dead and a.has(u.kind):
			a[u.kind] = int(a[u.kind]) + 1
	return a

func sync_online() -> void:
	if net == null or not net.online:
		return
	net.rpc_call("roy_sync", {"p_puissance": power(), "p_armee": _army_counts(), "p_save": save_state()})

# ---------------------------------------------------------------- sauvegarde (téléphone + serveur)
func save_state() -> Dictionary:
	var ss := []
	for s in sites:
		if BUILDS.has(s.kind) and not BUILDS[s.kind].has("trace"):
			ss.append({"k": s.kind, "x": s.global_position.x, "z": s.global_position.z})
	var tr := []
	for t in _traces:
		tr.append(t)
	var r := {}
	for k in res.keys():
		if k != "pieces":
			r[k] = int(res[k])
	return {"v": 1, "res": r, "day": day, "sites": ss, "traces": tr, "armee": _army_counts()}

var _traces: Array = []

func _save_local() -> void:
	if _autotest():
		return
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save_state()))

func _load_local() -> void:
	if _autotest() or not FileAccess.file_exists(SAVE):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if d is Dictionary and d.has("sites"):
		_restore(d)

func _restore(d: Dictionary) -> void:
	for s in d["sites"]:
		var k := String(s["k"])
		if not BUILDS.has(k):
			continue
		var at := Vector3(float(s["x"]), 0, float(s["z"]))
		for r in BUILDS[k]["cost"].keys():
			res[r] = int(res[r]) + int(BUILDS[k]["cost"][r])
		var site := place_site(k, at)
		site.add_work(99999.0)
	for t in d.get("traces", []):
		var pts: Array = []
		for p in t["pts"]:
			pts.append(Vector3(float(p[0]), 0, float(p[1])))
		if pts.size() < 2:
			continue
		trace_kind = String(t["k"])
		_preview_line(pts[0], pts[pts.size() - 1])
		build_trace(trace_kind, pts, _snap_dir(pts[pts.size() - 1] - pts[0]), trace_items.duplicate())
		_clear_trace()
		hud.show_place(false)
	for s in sites:
		if not s.done:
			s.add_work(99999.0)
	var rr: Dictionary = d.get("res", {})
	for k in rr.keys():
		res[k] = int(rr[k])
		hud.set_res(k, int(res[k]))
	day = int(d.get("day", day))
	# armée sauvegardée : on remplace les soldats de départ
	var a: Dictionary = d.get("armee", {})
	if not a.is_empty():
		for so in soldats.duplicate():
			var u: Unit = so.get("unit")
			if u:
				_remove_unit(u)
		soldats.clear()
		var n := 0
		for kind in ["piquier", "guerrier"]:
			for i in int(a.get(kind, 0)):
				var u2 := _make_unit(0, kind, Vector3(17.0 + (n % 6) * 1.5, 0, -9.6 + (n / 6) * 1.4))
				soldats.append({"node": u2, "kind": kind, "nom": kind.capitalize(), "unit": u2})
				n += 1
	_update_pop()

func _online_process(dt: float) -> void:
	_save_t += dt / Engine.time_scale
	_sync_t += dt / Engine.time_scale
	if _save_t > 30.0:
		_save_t = 0.0
		_save_local()
	if _sync_t > 120.0:
		_sync_t = 0.0
		sync_online()
	if not raid.is_empty():
		raid["t"] = float(raid["t"]) + dt
		if float(raid["t"]) > 300.0:
			_end_raid(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if net:
			_save_local()
			sync_online()

# ---------------------------------------------------------------- paiement par carte (Stripe)
func buy_cash(id: String) -> void:
	if not net.online:
		hud.toast("Connexion requise pour acheter")
		return
	hud.toast("Ouverture du paiement sécurisé…")
	var r = await net.pay("checkout", {"offer_id": id})
	if r is Dictionary and r.has("checkout_url"):
		pending_session = String(r["session_id"])
		OS.shell_open(String(r["checkout_url"]))
	else:
		hud.toast(String(r.get("error", "Paiement indisponible")) if r is Dictionary else "Paiement indisponible")

func claim_payment() -> void:
	var sid := pending_session
	var r = await net.pay("claim", {"session_id": sid})
	if r is Dictionary and (r.get("paid", false) or r.get("already", false)):
		pending_session = ""
		await net.rpc_call("roy_me")
		hud.toast("Merci ! +%d gemmes" % int(r.get("gems", 0)) if r.get("paid", false) else "Achat déjà livré")
		apply_skin()
	elif r is Dictionary and r.get("pending", false):
		hud.toast("Paiement pas encore confirmé")

# ---------------------------------------------------------------- gemme royale (modèle 3D taillé)
func _gem_mesh() -> Mesh:
	if _mesh.has("gem"):
		return _mesh["gem"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	var top := 0.42
	var gird := 0.22
	var table: Array[Vector3] = []
	var ring: Array[Vector3] = []
	for i in n:
		var a := float(i) / n * TAU
		table.append(Vector3(cos(a) * 0.32, top, sin(a) * 0.32))
		var a2 := a + PI / n
		ring.append(Vector3(cos(a2) * 0.52, gird, sin(a2) * 0.52))
	var tip := Vector3(0, -0.45, 0)
	var ct := Vector3(0, top, 0)
	for i in n:
		var j := (i + 1) % n
		st.add_vertex(ct); st.add_vertex(table[j]); st.add_vertex(table[i])
		st.add_vertex(table[i]); st.add_vertex(table[j]); st.add_vertex(ring[i])
		st.add_vertex(table[j]); st.add_vertex(ring[j]); st.add_vertex(ring[i])
		st.add_vertex(ring[i]); st.add_vertex(ring[j]); st.add_vertex(tip)
	st.generate_normals()
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.75, 1.0)
	mat.metallic = 0.3
	mat.roughness = 0.12
	mat.emission_enabled = true
	mat.emission = Color(0.05, 0.35, 0.6)
	mat.rim_enabled = true
	mat.rim = 0.6
	m.surface_set_material(0, mat)
	_mesh["gem"] = m
	return m

func _gem_node(count: int) -> Node3D:
	var root := Node3D.new()
	var spots := [Vector3.ZERO, Vector3(-0.7, -0.15, 0.3), Vector3(0.7, -0.15, 0.25), Vector3(-0.35, -0.25, -0.6), Vector3(0.4, -0.25, -0.55),
		Vector3(0, 0.55, -0.2), Vector3(-1.1, -0.3, -0.3), Vector3(1.1, -0.3, -0.35), Vector3(-0.6, 0.35, -0.6), Vector3(0.65, 0.35, -0.6)]
	for i in mini(count, spots.size()):
		var mi := MeshInstance3D.new()
		mi.mesh = _gem_mesh()
		mi.position = spots[i]
		mi.rotation = Vector3(0.25 * sin(i * 2.1), i * 0.7, 0.2 * cos(i * 1.3))
		root.add_child(mi)
	return root

# ---------------------------------------------------------------- icônes de la boutique
func shop_icon(id: String) -> Texture2D:
	if _sicons.has(id):
		return _sicons[id]
	var node: Node3D
	var yaw := 0.6
	var pitch := -0.35
	match id:
		"g1": node = _gem_node(1)
		"g2": node = _gem_node(3)
		"g3": node = _gem_node(6)
		"g4":
			node = _gem_node(10)
			_add_mesh(node, P % "Chest_Wood", Transform3D(Basis().scaled(Vector3.ONE * 1.4), Vector3(0, -1.2, -1.0)))
		"daily":
			node = _node_of([[P % "Chest_Wood", Transform3D()]])
			var g := _gem_node(3)
			g.scale = Vector3.ONE * 0.55
			g.position = Vector3(0, 1.1, 0.1)
			node.add_child(g)
		"fondateur":
			node = _banner_node(Color(1.0, 0.75, 0.2))
			_add_mesh(node, P % "Coin_Pile_2", Transform3D(Basis(), Vector3(0.9, 0, 0.6)))
			var g2 := _gem_node(3)
			g2.scale = Vector3.ONE * 0.6
			g2.position = Vector3(-0.9, 0.4, 0.6)
			node.add_child(g2)
		"pass":
			node = _node_of([[P % "Scroll_2", Transform3D(Basis().scaled(Vector3.ONE * 2.2), Vector3.ZERO)], [P % "Key_Gold", Transform3D(Basis(Vector3.UP, 0.6).scaled(Vector3.ONE * 2.6), Vector3(0.3, 0.25, 0.4))]])
			pitch = -0.6
		_:
			var o := net.offer(id) if net else {}
			var col: Variant = null
			if not o.is_empty() and (o["payload"] as Dictionary).has("color"):
				var c: Array = o["payload"]["color"]
				col = Color(c[0], c[1], c[2])
			if id.begins_with("toit"):
				node = _node_of(_capture_building("maison"))
				if col != null:
					_recolor_node(node, "MI_RoundTiles", col)
				yaw = 0.75
			else:
				node = _banner_node(col)
	var t := hud.icon3d(node, yaw, pitch)
	_sicons[id] = t
	return t

func _add_mesh(root: Node3D, path: String, xf: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(path)
	mi.transform = xf
	root.add_child(mi)

func _banner_node(col: Variant) -> Node3D:
	var node := _node_of([[P % "Banner_1", Transform3D()], [P % "Banner_1_Cloth", Transform3D()]])
	# sans couleur choisie : le rouge du royaume, indépendant de l'apparence équipée par le joueur
	_recolor_node(node, "MI_Banner", col if col != null else Color(0.62, 0.12, 0.1))
	return node

# ---------------------------------------------------------------- apparence : recoloration des tuiles et des bannières
var _orig_tex := {}
var _tex_cache := {}

func _recolored(orig: Texture2D, col: Color) -> Texture2D:
	var key := "%d_%s" % [orig.get_instance_id(), col.to_html()]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var img := orig.get_image()
	if img == null:
		return orig
	if img.is_compressed():
		if img.decompress() != OK:
			return orig
	img.convert(Image.FORMAT_RGBA8)
	img.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	# luminosité moyenne : la nouvelle couleur garde le relief du tissu ou des tuiles sans s'assombrir
	var avg := 0.0
	for y in range(0, 256, 4):
		for x in range(0, 256, 4):
			avg += img.get_pixel(x, y).get_luminance()
	avg = maxf(avg / 4096.0, 0.05)
	for y in 256:
		for x in 256:
			var c := img.get_pixel(x, y)
			var l := c.get_luminance() / avg * 0.82
			img.set_pixel(x, y, Color(minf(col.r * l, 1.0), minf(col.g * l, 1.0), minf(col.b * l, 1.0), c.a))
	var t := ImageTexture.create_from_image(img)
	_tex_cache[key] = t
	return t

func _recolor_mat(m: Material, name: String, col: Variant) -> void:
	if not (m is StandardMaterial3D) or not String(m.resource_name).begins_with(name):
		return
	var sm := m as StandardMaterial3D
	if not _orig_tex.has(sm):
		_orig_tex[sm] = sm.albedo_texture
	var orig: Texture2D = _orig_tex[sm]
	if name == "MI_Banner":
		# tissu : teinte unie, plus franche qu'une recoloration de texture
		if not _orig_tex.has("vc_%d" % sm.get_instance_id()):
			_orig_tex["vc_%d" % sm.get_instance_id()] = sm.vertex_color_use_as_albedo
		sm.albedo_texture = orig if col == null else null
		sm.albedo_color = Color.WHITE if col == null else (col as Color)
		# le tissu est teinté par couleurs de sommets (rouge) : on les ignore pour la nouvelle couleur
		sm.vertex_color_use_as_albedo = bool(_orig_tex["vc_%d" % sm.get_instance_id()]) if col == null else false
		return
	if orig == null:
		return
	sm.albedo_texture = orig if col == null else _recolored(orig, col)

func _recolor_node(node: Node3D, name: String, col: Color) -> void:
	for v in node.find_children("*", "MeshInstance3D", true, false):
		var mi := v as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D and String(m.resource_name).begins_with(name):
				var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				if name == "MI_Banner":
					d.albedo_texture = null
					d.albedo_color = col
					d.vertex_color_use_as_albedo = false
				elif d.albedo_texture:
					d.albedo_texture = _recolored(d.albedo_texture, col)
				mi.set_surface_override_material(i, d)

func apply_skin() -> void:
	if net == null or not net.online:
		return
	var eq: Dictionary = net.me.get("equip", {}) if net.me.get("equip") is Dictionary else {}
	for slot_name in [["toit", "MI_RoundTiles"], ["banniere", "MI_Banner"]]:
		var id := str(eq.get(slot_name[0], "base"))
		var col: Variant = null
		var o := net.offer(id)
		if not o.is_empty() and (o["payload"] as Dictionary).has("color"):
			var c: Array = o["payload"]["color"]
			col = Color(c[0], c[1], c[2])
		for m in _mesh.values():
			if m is Mesh:
				for i in (m as Mesh).get_surface_count():
					_recolor_mat((m as Mesh).surface_get_material(i), String(slot_name[1]), col)

# ---------------------------------------------------------------- conquête : assaut sur un royaume
func start_raid(o: Dictionary) -> void:
	if not raid.is_empty():
		hud.toast("Un assaut est déjà en cours")
		return
	var mine := []
	for u in units:
		if u.team == 0 and not u.dead:
			mine.append(u)
	if mine.is_empty():
		hud.toast("Aucun soldat : recrute à la caserne avant d'attaquer")
		return
	# les bandits du camp s'enfuient pour laisser place au champ de bataille
	for u in units.duplicate():
		if u.team == 1:
			_remove_unit(u)
	var a: Dictionary = o.get("armee", {}) if o.get("armee") is Dictionary else {}
	var col := Color(0.18, 0.2, 0.32)
	var defs := []
	var n := 0
	var tot := mini(int(a.get("piquier", 0)), 12) + mini(int(a.get("guerrier", 0)), 10)
	for kind in ["piquier", "guerrier"]:
		for i in mini(int(a.get(kind, 0)), 12 if kind == "piquier" else 10):
			var ang := float(n) / maxf(1.0, tot) * TAU
			var u2 := _make_unit(1, kind, CAMP + Vector3(cos(ang), 0, sin(ang)) * (2.5 + (n % 2) * 1.6))
			u2.nom = String(o["nom"])
			_tint_outfit(u2.model, col, true, kind == "guerrier")
			defs.append(u2)
			n += 1
	raid = {"def": String(o["user_id"]), "nom": String(o["nom"]), "t": 0.0, "n0": mine.size()}
	_set_army(mine)
	for u in mine:
		var tgt: Unit = defs[randi() % defs.size()] if not defs.is_empty() else null
		if tgt:
			u.order_attack(tgt)
	rig.focus_on(CAMP + Vector3(-6, 0, 8))
	rig.target_dist = 34.0
	_float_text("Assaut sur %s !" % String(o["nom"]), CAMP + Vector3(0, 5, 0), Color(1.0, 0.55, 0.4))
	hud.toast("Ton armée marche sur %s — dirige-la si besoin !" % String(o["nom"]))
	print("AUTOTEST raid lance")

func _raid_check() -> bool:
	if raid.is_empty():
		return false
	var a := 0
	var d := 0
	for u in units:
		if u.dead:
			continue
		if u.team == 0: a += 1
		else: d += 1
	if d == 0:
		_end_raid(true)
	elif a == 0:
		_end_raid(false)
	return true

func _end_raid(win: bool) -> void:
	var r := raid
	raid = {}
	for u in units.duplicate():
		if u.team == 1:
			_remove_unit(u)
	var txt := "VICTOIRE !" if win else "DÉFAITE…"
	_float_text(txt, CAMP + Vector3(0, 6, 0), Color(1.0, 0.85, 0.3) if win else Color(1.0, 0.4, 0.35))
	print("AUTOTEST raid fin %s" % ("victoire" if win else "defaite"))
	if net and net.online:
		var res2 = await net.rpc_call("roy_battle", {"p_def": r["def"], "p_win": win})
		if res2 is Dictionary and res2.has("delta"):
			var gold := int(res2.get("loot", 0)) * 10
			if win:
				_gain(gold)
			hud.show_card(txt, "%s\nTrophées : %+d\n%s\nPasse royal : +%d XP" % [String(r["nom"]), int(res2["delta"]), ("Butin : +%d or" % gold) if win else "Tes soldats tombés sont perdus : recrute, recompose, reviens.", 30 if win else 10])
		elif res2 is Dictionary:
			hud.toast(String(res2.get("error", "")))
	sync_online()

func _wt(sec: float) -> Signal:
	# en test sans écran (CI), on enchaîne vite
	if DisplayServer.get_name() == "headless":
		sec = minf(sec, 1.5)
	return get_tree().create_timer(sec, true, false, true).timeout

func _remove_unit(u: Unit) -> void:
	u.dead = true
	u.visible = false
	u.set_process(false)
	u.set_physics_process(false)
	units.erase(u)
	army_sel.erase(u)
	get_tree().create_timer(30.0).timeout.connect(u.queue_free)

func _count_draws() -> void:
	var by := {}
	for n in find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var owner_kind := "monde"
		var q: Node = g.get_parent()
		while q and q != self:
			if q is Villager: owner_kind = "villageois"; break
			if q is Unit: owner_kind = "soldat"; break
			if q is Site: owner_kind = "chantier"; break
			if q is SubViewport: owner_kind = "icone"; break
			q = q.get_parent()
		if owner_kind == "monde" and g.get_parent() != self:
			owner_kind = "monde/" + str(g.get_parent().get_class())
		var key := owner_kind + (" MMI" if g is MultiMeshInstance3D else "") + (" ombre" if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "")
		by[key] = int(by.get(key, 0)) + 1
	print("AUTOTEST dessins ", by)

## Personnage : seule la tenue (la plus grosse pièce) projette une ombre ; cheveux, yeux, tête et armes non.
func _slim_shadows(root: Node3D) -> void:
	var best: GeometryInstance3D = null
	var bv := -1.0
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var v := g.get_aabb().get_volume()
		if v > bv:
			bv = v
			best = g
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if n == best else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
