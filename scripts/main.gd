extends Node2D
## Candy Hex — hexagonal match-3 time killer.
##
## Board: flat-top hexagon lattice in axial coordinates (q, r).
##   screen x = COL_STEP * q
##   screen y = ROW_STEP * (r + q * 0.5)
## Because x depends only on q, every q forms a vertical column, so gravity
## and refill work per column, exactly like a classic match-3.

# ------------------------------------------------------------------ layout
const HEX_W := 114.0          # flat-top hexagon width  (2 * circumradius)
const HEX_H := 110.0          # flat-top hexagon height (flat-to-flat)
const COL_STEP := 85.5        # 0.75 * HEX_W
const ROW_STEP := 110.0       # HEX_H
const BOARD_RADIUS := 4       # 61 playable cells
const CANDY_BOX := 64.0       # candy sprite fits in this square
const BOARD_SCALE := 0.80
const BOARD_CENTER := Vector2(360.0, 600.0)

# ------------------------------------------------------------------ tuning
const START_TIME := 90.0
const MAX_TIME := 120.0
const SWAP_TIME := 0.17
const CLEAR_TIME := 0.22
const FALL_TIME := 0.24
const SAVE_PATH := "user://candyhex.cfg"

const NEIGHBORS = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]
const LINE_DIRS = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, -1)]

const CANDY_PATHS = [
	"res://assets/candy/bean_red.png",
	"res://assets/candy/jelly_blue.png",
	"res://assets/candy/lollipop_green.png",
	"res://assets/candy/mm_yellow.png",
	"res://assets/candy/star_purple.png",
	"res://assets/candy/swirl_orange.png",
]
const CANDY_NAMES = ["Бобы", "Желе", "Леденец", "Драже", "Звезда", "Спираль"]
const BOOM_COLORS = ["red", "blue", "green", "red", "pink", "red"]
const BOARD_TILE := "res://assets/hex/hex_stone.png"
const CELL_TINT := Color(0.74, 0.70, 0.92)
const RIM_TINT := Color(0.16, 0.11, 0.28)

# ------------------------------------------------------------------ state
var cells: Array = []                  # Array[Vector2i], all playable cells
var columns: Array = []                # Array[Array[Vector2i]], per q, top->bottom
var neighbours := {}                   # Vector2i -> Array[Vector2i]

var grid := {}                         # Vector2i -> candy type (-1 = empty)
var piece_nodes := {}                  # Vector2i -> Sprite2D

var candy_tex: Array = []
var boom_frames := {}                  # colour -> Array[Texture2D]
var particle_tex: Array = []
var coin_tex: Array = []

var board_root: Node2D
var piece_root: Node2D
var fx_root: Node2D

var selected := Vector2i(-999, -999)
var busy := false
var playing := false
var gen := 0

var score := 0
var best := 0
var time_left := 0.0
var combo := 0
var matches_done := 0

var lbl_score: Label
var lbl_best: Label
var lbl_time: Label
var bar_fill: Panel
var bar_width := 600.0
var lbl_hint: Label

var menu_layer: CanvasLayer
var over_layer: CanvasLayer
var lbl_over_score: Label
var lbl_over_best: Label
var lbl_over_combo: Label
var btn_restart: Button
var _bar_col := Color(0, 0, 0, 0)

var sfx_streams := {}
var sfx_players: Array = []
var sfx_i := 0
var idle_time := 0.0
var press_cell = null
var press_pos := Vector2.ZERO
var sel_marker: Sprite2D

# ================================================================== READY
func _ready() -> void:
	randomize()
	_load_assets()
	_build_audio()
	_build_geometry()
	_build_background()
	_build_board()
	_build_hud()
	_build_menu()
	_build_game_over()
	_load_best()
	_populate_backdrop()

	if _has_cli("--shots"):
		_shots()
	elif _has_cli("--selftest"):
		_selftest()


# ================================================================== ASSETS
func _load_assets() -> void:
	for p in CANDY_PATHS:
		candy_tex.append(load(p))
	for c in ["red", "blue", "green", "pink"]:
		var arr: Array = []
		for i in range(1, 6):
			arr.append(load("res://assets/candy/explosion%s0%d.png" % [c, i]))
		boom_frames[c] = arr
	for i in range(1, 6):
		particle_tex.append(load("res://assets/fx/particles/particleWhite_%d.png" % i))
	for i in range(1, 9):
		coin_tex.append(load("res://assets/fx/coins/coin_%02d.png" % i))


# ================================================================== GEOMETRY
func _build_audio() -> void:
	for n in ["swap", "match", "big", "fail", "over", "click"]:
		var p := "res://assets/sfx/sfx_%s.wav" % n
		if ResourceLoader.exists(p):
			sfx_streams[n] = load(p)
	for i in range(8):
		var ap := AudioStreamPlayer.new()
		ap.bus = "Master"
		add_child(ap)
		sfx_players.append(ap)


