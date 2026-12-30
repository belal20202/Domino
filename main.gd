extends Control
const Tile = preload("res://tile.gd")
const C = preload("res://config.gd")
const NATS = ["العراق", "السعودية", "الكويت", "الأردن", "سوريا", "لبنان", "مصر", "الإمارات", "قطر", "البحرين", "عُمان", "اليمن", "فلسطين", "المغرب", "الجزائر", "تونس", "ليبيا", "السودان", "أخرى"]
const PHRASES = ["هلا بيك", "عاشت إيدك", "يلا العب!", "دوشيش!", "خوش لعبة"]
const TARGET = 100
const TURN_SECONDS = 5.0
const GAME_MS = 10 * 60 * 1000
var ws: WebSocketPeer
var searching := false
var joined := false
var beat := 0.0
var page: VBoxContainer
var profile := {"name": "", "nat": "العراق"}
var session := 0 # يلغي الحلقات القديمة عند تغيير الشاشة
var room := ""
var me := 0
var st := {}
var names := ["", ""]
var chat := ""
var playing := false
var info: Label
var turn_left := 0.0
var next_left := 0.0
var last_v := 0
var end_ms := 0
var stats := {"games": 0, "wins": 0, "losses": 0}
var players := [{}, {}]
var recorded := false
var heard := [0, 14, 0, ""] # السلسلة، البنك، التمرير، النتيجة

func _ready():
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	var t := Theme.new()
	t.default_font_size = 30
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("8a2f23") if state != "pressed" else Color("5e1f17")
		box.border_color = Color("d4a64a")
		box.set_border_width_all(2)
		box.set_corner_radius_all(24)
		box.shadow_color = Color(0, 0, 0, 0.35)
		box.shadow_size = 6
		box.shadow_offset = Vector2(0, 4)
		box.set_content_margin_all(16)
		for type in ["Button", "OptionButton"]:
			t.set_stylebox(state, type, box)
	# نسخ الأنماط لواجهة اليمين لليسار
	for state in ["normal", "hover", "pressed"]:
		for type in ["Button", "OptionButton"]:
			t.set_stylebox(state + "_mirrored", type, t.get_stylebox(state, type))
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(state, "CheckBox", StyleBoxEmpty.new())
	var field := StyleBoxFlat.new()
	field.bg_color = Color("f6ecd4")
	field.border_color = Color("2f7a6c")
	field.set_border_width_all(3)
	field.set_corner_radius_all(16)
	field.set_content_margin_all(14)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_color("font_color", "LineEdit", Color("222222"))
	t.set_color("caret_color", "LineEdit", Color("222222"))
	t.set_color("font_placeholder_color", "LineEdit", Color("77705f"))
	theme = t
	var grad := Gradient.new()
	grad.set_color(0, Color("1b7565"))
	grad.set_color(1, Color("06251f"))
	var glow := GradientTexture2D.new()
	glow.gradient = grad
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.35)
	glow.fill_to = Vector2(1.1, 0.9)
	var bg := TextureRect.new()
	bg.texture = glow
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := MarginContainer.new()
	add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 30)
	page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	m.add_child(page)
	var f := ConfigFile.new()
	if f.load("user://p.cfg") == OK:
		profile = f.get_value("p", "data", profile)
		stats = f.get_value("p", "stats", stats)
	menu()

func sfx(sound: String):
	var p := AudioStreamPlayer.new()
	p.stream = load("res://sounds/%s.wav" % sound)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

# يشغل الصوت حسب التغيير اللي صار على الطاولة
func table_sounds():
	var now := [st.chain.size(), st.stock.size(), int(st.passes), st.over]
	if now[3] != heard[3] and now[3] != "":
		if not st.done:
			sfx("round")
		else:
			sfx("win" if st.scores[me] >= st.scores[1 - me] else "lose")
	elif now[0] > heard[0]:
		sfx("place")
	elif now[1] < heard[1] and now[0] > 0:
		sfx("draw")
	elif now[2] > heard[2]:
		sfx("knock")
	heard = now

