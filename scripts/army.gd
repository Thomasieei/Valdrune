class_name Army extends Node3D
## Armées massives : chaque personnage KayKit est « cuit » en N poses d'animation,
## puis rendu par MultiMesh (une instance par soldat). Deux niveaux de détail.

const TYPES := [
	{"m": "Knight", "keep": ["1H_Sword", "Round_Shield", "Knight_Helmet", "Knight_Cape"]},
	{"m": "Barbarian", "keep": ["2H_Axe", "Barbarian_Hat"]},
	{"m": "Rogue_Hooded", "keep": ["2H_Crossbow", "Rogue_Cape"]},
	{"m": "Mage", "keep": ["2H_Staff", "Mage_Hat", "Mage_Cape"]},
	{"m": "Skeleton_Rogue", "keep": ["Skeleton_Rogue_Hood", "Skeleton_Rogue_Cape"]},
	{"m": "Skeleton_Mage", "keep": ["Skeleton_Mage_Hat"]},
]
const TEAM_TYPES := [[0, 2], [1, 2], [0, 3], [4, 5]]
const TEAM_COL := [Color(0.3, 0.5, 1.0), Color(1.0, 0.28, 0.22), Color(1.0, 0.82, 0.15), Color(0.35, 0.9, 0.4)]
const WALK_F := 6
const NF := 7               # 6 poses de marche + 1 pose de repos
const LOD_D := 15.0
const HEIGHT := 0.44
const SQ := 25

var map: HexMap
var cam: Camera3D
var meshes := []            # meshes[type][frame][lod] -> Mesh
var scale_t := PackedFloat32Array()
var mmi: Array = []         # clé -> MultiMeshInstance3D (ou null)
var big := PackedFloat32Array()   # toutes les instances de tous les seaux
var boff := PackedInt32Array()
var bcnt := PackedInt32Array()
var bcap := PackedInt32Array()
var rings: MultiMeshInstance3D
var ring_buf := PackedFloat32Array()

# données des soldats
var n := 0
var px := PackedFloat32Array()
var pz := PackedFloat32Array()
var vx := PackedFloat32Array()
var vz := PackedFloat32Array()
var hd := PackedFloat32Array()
var ph := PackedFloat32Array()
var sx := PackedFloat32Array()
var sz := PackedFloat32Array()
var team := PackedInt32Array()
var typ := PackedInt32Array()
var squad := PackedInt32Array()
var slot := PackedInt32Array()
var squads: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var t := 0.0
var tick := 0.0
var shown := 0

# ---------------------------------------------------------------- cuisson des poses
func bake(progress: Callable) -> void:
	var lib: AnimationLibrary = load("res://assets/anims.res")
	var holder := Node3D.new()
	holder.position = Vector3(0, -60, 0)
	add_child(holder)
	for ti in TYPES.size():
		var T: Dictionary = TYPES[ti]
		var frames := []
		var ps: PackedScene = load("res://assets/chars/%s.glb" % T["m"])
		var m: Node3D = ps.instantiate()
		holder.add_child(m)
		for a in m.find_children("*", "AnimationPlayer", true, false):
			a.free()
		var sks := m.find_children("*", "Skeleton3D", true, false)
		var parts: Array[MeshInstance3D] = []
		for node in m.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var par := mi.get_parent()
			if par is BoneAttachment3D:
				if T["keep"].has(String(mi.name)) or T["keep"].has(String(par.name)):
					parts.append(mi)
			else:
				parts.append(mi)
		var ap := AnimationPlayer.new()
		ap.add_animation_library("", lib)
		m.add_child(ap)
		if sks.size() > 0:
			ap.root_node = ap.get_path_to((sks[0] as Node).get_parent())
		for f in NF:
			var anim := "Walking_A" if f < WALK_F else "Idle_A"
			if lib.has_animation(anim):
				var ln := lib.get_animation(anim).length
				ap.play(anim)
				ap.seek(ln * float(f) / WALK_F if f < WALK_F else 0.3, true)
				ap.pause()
			await get_tree().process_frame
			await get_tree().process_frame
			var full := _merge(m, parts)
			frames.append([full, _lod(full)])
			progress.call(float(ti * NF + f + 1) / float(TYPES.size() * NF), "Préparation des armées…")
		var h := 2.2
		var fm: Mesh = frames[NF - 1][0]
		if fm and fm.get_surface_count() > 0:
			h = maxf(fm.get_aabb().size.y, 0.5)
		scale_t.append(HEIGHT / h)
		meshes.append(frames)
		m.queue_free()
	holder.queue_free()