func _play(sound: String, pitch: float = 1.0) -> void:
	if not sfx_streams.has(sound) or sfx_players.is_empty():
		return
	var ap: AudioStreamPlayer = sfx_players[sfx_i]
	sfx_i = (sfx_i + 1) % sfx_players.size()
	ap.stream = sfx_streams[sound]
	ap.pitch_scale = clampf(pitch, 0.5, 2.0)
	ap.play()


func _build_geometry() -> void:
	for q in range(-BOARD_RADIUS, BOARD_RADIUS + 1):
		for r in range(-BOARD_RADIUS, BOARD_RADIUS + 1):
			if abs(q + r) <= BOARD_RADIUS:
				cells.append(Vector2i(q, r))

	for q in range(-BOARD_RADIUS, BOARD_RADIUS + 1):
		var col: Array = []
		for c in cells:
			if c.x == q:
				col.append(c)
		col.sort_custom(func(a, b): return a.y < b.y)
		columns.append(col)

	for c in cells:
		var ns: Array = []
		for d in NEIGHBORS:
			var n: Vector2i = c + d
			if _in_board(n):
				ns.append(n)
		neighbours[c] = ns


func _in_board(c: Vector2i) -> bool:
	return abs(c.x) <= BOARD_RADIUS and abs(c.y) <= BOARD_RADIUS and abs(c.x + c.y) <= BOARD_RADIUS


func _cell_pos(c: Vector2i) -> Vector2:
	return Vector2(COL_STEP * c.x, ROW_STEP * (c.y + 0.5 * c.x))


# ================================================================== BACKGROUND
func _build_background() -> void:
	var cl := CanvasLayer.new()
	cl.layer = -10
	add_child(cl)

	var bg := ColorRect.new()
	bg.color = Color("#150f26")
	bg.size = Vector2(720, 1280)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(bg)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([
		Color(0.13, 0.07, 0.24, 1.0),
		Color(0.24, 0.13, 0.40, 1.0),
		Color(0.08, 0.05, 0.16, 1.0),
	])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.0, 0.0)
	gt.fill_to = Vector2(0.0, 1.0)
	gt.width = 8
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.size = Vector2(720, 1280)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(tr)

	# soft radial glow behind the board
	var rg := Gradient.new()
	rg.offsets = PackedFloat32Array([0.0, 1.0])
	rg.colors = PackedColorArray([
		Color(0.45, 0.26, 0.75, 0.55),
		Color(0.45, 0.26, 0.75, 0.0),
	])
	var rgt := GradientTexture2D.new()
	rgt.gradient = rg
	rgt.fill = GradientTexture2D.FILL_RADIAL
	rgt.fill_from = Vector2(0.5, 0.5)
	rgt.fill_to = Vector2(1.0, 0.5)
	rgt.width = 256
	rgt.height = 256
	var glow := Sprite2D.new()
	glow.texture = rgt
	glow.position = Vector2(360, 590)
	glow.scale = Vector2(3.2, 4.0)
	cl.add_child(glow)

	# playful floating balls as menu backdrop decoration
	var deco := Node2D.new()
	deco.z_index = -5
	cl.add_child(deco)
	var deco_paths := [
		"res://assets/fx/balls/ballBlue_02.png",
		"res://assets/fx/balls/ballYellow_03.png",
		"res://assets/fx/balls/ballGrey_02.png",
		"res://assets/fx/coins/coin_06.png",
	]
	var spots := [
		Vector2(86, 226), Vector2(648, 330), Vector2(64, 1080), Vector2(660, 1128),
		Vector2(150, 1230), Vector2(580, 120), Vector2(300, 70),
	]
	for i in range(spots.size()):
		var s := Sprite2D.new()
		s.texture = load(deco_paths[i % deco_paths.size()])
		s.position = spots[i]
		var k: float = 0.30 + 0.14 * float(i % 3)
		s.scale = Vector2(k, k)
		s.modulate = Color(1, 1, 1, 0.30)
		deco.add_child(s)
		var tw := create_tween().set_loops()
		var off := 8.0 + 5.0 * float(i % 3)
		tw.tween_property(s, "position:y", spots[i].y - off, 1.6 + 0.3 * float(i % 4)).set_trans(Tween.TRANS_SINE)
		tw.tween_property(s, "position:y", spots[i].y, 1.6 + 0.3 * float(i % 4)).set_trans(Tween.TRANS_SINE)


# ================================================================== BOARD
func _hex_outline(centre: Vector2) -> Array:
	var r: float = HEX_W * 0.5
	var h: float = HEX_H * 0.5
	return [
		centre + Vector2(r, 0.0),
		centre + Vector2(r * 0.5, -h),
		centre + Vector2(-r * 0.5, -h),
		centre + Vector2(-r, 0.0),
		centre + Vector2(-r * 0.5, h),
		centre + Vector2(r * 0.5, h),
	]


func _cross2(o: Vector2, a: Vector2, b: Vector2) -> float:
	return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)