func clear():
	playing = false
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()

func label(text: String, size := 30, color := Color("f6ecd4")) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	page.add_child(l)
	return l

func button(text: String, action: Callable, parent: Node = null) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	(parent if parent else page).add_child(b)
	return b

func menu(notice := ""):
	disconnect_server()
	session += 1
	clear()
	page.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := label("دومنة العراق", 76, Color("f0c566"))
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_outline_color", Color("3a1a10"))
	label("گعدة چايخانة، وين ما چنت")
	if notice:
		label(notice, 28, Color.ORANGE)
	var n := LineEdit.new()
	n.placeholder_text = "اسم اللاعب"
	n.max_length = 16
	n.text = profile.name
	page.add_child(n)
	var nat := OptionButton.new()
	for x in NATS:
		nat.add_item(x)
	nat.selected = max(0, NATS.find(profile.nat))
	page.add_child(nat)
	var age := LineEdit.new()
	age.placeholder_text = "العمر (اختياري)"
	age.max_length = 3
	age.text = profile.get("age", "")
	page.add_child(age)
	var hide := CheckBox.new()
	hide.text = "إخفاء عمري"
	hide.button_pressed = profile.get("hide", true)
	page.add_child(hide)
	label("اختر صورتك", 26)
	var avatars := HFlowContainer.new()
	avatars.alignment = FlowContainer.ALIGNMENT_CENTER
	page.add_child(avatars)
	var group := ButtonGroup.new()
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color("d4a64a")
	ring.set_corner_radius_all(60)
	for i in 6:
		var b := Button.new()
		b.icon = avatar(i)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(100, 100)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == int(profile.get("av", 0))
		for style in ["normal", "hover"]:
			b.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		b.add_theme_stylebox_override("pressed", ring)
		b.pressed.connect(func(): profile.av = i)
		avatars.add_child(b)
	button("ابحث عن لاعب", func():
		if n.text.strip_edges() == "":
			n.placeholder_text = "اكتب اسمك أولاً!"
			return
		profile = {"name": n.text.strip_edges(), "nat": NATS[nat.selected], "age": age.text, "hide": hide.button_pressed, "av": profile.get("av", 0)}
		save()
		search())
	button("ملفي الشخصي", func(): show_profile(public_profile()))
	button("طريقة اللعب", func(): menu("لكل لاعب ٧ قطع. طابق الأرقام، وإذا ما عندك اسحب. عندك ٥ ثواني للدور. اللعبة ١٠ دقايق أو إلى ١٠٠ نقطة."))

func save():
	var f := ConfigFile.new()
	f.set_value("p", "data", profile)
	f.set_value("p", "stats", stats)
	f.save("user://p.cfg")

# 1 فوز، -1 خسارة، 0 تعادل (تنحسب مرة وحدة لكل لعبة)
func record(result: int):
	if recorded:
		return
	recorded = true
	stats.games += 1
	if result > 0:
		stats.wins += 1
	elif result < 0:
		stats.losses += 1
	save()

# الفوز ٣٠ خبرة والخسارة ١٠، وكل ١٠٠ خبرة مستوى
func level(p: Dictionary) -> int:
	return 1 + int(p.get("wins", 0) * 30 + p.get("losses", 0) * 10) / 100

func avatar(i) -> Texture2D:
	return load("res://avatars/%d.svg" % clampi(int(i), 0, 5))

# بطاقة صغيرة، تنغلق بلمسة خارجها
func show_profile(p: Dictionary):
	var d := PopupPanel.new()
	var v := VBoxContainer.new()
	d.add_child(v)
	var pic := TextureRect.new()
	pic.texture = avatar(p.get("av", 0))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(90, 90)
	v.add_child(pic)
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 24)
	l.text = "%s - %s%s\nالمستوى %d\nلعب %d | فوز %d | خسارة %d" % [p.name if p.name != "" else "لاعب", p.nat, " - %s سنة" % p.age if p.has("age") else "", level(p), p.get("games", 0), p.get("wins", 0), p.get("losses", 0)]
	v.add_child(l)
	add_child(d)
	d.popup_hide.connect(d.queue_free)
	d.popup_centered(Vector2i(360, 0))