func _merge(root: Node3D, parts: Array[MeshInstance3D]) -> ArrayMesh:
	var inv := root.global_transform.affine_inverse()
	var groups := {}   # material -> [verts, normals, uvs, idx]
	for mi in parts:
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		var sk: Skeleton3D = null
		var mats: Array[Transform3D] = []
		if mi.skin != null:
			sk = mi.get_node_or_null(mi.skeleton) as Skeleton3D
			if sk == null:
				sk = mi.get_parent() as Skeleton3D
			if sk:
				for bi in mi.skin.get_bind_count():
					var bone := mi.skin.get_bind_bone(bi)
					if bone < 0:
						bone = sk.find_bone(mi.skin.get_bind_name(bi))
					mats.append(sk.get_bone_global_pose(maxi(bone, 0)) * mi.skin.get_bind_pose(bi))
		var xf: Transform3D = inv * (sk.global_transform if sk else mi.global_transform)
		for s in mesh.get_surface_count():
			var a: Array = mesh.surface_get_arrays(s)
			if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
				continue
			if sk and not mats.is_empty() and a[Mesh.ARRAY_BONES] != null and a[Mesh.ARRAY_WEIGHTS] != null:
				a = _skin(a, mats)
			var mat: Material = mi.get_active_material(s)
			if mat == null:
				mat = mesh.surface_get_material(s)
			if not groups.has(mat):
				groups[mat] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
			var g: Array = groups[mat]
			var base := (g[0] as PackedVector3Array).size()
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ns = a[Mesh.ARRAY_NORMAL]
			var us = a[Mesh.ARRAY_TEX_UV]
			var V: PackedVector3Array = g[0]
			var N: PackedVector3Array = g[1]
			var U: PackedVector2Array = g[2]
			var I: PackedInt32Array = g[3]
			for k in vs.size():
				V.append(xf * vs[k])
				N.append((xf.basis * ns[k]).normalized() if ns != null else Vector3.UP)
				U.append(us[k] if us != null else Vector2.ZERO)
			var ix = a[Mesh.ARRAY_INDEX]
			if ix != null:
				for k in (ix as PackedInt32Array):
					I.append(base + k)
			else:
				for k in vs.size():
					I.append(base + k)
			g[0] = V
			g[1] = N
			g[2] = U
			g[3] = I
	var out := ArrayMesh.new()
	for mat in groups.keys():
		var g: Array = groups[mat]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g[0]
		arr[Mesh.ARRAY_NORMAL] = g[1]
		arr[Mesh.ARRAY_TEX_UV] = g[2]
		arr[Mesh.ARRAY_INDEX] = g[3]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var nm: Material = mat
		if mat is StandardMaterial3D:
			var sm: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
			sm.vertex_color_use_as_albedo = true
			nm = sm
		out.surface_set_material(out.get_surface_count() - 1, nm)
	return out

