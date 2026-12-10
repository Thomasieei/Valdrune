class_name Hud extends CanvasLayer
## Interface : ressources (haut gauche), perfs + test (haut droite), barre des 5 icônes (bas), toast, écran de chargement.

signal add_units(delta: int)
signal overview_pressed
signal bar_pressed(slot: String)
signal build_pick(kind: String)
signal place_ok
signal place_cancel
signal card_closed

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
	_build_card()
	_build_place()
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

# ---------------------------------------------------------------- style « médaillon »
const GOLD := Color(0.97, 0.78, 0.33)
const NAVY := Color(0.11, 0.13, 0.22)

func _flat(bg: Color, radius: int, border := 0, bcol := GOLD, shadow := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = bcol
	sb.anti_aliasing = true
	if shadow > 0:
		sb.shadow_size = shadow
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_offset = Vector2(0, 4)
	return sb

func _medallion(slot: String, title: String, d: float, icon_px: float) -> Button:
	## Bouton rond doré avec icône 3D qui déborde et ruban rouge sous le médaillon.
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(d, d)
	b.pivot_offset = Vector2(d, d) * 0.5
	var n := _flat(NAVY, int(d * 0.5), 5, GOLD, 10)
	var inner := _flat(Color(0.2, 0.25, 0.42), int(d * 0.5), 5, Color(1.0, 0.9, 0.55), 14)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)
	b.add_theme_stylebox_override("pressed", inner)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# halo intérieur
	var halo := Panel.new()
	halo.add_theme_stylebox_override("panel", _flat(Color(0.3, 0.38, 0.62, 0.55), int(d * 0.38)))
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.position = Vector2(d * 0.12, d * 0.1)
	halo.size = Vector2(d * 0.76, d * 0.6)
	b.add_child(halo)
	var ic := _icon_rect(slot, icon_px, null)
	ic.position = Vector2((d - icon_px) * 0.5, (d - icon_px) * 0.5 - d * 0.12)
	ic.size = Vector2(icon_px, icon_px)
	b.add_child(ic)
	if title != "":
		var rib := PanelContainer.new()
		var rs := _flat(Color(0.62, 0.14, 0.1), 9, 3, GOLD, 6)
		rs.content_margin_left = 10; rs.content_margin_right = 10; rs.content_margin_top = 1; rs.content_margin_bottom = 2
		rib.add_theme_stylebox_override("panel", rs)
		rib.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _label(title, int(d * 0.16), Color(1, 0.97, 0.88))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rib.add_child(l)
		b.add_child(rib)
		rib.position = Vector2(-d * 0.08, d * 0.74)
		rib.custom_minimum_size = Vector2(d * 1.16, 0)
	b.button_down.connect(_squash.bind(b, true))
	b.button_up.connect(_squash.bind(b, false))
	return b

func _squash(b: Control, down: bool) -> void:
	var t := create_tween()
	if down:
		t.tween_property(b, "scale", Vector2(0.9, 0.9), 0.07)
	else:
		t.tween_property(b, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# ---------------------------------------------------------------- blocs
func _build_resources() -> void:
	var p := PanelContainer.new()
	var ps := _flat(Color(0.07, 0.08, 0.13, 0.82), 26, 3, Color(0.86, 0.66, 0.3), 8)
	ps.content_margin_left = 16; ps.content_margin_right = 20; ps.content_margin_top = 4; ps.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", ps)
	p.position = Vector2(14, 10)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 22)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	for r in [["bois", "200"], ["nourriture", "200"], ["pierre", "100"], ["or", "100"], ["pieces", "50"]]:
		var e := HBoxContainer.new()
		e.add_theme_constant_override("separation", 2)
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		e.add_child(_icon_rect(String(r[0]), 50.0, null))
		var l := _label(String(r[1]), 26, Color(1, 0.96, 0.86))
		l.add_theme_constant_override("outline_size", 7)
		e.add_child(l)
		_res_lbl[String(r[0])] = l
		hb.add_child(e)

func _build_perf() -> void:
	_perf = _label("", 15, Color(1, 1, 1, 0.7))
	_perf.anchor_left = 1.0
	_perf.anchor_right = 1.0
	_perf.offset_left = -200.0
	_perf.offset_right = -14.0
	_perf.offset_top = 8.0
	_perf.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_perf)
	# bouton Vue : médaillon centré en (W-70, 112) pour les tests automatisés
	var b := _medallion("vue", "Vue", 92.0, 70.0)
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -70.0 - 46.0
	b.offset_right = -70.0 + 46.0
	b.offset_top = 112.0 - 56.0
	b.offset_bottom = 112.0 + 36.0
	b.pressed.connect(func() -> void: overview_pressed.emit())
	root.add_child(b)