func player_chip(i: int, text: String):
	var p: Dictionary = players[i]
	var b := button(text, func(): show_profile(public_profile() if i == me else players[i]))
	b.icon = avatar(p.get("av", 0))
	b.add_theme_constant_override("icon_max_width", 64)
	b.add_theme_font_size_override("font_size", 22)

func leave():
	if not st.done:
		record(-1)
	menu()

func public_profile() -> Dictionary:
	var p := {"name": profile.name, "nat": profile.nat, "av": profile.get("av", 0)}
	if not profile.get("hide", true) and profile.get("age", "") != "":
		p["age"] = profile.age
	p.merge(stats)
	return p

func ends() -> Array:
	return [] if st.chain.is_empty() else [st.chain[0][0], st.chain[-1][1]]

func fits(t: Array, v) -> bool:
	return t[0] == v or t[1] == v

func playable(t: Array) -> bool:
	return st.chain.is_empty() or fits(t, ends()[0]) or fits(t, ends()[1])

func board():
	clear()
	page.alignment = BoxContainer.ALIGNMENT_BEGIN
	var mine: bool = int(st.turn) == me and st.over == ""
	if int(st.v) != last_v: # حركة جديدة: صفّر المؤقتات
		last_v = int(st.v)
		turn_left = TURN_SECONDS
		next_left = 4.0
	info = label("", 28, Color.YELLOW)
	playing = true
	update_info()
	table_sounds()
	player_chip(1 - me, "%s\nالنقاط %d | قطعه %d" % [names[1 - me], st.scores[1 - me], st.hands[1 - me].size()])
	if chat:
		label("💬 " + chat, 28, Color.SKY_BLUE)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var felt := StyleBoxFlat.new() # طاولة بإطار خشبي
	felt.bg_color = Color("12665a")
	felt.border_color = Color("6e4423")
	felt.set_border_width_all(12)
	felt.set_corner_radius_all(32)
	felt.set_content_margin_all(18)
	felt.shadow_color = Color(0, 0, 0, 0.45)
	felt.shadow_size = 10
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", felt)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(frame)
	frame.add_child(scroll)
	scroll.add_child(snake())
	label(st.over if st.over else ("دورك" if mine else "دور الخصم"), 36, Color("d4a64a"))
	var hand := HFlowContainer.new()
	hand.alignment = FlowContainer.ALIGNMENT_CENTER
	page.add_child(hand)
	var can := false
	for i in st.hands[me].size():
		var t: Array = st.hands[me][i]
		var tile = Tile.new().setup(t[0], t[1], false, 72)
		tile.disabled = not (mine and playable(t))
		can = can or not tile.disabled
		tile.pressed.connect(choose.bind(i))
		hand.add_child(tile)
	player_chip(me, "%s | نقاطك %d" % [names[me], st.scores[me]])
	if mine and not can and not st.done:
		button("اسحب من البنك (%d)" % st.stock.size() if st.stock.size() else "عبّر دورك ➜", draw_or_pass)
	if st.done:
		record(sign(int(st.scores[me]) - int(st.scores[1 - me])))
		button("لاعب جديد", search)
	var row := HFlowContainer.new()
	page.add_child(row)
	for i in PHRASES.size():
		button(PHRASES[i], say.bind(i), row).add_theme_font_size_override("font_size", 22)
	button("خروج", leave)

