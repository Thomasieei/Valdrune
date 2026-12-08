class_name Hud extends CanvasLayer
## Interface : ressources (haut gauche), perfs + test (haut droite), barre des 5 icônes (bas), toast, écran de chargement.

signal add_units(delta: int)
signal overview_pressed

const UI := "res://assets/ui/%s.png"
var root: Control
var _icons := {}        # slot -> TextureRect
var _perf: Label
var _toast: PanelContainer
var _toast_lbl: Label
var _toast_tw: Tween
var _loading: ColorRect
var _load_bar: ProgressBar
var _load_lbl: Label

func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_resources()
	_build_perf()
	_build_bar()
	_build_toast()
	_build_loading()

# ---------------------------------------------------------------- styles
func _tex(name: String) -> Texture2D:
	return load(UI % name) as Texture2D

func _box(name: String, m := 14.0, pad := 10.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = _tex(name)
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.7
	sb.content_margin_bottom = pad * 0.7
	return sb

func _label(text: String, size := 22, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.07, 0.03))
	l.add_theme_constant_override("outline_size", maxi(4, size / 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(text: String, normal: String, pressed: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _box(normal))
	b.add_theme_stylebox_override("hover", _box(normal))
	b.add_theme_stylebox_override("pressed", _box(pressed))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color(1, 0.95, 0.85))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.85, 0.5))
	b.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.85))
	b.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.03))
	b.add_theme_constant_override("outline_size", 5)
	return b

func _icon_rect(slot: String, px: float, tex: Texture2D) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = tex
	_icons[slot] = tr
	return tr

# ---------------------------------------------------------------- blocs
func _build_resources() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("panel_brown", 14.0, 12.0))
	p.position = Vector2(12, 10)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	var res := [["bois", "032_Wood_Log_Stack", "200"], ["nourriture", "", "200"], ["pierre", "028_Stone_Chunks_Large", "100"], ["or", "063_Copper_Bars", "100"], ["pieces", "", "50"]]
	for r in res:
		var e := HBoxContainer.new()
		e.add_theme_constant_override("separation", 4)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t: Texture2D = null
		if String(r[1]) != "":
			t = _tex(String(r[1]))
		var ic := _icon_rect(String(r[0]), 40.0, t)
		if r[0] == "or":
			ic.modulate = Color(1.35, 1.1, 0.35)
		e.add_child(ic)
		e.add_child(_label(String(r[2]), 22))
		hb.add_child(e)

func _build_perf() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("panel_brown", 14.0, 10.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.offset_left = -350.0
	p.offset_right = -12.0
	p.offset_top = 10.0
	p.offset_bottom = 150.0
	root.add_child(p)
	_perf = _label("60 i/s · 800 unités", 20)
	_perf.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_perf.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.add_child(_perf)
	# boutons à positions fixes (tests automatisés) : centres à x = W-290, W-180, W-70 ; y = 112
	var defs := [["−200", -290.0, -200], ["+200", -180.0, 200], ["Vue", -70.0, 0]]
	for d in defs:
		var b := _button(String(d[0]), "buttonLong_brown", "buttonLong_brown_pressed")
		b.anchor_left = 1.0
		b.anchor_right = 1.0
		var cx: float = d[1]
		b.offset_left = cx - 48.0
		b.offset_right = cx + 48.0
		b.offset_top = 112.0 - 28.0
		b.offset_bottom = 112.0 + 28.0
		var delta: int = d[2]
		if delta == 0:
			b.pressed.connect(func() -> void: overview_pressed.emit())
		else:
			b.pressed.connect(func() -> void: add_units.emit(delta))
			unit_buttons.append(b)
		root.add_child(b)

func _build_bar() -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.anchor_left = 0.5
	hb.anchor_right = 0.5
	hb.anchor_top = 1.0
	hb.anchor_bottom = 1.0
	var w := 5.0 * 118.0 + 4.0 * 12.0
	hb.offset_left = -w * 0.5
	hb.offset_right = w * 0.5
	hb.offset_top = -130.0
	hb.offset_bottom = -12.0
	root.add_child(hb)
	var items := [["village", "Village", ""], ["armee", "Armée", "013_sword_1handed"], ["peuple", "Peuple", ""], ["savoir", "Savoir", "012_spellbook_open"], ["carte", "Carte", ""]]
	for it in items:
		var b := _button("", "buttonSquare_beige", "buttonSquare_beige_pressed")
		b.custom_minimum_size = Vector2(118, 118)
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 0)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(vb)
		var t: Texture2D = null
		if String(it[2]) != "":
			t = _tex(String(it[2]))
		var ic := _icon_rect(String(it[0]), 64.0, t)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(ic)
		var l := _label(String(it[1]), 19, Color(1, 0.96, 0.86))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(l)
		var nm: String = it[1]
		b.pressed.connect(func() -> void: toast("Bientôt : " + nm + " (phase 2)"))
		hb.add_child(b)