func _skin(a: Array, mats: Array[Transform3D]) -> Array:
	## Skinning CPU : applique la pose courante du squelette aux sommets.
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns = a[Mesh.ARRAY_NORMAL]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per := bo.size() / maxi(vs.size(), 1)
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	ov.resize(vs.size())
	on.resize(vs.size())
	for k in vs.size():
		var p := Vector3.ZERO
		var nn := Vector3.ZERO
		var tw := 0.0
		for j in per:
			var w := we[k * per + j]
			if w <= 0.0:
				continue
			var bi := bo[k * per + j]
			if bi < 0 or bi >= mats.size():
				continue
			var m: Transform3D = mats[bi]
			p += (m * vs[k]) * w
			if ns != null:
				nn += (m.basis * (ns as PackedVector3Array)[k]) * w
			tw += w
		if tw <= 0.0:
			p = vs[k]
			nn = (ns as PackedVector3Array)[k] if ns != null else Vector3.UP
		else:
			p /= tw
		ov[k] = p
		on[k] = nn.normalized()
	var out := a.duplicate()
	out[Mesh.ARRAY_VERTEX] = ov
	out[Mesh.ARRAY_NORMAL] = on
	return out

func _lod(full: ArrayMesh) -> ArrayMesh:
	## Version allégée (~25 % des triangles) pour les soldats éloignés.
	var out := ArrayMesh.new()
	for s in full.get_surface_count():
		var a: Array = full.surface_get_arrays(s)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		var lod: PackedInt32Array = st.generate_lod(25.0, maxi(int(idx.size() * 0.25) / 3 * 3, 3))
		if lod.size() >= 3:
			a[Mesh.ARRAY_INDEX] = lod
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, full.surface_get_material(s))
	return out

# ---------------------------------------------------------------- création des armées
func spawn(total: int) -> void:
	for c in mmi:
		if c: (c as Node).queue_free()
	if rings:
		rings.queue_free()
	squads.clear()
	var nk := TYPES.size() * NF * 2
	mmi.clear(); mmi.resize(nk)
	boff.resize(nk); bcnt.resize(nk); bcap.resize(nk)
	boff.fill(0); bcnt.fill(0); bcap.fill(0)
	big.resize(0)
	rng.seed = 42
	var per_team := int(total / 4.0 / SQ) * SQ
	n = per_team * 4
	px.resize(n); pz.resize(n); vx.resize(n); vz.resize(n)
	hd.resize(n); ph.resize(n); sx.resize(n); sz.resize(n)
	team.resize(n); typ.resize(n); squad.resize(n); slot.resize(n)
	sx.fill(0.0); sz.fill(0.0)
	var per_type := PackedInt32Array()
	per_type.resize(TYPES.size())
	var u := 0
	for tm in 4:
		var bw := map.base_pos(tm)
		var inward := -bw.normalized()
		var side := Vector3(-inward.z, 0, inward.x)
		for k in per_team / SQ:
			var ty: int = TEAM_TYPES[tm][k % 2]
			var row := k / 4
			var colk := k % 4
			var c := bw + inward * (7.5 + row * 2.2) + side * ((colk - 1.5) * 2.2)
			c = _snap_open(c)
			var sqd := {"x": c.x, "z": c.z, "tx": c.x, "tz": c.z, "h": atan2(inward.x, inward.z), "wait": rng.randf_range(1.0, 6.0), "team": tm}
			squads.append(sqd)
			for m in SQ:
				team[u] = tm; typ[u] = ty; squad[u] = squads.size() - 1; slot[u] = m
				var off := _offset(m, float(sqd["h"]))
				px[u] = c.x + off.x; pz[u] = c.z + off.y
				vx[u] = 0; vz[u] = 0; hd[u] = float(sqd["h"]); ph[u] = rng.randf() * WALK_F
				per_type[ty] += 1
				u += 1
	for ti in TYPES.size():
		if per_type[ti] == 0:
			continue
		for f in NF:
			for l in 2:
				var c0 := per_type[ti] if f == NF - 1 else int(ceil(per_type[ti] * 0.4)) + 8
				if l == 0:
					c0 = mini(c0, 160)
				_make_bucket(_key(ti, f, l), meshes[ti][f][l], c0)
	# anneaux de couleur d'équipe au sol
	var disc := CylinderMesh.new()
	disc.top_radius = 0.16; disc.bottom_radius = 0.16; disc.height = 0.01; disc.radial_segments = 12; disc.rings = 1
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.vertex_color_use_as_albedo = true
	disc.material = dm
	var rm := MultiMesh.new()
	rm.transform_format = MultiMesh.TRANSFORM_3D
	rm.use_colors = true
	rm.mesh = disc
	rm.instance_count = n
	rings = MultiMeshInstance3D.new()
	rings.multimesh = rm
	rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rings)
	ring_buf.resize(n * 16)