# ترتيب السلسلة على شكل أفعى: تلف عند الحافة، والدبل بالعرض
func snake() -> Control:
	var table := Control.new()
	table.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var u := 40.0
	var g := 3.0
	var width: float = get_viewport_rect().size.x - 100
	var dir := 1
	var x := 0.0 # طرف السلسلة الحالي
	var y := u # منتصف السطر
	for t in st.chain:
		var double: bool = t[0] == t[1]
		var w := u if double else u * 2
		var tile
		if (dir == 1 and x + w > width) or (dir == -1 and x - w < 0):
			# قطعة الزاوية: عمودية تحت آخر قطعة
			var cx := x - g - u if dir == 1 else x + g
			tile = Tile.new().setup(t[0], t[1], false, u)
			tile.position = Vector2(cx, y + u / 2 + g)
			y += u * 2 + g
			dir = -dir
			x = cx - g if dir == -1 else cx + u + g
		else:
			var left := x if dir == 1 else x - w
			if double:
				tile = Tile.new().setup(t[0], t[1], false, u)
				tile.position = Vector2(left, y - u)
			else:
				tile = Tile.new().setup(t[0] if dir == 1 else t[1], t[1] if dir == 1 else t[0], true, u)
				tile.position = Vector2(left, y - u / 2)
			x += dir * (w + g)
		tile.size = tile.custom_minimum_size
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		table.add_child(tile)
	table.custom_minimum_size = Vector2(width, y + u * 2)
	return table

func update_info():
	var sec: int = max(0, end_ms - Time.get_ticks_msec()) / 1000
	var text := "الجولة %d | وقت اللعبة %02d:%02d" % [st.round, sec / 60, sec % 60]
	if st.over == "":
		text += " | الدور %d" % ceil(max(0.0, turn_left))
	info.text = text

func choose(i: int):
	var t: Array = st.hands[me][i]
	var e := ends()
	# إذا تناسب الطرفين يختار اللاعب
	if e.size() and e[0] != e[1] and fits(t, e[0]) and fits(t, e[1]):
		var d := PopupMenu.new()
		d.add_item("الطرف الأيسر (%d)" % e[0], 0)
		d.add_item("الطرف الأيمن (%d)" % e[1], 1)
		page.add_child(d)
		d.id_pressed.connect(func(side): play(i, side == 0))
		d.popup_centered()
	else:
		play(i, e.size() > 0 and fits(t, e[0]))

func disconnect_server():
	if ws:
		ws.close()
		ws = null
	searching = false

func tx(m: Dictionary):
	if ws and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(m))

func search():
	disconnect_server()
	clear()
	label("جاري البحث عن لاعب", 48, Color("d4a64a"))
	button("إلغاء", menu)
	ws = WebSocketPeer.new()
	searching = true
	joined = false
	beat = 0.0
	if ws.connect_to_url(C.SERVER_URL) != OK:
		menu("رابط السيرفر غير صحيح")

func _process(delta):
	if ws:
		ws.poll()
		var state := ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN and not joined:
			joined = true
			tx({"t": "join", "p": public_profile()})
		while ws and ws.get_available_packet_count() > 0:
			handle(JSON.parse_string(ws.get_packet().get_string_from_utf8()))
		if ws and state == WebSocketPeer.STATE_CLOSED:
			if searching or (playing and not st.done):
				menu("انقطع الاتصال بالسيرفر")
				return
			ws = null
	if searching:
		beat -= delta
		if beat <= 0:
			beat = 1.5
			sfx("search")
	if playing and not st.done:
		turn_left -= delta
		update_info()

func handle(m):
	if not m is Dictionary:
		return
	if m.t == "start":
		searching = false
		me = int(m.me)
		players = m.players
		for i in 2:
			var p: Dictionary = players[i]
			names[i] = "%s - %s%s" % [p.name, p.nat, " - %s سنة" % p.age if p.has("age") else ""]
		chat = ""
		last_v = 0
		recorded = false
		heard = [0, 14, 0, ""]
		sfx("found")
	elif m.t == "state":
		st = m.st
		end_ms = Time.get_ticks_msec() + int(m.game_ms)
		board()
	elif m.t == "msg":
		chat = PHRASES[clampi(int(m.i), 0, PHRASES.size() - 1)]
		board()
	elif m.t == "gone" and m.won:
		record(1)
		menu("انقطع اللاعب الآخر")

func play(i: int, left: bool):
	tx({"t": "play", "i": i, "left": left})

func draw_or_pass():
	tx({"t": "draw"})

func say(i: int):
	tx({"t": "msg", "i": i})