func _convex_hull(points: Array) -> PackedVector2Array:
	var pts: Array = points.duplicate()
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		if absf(a.x - b.x) > 0.001:
			return a.x < b.x
		return a.y < b.y)
	var n: int = pts.size()
	if n < 3:
		return PackedVector2Array(pts)
	var lower: Array = []
	for p in pts:
		while lower.size() >= 2 and _cross2(lower[-2], lower[-1], p) <= 0.0:
			lower.pop_back()
		lower.append(p)
	var upper: Array = []
	for i in range(n - 1, -1, -1):
		var p: Vector2 = pts[i]
		while upper.size() >= 2 and _cross2(upper[-2], upper[-1], p) <= 0.0:
			upper.pop_back()
		upper.append(p)
	lower.pop_back()
	upper.pop_back()
	return PackedVector2Array(lower + upper)


func _build_plate() -> void:
	var corners: Array = []
	for c in cells:
		for p in _hex_outline(_cell_pos(c)):
			corners.append(p)
	var hull := _convex_hull(corners)
	if hull.size() < 3:
		return

	var rim := Polygon2D.new()
	rim.polygon = hull
	rim.color = Color(0.38, 0.26, 0.62, 0.85)
	rim.scale = Vector2(1.035, 1.045)
	rim.z_index = -5
	board_root.add_child(rim)

	var plate := Polygon2D.new()
	plate.polygon = hull
	plate.color = Color("#241a3d")
	plate.z_index = -4
	board_root.add_child(plate)


func _build_board() -> void:
	board_root = Node2D.new()
	board_root.position = BOARD_CENTER
	board_root.scale = Vector2(BOARD_SCALE, BOARD_SCALE)
	add_child(board_root)

	_build_plate()

	var tile_tex: Texture2D = load(BOARD_TILE)
	var ts: float = HEX_W / float(tile_tex.get_width())

	for c in cells:
		var rim := Sprite2D.new()
		rim.texture = tile_tex
		rim.position = _cell_pos(c)
		rim.scale = Vector2(ts * 1.09, ts * 1.09)
		rim.modulate = RIM_TINT
		rim.z_index = -2
		board_root.add_child(rim)

		var s := Sprite2D.new()
		s.texture = tile_tex
		s.position = _cell_pos(c)
		s.scale = Vector2(ts, ts)
		s.modulate = CELL_TINT
		s.z_index = -1
		board_root.add_child(s)

	piece_root = Node2D.new()
	piece_root.z_index = 2
	board_root.add_child(piece_root)

	sel_marker = Sprite2D.new()
	sel_marker.texture = tile_tex
	sel_marker.scale = Vector2(ts * 1.10, ts * 1.10)
	sel_marker.modulate = Color(1.75, 1.60, 1.10, 0.95)
	sel_marker.z_index = 1
	sel_marker.visible = false
	board_root.add_child(sel_marker)

	fx_root = Node2D.new()
	fx_root.z_index = 8
	board_root.add_child(fx_root)