func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", _box("panel_brown", 14.0, 14.0))
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_left = -260.0
	_toast.offset_right = 260.0
	_toast.offset_top = -210.0
	_toast.offset_bottom = -150.0
	_toast.modulate.a = 0.0
	root.add_child(_toast)
	_toast_lbl = _label("", 22)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.add_child(_toast_lbl)

func _build_loading() -> void:
	_loading = ColorRect.new()
	_loading.color = Color(0.06, 0.07, 0.1)
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(_loading)
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.anchor_left = 0.5
	vb.anchor_right = 0.5
	vb.anchor_top = 0.5
	vb.anchor_bottom = 0.5
	vb.offset_left = -320.0
	vb.offset_right = 320.0
	vb.offset_top = -140.0
	vb.offset_bottom = 140.0
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 18)
	_loading.add_child(vb)
	var title := _label("ROYAUMES", 72, Color(1.0, 0.82, 0.3))
	title.add_theme_constant_override("outline_size", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	_load_lbl = _label("Préparation du royaume…", 24, Color(0.92, 0.88, 0.8))
	_load_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_load_lbl)
	_load_bar = ProgressBar.new()
	_load_bar.custom_minimum_size = Vector2(520, 26)
	_load_bar.show_percentage = false
	_load_bar.min_value = 0.0
	_load_bar.max_value = 1.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.16, 0.13, 0.1)
	bg.set_corner_radius_all(8)
	bg.border_color = Color(0.55, 0.42, 0.22)
	bg.set_border_width_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.95, 0.72, 0.25)
	fg.set_corner_radius_all(8)
	_load_bar.add_theme_stylebox_override("background", bg)
	_load_bar.add_theme_stylebox_override("fill", fg)
	_load_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(_load_bar)

# ---------------------------------------------------------------- API
func set_loading(p: float, text: String) -> void:
	if _loading == null:
		return
	_loading.visible = true
	_load_bar.value = clampf(p, 0.0, 1.0)
	if text != "":
		_load_lbl.text = text

func hide_loading() -> void:
	if _loading == null or not _loading.visible:
		return
	var tw := create_tween()
	tw.tween_property(_loading, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func() -> void: _loading.visible = false)

var unit_buttons: Array[Button] = []

func hide_unit_buttons() -> void:
	for b in unit_buttons:
		b.visible = false

func set_info(text: String) -> void:
	if _perf:
		_perf.text = text

func set_perf(fps: int, units: int, shown: int) -> void:
	if _perf:
		_perf.text = "%d i/s · %d unités (%d à l'écran)" % [fps, units, shown]

func toast(msg: String) -> void:
	_toast_lbl.text = msg
	if _toast_tw and _toast_tw.is_valid():
		_toast_tw.kill()
	_toast.modulate.a = 1.0
	_toast_tw = create_tween()
	_toast_tw.tween_interval(1.8)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.5)

func set_icon(slot: String, tex: Texture2D) -> void:
	if _icons.has(slot):
		(_icons[slot] as TextureRect).texture = tex

func icon3d(node: Node3D, yaw := 0.7, pitch := -0.45) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 160)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	w.add_child(node)
	var aabb := AABB()
	var first := true
	var vis: Array = node.find_children("*", "VisualInstance3D", true, false)
	if node is VisualInstance3D:
		vis.append(node)
	for v in vis:
		var vi := v as VisualInstance3D
		var bb: AABB = vi.global_transform * vi.get_aabb()
		if first:
			aabb = bb
			first = false
		else:
			aabb = aabb.merge(bb)
	if first:
		aabb = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var c := aabb.get_center()
	var r := maxf(aabb.size.length() * 0.5, 0.05)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = r * 2.05
	cam.near = 0.01
	cam.far = r * 10.0
	w.add_child(cam)
	cam.position = c + Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3(0.0, 0.0, r * 4.0)
	cam.look_at(c, Vector3.UP)
	cam.current = true
	var l := DirectionalLight3D.new()
	l.rotation = Vector3(-0.9, 0.6, 0.0)
	l.light_energy = 1.1
	w.add_child(l)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.65
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	return vp.get_texture()
