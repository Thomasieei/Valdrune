class_name Villager extends Node3D
## Villageois autonome : marche, coupe du bois, construit, cultive. Reçoit des ordres du joueur.

enum { IDLE, WALK, CHOP, CARRY, BUILD, FARM, MINE, REST }
const TASK_NAMES := {"": "Libre", "chop": "Bûcheron", "build": "Bâtisseur", "farm": "Fermier", "mine": "Mineur", "move": "En route", "home": "Rentre chez lui", "recrue": "Part à la caserne"}

var world: Node            # village.gd
var model: Node3D
var ap: AnimationPlayer
var nom := ""
var male := true
var bourse := 0
var logement := "—"
var home = null            # Dictionary de la maison (voir village.gd)
var humeur := 70
var pref := "chop"         # métier préféré (liberté de choix)
var envie := "maison"      # envie actuelle
var paye_hier := 0
var task := ""             # chop / build / farm / move / ""
var ordered := false       # tâche donnée par le joueur (sinon autonome)
var state := IDLE
var target = null          # Dictionary (arbre), Site, Vector3
var path: Array[Vector3] = []
var carry := 0
var work_t := 0.0
var speed := 1.5
var cur_anim := ""
var axe: Node3D
var badge: Sprite3D
var pick: Node3D
var think_t := 0.0

func setup(w: Node, m: Node3D, n: String, is_male: bool) -> void:
	world = w
	model = m
	nom = n
	male = is_male
	add_child(m)
	ap = m.get_meta("ap")
	think_t = randf() * 2.0
	# hache dans la main droite (visible seulement en coupe)
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.size() > 0:
		var sk: Skeleton3D = sks[0]
		var ba := BoneAttachment3D.new()
		ba.bone_name = "hand_r"
		sk.add_child(ba)
		axe = Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = world.mesh("res://assets/q/props/Axe_Bronze.gltf")
		mi.transform = Transform3D(Basis.from_euler(Vector3(PI / 2, 0, PI / 2)), Vector3(0, 0.1, 0.02))
		axe.add_child(mi)
		ba.add_child(axe)
		axe.visible = false
		pick = Node3D.new()
		var pm := MeshInstance3D.new()
		pm.mesh = world.mesh("res://assets/q/props/Pickaxe_Bronze.gltf")
		pm.transform = Transform3D(Basis.from_euler(Vector3(PI / 2, 0, 0)), Vector3(0, 0.1, 0.02))
		pick.add_child(pm)
		ba.add_child(pick)
		pick.visible = false
	badge = Sprite3D.new()
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.pixel_size = 0.0045
	badge.position = Vector3(0, 2.35, 0)
	badge.no_depth_test = true
	badge.render_priority = 10
	badge.visible = false
	add_child(badge)

func anim(n: String) -> void:
	if n == cur_anim:
		return
	cur_anim = n
	world.play_anim(model, n)

func job_label() -> String:
	return String(TASK_NAMES.get(task, "Libre"))

func salaire() -> int:
	match task:
		"build":
			return 9
		"chop", "farm":
			return 8
		"mine":
			return 9
	return 0

func humeur_txt() -> String:
	if humeur >= 75:
		return "Heureux"
	if humeur >= 50:
		return "Content"
	if humeur >= 25:
		return "Inquiet"
	return "Malheureux"

# ---------------------------------------------------------------- ordres
func order(kind: String, tgt, by_player := true) -> void:
	task = kind
	target = tgt
	ordered = by_player
	carry = 0 if kind != "chop" else carry
	axe.visible = kind == "chop"
	if pick:
		pick.visible = false
	match kind:
		"chop":
			_go(tgt["pos"], 1.15)
		"build":
			_go((tgt as Node3D).global_position, (tgt as Site).radius + 0.6)
		"farm":
			_go(tgt, 0.2)
		"mine":
			_go(tgt, 1.6)
		"move", "home", "recrue":
			_go(tgt, 0.1)
	_update_badge()