# ================================================================== HUD
func _build_hud() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 10
	add_child(cl)
	var root := Control.new()
	root.size = Vector2(720, 1280)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(root)

	var cap := _label("СЧЁТ", 20, Color(0.72, 0.64, 0.95))
	cap.position = Vector2(0, 16)
	cap.size = Vector2(720, 26)
	root.add_child(cap)

	lbl_score = _label("0", 58, Color(1, 1, 1))
	lbl_score.position = Vector2(0, 36)
	lbl_score.size = Vector2(720, 74)
	root.add_child(lbl_score)

	lbl_best = _label("Рекорд: 0", 22, Color(1.0, 0.82, 0.40))
	lbl_best.position = Vector2(0, 120)
	lbl_best.size = Vector2(720, 28)
	root.add_child(lbl_best)

	# timer bar
	var bar_bg := Panel.new()
	var sb := _style(Color(0.10, 0.07, 0.19, 0.9), 18)
	sb.border_width_bottom = 3
	sb.border_color = Color(0.32, 0.24, 0.52)
	bar_bg.add_theme_stylebox_override("panel", sb)
	bar_bg.position = Vector2(60, 152)
	bar_bg.size = Vector2(bar_width, 30)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_bg)

	bar_fill = Panel.new()
	bar_fill.add_theme_stylebox_override("panel", _style(Color("#ffd166"), 15))
	bar_fill.position = Vector2(60, 152)
	bar_fill.size = Vector2(bar_width, 30)
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_fill)

	lbl_time = _label("90", 22, Color(0.10, 0.07, 0.16))
	lbl_time.add_theme_constant_override("outline_size", 0)
	lbl_time.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	lbl_time.position = Vector2(60, 152)
	lbl_time.size = Vector2(bar_width, 30)
	root.add_child(lbl_time)

	lbl_hint = _label("Меняй местами соседние конфеты", 22, Color(0.70, 0.63, 0.92))
	lbl_hint.position = Vector2(0, 1030)
	lbl_hint.size = Vector2(720, 30)
	lbl_hint.visible = false
	root.add_child(lbl_hint)

	btn_restart = _button("Заново", Vector2(360 - 120, 1078), Vector2(240, 74), _on_restart)
	btn_restart.visible = false
	root.add_child(btn_restart)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.10))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _style(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.anti_aliasing = true
	return sb


func _button(text: String, pos: Vector2, size: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = size
	b.add_theme_font_size_override("font_size", 30)
	b.add_theme_color_override("font_color", Color(0.10, 0.06, 0.16))
	b.add_theme_color_override("font_hover_color", Color(0.10, 0.06, 0.16))
	b.add_theme_color_override("font_pressed_color", Color(0.20, 0.14, 0.30))
	b.add_theme_stylebox_override("normal", _btn_style(Color("#ffd166"), Color("#c99a20")))
	b.add_theme_stylebox_override("hover", _btn_style(Color("#ffe08a"), Color("#e0b030")))
	b.add_theme_stylebox_override("pressed", _btn_style(Color("#e0b850"), Color("#a87d18")))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := _style(bg, 22)
	sb.border_width_bottom = 6
	sb.border_color = border
	sb.content_margin_top = 8
	sb.content_margin_bottom = 12
	return sb


# ================================================================== MENU
func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 20
	add_child(menu_layer)
	var root := Control.new()
	root.size = Vector2(720, 1280)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.10, 0.82)
	dim.size = Vector2(720, 1280)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var t1 := _label("CANDY", 92, Color("#ffd166"))
	t1.position = Vector2(0, 300)
	t1.size = Vector2(720, 100)
	root.add_child(t1)
	var t2 := _label("HEX", 92, Color("#7fe3ff"))
	t2.position = Vector2(0, 386)
	t2.size = Vector2(720, 100)
	root.add_child(t2)

	var sub := _label("Гексагональная три-в-ряд", 28, Color(0.80, 0.74, 0.98))
	sub.position = Vector2(0, 500)
	sub.size = Vector2(720, 40)
	root.add_child(sub)

	var rules := _label("90 секунд. Собирай по 3 и больше.\nСерии из 4+ добавляют время.", 24,
		Color(0.72, 0.66, 0.90))
	rules.position = Vector2(0, 566)
	rules.size = Vector2(720, 80)
	root.add_child(rules)

	var play := _button("ИГРАТЬ", Vector2(360 - 150, 700), Vector2(300, 92), _on_play)
	play.add_theme_font_size_override("font_size", 40)
	root.add_child(play)

	var credit := _label("Графика: Kenney.nl (CC0)", 18, Color(0.55, 0.50, 0.72))
	credit.position = Vector2(0, 1200)
	credit.size = Vector2(720, 30)
	root.add_child(credit)


func _build_game_over() -> void:
	over_layer = CanvasLayer.new()
	over_layer.layer = 22
	over_layer.visible = false
	add_child(over_layer)
	var root := Control.new()
	root.size = Vector2(720, 1280)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_layer.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.10, 0.86)
	dim.size = Vector2(720, 1280)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var panel := Panel.new()
	var sb := _style(Color(0.16, 0.10, 0.28, 0.98), 36)
	sb.border_width_left = 4
	sb.border_width_right = 4
	sb.border_width_top = 4
	sb.border_width_bottom = 4
	sb.border_color = Color(0.55, 0.40, 0.85)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(70, 340)
	panel.size = Vector2(580, 600)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)

	var t := _label("ВРЕМЯ ВЫШЛО", 44, Color("#ffd166"))
	t.position = Vector2(70, 380)
	t.size = Vector2(580, 60)
	root.add_child(t)

	var cap := _label("Твой счёт", 24, Color(0.75, 0.68, 0.92))
	cap.position = Vector2(70, 470)
	cap.size = Vector2(580, 30)
	root.add_child(cap)

	lbl_over_score = _label("0", 84, Color(1, 1, 1))
	lbl_over_score.position = Vector2(70, 500)
	lbl_over_score.size = Vector2(580, 96)
	root.add_child(lbl_over_score)

	lbl_over_combo = _label("", 24, Color("#7fe3ff"))
	lbl_over_combo.position = Vector2(70, 600)
	lbl_over_combo.size = Vector2(580, 30)
	root.add_child(lbl_over_combo)

	lbl_over_best = _label("Рекорд: 0", 26, Color(1.0, 0.82, 0.40))
	lbl_over_best.position = Vector2(70, 640)
	lbl_over_best.size = Vector2(580, 34)
	root.add_child(lbl_over_best)

	var again := _button("ЕЩЁ РАЗ", Vector2(70 + 290 - 160, 760), Vector2(320, 92), _on_play)
	again.add_theme_font_size_override("font_size", 38)
	root.add_child(again)


# ================================================================== GAME FLOW
func _on_play() -> void:
	_play("click")
	menu_layer.visible = false
	over_layer.visible = false
	lbl_hint.visible = true
	btn_restart.visible = true
	_new_game()


func _on_restart() -> void:
	if busy:
		return
	over_layer.visible = false
	_new_game()


func _populate_backdrop() -> void:
	for c in cells:
		grid[c] = randi() % CANDY_PATHS.size()
	_fix_initial_matches()
	for c in cells:
		_spawn_piece(c, grid[c], _cell_pos(c))


