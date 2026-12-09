extends Control
class_name Shop
## Boutique royale et Conquête (multijoueur) — plein écran, style médaillon or/bleu nuit.

const GOLD := Color(0.97, 0.78, 0.33)
const NAVY := Color(0.11, 0.13, 0.22)
const CREAM := Color(1, 0.96, 0.86)
const GREEN := Color(0.24, 0.62, 0.28)
const RED := Color(0.66, 0.16, 0.12)

var world: Node
var net: Net
var mode := "boutique"
var tab := "une"
var _content: Control
var _gems_lbl: Label
var _tabs_box: VBoxContainer
var _title: Label
var _busy := false
var _opponents: Array = []
var _top: Array = []

func _init(w: Node, n: Net) -> void:
	world = w
	net = n

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", _flat(Color(0.09, 0.1, 0.17, 0.98), 30, 5, GOLD, 18))
	p.position = Vector2(36, 26)
	p.size = Vector2(1528, 668)
	add_child(p)
	# bandeau d'en-tête
	var head := Panel.new()
	var hs := _flat(Color(0.16, 0.19, 0.33), 24, 0)
	hs.corner_radius_bottom_left = 0; hs.corner_radius_bottom_right = 0
	head.add_theme_stylebox_override("panel", hs)
	head.position = Vector2(5, 5)
	head.size = Vector2(1518, 86)
	p.add_child(head)
	_title = _label("BOUTIQUE ROYALE", 40, GOLD)
	_title.position = Vector2(36, 14)
	head.add_child(_title)
	var pill := PanelContainer.new()
	var ps := _flat(Color(0.05, 0.06, 0.1), 26, 3, GOLD, 6)
	ps.content_margin_left = 10; ps.content_margin_right = 8; ps.content_margin_top = 2; ps.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", ps)
	pill.position = Vector2(1060, 16)
	head.add_child(pill)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	pill.add_child(hb)
	var gi := TextureRect.new()
	gi.texture = world.gem_tex
	gi.custom_minimum_size = Vector2(46, 46)
	gi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(gi)
	_gems_lbl = _label("—", 30, CREAM)
	_gems_lbl.custom_minimum_size = Vector2(110, 0)
	hb.add_child(_gems_lbl)
	var plus := _btn("+", GREEN, 30, Vector2(48, 44))
	plus.pressed.connect(func() -> void: open("boutique", "gemmes"))
	hb.add_child(plus)
	var close := _btn("✕", RED, 30, Vector2(64, 64))
	close.position = Vector2(1436, 11)
	close.pressed.connect(func() -> void: visible = false)
	head.add_child(close)
	_tabs_box = VBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 12)
	_tabs_box.position = Vector2(24, 112)
	_tabs_box.size = Vector2(230, 520)
	p.add_child(_tabs_box)
	_content = Control.new()
	_content.position = Vector2(276, 106)
	_content.size = Vector2(1228, 544)
	p.add_child(_content)
	net.changed.connect(_on_changed)

func _on_changed(_m: Dictionary) -> void:
	_gems_lbl.text = str(int(net.me.get("gems", 0)))
	if visible and not _busy:
		_render()

func _notification(what: int) -> void:
	# retour du navigateur de paiement : on vérifie le paiement auprès du serveur
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and world.pending_session != "":
		world.claim_payment()

