class_name HexMap extends Node3D
## Carte hexagonale (tuiles KayKit pointe en haut, 2 unités de large). Tout le décor passe en MultiMesh.

const R := 1.1547
const RAD := 20
enum { GRASS, WATER, FOREST, HILL, MOUNT, STONE, GOLD, BLD }
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const COLORS := ["blue", "red", "yellow", "green"]

var tiles := {}            # Vector2i -> type
var base_hex: Array[Vector2i] = []
var open: Array[Vector2i] = []   # tuiles libres où les armées peuvent aller
var _deco := {}            # nom de modèle -> Array[Transform3D]
var _gold := {}
var _mesh_cache := {}
var rng := RandomNumberGenerator.new()

static func h2w(h: Vector2i) -> Vector3:
	return Vector3(2.0 * (h.x + h.y * 0.5), 0.0, 1.7320508 * h.y)

static func w2h(p: Vector3) -> Vector2i:
	var q := (0.57735027 * p.x - 0.33333333 * p.z) / R
	var r := (0.66666667 * p.z) / R
	var s := -q - r
	var rq := roundf(q)
	var rr := roundf(r)
	var rs := roundf(s)
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(int(rq), int(rr))

static func hdist(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2

func walkable_xz(x: float, z: float) -> bool:
	return int(tiles.get(w2h(Vector3(x, 0, z)), WATER)) == GRASS

func base_pos(i: int) -> Vector3:
	return h2w(base_hex[i])

func _nearest_hex(p: Vector3) -> Vector2i:
	return w2h(p)

# ---------------------------------------------------------------- génération
func build(seed_v: int) -> void:
	rng.seed = seed_v
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = 0.05
	n.fractal_octaves = 3
	var mo := FastNoiseLite.new()
	mo.seed = seed_v + 11
	mo.frequency = 0.09
	for ang in [30.0, 150.0, 210.0, 330.0]:
		var a := deg_to_rad(ang)
		base_hex.append(w2h(Vector3(cos(a), 0, sin(a)) * 25.0))
	for q in range(-RAD, RAD + 1):
		for r in range(maxi(-RAD, -q - RAD), mini(RAD, -q + RAD) + 1):
			var h := Vector2i(q, r)
			var w := h2w(h)
			var e := n.get_noise_2d(w.x, w.z)
			var m := mo.get_noise_2d(w.x, w.z)
			var edge := float(hdist(h, Vector2i.ZERO)) / RAD
			var bd := 99
			for b in base_hex:
				bd = mini(bd, hdist(h, b))
			var t := GRASS
			if edge > 0.94 or (edge > 0.86 and rng.randf() < 0.55):
				t = MOUNT
			elif e < -0.32:
				t = WATER
			elif e > 0.46:
				t = MOUNT
			elif e > 0.3:
				t = HILL
			elif m > 0.25:
				t = FOREST
			if bd <= 4 or hdist(h, Vector2i.ZERO) <= 3:
				t = GRASS
			tiles[h] = t
	# ressources de chaque base : forêt derrière, or et pierre sur les côtés
	for i in base_hex.size():
		var bw := h2w(base_hex[i])
		var o := bw.normalized()
		var s := Vector3(-o.z, 0, o.x)
		var fc := bw + o * 12.0
		for h in tiles.keys():
			var w := h2w(h)
			if w.distance_to(fc) < 5.2 and int(tiles[h]) != WATER and hdist(h, base_hex[i]) > 4:
				tiles[h] = FOREST
		for k in 2:
			var g := w2h(bw + s * (9.0 + k * 2.0) + o * 1.5)
			var st := w2h(bw - s * (9.0 + k * 2.0) + o * 1.5)
			if tiles.has(g): tiles[g] = GOLD
			if tiles.has(st): tiles[st] = STONE
	for i in base_hex.size():
		_build_base(i)
	for h in tiles.keys():
		_decorate(h)
	for h in tiles.keys():
		if int(tiles[h]) == GRASS and hdist(h, Vector2i.ZERO) <= 15:
			var near := 99
			for b in base_hex:
				near = mini(near, hdist(h, b))
			if near > 3:
				open.append(h)
	_flush()
	_sea()

func _put(name: String, w: Vector3, rot: float, sc := 1.0) -> void:
	if not _deco.has(name):
		_deco[name] = []
	_deco[name].append(Transform3D(Basis(Vector3.UP, rot).scaled(Vector3.ONE * sc), w))

func _r60() -> float:
	return float(rng.randi_range(0, 5)) * PI / 3.0

func _pick(arr: Array) -> String:
	return String(arr[rng.randi_range(0, arr.size() - 1)])

func _decorate(h: Vector2i) -> void:
	var t := int(tiles[h])
	var w := h2w(h)
	if t == WATER:
		_put("hex_water", w, 0.0)
		if rng.randf() < 0.12:
			_put(_pick(["waterlily_A", "waterlily_B", "waterplant_A", "waterplant_B"]), w + Vector3(rng.randf_range(-0.5, 0.5), -0.2, rng.randf_range(-0.5, 0.5)), _r60())
		return
	_put("hex_grass", w, _r60())
	match t:
		FOREST:
			_put(_pick(["trees_A_large", "trees_B_large", "trees_A_medium", "trees_B_medium", "trees_A_large"]), w, _r60())
		HILL:
			_put(_pick(["hills_A", "hills_B", "hills_C", "hills_A_trees", "hills_B_trees"]), w, _r60())
		MOUNT:
			_put(_pick(["mountain_A_grass_trees", "mountain_B_grass_trees", "mountain_C_grass", "mountain_A_grass", "mountain_B", "mountain_C_grass_trees"]), w, _r60())
		STONE, GOLD:
			for k in 4:
				var off := Vector3(rng.randf_range(-0.55, 0.55), 0, rng.randf_range(-0.55, 0.55))
				var nm := _pick(["rock_single_A", "rock_single_B", "rock_single_C", "rock_single_D", "rock_single_E"])
				if t == GOLD:
					if not _gold.has(nm): _gold[nm] = []
					_gold[nm].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(1.1, 1.6)), w + off))
				else:
					_put(nm, w + off, rng.randf() * TAU, rng.randf_range(1.1, 1.6))
		GRASS:
			var f := rng.randf()
			if f < 0.05:
				_put(_pick(["tree_single_A", "tree_single_B"]), w + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)), rng.randf() * TAU)
			elif f < 0.075:
				_put(_pick(["rock_single_A", "rock_single_C", "rock_single_E"]), w + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)), rng.randf() * TAU, 0.8)