func _new_game() -> void:
	gen += 1
	busy = false
	playing = false

	for c in piece_nodes.keys():
		var n = piece_nodes[c]
		if is_instance_valid(n):
			n.queue_free()
	piece_nodes.clear()
	grid.clear()
	selected = Vector2i(-999, -999)
	if is_instance_valid(sel_marker):
		sel_marker.visible = false

	for c in cells:
		grid[c] = randi() % CANDY_PATHS.size()
	_fix_initial_matches()

	var guard := 0
	while not _has_move() and guard < 40:
		guard += 1
		for c in cells:
			grid[c] = randi() % CANDY_PATHS.size()
		_fix_initial_matches()

	for c in cells:
		var s := _spawn_piece(c, grid[c], _cell_pos(c))
		s.scale = Vector2.ZERO
		var tw := create_tween()
		tw.tween_property(s, "scale", s.get_meta("base_scale"), 0.32) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT) \
			.set_delay(0.012 * float(c.x + BOARD_RADIUS) + 0.010 * float(c.y + BOARD_RADIUS))

	score = 0
	combo = 0
	matches_done = 0
	time_left = START_TIME
	playing = true
	_update_hud()


func _game_over() -> void:
	if not playing:
		return
	playing = false
	gen += 1
	_play("over")
	if score > best:
		best = score
		_save_best()
	lbl_over_score.text = str(score)
	lbl_over_best.text = "Рекорд: %d" % best
	lbl_over_combo.text = "Совпадений: %d" % matches_done if matches_done > 0 else ""
	over_layer.visible = true
	_update_hud()


func _on_restart_btn() -> void:
	_on_play()


# ================================================================== PROCESS
func _process(delta: float) -> void:
	if playing:
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
			_update_hud()
			_game_over()
			return
		if not busy:
			idle_time += delta
			if idle_time > 6.5:
				idle_time = 0.0
				_hint()
	_update_hud()


func _hint() -> void:
	if busy or not playing:
		return
	var mv := _find_any_move()
	if mv.is_empty():
		return
	for c in mv:
		var n = piece_nodes.get(c)
		if not is_instance_valid(n):
			continue
		var node: Node2D = n
		var base: Vector2 = node.get_meta("base_scale", Vector2.ONE)
		var tw := create_tween()
		tw.tween_property(node, "scale", base * 1.24, 0.24).set_trans(Tween.TRANS_SINE)
		tw.tween_property(node, "scale", base, 0.34).set_trans(Tween.TRANS_SINE)


func _update_hud() -> void:
	if lbl_score == null:
		return
	lbl_score.text = str(score)
	lbl_best.text = "Рекорд: %d" % best
	var frac: float = clampf(time_left / START_TIME, 0.0, 1.0)
	bar_fill.size = Vector2(maxf(2.0, bar_width * frac), 30)
	var col := Color("#ffd166")
	if frac < 0.30:
		col = Color("#ff6b6b")
	elif frac < 0.60:
		col = Color("#ffa94d")
	if col != _bar_col:
		_bar_col = col
		bar_fill.add_theme_stylebox_override("panel", _style(col, 15))
	lbl_time.text = "%d" % int(ceil(time_left))


# ================================================================== INPUT
func _unhandled_input(event: InputEvent) -> void:
	if not playing or busy:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press_pos = event.position
			press_cell = _pick_cell(board_root.to_local(event.position))
			idle_time = 0.0
		else:
			var start = press_cell
			press_cell = null
			if start == null:
				return
			var target = _pick_cell(board_root.to_local(event.position))
			var dragged: bool = event.position.distance_to(press_pos) > 16.0
			if target != null and target != start and _adjacent(start, target) and dragged:
				# swipe: swap straight away
				if selected.x != -999:
					_set_highlight(selected, false)
					selected = Vector2i(-999, -999)
				_try_swap(start, target)
			else:
				_tap_cell(start)


func _pick_cell(local: Vector2):
	var best_d := 1e9
	var best_c = null
	for c in cells:
		var d: float = local.distance_squared_to(_cell_pos(c))
		if d < best_d:
			best_d = d
			best_c = c
	if best_c == null:
		return null
	if best_d > 62.0 * 62.0:
		return null
	return best_c


func _tap_cell(c: Vector2i) -> void:
	if selected.x == -999:
		selected = c
		_set_highlight(c, true)
		return
	if selected == c:
		_set_highlight(c, false)
		selected = Vector2i(-999, -999)
		return
	if _adjacent(selected, c):
		var a: Vector2i = selected
		_set_highlight(a, false)
		selected = Vector2i(-999, -999)
		_try_swap(a, c)
	else:
		_set_highlight(selected, false)
		selected = c
		_set_highlight(c, true)


func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return NEIGHBORS.has(b - a)


func _set_highlight(c: Vector2i, on: bool) -> void:
	if is_instance_valid(sel_marker):
		if on:
			sel_marker.position = _cell_pos(c)
			sel_marker.visible = true
		else:
			sel_marker.visible = false
	var n = piece_nodes.get(c)
	if not is_instance_valid(n):
		return
	var base: Vector2 = n.get_meta("base_scale", Vector2.ONE)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(n, "scale", base * (1.18 if on else 1.0), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "modulate", Color(1.45, 1.38, 1.15) if on else Color(1, 1, 1), 0.12)