# ---------------------------------------------------------------- briques graphiques
func _flat(bg: Color, radius: int, border := 0, bcol := GOLD, shadow := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = bcol
	sb.anti_aliasing = true
	if shadow > 0:
		sb.shadow_size = shadow
		sb.shadow_color = Color(0, 0, 0, 0.5)
		sb.shadow_offset = Vector2(0, 5)
	return sb

func _label(t: String, size := 22, col := CREAM) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.06))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _btn(t: String, col: Color, size := 26, min_size := Vector2(0, 62)) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.8))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	b.add_theme_constant_override("outline_size", 6)
	var n := _flat(col, 18, 3, col.lightened(0.45), 6)
	n.content_margin_left = 14; n.content_margin_right = 14
	var pr := _flat(col.darkened(0.25), 18, 3, col.lightened(0.3))
	pr.content_margin_left = 14; pr.content_margin_right = 14
	var ds := _flat(Color(0.28, 0.29, 0.34), 18, 3, Color(0.45, 0.46, 0.5))
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("disabled", ds)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pivot_offset = min_size * 0.5
	b.button_down.connect(func() -> void: create_tween().tween_property(b, "scale", Vector2(0.93, 0.93), 0.06))
	b.button_up.connect(func() -> void: create_tween().tween_property(b, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	return b

func _icon(tex: Texture2D, px: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _card(w: float, accent: Color) -> PanelContainer:
	var c := PanelContainer.new()
	var s := _flat(Color(0.15, 0.17, 0.29), 24, 4, accent, 10)
	s.content_margin_left = 16; s.content_margin_right = 16; s.content_margin_top = 14; s.content_margin_bottom = 16
	c.add_theme_stylebox_override("panel", s)
	c.custom_minimum_size = Vector2(w, 520)
	return c

func _badge(t: String, col: Color) -> Control:
	var b := PanelContainer.new()
	var s := _flat(col, 12, 2, Color(1, 0.92, 0.6))
	s.content_margin_left = 12; s.content_margin_right = 12; s.content_margin_top = 1; s.content_margin_bottom = 2
	b.add_theme_stylebox_override("panel", s)
	b.add_child(_label(t, 19, Color.WHITE))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return b

func _price_gems(n: int) -> String:
	return "%d gemmes" % n

func _euros(c: int) -> String:
	return ("%d,%02d €" % [c / 100, c % 100])

# ---------------------------------------------------------------- navigation
func open(m: String, t: String) -> void:
	mode = m
	tab = t
	visible = true
	move_to_front()
	_gems_lbl.text = str(int(net.me.get("gems", 0))) if net.online else "—"
	_title.text = "BOUTIQUE ROYALE" if mode == "boutique" else "CONQUÊTE"
	for c in _tabs_box.get_children():
		c.queue_free()
	var tabs := [["une", "À la une"], ["gemmes", "Gemmes"], ["apparence", "Apparence"], ["passe", "Passe royal"]] if mode == "boutique" else \
		[["adversaires", "Adversaires"], ["classement", "Classement"], ["regles", "Règles"]]
	for it in tabs:
		var on: bool = it[0] == tab
		var b := _btn(String(it[1]), Color(0.62, 0.14, 0.1) if on else Color(0.2, 0.24, 0.4), 26, Vector2(230, 72))
		var id: String = it[0]
		b.pressed.connect(func() -> void: open(mode, id))
		_tabs_box.add_child(b)
	if mode == "boutique":
		var bc := _btn("Conquête →", Color(0.45, 0.3, 0.08), 22, Vector2(230, 56))
		bc.pressed.connect(func() -> void: open("conquete", "adversaires"))
		_tabs_box.add_child(bc)
	else:
		var bs := _btn("Boutique →", Color(0.45, 0.3, 0.08), 22, Vector2(230, 56))
		bs.pressed.connect(func() -> void: open("boutique", "une"))
		_tabs_box.add_child(bs)
	_render()
	if tab == "adversaires":
		_load_opponents()
	elif tab == "classement":
		_load_top()

func _clear() -> void:
	for c in _content.get_children():
		c.queue_free()

func _row() -> HBoxContainer:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.size = _content.size
	_content.add_child(sc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 22)
	sc.add_child(hb)
	return hb

func _offline() -> bool:
	if net.online:
		return false
	var v := VBoxContainer.new()
	v.size = _content.size
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_child(v)
	var l := _label("Connexion au royaume en cours…\nVérifie ta connexion internet.", 30)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var b := _btn("Réessayer", GREEN, 28, Vector2(300, 70))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: world.go_online())
	v.add_child(b)
	return true

func _render() -> void:
	_clear()
	if _offline():
		return
	match tab:
		"une": _tab_une()
		"gemmes": _tab_gemmes()
		"apparence": _tab_apparence()
		"passe": _tab_passe()
		"adversaires": _tab_adversaires()
		"classement": _tab_classement()
		"regles": _tab_regles()

# ---------------------------------------------------------------- onglets boutique
func _offer_card(o: Dictionary, w := 280.0) -> PanelContainer:
	var accent := GOLD if o.get("badge") == null else Color(1.0, 0.6, 0.25)
	var c := _card(w, accent)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	c.add_child(v)
	if o.get("badge") != null:
		v.add_child(_badge(String(o["badge"]), Color(0.75, 0.2, 0.12)))
	else:
		v.add_child(Control.new())
	var ic := _icon(world.shop_icon(String(o["id"])), 210)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var t := _label(String(o["name"]), 26, GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var d := _label(String(o["descr"]), 18, Color(0.86, 0.88, 0.95))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	v.add_child(_action(o))
	return c

func _action(o: Dictionary) -> Button:
	var id := String(o["id"])
	var kind := String(o["kind"])
	if kind == "cosmetic" and (net.owns(id) or (id == "ban_or" and net.owns("ban_or"))):
		var slot := String((o["payload"] as Dictionary).get("slot", ""))
		var on := String((net.me.get("equip", {}) as Dictionary).get(slot, "")) == id
		var b := _btn("Équipé" if on else "Équiper", Color(0.2, 0.42, 0.7), 24)
		b.disabled = on
		b.pressed.connect(func() -> void: _do(func(): return await net.rpc_call("roy_equip", {"p_slot": slot, "p_offer": id}), "Apparence appliquée !"))
		return b
	if kind == "pass" and net.me.get("pass_premium", false):
		var bp := _btn("Actif", GREEN, 24)
		bp.disabled = true
		return bp
	if o.get("amount_cents") != null:
		var b2 := _btn(_euros(int(o["amount_cents"])), Color(0.82, 0.52, 0.08), 28)
		b2.pressed.connect(func() -> void: world.buy_cash(id))
		return b2
	if o.get("price_gems") == null:
		var bx := _btn("Pack du Fondateur", Color(0.35, 0.3, 0.2), 20)
		bx.disabled = true
		return bx
	var price := int(o["price_gems"])
	var b3 := _btn("%d" % price, GREEN, 28)
	b3.icon = world.gem_small
	b3.expand_icon = false
	b3.disabled = int(net.me.get("gems", 0)) < price
	if b3.disabled:
		b3.text = "%d  (manque %d)" % [price, price - int(net.me.get("gems", 0))]
		b3.add_theme_font_size_override("font_size", 20)
	b3.pressed.connect(func() -> void: _do(func(): return await net.rpc_call("roy_buy", {"p_offer": id}), "Achat réussi !"))
	return b3

func _do(f: Callable, ok_msg: String) -> void:
	if _busy:
		return
	_busy = true
	var r = await f.call()
	_busy = false
	if r is Dictionary and r.has("error"):
		world.hud.toast(String(r["error"]))
	else:
		world.hud.toast(ok_msg)
		world.apply_skin()
	_render()

func _tab_une() -> void:
	var hb := _row()
	# grande carte : Pack du Fondateur
	var o := net.offer("fondateur")
	if not o.is_empty() and not net.owns("ban_or"):
		var c := _card(560, Color(1.0, 0.7, 0.2))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		c.add_child(h)
		var ic := _icon(world.shop_icon("fondateur"), 250)
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		v.add_child(_badge("Offre unique · -70 %", Color(0.75, 0.2, 0.12)))
		var t := _label("Pack du Fondateur", 34, GOLD)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(t)
		for line in ["600 gemmes", "Bannières d'or exclusives", "Titre « Fondateur »", "Soutiens le développement du jeu"]:
			v.add_child(_label("• " + line, 22))
		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sp)
		v.add_child(_action(o))
		hb.add_child(c)
	# récompense du jour
	var dc := _card(280, Color(0.45, 0.85, 0.5))
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	dc.add_child(dv)
	dv.add_child(_badge("Gratuit", GREEN))
	var di := _icon(world.shop_icon("daily"), 210)
	di.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dv.add_child(di)
	var dt := _label("Cadeau du jour", 26, GOLD)
	dt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(dt)
	var prem: bool = net.me.get("pass_premium", false)
	var dd := _label("%d gemmes offertes chaque jour\n+50 XP de passe" % (40 if prem else 20), 18, Color(0.86, 0.88, 0.95))
	dd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dd.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(dd)
	var today := Time.get_date_string_from_system(true)
	var done := String(net.me.get("last_daily", "")) == today
	var db := _btn("Revenez demain" if done else "Récupérer", GREEN, 26)
	db.disabled = done
	db.pressed.connect(func() -> void: _do(func(): return await net.rpc_call("roy_daily"), "+%d gemmes !" % (40 if prem else 20)))
	dv.add_child(db)
	hb.add_child(dc)
	var po := net.offer("pass")
	if not po.is_empty():
		hb.add_child(_offer_card(po))
	var g2 := net.offer("g2")
	if not g2.is_empty():
		hb.add_child(_offer_card(g2))

func _tab_gemmes() -> void:
	var hb := _row()
	for o in net.catalog:
		if o["kind"] == "gems" and o["id"] != "fondateur":
			hb.add_child(_offer_card(o))

func _tab_apparence() -> void:
	var hb := _row()
	for o in net.catalog:
		if o["kind"] == "cosmetic":
			hb.add_child(_offer_card(o, 250))

func _tab_passe() -> void:
	var v := VBoxContainer.new()
	v.size = _content.size
	v.add_theme_constant_override("separation", 14)
	_content.add_child(v)
	var xp := int(net.me.get("pass_xp", 0))
	var lvl := mini(30, xp / 100)
	var prem: bool = net.me.get("pass_premium", false)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 20)
	v.add_child(top)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info)
	info.add_child(_label("Saison 1 — Les Bâtisseurs · Niveau %d / 30" % lvl, 30, GOLD))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 26)
	bar.max_value = 100
	bar.value = xp % 100 if lvl < 30 else 100
	bar.add_theme_stylebox_override("background", _flat(Color(0.05, 0.06, 0.1), 12, 2, Color(0.4, 0.4, 0.5)))
	bar.add_theme_stylebox_override("fill", _flat(GOLD, 12))
	info.add_child(bar)
	info.add_child(_label("XP : cadeau du jour +50 · victoire en Conquête +30 · défaite +10", 18, Color(0.8, 0.82, 0.9)))
	if not prem:
		var o := net.offer("pass")
		if not o.is_empty():
			var b := _action(o)
			b.custom_minimum_size = Vector2(300, 80)
			b.text = "Passe royal : %d" % int(o["price_gems"])
			top.add_child(b)
	else:
		top.add_child(_badge("Passe royal actif", GREEN))
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.custom_minimum_size = Vector2(_content.size.x, 400)
	v.add_child(sc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	sc.add_child(hb)
	var owned: Array = net.me.get("owned", [])
	for i in range(1, 31):
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		col.custom_minimum_size = Vector2(150, 0)
		hb.add_child(col)
		var nl := _label("Niv. %d" % i, 22, GOLD if i <= lvl else Color(0.6, 0.62, 0.7))
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(nl)
		for premium in [false, true]:
			var tile := PanelContainer.new()
			var acc := Color(1.0, 0.7, 0.2) if premium else Color(0.5, 0.6, 0.85)
			var st := _flat(Color(0.17, 0.19, 0.31) if i <= lvl else Color(0.12, 0.13, 0.2), 18, 3, acc if i <= lvl else Color(0.3, 0.3, 0.38))
			st.content_margin_left = 8; st.content_margin_right = 8; st.content_margin_top = 8; st.content_margin_bottom = 8
			tile.add_theme_stylebox_override("panel", st)
			col.add_child(tile)
			var tv := VBoxContainer.new()
			tile.add_child(tv)
			var ic := _icon(world.gem_tex, 64)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			tv.add_child(ic)
			var tl := _label("%d gemmes" % (25 if premium else 10), 18)
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tv.add_child(tl)
			var tag := "pass%d%s" % [i, "p" if premium else "f"]
			var b: Button
			if owned.has(tag):
				b = _btn("Reçu", Color(0.25, 0.3, 0.4), 18, Vector2(0, 44))
				b.disabled = true
			elif premium and not prem:
				b = _btn("Royal", Color(0.4, 0.33, 0.15), 18, Vector2(0, 44))
				b.disabled = true
			elif i > lvl:
				b = _btn("Niv. %d" % i, Color(0.25, 0.3, 0.4), 18, Vector2(0, 44))
				b.disabled = true
			else:
				b = _btn("Prendre", GREEN, 20, Vector2(0, 44))
				var lv := i
				var pr: bool = premium
				b.pressed.connect(func() -> void: _do(func(): return await net.rpc_call("roy_claim_pass", {"p_level": lv, "p_premium": pr}), "Récompense reçue !"))
			tv.add_child(b)

# ---------------------------------------------------------------- conquête
func _load_opponents() -> void:
	if not net.online:
		return
	world.sync_online()
	var r = await net.rpc_call("roy_opponents")
	if r is Array:
		_opponents = r
		if tab == "adversaires" and visible:
			_render()

func _load_top() -> void:
	if not net.online:
		return
	var r = await net.rpc_call("roy_top")
	if r is Array:
		_top = r
		if tab == "classement" and visible:
			_render()

func _tab_adversaires() -> void:
	var v := VBoxContainer.new()
	v.size = _content.size
	v.add_theme_constant_override("separation", 12)
	_content.add_child(v)
	v.add_child(_label("Mes trophées : %d · Rang %d · Puissance %d" % [int(net.me.get("trophees", 0)), int(net.me.get("rang", 0)), world.power()], 26, GOLD))
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.custom_minimum_size = Vector2(_content.size.x, 480)
	v.add_child(sc)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 20)
	sc.add_child(hb)
	if _opponents.is_empty():
		hb.add_child(_label("Recherche d'adversaires…", 26))
		return
	for o in _opponents:
		var c := _card(290, Color(0.85, 0.35, 0.25))
		c.custom_minimum_size.y = 470
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		c.add_child(cv)
		var eq: Dictionary = o.get("equip", {}) if o.get("equip") is Dictionary else {}
		var ic := _icon(world.shop_icon(String(eq.get("banniere", "ban_rouge"))), 170)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(ic)
		var t := _label(String(o["nom"]), 26, GOLD)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(t)
		var a: Dictionary = o.get("armee", {}) if o.get("armee") is Dictionary else {}
		var d := _label("Trophées : %d\nPuissance : %d\nDéfenseurs : %d piquiers, %d guerriers\n%s" % [int(o["trophees"]), int(o["puissance"]), int(a.get("piquier", 0)), int(a.get("guerrier", 0)), "Royaume voisin (IA)" if o.get("is_bot", false) else "Joueur"], 19, Color(0.88, 0.9, 0.96))
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(d)
		var b := _btn("Attaquer", RED, 28)
		var od: Dictionary = o
		b.pressed.connect(_attack.bind(od))
		cv.add_child(b)