func _key(ti: int, f: int, l: int) -> int:
	return (ti * NF + f) * 2 + l

func _make_bucket(key: int, mesh: Mesh, c: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = c
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)
	mmi[key] = mi
	boff[key] = big.size()
	bcap[key] = c
	big.resize(big.size() + c * 16)

func _offset(m: int, h: float) -> Vector2:
	var ox := (m % 5 - 2) * 0.36
	var oz := (2 - m / 5) * 0.36
	return Vector2(ox * cos(h) + oz * sin(h), -ox * sin(h) + oz * cos(h))

func _snap_open(p: Vector3) -> Vector3:
	if map.walkable_xz(p.x, p.z):
		return p
	var best := p
	var bd := INF
	for h in map.open:
		var w := HexMap.h2w(h)
		var d := w.distance_to(p)
		if d < bd:
			bd = d
			best = w
	return best

# ---------------------------------------------------------------- simulation
func _new_target(s: Dictionary) -> void:
	if map.open.is_empty():
		return
	var h: Vector2i = map.open[rng.randi_range(0, map.open.size() - 1)]
	var w := HexMap.h2w(h)
	s["tx"] = w.x
	s["tz"] = w.z

func _sim_squads(dt: float) -> void:
	for s in squads:
		var w: float = s["wait"]
		if w > 0:
			s["wait"] = w - dt
			if w - dt <= 0:
				_new_target(s)
			continue
		var dx: float = float(s["tx"]) - float(s["x"])
		var dz: float = float(s["tz"]) - float(s["z"])
		var d := sqrt(dx * dx + dz * dz)
		if d < 0.4:
			s["wait"] = rng.randf_range(2.5, 6.0)
			continue
		var sp := 0.8 * dt
		var nx: float = float(s["x"]) + dx / d * sp
		var nz: float = float(s["z"]) + dz / d * sp
		if map.walkable_xz(nx, nz):
			s["x"] = nx
			s["z"] = nz
			s["h"] = lerp_angle(float(s["h"]), atan2(dx, dz), 1.0 - exp(-3.0 * dt))
		else:
			s["wait"] = 0.6

func _separation() -> void:
	var grid := {}
	for i in n:
		var key := int(floor(px[i] * 3.0)) * 4096 + int(floor(pz[i] * 3.0))
		if grid.has(key):
			(grid[key] as Array).append(i)
		else:
			grid[key] = [i]
	for i in n:
		var cx := int(floor(px[i] * 3.0))
		var cz := int(floor(pz[i] * 3.0))
		var fx := 0.0
		var fz := 0.0
		for ax in range(cx - 1, cx + 2):
			for az in range(cz - 1, cz + 2):
				var k := ax * 4096 + az
				if not grid.has(k):
					continue
				for j in grid[k]:
					if j == i:
						continue
					var ddx := px[i] - px[j]
					var ddz := pz[i] - pz[j]
					var d2 := ddx * ddx + ddz * ddz
					if d2 < 0.07 and d2 > 0.000001:
						var d := sqrt(d2)
						fx += ddx / d * (0.27 - d)
						fz += ddz / d * (0.27 - d)
		sx[i] = fx * 6.0
		sz[i] = fz * 6.0