func _build_bar() -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 30)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.anchor_left = 0.5
	hb.anchor_right = 0.5
	hb.anchor_top = 1.0
	hb.anchor_bottom = 1.0
	var d := 118.0
	var w := 5.0 * d + 4.0 * 30.0
	hb.offset_left = -w * 0.5
	hb.offset_right = w * 0.5
	hb.offset_top = -d - 34.0
	hb.offset_bottom = -34.0
	root.add_child(hb)
	for it in [["village", "Village"], ["armee", "Armée"], ["peuple", "Peuple"], ["savoir", "Savoir"], ["carte", "Conquête"]]:
		var b := _medallion(String(it[0]), String(it[1]), d, 104.0)
		var nm: String = it[1]
		var sl: String = it[0]
		b.pressed.connect(func() -> void: bar_pressed.emit(sl))
		hb.add_child(b)

func _build_toast() -> void:
	_toast = PanelContainer.new()
	var tsb := _flat(Color(0.07, 0.08, 0.13, 0.9), 18, 3, GOLD, 8)
	tsb.content_margin_left = 16; tsb.content_margin_right = 16; tsb.content_margin_top = 8; tsb.content_margin_bottom = 8
	_toast.add_theme_stylebox_override("panel", tsb)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_left = -260.0
	_toast.offset_right = 260.0
	_toast.offset_top = -240.0
	_toast.offset_bottom = -184.0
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

var _clock: Label

func set_clock(text: String) -> void:
	if _clock == null:
		_clock = _label("", 24, Color(1, 0.92, 0.7))
		_clock.add_theme_constant_override("outline_size", 7)
		_clock.position = Vector2(790, 22)
		root.add_child(_clock)
	_clock.text = text

func set_res_text(slot: String, text: String) -> void:
	if _res_lbl.has(slot):
		(_res_lbl[slot] as Label).text = text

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

# ---------------------------------------------------------------- jeu : ressources, menu de construction, fiche, pose
var _res_lbl := {}
var _menu: PanelContainer
var _card: PanelContainer
var _card_lbl: Label
var _card_title: Label
var _place: Control

func set_res(slot: String, v: int) -> void:
	if _res_lbl.has(slot):
		var l: Label = _res_lbl[slot]
		var old := int(l.text) if l.text.is_valid_int() else v
		l.text = str(v)
		if v != old:
			l.add_theme_color_override("font_color", Color(0.55, 1.0, 0.5) if v > old else Color(1.0, 0.5, 0.45))
			var tw := create_tween()
			tw.tween_interval(0.6)
			tw.tween_callback(func() -> void: l.add_theme_color_override("font_color", Color(1, 0.96, 0.86)))

func show_build_menu(items: Array) -> void:
	## items : [{id, label, cost, icon, ok}]
	if _menu:
		_menu.queue_free()
		_menu = null
		return
	_menu = PanelContainer.new()
	var ms := _flat(Color(0.07, 0.08, 0.13, 0.92), 22, 3, GOLD, 10)
	ms.content_margin_left = 14; ms.content_margin_right = 14; ms.content_margin_top = 10; ms.content_margin_bottom = 10
	_menu.add_theme_stylebox_override("panel", ms)
	_menu.anchor_left = 0.5; _menu.anchor_right = 0.5; _menu.anchor_top = 1.0; _menu.anchor_bottom = 1.0
	var mw := items.size() * 196.0 + (items.size() - 1) * 14.0 + 28.0
	_menu.offset_left = -mw * 0.5; _menu.offset_right = mw * 0.5; _menu.offset_top = -500.0; _menu.offset_bottom = -252.0
	root.add_child(_menu)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	if items.size() > 6:
		# catalogue long : défilement horizontal au doigt
		mw = 6.0 * 196.0 + 5.0 * 14.0 + 28.0
		_menu.offset_left = -mw * 0.5; _menu.offset_right = mw * 0.5
		var sc := ScrollContainer.new()
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		sc.custom_minimum_size = Vector2(mw - 28.0, 232)
		_menu.add_child(sc)
		sc.add_child(hb)
	else:
		_menu.add_child(hb)
	for it in items:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(196, 228)
		var bs := _flat(Color(0.16, 0.19, 0.31), 16, 3, GOLD if it["ok"] else Color(0.45, 0.4, 0.35), 6)
		b.add_theme_stylebox_override("normal", bs)
		b.add_theme_stylebox_override("hover", bs)
		b.add_theme_stylebox_override("pressed", _flat(Color(0.25, 0.3, 0.48), 16, 3, Color(1, 0.9, 0.55), 6))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var vb := VBoxContainer.new()
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 2)
		b.add_child(vb)
		var tr := TextureRect.new()
		tr.texture = it["icon"]
		tr.custom_minimum_size = Vector2(130, 130)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(tr)
		var t := _label(String(it["label"]), 22, Color(1, 0.96, 0.86))
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(t)
		var c := _label(String(it["cost"]), 17, Color(1, 0.85, 0.5) if it["ok"] else Color(1, 0.5, 0.45))
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(c)
		var kid: String = it["id"]
		b.pressed.connect(func() -> void: build_pick.emit(kid))
		hb.add_child(b)

func close_build_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null