# ---------------------------------------------------------------- bases
func _facing(from: Vector3, to: Vector3) -> float:
	var d := to - from
	var a := atan2(d.x, d.z)
	return roundf((a - PI / 6.0) / (PI / 3.0)) * (PI / 3.0) + PI / 6.0

func _building(kind: String, col: String, h: Vector2i, castle: Vector3) -> void:
	var file := "building_%s_%s" % [kind, col] if col != "" else "building_" + kind
	var w := h2w(h)
	var rot := _facing(w, castle) if w.distance_to(castle) > 0.1 else PI / 6.0
	_put(file, w, rot)
	tiles[h] = BLD

func _closest(cands: Array, target: Vector3) -> Vector2i:
	var best: Vector2i = cands[0]
	var bd := INF
	for c in cands:
		var d := h2w(c).distance_to(target)
		if d < bd:
			bd = d
			best = c
	return best

func _build_base(i: int) -> void:
	var col: String = COLORS[i]
	var c := base_hex[i]
	var cw := h2w(c)
	var o := cw.normalized()
	var s := Vector3(-o.z, 0, o.x)
	_building("castle", col, c, cw)
	var ring1 := ["home_A", "home_B", "well", "market", "tavern", "blacksmith"]
	for k in 6:
		_building(ring1[k], col, c + DIRS[k], cw)
	var ring2: Array = []
	for k in 6:
		ring2.append(c + DIRS[k] * 2)
		ring2.append(c + DIRS[k] + DIRS[(k + 1) % 6])
	var targets := [
		["lumbermill", cw + o * 12.0],
		["mine", cw + s * 10.0],
		["tower_A", cw - o * 10.0],
		["barracks", cw - o * 10.0 + s * 3.0],
		["archeryrange", cw - o * 10.0 - s * 3.0],
		["windmill", cw - s * 10.0 + o * 4.0],
	]
	for tg in targets:
		var hh := _closest(ring2, tg[1])
		ring2.erase(hh)
		_building(String(tg[0]), col, hh, cw)
		if tg[0] == "windmill":
			for g in 2:
				var gh := _closest(ring2, h2w(hh))
				ring2.erase(gh)
				_building("grain", "", gh, cw)
		if tg[0] == "lumbermill":
			var pw := h2w(hh) + (h2w(hh) - cw).normalized() * 1.25
			_put("resource_lumber", pw, rng.randf() * TAU)
			_put("wheelbarrow", pw + s * 0.45, rng.randf() * TAU)
		if tg[0] == "mine":
			var pw2 := h2w(hh) + (h2w(hh) - cw).normalized() * 1.25
			_put("resource_stone", pw2, rng.randf() * TAU)
			_put("crate_A_big", pw2 - o * 0.45, rng.randf() * TAU)
		if tg[0] == "barracks":
			var pw3 := h2w(hh) + (h2w(hh) - cw).normalized() * 1.2
			_put("weaponrack", pw3, _facing(pw3, cw))
			_put("target", pw3 + s * 0.5, _facing(pw3, cw))
	for extra in ["church", "home_A", "home_B"]:
		if ring2.is_empty(): break
		var eh: Vector2i = ring2[rng.randi_range(0, ring2.size() - 1)]
		ring2.erase(eh)
		_building(extra, col, eh, cw)
	# drapeaux et vie autour du château
	for k in 2:
		var fw := cw - o * 3.4 + s * (0.7 if k == 0 else -0.7)
		_put("flag_" + col, fw, 0.0)
	for k in 5:
		var a := rng.randf() * TAU
		var pw := cw + Vector3(cos(a), 0, sin(a)) * rng.randf_range(4.6, 5.6)
		if int(tiles.get(w2h(pw), WATER)) == GRASS:
			_put(_pick(["barrel", "crate_A_small", "sack", "crate_long_A", "bucket_water"]), pw, rng.randf() * TAU)