func _tab_classement() -> void:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size = _content.size
	_content.add_child(sc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.custom_minimum_size = Vector2(_content.size.x - 20, 0)
	sc.add_child(v)
	if _top.is_empty():
		v.add_child(_label("Chargement du classement…", 26))
		return
	var i := 0
	for p in _top:
		i += 1
		var row := PanelContainer.new()
		var moi: bool = p.get("moi", false)
		var st := _flat(Color(0.3, 0.24, 0.1) if moi else Color(0.15, 0.17, 0.29), 14, 2, GOLD if moi or i <= 3 else Color(0.3, 0.32, 0.45))
		st.content_margin_left = 18; st.content_margin_right = 18; st.content_margin_top = 6; st.content_margin_bottom = 6
		row.add_theme_stylebox_override("panel", st)
		v.add_child(row)
		var h := HBoxContainer.new()
		row.add_child(h)
		var rk := _label("%d" % i, 26, [GOLD, Color(0.85, 0.87, 0.95), Color(0.85, 0.55, 0.3)][i - 1] if i <= 3 else CREAM)
		rk.custom_minimum_size = Vector2(70, 0)
		h.add_child(rk)
		var nm := _label(String(p["nom"]) + ("  (toi)" if moi else ""), 24)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		h.add_child(_label("%d trophées" % int(p["trophees"]), 24, GOLD))

func _tab_regles() -> void:
	var l := _label("Le pacte des royaumes — un jeu juste, promis :\n\n" +
		"• Aucun achat ne donne de puissance : la boutique ne vend que l'apparence, le passe et les gemmes.\n" +
		"• Pas de publicité forcée, jamais.\n" +
		"• Perdre une défense ne détruit rien : seulement quelques trophées, puis 8 h de bouclier.\n" +
		"• Les adversaires sont choisis selon tes trophées, pas au hasard.\n" +
		"• Ton royaume est sauvegardé sur le serveur : tu ne perds jamais ta progression.\n" +
		"• Ton armée attaque en vrai sur le terrain : à toi de bien la composer et de la diriger.", 24)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size = _content.size
	_content.add_child(l)

func _attack(od: Dictionary) -> void:
	visible = false
	world.start_raid(od)
