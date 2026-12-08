class_name CamRig extends Node3D
## Caméra RTS tactile : glisser 1 doigt = déplacer (avec inertie), pincer 2 doigts = zoom.

var MIN_D := 6.0
var MAX_D := 55.0
var BOUND := 34.0
var NEAR_D := 16.0
var FAR_D := 52.0

var cam: Camera3D
var sun: DirectionalLight3D = null
var focus := Vector3.ZERO
var dist := 16.0
var target_dist := 16.0
var vel := Vector3.ZERO
var _touches := {}
var _pinch := 0.0
var _last_t := 0

func setup(focus_pos: Vector3) -> void:
	focus = focus_pos
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 300.0
	cam.near = 0.1
	add_child(cam)
	cam.current = true
	_apply()

func focus_on(p: Vector3) -> void:
	focus = Vector3(p.x, 0.0, p.z)
	vel = Vector3.ZERO
	_clamp()
	_apply()

func overview() -> void:
	target_dist = NEAR_D if target_dist > (NEAR_D + FAR_D) * 0.5 else FAR_D

func _clamp() -> void:
	var f2 := Vector2(focus.x, focus.z)
	if f2.length() > BOUND:
		f2 = f2.normalized() * BOUND
	focus = Vector3(f2.x, 0.0, f2.y)

func _apply() -> void:
	if cam == null:
		return
	var t := clampf((dist - MIN_D) / (MAX_D - MIN_D), 0.0, 1.0)
	var pitch := deg_to_rad(lerpf(42.0, 62.0, t))
	cam.position = focus + Vector3(0.0, sin(pitch), cos(pitch)) * dist
	cam.look_at(focus, Vector3.UP)

func _ground(sp: Vector2) -> Vector3:
	var o := cam.project_ray_origin(sp)
	var d := cam.project_ray_normal(sp)
	if absf(d.y) < 0.0001:
		return focus
	var k := -o.y / d.y
	return o + d * k

func _unhandled_input(e: InputEvent) -> void:
	if cam == null:
		return
	if e is InputEventScreenTouch:
		var st := e as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			vel = Vector3.ZERO
		else:
			_touches.erase(st.index)
		_pinch = 0.0
	elif e is InputEventScreenDrag:
		var sd := e as InputEventScreenDrag
		if not _touches.has(sd.index):
			_touches[sd.index] = sd.position - sd.relative
		if _touches.size() == 1:
			var prev: Vector2 = _touches[sd.index]
			var a := _ground(prev)
			var b := _ground(sd.position)
			var d := a - b
			d.y = 0.0
			focus += d
			_clamp()
			var now := Time.get_ticks_msec()
			var dt := maxf(float(now - _last_t) / 1000.0, 0.008)
			_last_t = now
			vel = vel.lerp(d / dt, 0.5) if dt < 0.1 else d / 0.016
			_touches[sd.index] = sd.position
			_apply()
		else:
			_touches[sd.index] = sd.position
			if _touches.size() == 2:
				var ks: Array = _touches.keys()
				var p0: Vector2 = _touches[ks[0]]
				var p1: Vector2 = _touches[ks[1]]
				var d2 := p0.distance_to(p1)
				if _pinch > 1.0 and d2 > 1.0:
					target_dist = clampf(target_dist * _pinch / d2, MIN_D, MAX_D)
					dist = target_dist
					_apply()
				_pinch = d2
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_dist = clampf(target_dist * 0.88, MIN_D, MAX_D)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_dist = clampf(target_dist * 1.12, MIN_D, MAX_D)

func _process(dt: float) -> void:
	if cam == null:
		return
	if _touches.is_empty() and vel.length() > 0.01:
		focus += vel * dt
		vel *= exp(-5.0 * dt)
		_clamp()
	elif _touches.size() == 1 and Time.get_ticks_msec() - _last_t > 120:
		vel = Vector3.ZERO
	dist = lerpf(dist, target_dist, 1.0 - exp(-8.0 * dt))
	_apply()
	if sun != null:
		sun.directional_shadow_max_distance = clampf(dist * 1.8, 25.0, 140.0)