func _update_badge() -> void:
	var tex: Texture2D = world.task_icon(task)
	badge.texture = tex
	if tex:
		badge.pixel_size = 0.6 / maxf(float(tex.get_width()), 1.0)
	badge.visible = tex != null and (world.selected == self or ordered)

func _go(dest: Vector3, stop: float) -> void:
	var to := dest
	var d := to - global_position
	d.y = 0
	if d.length() > stop:
		to = dest - d.normalized() * stop
	else:
		to = global_position
	path = world.route(global_position, to)
	state = WALK

# ---------------------------------------------------------------- boucle
func _process(dt: float) -> void:
	# la nuit, chacun rentre chez soi ; au matin, la journée reprend
	if task != "recrue":
		if world.is_night():
			if task != "home" and home != null:
				carry = 0
				axe.visible = false
				order("home", world.home_door(home), false)
		elif task == "home":
			task = ""
			state = IDLE
			think_t = randf() * 2.0
	match state:
		REST:
			anim("Idle_Talking_Loop" if int(nom.length()) % 2 == 0 else "Idle_Loop")
		WALK:
			_walk(dt)
		IDLE:
			anim("Idle_Loop")
			think_t -= dt
			if think_t <= 0:
				think_t = 1.5
				if task == "" or task == "move":
					world.auto_task(self)
		CHOP:
			anim("TreeChopping_Loop")
			_face(target["pos"])
			work_t += dt
			if work_t >= 1.2:
				work_t = 0.0
				var got: int = world.chop_tree(target, 2)
				carry += got
				if got == 0 or carry >= 10:
					state = CARRY
					axe.visible = false
					path = world.route(global_position, world.stock_point())
					if got == 0:
						target = null
		CARRY:
			anim("Walk_Carry_Loop")
			if _step(dt, speed * 0.8):
				world.deposit("bois", carry)
				carry = 0
				if target == null or int(target["wood"]) <= 0:
					target = world.nearest_tree(global_position)
				if target == null:
					task = ""
					state = IDLE
				else:
					order("chop", target, ordered)
		BUILD:
			var site: Site = target
			if site == null or not is_instance_valid(site) or site.done:
				task = ""
				ordered = false
				state = IDLE
				_update_badge()
				return
			anim("Fixing_Kneeling")
			_face(site.global_position)
			site.add_work(dt)
		MINE:
			anim("TreeChopping_Loop")
			_face(target)
			work_t += dt
			if work_t >= 3.0:
				work_t = 0.0
				world.mine_gold(self, 2)
		FARM:
			anim(["Farm_Harvest", "Farm_Watering", "Farm_PlantSeed"][int(nom.length()) % 3])
			work_t += dt
			if work_t >= 4.0:
				work_t = 0.0
				world.deposit("nourriture", 3)

func _walk(dt: float) -> void:
	anim("Walk_Loop")
	if _step(dt, speed):
		match task:
			"chop":
				if target == null or int(target["wood"]) <= 0:
					target = world.nearest_tree(global_position)
					if target == null:
						task = ""
						state = IDLE
						return
					order("chop", target, ordered)
					return
				state = CHOP
				axe.visible = true
				work_t = 0.0
			"build":
				state = BUILD
			"farm":
				state = FARM
				work_t = 0.0
			"mine":
				state = MINE
				work_t = 0.0
				pick.visible = true
			"recrue":
				world.enlist(self)
			"home":
				state = REST
			_:
				task = ""
				ordered = false
				state = IDLE
				_update_badge()

func _step(dt: float, sp: float) -> bool:
	## Avance le long du chemin ; vrai quand arrivé.
	if path.is_empty():
		return true
	var p: Vector3 = path[0]
	var d := p - global_position
	d.y = 0
	var L := d.length()
	if L < 0.15:
		path.remove_at(0)
		return path.is_empty()
	var mv := minf(sp * dt, L)
	global_position += d / L * mv
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 1.0 - exp(-8.0 * dt))
	return false

func _face(p: Vector3) -> void:
	var d := p - global_position
	rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 0.2)