# ---------------------------------------------------------------- rendu
func mesh_of(name: String) -> Mesh:
	if _mesh_cache.has(name):
		return _mesh_cache[name]
	var ps: PackedScene = load("res://assets/hex/%s.gltf" % name)
	var mesh: Mesh = null
	if ps:
		var inst := ps.instantiate()
		var mis := inst.find_children("*", "MeshInstance3D", true, false)
		if inst is MeshInstance3D:
			mesh = (inst as MeshInstance3D).mesh
		elif mis.size() > 0:
			mesh = (mis[0] as MeshInstance3D).mesh
		inst.free()
	_mesh_cache[name] = mesh
	return mesh

func _mm(mesh: Mesh, xs: Array, shadows: bool, mat: Material = null) -> void:
	if mesh == null or xs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xs.size()
	for k in xs.size():
		mm.set_instance_transform(k, xs[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mat:
		mi.material_override = mat
	add_child(mi)

func _flush() -> void:
	for name in _deco.keys():
		var flat: bool = name.begins_with("hex_") or name.begins_with("water") or name == "building_grain"
		var mesh := mesh_of(name)
		var ov: Material = null
		# l'herbe KayKit est vert-jaune : on la ramène vers un vert prairie franc
		if mesh and (name == "hex_grass" or name.begins_with("hills_")) and mesh.surface_get_material(0) is StandardMaterial3D:
			var gm2: StandardMaterial3D = (mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
			gm2.albedo_color = Color(0.66, 0.97, 0.58)
			ov = gm2
		_mm(mesh, _deco[name], not flat, ov)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.78, 0.22)
	gm.metallic = 0.75
	gm.roughness = 0.3
	gm.emission_enabled = true
	gm.emission = Color(0.35, 0.25, 0.02)
	for name in _gold.keys():
		_mm(mesh_of(name), _gold[name], true, gm)

func _sea() -> void:
	var p := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	p.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.52, 0.72)
	m.roughness = 0.15
	m.metallic_specular = 0.8
	p.material_override = m
	p.position.y = -0.25
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	for k in 6:
		var cl := mesh_of("cloud_big" if k % 2 == 0 else "cloud_small")
		if cl == null: continue
		var ci := MeshInstance3D.new()
		ci.mesh = cl
		ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ci.position = Vector3(rng.randf_range(-40, 40), rng.randf_range(16, 19), rng.randf_range(-36, 36))
		ci.scale = Vector3.ONE * rng.randf_range(1.2, 1.8)
		ci.set_meta("v", rng.randf_range(0.25, 0.6))
		ci.add_to_group("cloud")
		add_child(ci)

func _process(dt: float) -> void:
	for c in get_tree().get_nodes_in_group("cloud"):
		var n3 := c as Node3D
		n3.position.x += float(n3.get_meta("v")) * dt
		if n3.position.x > 55.0:
			n3.position.x = -55.0