func _process(dt: float) -> void:
	if n == 0 or cam == null:
		return
	dt = minf(dt, 0.05)
	t += dt
	_sim_squads(dt)
	tick -= dt
	if tick <= 0:
		tick = 0.1
		_separation()
	bcnt.fill(0)
	var cpos := cam.global_position
	shown = 0
	var smooth := 1.0 - exp(-6.0 * dt)
	var turn := 1.0 - exp(-9.0 * dt)
	for i in n:
		var s: Dictionary = squads[squad[i]]
		var off := _offset(slot[i], float(s["h"]))
		var dx: float = float(s["x"]) + off.x - px[i]
		var dz: float = float(s["z"]) + off.y - pz[i]
		var d := sqrt(dx * dx + dz * dz)
		var dvx := 0.0
		var dvz := 0.0
		if d > 0.05:
			var spd := minf(1.15, d * 2.2)
			dvx = dx / d * spd
			dvz = dz / d * spd
		vx[i] = lerpf(vx[i], dvx + sx[i], smooth)
		vz[i] = lerpf(vz[i], dvz + sz[i], smooth)
		var nx := px[i] + vx[i] * dt
		var nz := pz[i] + vz[i] * dt
		if map.walkable_xz(nx, nz):
			px[i] = nx; pz[i] = nz
		elif map.walkable_xz(nx, pz[i]):
			px[i] = nx; vz[i] *= 0.3
		elif map.walkable_xz(px[i], nz):
			pz[i] = nz; vx[i] *= 0.3
		else:
			vx[i] *= 0.2; vz[i] *= 0.2
		var sp2 := vx[i] * vx[i] + vz[i] * vz[i]
		if sp2 > 0.01:
			hd[i] = lerp_angle(hd[i], atan2(vx[i], vz[i]), turn)
		else:
			hd[i] = lerp_angle(hd[i], float(s["h"]), turn * 0.3)
		# anneau d'équipe (toujours écrit, buffer complet)
		var tc: Color = TEAM_COL[team[i]]
		var o := i * 16
		ring_buf[o] = 1; ring_buf[o + 1] = 0; ring_buf[o + 2] = 0; ring_buf[o + 3] = px[i]
		ring_buf[o + 4] = 0; ring_buf[o + 5] = 1; ring_buf[o + 6] = 0; ring_buf[o + 7] = 0.012
		ring_buf[o + 8] = 0; ring_buf[o + 9] = 0; ring_buf[o + 10] = 1; ring_buf[o + 11] = pz[i]
		ring_buf[o + 12] = tc.r; ring_buf[o + 13] = tc.g; ring_buf[o + 14] = tc.b; ring_buf[o + 15] = 0.6
		var p3 := Vector3(px[i], 0.2, pz[i])
		if not cam.is_position_in_frustum(p3):
			continue
		var f := NF - 1
		if sp2 > 0.03:
			f = int(t * 9.0 * sqrt(sp2) + ph[i]) % WALK_F
		var l := 0 if p3.distance_to(cpos) < LOD_D else 1
		var key := _key(typ[i], f, l)
		var c: int = bcnt[key]
		if c >= bcap[key]:
			key = _key(typ[i], f, 1)
			c = bcnt[key]
			if c >= bcap[key]:
				continue
		var sc := scale_t[typ[i]]
		var cs := cos(hd[i]) * sc
		var sn := sin(hd[i]) * sc
		var tint := Color.WHITE.lerp(tc, 0.4)
		o = boff[key] + c * 16
		big[o] = cs; big[o + 1] = 0; big[o + 2] = sn; big[o + 3] = px[i]
		big[o + 4] = 0; big[o + 5] = sc; big[o + 6] = 0; big[o + 7] = 0.0
		big[o + 8] = -sn; big[o + 9] = 0; big[o + 10] = cs; big[o + 11] = pz[i]
		big[o + 12] = tint.r; big[o + 13] = tint.g; big[o + 14] = tint.b; big[o + 15] = 1.0
		bcnt[key] = c + 1
		shown += 1
	for key in mmi.size():
		if mmi[key] == null:
			continue
		var mi: MultiMeshInstance3D = mmi[key]
		var c2: int = bcnt[key]
		mi.visible = c2 > 0
		if c2 > 0:
			mi.multimesh.buffer = big.slice(boff[key], boff[key] + bcap[key] * 16)
			mi.multimesh.visible_instance_count = c2
	rings.multimesh.buffer = ring_buf