func _build_card() -> void:
	_card = PanelContainer.new()
	var cs := _flat(Color(0.07, 0.08, 0.13, 0.9), 18, 3, GOLD, 8)
	cs.content_margin_left = 16; cs.content_margin_right = 16; cs.content_margin_top = 10; cs.content_margin_bottom = 12
	_card.add_theme_stylebox_override("panel", cs)
	_card.position = Vector2(14, 92)
	_card.custom_minimum_size = Vector2(300, 0)
	_card.visible = false
	root.add_child(_card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_card.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	_card_title = _label("", 28, GOLD)
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_card_title)
	var x := Button.new()
	x.text = "✕"
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_font_size_override("font_size", 24)
	var xs := _flat(Color(0.62, 0.14, 0.1), 14, 2, GOLD)
	x.add_theme_stylebox_override("normal", xs)
	x.add_theme_stylebox_override("hover", xs)
	x.add_theme_stylebox_override("pressed", xs)
	x.custom_minimum_size = Vector2(44, 40)
	x.pressed.connect(func() -> void: card_closed.emit())
	top.add_child(x)
	_card_lbl = _label("", 20, Color(1, 0.96, 0.86))
	vb.add_child(_card_lbl)

func show_card(title: String, body: String) -> void:
	_card_title.text = title
	_card_lbl.text = body
	_card.visible = true

func hide_card() -> void:
	_card.visible = false

func _build_place() -> void:
	_place = HBoxContainer.new()
	(_place as HBoxContainer).add_theme_constant_override("separation", 26)
	_place.anchor_left = 1.0; _place.anchor_right = 1.0; _place.anchor_top = 1.0; _place.anchor_bottom = 1.0
	_place.offset_left = -330.0; _place.offset_right = -30.0; _place.offset_top = -200.0; _place.offset_bottom = -60.0
	_place.visible = false
	root.add_child(_place)
	for d in [["Valider", Color(0.16, 0.5, 0.2)], ["Annuler", Color(0.62, 0.14, 0.1)]]:
		var b := Button.new()
		b.text = String(d[0])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(136, 72)
		b.add_theme_font_size_override("font_size", 26)
		var st := _flat(d[1], 20, 4, GOLD, 8)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		b.add_theme_stylebox_override("pressed", _flat((d[1] as Color).lightened(0.2), 20, 4, GOLD, 8))
		b.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02))
		b.add_theme_constant_override("outline_size", 6)
		if d[0] == "Valider":
			b.pressed.connect(func() -> void: place_ok.emit())
		else:
			b.pressed.connect(func() -> void: place_cancel.emit())
		_place.add_child(b)

func show_place(on: bool) -> void:
	_place.visible = on

func set_icon(slot: String, tex: Texture2D) -> void:
	if _icons.has(slot):
		(_icons[slot] as TextureRect).texture = tex

var _live: Array[SubViewport] = []
var _live_timer: Timer
var _live_i := 0

func _live_tick() -> void:
	if _live.is_empty():
		return
	_live_i = (_live_i + 1) % _live.size()
	var vp := _live[_live_i]
	if is_instance_valid(vp):
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func icon3d(node: Node3D, yaw := 0.7, pitch := -0.45, live := false, portrait := false) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 160)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.size = Vector2i(200, 200)
	add_child(vp)
	if live:
		# portraits animés : redessinés tour à tour quelques fois par seconde, pas à chaque image
		_live.append(vp)
		if _live_timer == null:
			_live_timer = Timer.new()
			_live_timer.wait_time = 0.08
			_live_timer.autostart = true
			_live_timer.timeout.connect(_live_tick)
			add_child(_live_timer)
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
	if portrait:
		# buste : tête et épaules
		c = Vector3(c.x, aabb.position.y + aabb.size.y * 0.7, c.z)
		cam.size = aabb.size.y * 0.7
	cam.near = 0.01
	cam.far = r * 10.0
	w.add_child(cam)
	cam.position = c + Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3(0.0, 0.0, r * 4.0)
	cam.look_at(c, Vector3.UP)
	cam.current = true
	var l := DirectionalLight3D.new()
	l.rotation = Vector3(-0.9, 0.6, 0.0)
	l.light_energy = 1.5
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.3, -2.4, 0.0)
	fill.light_energy = 0.55
	w.add_child(fill)
	w.add_child(l)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	return vp.get_texture()

signal shop_pressed

func add_shop_button() -> void:
	## Boutique : médaillon doré qui « respire » en haut à droite, à gauche du bouton Vue.
	var b := _medallion("boutique", "Boutique", 104.0, 84.0)
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -196.0 - 52.0
	b.offset_right = -196.0 + 52.0
	b.offset_top = 112.0 - 62.0
	b.offset_bottom = 112.0 + 42.0
	b.pressed.connect(func() -> void: shop_pressed.emit())
	root.add_child(b)
	var t := create_tween().set_loops()
	t.tween_property(b, "modulate", Color(1.25, 1.15, 0.9), 0.9).set_trans(Tween.TRANS_SINE)
	t.tween_property(b, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)