# ================================================================== SWAP
func _try_swap(a: Vector2i, b: Vector2i) -> void:
	busy = true
	var g := gen
	var ta: int = grid[a]
	var tb: int = grid[b]
	var pa = piece_nodes[a]
	var pb = piece_nodes[b]

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(pa, "position", _cell_pos(b), SWAP_TIME).set_trans(Tween.TRANS_SINE)
	tw.tween_property(pb, "position", _cell_pos(a), SWAP_TIME).set_trans(Tween.TRANS_SINE)
	await tw.finished
	if g != gen or not is_instance_valid(pa) or not is_instance_valid(pb):
		return

	grid[a] = tb
	grid[b] = ta
	piece_nodes[a] = pb
	piece_nodes[b] = pa
	_play("swap")

	if _find_matches().is_empty():
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(pa, "position", _cell_pos(a), SWAP_TIME).set_trans(Tween.TRANS_SINE)
		t2.tween_property(pb, "position", _cell_pos(b), SWAP_TIME).set_trans(Tween.TRANS_SINE)
		await t2.finished
		if g != gen:
			return
		grid[a] = ta
		grid[b] = tb
		piece_nodes[a] = pa
		piece_nodes[b] = pb
		_shake(5.0)
		_play("fail")
		busy = false
		return

	await _resolve(g)
	if g != gen:
		return
	busy = false
	if playing and not _has_move():
		await _reshuffle(g)


# ================================================================== RESOLVE
func _resolve(g: int) -> void:
	combo = 0
	while g == gen:
		var m := _find_matches()
		if m.is_empty():
			break
		combo += 1
		await _clear_cells(m, g)
		if g != gen:
			return
		await _apply_gravity(g)
		if g != gen:
			return
		await _refill(g)
		if g != gen:
			return
	combo = 0


func _find_matches() -> Array:
	var marked := {}
	for c in cells:
		var t: int = grid.get(c, -1)
		if t == -1:
			continue
		for d in LINE_DIRS:
			var prev: Vector2i = c + (d as Vector2i) * -1
			if _in_board(prev) and grid.get(prev, -1) == t:
				continue
			var run: Array = []
			var cur: Vector2i = c
			while _in_board(cur) and grid.get(cur, -1) == t:
				run.append(cur)
				cur = cur + d
			if run.size() >= 3:
				for x in run:
					marked[x] = true
	return marked.keys()


func _clear_cells(m: Array, g: int) -> void:
	var count := m.size()
	var gained: int = 0
	var mult: int = maxi(combo, 1)
	var base: int = 20
	gained = count * base * mult
	score += gained
	matches_done += count
	if score > best:
		best = score
	if count >= 4:
		_play("big")
	else:
		_play("match", 1.0 + 0.07 * float(maxi(combo, 1) - 1))

	if count >= 4:
		time_left = minf(MAX_TIME, time_left + (1.0 if count < 5 else 2.0))

	# clear animation, one tween for everything
	var tw := create_tween()
	tw.set_parallel(true)
	for c in m:
		var t: int = grid.get(c, -1)
		if t == -1:
			continue
		_boom(c, t)
		var n = piece_nodes.get(c)
		if is_instance_valid(n):
			var node: Node2D = n
			tw.tween_property(node, "scale", Vector2.ZERO, CLEAR_TIME * 0.85) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(node, "modulate:a", 0.0, CLEAR_TIME * 0.85)
			tw.tween_callback(func():
				if is_instance_valid(node):
					node.queue_free()
			).set_delay(CLEAR_TIME * 0.85)
		piece_nodes.erase(c)
		grid[c] = -1

	_popup(m, gained, mult)
	if mult >= 3:
		_shake(4.0 + 2.0 * float(mini(mult, 5)))

	await _wait(CLEAR_TIME)


func _apply_gravity(g: int) -> void:
	var moves: Array = []
	for col in columns:
		var occupied: Array = []
		for i in range(col.size() - 1, -1, -1):
			var c: Vector2i = col[i]
			if grid.get(c, -1) != -1:
				occupied.append(c)
		for k in range(occupied.size()):
			var dst: Vector2i = col[col.size() - 1 - k]
			var src: Vector2i = occupied[k]
			if src == dst:
				continue
			grid[dst] = grid[src]
			grid[src] = -1
			piece_nodes[dst] = piece_nodes[src]
			piece_nodes.erase(src)
			moves.append([piece_nodes[dst], _cell_pos(dst)])

	if moves.is_empty():
		return

	var tw := create_tween()
	tw.set_parallel(true)
	for mv in moves:
		if is_instance_valid(mv[0]):
			tw.tween_property(mv[0], "position", mv[1], FALL_TIME) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished


func _refill(g: int) -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	var any := false
	for col in columns:
		var idx := 0
		for c in col:
			if grid.get(c, -1) == -1:
				var t: int = randi() % CANDY_PATHS.size()
				var start: Vector2 = _cell_pos(c) + Vector2(0.0, -ROW_STEP * 0.95)
				var s := _spawn_piece(c, t, start)
				var node: Node2D = s
				node.modulate.a = 0.0
				tw.tween_property(node, "position", _cell_pos(c), FALL_TIME + 0.05) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT) \
					.set_delay(0.02 * idx)
				tw.tween_property(node, "modulate:a", 1.0, (FALL_TIME + 0.05) * 0.45) \
					.set_delay(0.02 * idx)
				any = true
			idx += 1
	if not any:
		tw.kill()
		return
	await tw.finished


