extends Node3D
## Royaumes — phase 1 : carte hexagonale, 4 royaumes, test de charge des armées.

var map: HexMap
var rig: CamRig
var army: Army
var hud: Hud
var sun: DirectionalLight3D
var perf_t := 0.0

func _ready() -> void:
	_env()
	hud = Hud.new()
	add_child(hud)
	get_viewport().disable_3d = true
	hud.set_loading(0.02, "Génération du monde…")
	await get_tree().process_frame
	map = HexMap.new()
	add_child(map)
	map.build(7)
	rig = CamRig.new()
	add_child(rig)
	rig.setup(map.base_pos(0) * 0.62)
	rig.sun = sun
	army = Army.new()
	army.map = map
	army.cam = rig.cam
	add_child(army)
	hud.set_loading(0.1, "Préparation des armées…")
	await army.bake(func(p: float, txt: String) -> void: hud.set_loading(0.1 + p * 0.85, txt))
	army.spawn(800)
	_icons()
	hud.add_units.connect(_on_add_units)
	hud.overview_pressed.connect(rig.overview)
	get_viewport().disable_3d = false
	hud.hide_loading()

func _env() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.55, 0.88)
	sm.sky_horizon_color = Color(0.78, 0.86, 0.95)
	sm.ground_horizon_color = Color(0.72, 0.8, 0.88)
	sm.ground_bottom_color = Color(0.25, 0.42, 0.55)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.84, 0.93)
	env.fog_density = 0.0035
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_blur = 1.5
	add_child(sun)

func _icons() -> void:
	var home := MeshInstance3D.new()
	home.mesh = map.mesh_of("building_home_A_blue")
	hud.set_icon("village", hud.icon3d(home))
	var flag := MeshInstance3D.new()
	flag.mesh = map.mesh_of("flag_blue")
	hud.set_icon("carte", hud.icon3d(flag, 0.5, -0.2))
	var grain := MeshInstance3D.new()
	grain.mesh = map.mesh_of("building_grain")
	hud.set_icon("nourriture", hud.icon3d(grain, 0.6, -0.6))
	if army.meshes.size() > 0:
		var kn := MeshInstance3D.new()
		kn.mesh = army.meshes[0][Army.NF - 1][0]
		hud.set_icon("peuple", hud.icon3d(kn, 0.4, -0.15))
	var coin := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5; cm.bottom_radius = 0.5; cm.height = 0.12
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.8, 0.25); gm.metallic = 0.8; gm.roughness = 0.3
	cm.material = gm
	coin.mesh = cm
	coin.rotation_degrees = Vector3(70, 0, 0)
	hud.set_icon("pieces", hud.icon3d(coin, 0.3, -0.3))

func _on_add_units(d: int) -> void:
	army.spawn(clampi(army.n + d, 200, 2000))
	hud.toast("%d soldats sur la carte" % army.n)

func _process(dt: float) -> void:
	if army == null:
		return
	perf_t += dt
	if perf_t > 0.5:
		perf_t = 0.0
		var fps := int(Engine.get_frames_per_second())
		hud.set_perf(fps, army.n, army.shown)
		print("PERF fps=%d unites=%d visibles=%d dist=%.1f" % [fps, army.n, army.shown, rig.dist])
