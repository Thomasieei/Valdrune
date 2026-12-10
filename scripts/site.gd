class_name Site extends Node3D
## Chantier : le bâtiment apparaît pièce par pièce (du sol vers le toit) au rythme du travail des villageois.

signal finished(site: Site)

var kind := ""
var label := ""
var work_needed := 30.0
var work := 0.0
var done := false
var radius := 3.0
var footprint := Rect2()
var pieces: Array[MeshInstance3D] = []
var _bar_px := -1
var shown := 0
var props: Array[Node3D] = []
var pad: MeshInstance3D
var bar: Sprite3D
var bar_img: Image
var bar_tex: ImageTexture

func build_from(items: Array, world: Node, center: Vector3) -> void:
	## items = [[chemin, Transform3D monde], …]
	global_position = center
	var list := []
	for it in items:
		var m: Mesh = it[0] if it[0] is Mesh else world.mesh(String(it[0]))
		if m == null:
			continue
		var xf: Transform3D = it[1]
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.transform = Transform3D(xf.basis, xf.origin - center)
		mi.visible = false
		if it.size() > 2:
			mi.set_meta("seg", int(it[2]))
		add_child(mi)
		# ordre : étage (par tranche de 1,5 m), toit en dernier, puis distance au centre
		var is_roof := (it[0] is String) and (String(it[0]).contains("Roof") or String(it[0]).contains("Chimney"))
		var key := (100.0 if is_roof else floorf(mi.position.y / 1.5) * 10.0) + Vector2(mi.position.x, mi.position.z).length() * 0.01
		list.append([key, mi])
	list.sort_custom(func(a, b): return a[0] < b[0])
	for e in list:
		pieces.append(e[1])
	# sol de chantier et matériaux
	var dirt := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = footprint.size + Vector2(1.6, 1.6)
	dirt.mesh = pm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.5, 0.38, 0.25)
	dm.roughness = 1.0
	dirt.material_override = dm
	dirt.position = Vector3(footprint.get_center().x - center.x, 0.015, footprint.get_center().y - center.z)
	add_child(dirt)
	pad = dirt
	var stuff := [["res://assets/q/props/Crate_Wooden.gltf", Vector3(1, 0, 0)], ["res://assets/q/props/Barrel.gltf", Vector3(1, 0, 0.9)], ["res://assets/q/village/Prop_Wagon.gltf", Vector3(0, 0, 1)]]
	for k in stuff.size():
		var s := MeshInstance3D.new()
		s.mesh = world.mesh(String(stuff[k][0]))
		var side: Vector3 = stuff[k][1]
		s.position = Vector3((footprint.size.x * 0.5 + 1.4) * side.x, 0, (footprint.size.y * 0.5 + 1.6) * side.z) + Vector3(0, 0, -0.8 + k * 0.6) * side.x
		s.rotation.y = 0.4 * k
		add_child(s)
		props.append(s)
	radius = maxf(footprint.size.x, footprint.size.y) * 0.5
	# barre de progression au-dessus du chantier
	bar = Sprite3D.new()
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bar.no_depth_test = true
	bar.render_priority = 9
	bar.pixel_size = 0.02
	bar.position = Vector3(0, 7.5, 0)
	bar_img = Image.create(160, 22, false, Image.FORMAT_RGBA8)
	bar_tex = ImageTexture.create_from_image(bar_img)
	bar.texture = bar_tex
	add_child(bar)
	_refresh()

func add_work(dt: float) -> void:
	if done:
		return
	work += dt
	_refresh()
	if work >= work_needed:
		done = true
		for p in pieces:
			p.visible = true
		for s in props:
			s.queue_free()
		props.clear()
		bar.visible = false
		finished.emit(self)
		if not kind in ["mur", "palissade"]:
			call_deferred("_merge")

## Bâtiment terminé : toutes ses pièces fusionnées en un seul maillage (une poignée d'appels de dessin au lieu de dizaines).
func _merge() -> void:
	var groups := {}
	for p in pieces:
		if not is_instance_valid(p) or not p.visible or p.mesh == null:
			continue
		var xf := p.transform
		for i in p.mesh.get_surface_count():
			var mat: Material = p.get_surface_override_material(i)
			if mat == null:
				mat = p.mesh.surface_get_material(i)
			if not groups.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[mat] = st
			(groups[mat] as SurfaceTool).append_from(p.mesh, i, xf)
	if groups.is_empty():
		return
	var am := ArrayMesh.new()
	for mat in groups.keys():
		var st: SurfaceTool = groups[mat]
		st.set_material(mat)
		st.commit(am)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	add_child(mi)
	for p in pieces:
		if is_instance_valid(p):
			p.queue_free()
	pieces.clear()
	pieces.append(mi)

func progress() -> float:
	return clampf(work / work_needed, 0.0, 1.0)

func _refresh() -> void:
	var target := int(round(progress() * pieces.size()))
	while shown < target:
		var p := pieces[shown]
		p.visible = true
		p.scale = Vector3(1, 0.05, 1)
		var tw := create_tween()
		tw.tween_property(p, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		shown += 1
	# dessin de la barre : seulement quand elle avance d'un pixel (éviter un envoi de texture à chaque image)
	var px := int(154 * progress())
	if px == _bar_px:
		return
	_bar_px = px
	bar_img.fill(Color(0, 0, 0, 0))
	bar_img.fill_rect(Rect2i(0, 0, 160, 22), Color(0.97, 0.78, 0.33))
	bar_img.fill_rect(Rect2i(3, 3, 154, 16), Color(0.1, 0.11, 0.18))
	bar_img.fill_rect(Rect2i(3, 3, int(154 * progress()), 16), Color(0.35, 0.85, 0.35))
	bar_tex.update(bar_img)