func _reshuffle(g: int) -> void:
	busy = true
	var types: Array = []
	for c in cells:
		types.append(grid[c])

	var ok := false
	for attempt in range(120):
		types.shuffle()
		for i in range(cells.size()):
			grid[cells[i]] = types[i]
		if _find_matches().is_empty() and _has_move():
			ok = true
			break
	if not ok:
		busy = false
		return

	var tw := create_tween()
	tw.set_parallel(true)
	for c in cells:
		var n = piece_nodes.get(c)
		if is_instance_valid(n):
			var node: Node2D = n
			tw.tween_property(node, "scale", Vector2.ZERO, 0.18)
	await tw.finished
	if g != gen:
		return

	for c in cells:
		var n = piece_nodes.get(c)
		if is_instance_valid(n):
			(n as Sprite2D).texture = candy_tex[grid[c]]

	var tw2 := create_tween()
	tw2.set_parallel(true)
	for c in cells:
		var n = piece_nodes.get(c)
		if is_instance_valid(n):
			var node: Node2D = n
			tw2.tween_property(node, "scale", node.get_meta("base_scale", Vector2.ONE), 0.26) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw2.finished
	busy = false


func _has_move() -> bool:
	for c in cells:
		for n in neighbours.get(c, []):
			var a: int = grid.get(c, -1)
			var b: int = grid.get(n, -1)
			if a == -1 or b == -1 or a == b:
				continue
			grid[c] = b
			grid[n] = a
			var m := _find_matches()
			grid[c] = a
			grid[n] = b
			if not m.is_empty():
				return true
	return false


# ================================================================== PIECES
func _spawn_piece(c: Vector2i, type: int, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	var tex: Texture2D = candy_tex[type]
	s.texture = tex
	var m: float = maxf(float(tex.get_width()), float(tex.get_height()))
	var k: float = CANDY_BOX / m
	s.scale = Vector2(k, k)
	s.set_meta("base_scale", Vector2(k, k))
	s.position = at
	s.z_index = 2
	piece_root.add_child(s)
	piece_nodes[c] = s
	grid[c] = type
	return s


# ================================================================== FX
func _boom(c: Vector2i, type: int) -> void:
	var colour: String = BOOM_COLORS[type]
	var frames: Array = boom_frames[colour]
	var a := AnimatedSprite2D.new()
	var sf := SpriteFrames.new()
	sf.add_animation("b")
	sf.set_animation_speed("b", 34.0)
	sf.set_animation_loop("b", false)
	for f in frames:
		sf.add_frame("b", f)
	a.sprite_frames = sf
	a.animation = "b"
	a.position = _cell_pos(c)
	a.scale = Vector2(0.62, 0.62)
	a.z_index = 9
	fx_root.add_child(a)
	a.play("b")
	a.animation_finished.connect(func():
		if is_instance_valid(a):
			a.queue_free()
	)

	# spark particles
	for i in range(4):
		var p := Sprite2D.new()
		p.texture = particle_tex[randi() % particle_tex.size()]
		p.position = _cell_pos(c)
		var k: float = 0.13 + randf() * 0.09
		p.scale = Vector2(k, k)
		p.modulate = Color(1, 1, 1, 0.95)
		p.z_index = 10
		fx_root.add_child(p)
		var ang: float = randf() * TAU
		var dist: float = 30.0 + randf() * 24.0
		var target: Vector2 = _cell_pos(c) + Vector2(cos(ang), sin(ang)) * dist
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "position", target, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, 0.36)
		tw.tween_property(p, "scale", Vector2.ZERO, 0.36)
		var node: Node2D = p
		tw.tween_callback(func():
			if is_instance_valid(node):
				node.queue_free()
		).set_delay(0.38)


func _popup(group: Array, amount: int, mult: int) -> void:
	var sum := Vector2.ZERO
	for c in group:
		sum += _cell_pos(c)
	var centre: Vector2 = sum / float(maxi(group.size(), 1))
	centre.x = clampf(centre.x, -300.0, 300.0)
	centre.y = clampf(centre.y, -400.0, 400.0)

	var l := Label.new()
	l.text = "+%d" % amount
	if mult > 1:
		l.text += "  x%d" % mult
	l.add_theme_font_size_override("font_size", 30 + mini(mult, 5) * 4)
	l.add_theme_color_override("font_color", Color("#ffd166") if mult < 3 else Color("#7fe3ff"))
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.12))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(240, 44)
	l.position = centre - Vector2(120, 22)
	l.z_index = 20
	fx_root.add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 78.0, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.75).set_delay(0.25)
	var node: CanvasItem = l
	tw.tween_callback(func():
		if is_instance_valid(node):
			node.queue_free()
	).set_delay(1.02)


