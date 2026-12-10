class_name Unit extends Node3D
## Combattant (soldat du joueur ou bandit) : déplacement, combat au corps à corps, points de vie, mort.

var world: Node
var model: Node3D
var team := 0              # 0 = royaume, 1 = bandits
var kind := "piquier"
var nom := ""
var hp := 100.0
var hp_max := 100.0
var atk := 10.0
var reach := 1.5
var speed := 2.2
var aggro := 9.0
var engage := false       # ordre d'attaque : poursuit le combat jusqu'au dernier ennemi proche
var target: Unit = null
var _seek_t := 0.0
var _sep := Vector3.ZERO
var _sep_t := 0.0
var move_to = null         # Vector3 ou null
var path: Array[Vector3] = []
var home_pos := Vector3.ZERO
var dead := false
var cur_anim := ""
var atk_t := 0.0
var bar: Sprite3D
var bar_img: Image
var bar_tex: ImageTexture
var ring: MeshInstance3D

func setup(w: Node, m: Node3D, t: int, k: String, stats: Dictionary) -> void:
	world = w
	model = m
	team = t
	kind = k
	add_child(m)
	hp_max = float(stats.get("hp", 100.0))
	hp = hp_max
	atk = float(stats.get("atk", 10.0))
	reach = float(stats.get("reach", 1.5))
	speed = float(stats.get("speed", 2.2))
	bar = Sprite3D.new()
	bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bar.no_depth_test = true
	bar.render_priority = 8
	bar.pixel_size = 0.012
	bar.position = Vector3(0, 2.25, 0)
	bar_img = Image.create(64, 9, false, Image.FORMAT_RGBA8)
	bar_tex = ImageTexture.create_from_image(bar_img)
	bar.texture = bar_tex
	bar.visible = false
	add_child(bar)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42; tm.outer_radius = 0.54; tm.rings = 20; tm.ring_segments = 5
	ring.mesh = tm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.82, 0.25) if t == 0 else Color(1.0, 0.25, 0.2)
	ring.material_override = sm
	ring.scale = Vector3(1, 0.15, 1)
	ring.position.y = 0.04
	ring.visible = false
	add_child(ring)

func anim(n: String) -> void:
	if n == cur_anim:
		return
	cur_anim = n
	world.play_anim(model, n)

func set_selected(on: bool) -> void:
	ring.visible = on

func order_move(p: Vector3) -> void:
	target = null
	engage = false
	move_to = p
	path = world.route(global_position, p)

func order_attack(u: Unit) -> void:
	target = u
	engage = true
	move_to = null
	path.clear()

func _process(dt: float) -> void:
	if dead:
		return
	# cible automatique : l'ennemi le plus proche à portée de vue
	if target != null and not is_instance_valid(target):
		target = null
	_seek_t -= dt
	if (target == null or target.dead) and move_to == null and _seek_t <= 0.0:
		_seek_t = 0.3 + randf() * 0.1
		target = world.nearest_enemy(self, 25.0 if engage else aggro)
		if target == null:
			engage = false
	if (target == null or target.dead) and move_to == null and team == 1 and global_position.distance_to(home_pos) > 1.5:
		_walk_to(home_pos, dt)
		return
	if target != null and target.dead:
		target = null
	if target != null:
		var d := target.global_position - global_position
		d.y = 0
		# les bandits ne poursuivent pas loin de leur camp
		if team == 1 and global_position.distance_to(home_pos) > 16.0:
			target = null
			return
		if d.length() > reach:
			_walk_to(target.global_position, dt)
		else:
			_face(target.global_position, dt)
			anim("Sword_Regular_Combo" if kind != "piquier" else "Sword_Regular_A")
			atk_t += dt
			if atk_t >= 1.15:
				atk_t = 0.0
				target.hit(atk * randf_range(0.8, 1.2), self)
		return
	if move_to != null:
		if _walk_path(dt):
			move_to = null
		return
	atk_t = 0.0
	anim("Idle_Loop")

func _walk_to(p: Vector3, dt: float) -> void:
	var d := p - global_position
	d.y = 0
	_sep_t -= dt
	if _sep_t <= 0.0:
		_sep_t = 0.15
		_sep = world.separation(self)
	var sep: Vector3 = _sep
	var v := d.normalized() * speed + sep
	global_position += v * dt
	_face(global_position + d, dt)
	anim("Walk_Loop" if speed < 2.5 else "Jog_Fwd_Loop")

func _walk_path(dt: float) -> bool:
	if path.is_empty():
		return true
	var p: Vector3 = path[0]
	var d := p - global_position
	d.y = 0
	if d.length() < 0.35:
		path.remove_at(0)
		return path.is_empty()
	_walk_to(p, dt)
	return false

func _face(p: Vector3, dt: float) -> void:
	var d := p - global_position
	if d.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 1.0 - exp(-10.0 * dt))

func hit(dmg: float, from: Unit) -> void:
	if dead:
		return
	hp -= dmg
	world.float_damage(self, int(round(dmg)))
	if target == null and from != null and is_instance_valid(from) and not from.dead:
		target = from
	_draw_bar()
	if hp <= 0.0:
		die()

func _draw_bar() -> void:
	bar.visible = true
	bar_img.fill(Color(0.05, 0.05, 0.08, 0.9))
	var w := int(62.0 * clampf(hp / hp_max, 0.0, 1.0))
	var col := Color(0.35, 0.85, 0.35) if team == 0 else Color(0.9, 0.25, 0.2)
	bar_img.fill_rect(Rect2i(1, 1, w, 7), col)
	bar_tex.update(bar_img)

func die() -> void:
	dead = true
	ring.visible = false
	bar.visible = false
	cur_anim = ""
	world.play_anim(model, "Death01")
	world.unit_died(self)
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(self, "position:y", -1.2, 1.5)
	tw.tween_callback(queue_free)