func _shake(amount: float) -> void:
	var tw := create_tween()
	for i in range(4):
		var off := Vector2(randf_range(-amount, amount), randf_range(-amount, amount))
		tw.tween_property(board_root, "position", BOARD_CENTER + off, 0.035)
	tw.tween_property(board_root, "position", BOARD_CENTER, 0.07)


# ================================================================== HELPERS
func _fix_initial_matches() -> void:
	var guard := 0
	while guard < 300:
		guard += 1
		var m := _find_matches()
		if m.is_empty():
			return
		for c in m:
			grid[c] = randi() % CANDY_PATHS.size()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _load_best() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		best = int(cf.get_value("score", "best", 0))
	_update_hud()


func _save_best() -> void:
	var cf := ConfigFile.new()
	cf.set_value("score", "best", best)
	cf.save(SAVE_PATH)


func _has_cli(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)


# ================================================================== SELFTEST
func _invariants_ok(step: int) -> bool:
	var problems: Array = []
	for c in cells:
		if grid.get(c, -1) == -1:
			problems.append("empty cell %s" % str(c))
		if not piece_nodes.has(c) or not is_instance_valid(piece_nodes[c]):
			problems.append("missing piece %s" % str(c))
	var m := _find_matches()
	if not m.is_empty():
		problems.append("leftover match (%d cells)" % m.size())
	if piece_nodes.size() != cells.size():
		problems.append("piece_nodes=%d cells=%d" % [piece_nodes.size(), cells.size()])
	if not problems.is_empty():
		print("[selftest] FAIL step ", step, ": ", problems.slice(0, 4))
		return false
	return true


func _selftest() -> void:
	Engine.time_scale = 8.0
	print("[selftest] start")
	_on_play()
	await _wait(0.6)
	print("[selftest] initial cells=", cells.size(), " has_move=", _has_move())

	var fails := 0
	var reshuffles := 0
	for i in range(140):
		if not playing:
			break
		time_left = START_TIME  # keep the run alive
		var mv := _find_any_move()
		if mv.is_empty():
			reshuffles += 1
			await _reshuffle(gen)
			if not _invariants_ok(i):
				fails += 1
				break
			continue
		selected = Vector2i(-999, -999)
		await _try_swap(mv[0], mv[1])
		if not _invariants_ok(i):
			fails += 1
			break
		if i % 20 == 0:
			print("[selftest] step ", i, " score=", score, " reshuffles=", reshuffles)

	print("[selftest] result fails=", fails, " score=", score,
		" matches=", matches_done, " reshuffles=", reshuffles)

	# exercise the "no moves left" reshuffle path explicitly
	await _reshuffle(gen)
	if not _invariants_ok(-2):
		fails += 1
	if not _has_move():
		print("[selftest] FAIL: reshuffle produced a dead board")
		fails += 1
	else:
		print("[selftest] reshuffle produced a playable board")

	print("[selftest] ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit()


# ================================================================== SCREENSHOTS
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var dir: String = ProjectSettings.globalize_path("res://screenshots")
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir + "/" + name + ".png")
	print("[shot] ", name)


func _find_any_move() -> Array:
	for c in cells:
		for n in neighbours.get(c, []):
			var a: int = grid.get(c, -1)
			var b: int = grid.get(n, -1)
			if a == -1 or b == -1 or a == b:
				continue
			grid[c] = b
			grid[n] = a
			var m := _find_matches()
			grid[c] = a
			grid[n] = b
			if not m.is_empty():
				return [c, n]
	return []


func _wait_idle() -> void:
	var guard := 0
	while busy and guard < 400:
		guard += 1
		await _wait(0.04)


func _do_move() -> bool:
	if busy:
		return false
	var mv := _find_any_move()
	if mv.is_empty():
		return false
	selected = Vector2i(-999, -999)
	_try_swap(mv[0], mv[1])
	return true


func _shots() -> void:
	# force a 9:16 framebuffer so captures match the phone layout
	get_window().size = Vector2i(720, 1280)
	await _wait(0.35)
	await RenderingServer.frame_post_draw
	print("[shots] framebuffer = ", get_viewport().get_texture().get_image().get_size())

	await _wait(0.7)
	await _shot("01_menu")

	_on_play()
	await _wait(1.7)
	await _shot("02_board")

	# catch the very first clear in progress (explosion + floating score)
	_do_move()
	await _wait(0.20)
	await _shot("03_match")
	await _wait_idle()

	# build up a bit of score
	for i in range(6):
		if not _do_move():
			break
		await _wait_idle()
	await _wait(0.6)
	await _shot("04_playing")

	# selected piece highlight
	await _wait_idle()
	var pick := Vector2i(0, 0)
	if piece_nodes.has(pick):
		selected = pick
		_set_highlight(pick, true)
		await _wait(0.35)
		await _shot("05_selected")
		_set_highlight(pick, false)
		selected = Vector2i(-999, -999)

	# game over
	await _wait_idle()
	time_left = 0.35
	await _wait(1.2)
	await _shot("06_gameover")

	print("[shots] done")
	get_tree().quit()
