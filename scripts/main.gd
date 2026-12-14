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

# per-candy burst orb sprite (12-frame strip, 48x48)
const ORB_KEYS = ["magma", "soap", "ice", "light", "sound", "fire"]
const ORB_FRAMES := 12
const ORB_SCALE := 1.55

# big-cascade star burst (20 frames on a 5x4 grid, 192x384 each)
const BURST_COLS := 5
const BURST_ROWS := 4

const MODE_TIMED := 0
const MODE_ZEN := 1
const MODE_LEVEL := 2

const ALCHEMY_NAMES := [
	"lv01_fire", "lv02_water", "lv03_earth", "lv04_air", "lv05_storm",
	"lv06_eclipse", "lv07_sun", "lv08_dragon", "lv09_orb", "lv10_sigil",
	"blk_stone", "blk_ice", "blk_stone_inner", "blk_ice_inner",
	"bonus_bomb", "bonus_rainbow", "bonus_time",
	"icon_lock", "icon_star", "icon_cauldron",
]

# ------------------------------------------------------------------ state
var cells: Array = []                  # Array[Vector2i], all playable cells
var columns: Array = []                # Array[Array[Vector2i]], per q, top->bottom
var neighbours := {}                   # Vector2i -> Array[Vector2i]

var grid := {}                         # Vector2i -> candy type (-1 = empty)
var piece_nodes := {}                  # Vector2i -> Sprite2D

var candy_tex: Array = []
var chapter_tex: Array = []      # per chapter: Array[Texture2D] of 6 pieces
var piece_tex: Array = []        # the set currently on the board
var piece_labels: Array = []     # matching human-readable names
var piece_box := 64.0            # target size of a piece in board units
var tile_nodes: Array = []       # per cell: [rim sprite, tile sprite]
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
var bar_bg: Panel
var lbl_mode: Label
var btn_menu: Button
var hud_fx: Control

var orb_frames := {}
var burst_frames := {}
var vfx_frames := {}
var coin_frames: SpriteFrames
var petal_tex: Array = []
var leaf_tex: Array = []
var ambient_root: Node2D

var mode := 0
var best_at_start := 0
var best_celebrated := false

# --- campaign state
var alchemy := {}
var current_level := 0
var moves_left := 0
var moves_total := 0
var goals: Array = []
var collected := {}
var ice := {}
var stones := {}
var stone_nodes := {}
var ice_total := 0
var stones_total := 0
var unlocked := 1
var level_stars := {}
var level_result := 0
var stars_earned := 0
var cur_bonus := "none"
var _stone_phase := 0.0
var bg_art: TextureRect
var bg_veil: ColorRect
var bg_video: VideoStreamPlayer
var _headless := false

const CHAPTER_BACKDROPS := [
	"res://assets/alchemy/lab.png",
	"res://assets/alchemy/lab_arcane.png",
	"res://assets/alchemy/lab_cauldron.png",
]
const CHAPTER_VIDEO := [
	"res://assets/video/lab_water.ogv",
	"res://assets/video/lab_earth.ogv",
	"res://assets/video/lab_fire.ogv",
]
const CHAPTER_FRAMES := [
	"res://assets/hexframes/frame_water.png",
	"res://assets/hexframes/frame_earth.png",
	"res://assets/hexframes/frame_fire.png",
]
const CHAPTER_VEIL := [
	Color(0.06, 0.035, 0.12, 0.52),
	Color(0.04, 0.07, 0.05, 0.54),
	Color(0.09, 0.03, 0.07, 0.52),
]


## Campaign chapters get a matching laboratory; arcade keeps the candy nebula.
## Levels prefer the looping video, falling back to the still artwork.
func _apply_backdrop_for_mode() -> void:
	if bg_art == null:
		return
	var path := "res://assets/bg/background.png"
	var veil := Color(0.06, 0.035, 0.12, 0.46)
	var video := ""
	if mode == MODE_LEVEL:
		var ch: int = LevelData.chapter_of(current_level)
		if ch >= 0 and ch < CHAPTER_BACKDROPS.size():
			path = CHAPTER_BACKDROPS[ch]
			veil = CHAPTER_VEIL[ch]
		if ch >= 0 and ch < CHAPTER_VIDEO.size():
			video = CHAPTER_VIDEO[ch]
	if ResourceLoader.exists(path):
		bg_art.texture = load(path)
	if bg_veil != null:
		bg_veil.color = veil
	_apply_video(video)


func _apply_video(path: String) -> void:
	if bg_video == null:
		return
	var usable: bool = path != "" and ResourceLoader.exists(path) and not _headless
	if not usable:
		bg_video.visible = false
		bg_video.stop()
		return
	var st: VideoStream = load(path)
	if bg_video.stream != st:
		bg_video.stream = st
	bg_video.visible = true
	bg_video.play()
var level_select_layer: CanvasLayer
var level_result_layer: CanvasLayer
var level_cards: Array = []
var level_cards_root: Control
var lbl_res_title: Label
var lbl_res_score: Label
var lbl_res_info: Label
var res_stars: Array = []
var btn_res_next: Button
var btn_res_retry: Button
var btn_res_menu: Button

# ================================================================== READY
func _ready() -> void:
	randomize()
	_headless = DisplayServer.get_name() == "headless"
	_load_assets()
	_build_audio()
	_build_geometry()
	_build_background()
	_build_ambient()
	_build_board()
	_build_hud()
	_build_menu()
	_build_game_over()
	_build_level_select()
	_build_level_result()
	_load_progress()
	_populate_backdrop()

	if _has_cli("--shots"):
		_shots()
	elif _has_cli("--fxcheck"):
		_fxcheck()
	elif _has_cli("--leveltest"):
		_leveltest()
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

	# per-candy burst orbs
	for key in ORB_KEYS:
		var p := "res://assets/fx/orbs/orb_%s.png" % key
		if ResourceLoader.exists(p):
			orb_frames[key] = _sheet_frames(load(p), Vector2i(ORB_FRAMES, 1), 26.0)

	# big-cascade star bursts
	for key in ["dark", "red"]:
		var p := "res://assets/fx/burst/burst_%s.png" % key
		if ResourceLoader.exists(p):
			burst_frames[key] = _sheet_frames(load(p), Vector2i(BURST_COLS, BURST_ROWS), 26.0)

	# spinning coin, used for the new-record celebration
	coin_frames = SpriteFrames.new()
	coin_frames.add_animation("spin")
	coin_frames.set_animation_speed("spin", 20.0)
	for t in coin_tex:
		coin_frames.add_frame("spin", t)

	for i in range(8):
		var p := "res://assets/fx/ambient/petal_%02d.png" % i
		if ResourceLoader.exists(p):
			petal_tex.append(load(p))
	for i in range(8):
		var p := "res://assets/fx/ambient/leaf_%02d.png" % i
		if ResourceLoader.exists(p):
			leaf_tex.append(load(p))

	for n in ALCHEMY_NAMES:
		var p := "res://assets/alchemy/%s.png" % n
		if ResourceLoader.exists(p):
			alchemy[n] = load(p)

	# default board set (arcade modes use candies)
	piece_tex = candy_tex
	piece_labels = LevelData.CANDY_LABELS

	# board piece sets, one per campaign chapter (hexagonal artwork)
	for ch in LevelData.CHAPTERS:
		var set_tex: Array = []
		for icon_name in ch.get("icons", []):
			var p := "res://assets/pieces_hex/%s.png" % String(icon_name)
			if ResourceLoader.exists(p):
				set_tex.append(load(p))
		chapter_tex.append(set_tex)

	var stone_path := "res://assets/pieces_hex/hex_stone.png"
	if ResourceLoader.exists(stone_path):
		alchemy["hex_stone"] = load(stone_path)

	# additive VFX strips (6 frames each, drawn on black -> perfect for ADD blend)
	for name in ["splash", "leaves", "sparks", "confetti", "smoke", "snow", "hearts", "feathers"]:
		var p := "res://assets/fx/vfx/vfx_%s.png" % name
		if ResourceLoader.exists(p):
			vfx_frames[name] = _sheet_frames(load(p), Vector2i(6, 1), 20.0)


## Slice a horizontal/rectangular sheet into a one-shot SpriteFrames animation.
func _sheet_frames(tex: Texture2D, grid: Vector2i, fps: float) -> SpriteFrames:
	var sf := SpriteFrames.new()
	# a fresh SpriteFrames already ships with an empty "default" animation
	sf.set_animation_speed("default", fps)
	sf.set_animation_loop("default", false)
	var fw: float = float(tex.get_width()) / float(grid.x)
	var fh: float = float(tex.get_height()) / float(grid.y)
	for idx in range(grid.x * grid.y):
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(float(idx % grid.x) * fw, float(idx / grid.x) * fh, fw, fh)
		sf.add_frame("default", at)
	return sf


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


## Deepest cell of a column — that is where stone blocks are anchored.
func _bottom_cell(q: int) -> Vector2i:
	return Vector2i(q, mini(BOARD_RADIUS, BOARD_RADIUS - q))


# ================================================================== BLOCKERS
func _prepare_level_blockers(idx: int) -> void:
	stones.clear()
	ice.clear()
	var lv := LevelData.get_level(idx)
	if lv.is_empty():
		ice_total = 0
		stones_total = 0
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261207 + idx * 7919

	for q in lv.get("stones", []):
		var c := _bottom_cell(int(q))
		if _in_board(c):
			stones[c] = int(lv.get("stone_hp", 1))

	var want: int = int(lv.get("ice", 0))
	var pool: Array = []
	for c in cells:
		if stones.has(c):
			continue
		if c.y >= 0:
			pool.append(c)
	for i in range(mini(want, pool.size())):
		var k := rng.randi_range(0, pool.size() - 1)
		ice[pool[k]] = true
		pool.remove_at(k)

	ice_total = ice.size()
	stones_total = stones.size()


func _spawn_stone(c: Vector2i) -> void:
	var s := Sprite2D.new()
	var tex: Texture2D = alchemy.get("hex_stone", alchemy.get("blk_stone_inner"))
	s.texture = tex
	if tex != null:
		var k: float = 106.0 / maxf(float(tex.get_width()), float(tex.get_height()))
		s.scale = Vector2(k, k)
	s.position = _cell_pos(c)
	s.z_index = 2
	s.modulate = Color(1.0, 0.97, 0.92)
	piece_root.add_child(s)
	stone_nodes[c] = s


func _apply_ice_visual(c: Vector2i) -> void:
	var n = piece_nodes.get(c)
	if not is_instance_valid(n):
		return
	var tex: Texture2D = alchemy.get("blk_ice_inner")
	if tex == null:
		return
	var ov := Sprite2D.new()
	ov.texture = tex
	var k: float = 74.0 / maxf(float(tex.get_width()), float(tex.get_height()))
	var psc: float = maxf(0.001, (n as Sprite2D).scale.x)
	ov.scale = Vector2(k / psc, k / psc)
	ov.modulate = Color(0.72, 0.92, 1.0, 0.90)
	ov.z_index = 3
	ov.set_meta("is_ice", true)
	n.add_child(ov)


func _break_stone(c: Vector2i) -> void:
	if not stones.has(c):
		return
	var hp: int = int(stones.get(c, 1)) - 1
	if hp > 0:
		stones[c] = hp
		var node = stone_nodes.get(c)
		if is_instance_valid(node):
			var n: Node2D = node
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(n, "modulate", Color(0.72, 0.68, 0.80), 0.18)
			tw.tween_property(n, "scale", n.scale * 0.86, 0.18) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_play("fail", 1.45)
		_haptic(15)
		return

	stones.erase(c)
	var node2 = stone_nodes.get(c)
	stone_nodes.erase(c)
	if is_instance_valid(node2):
		var n2: Node2D = node2
		var tw2 := create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(n2, "scale", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw2.tween_property(n2, "modulate:a", 0.0, 0.22)
		tw2.tween_callback(func():
			if is_instance_valid(n2):
				n2.queue_free())
	_play("big", 1.2)
	_haptic(25)
	_orb_pop(c, 3)
	_vfx("vfx_smoke", _cell_pos(c), 0.95)


func _is_special(c: Vector2i) -> bool:
	var n = piece_nodes.get(c)
	if not is_instance_valid(n):
		return false
	return String(n.get_meta("special", "")) != ""


func _make_special(c: Vector2i, kind: String) -> void:
	var n = piece_nodes.get(c)
	if not is_instance_valid(n):
		return
	if String(n.get_meta("special", "")) != "":
		return
	n.set_meta("special", kind)
	var tex: Texture2D = alchemy.get("bonus_bomb" if kind == "bomb" else "bonus_rainbow")
	if tex == null:
		return
	var psc: float = maxf(0.001, (n as Sprite2D).scale.x)
	var badge := Sprite2D.new()
	badge.texture = tex
	var target: float = 40.0 / maxf(float(tex.get_width()), float(tex.get_height()))
	badge.scale = Vector2(target / psc * 0.2, target / psc * 0.2)
	badge.position = Vector2(16.0 / psc, -16.0 / psc)
	badge.z_index = 4
	badge.set_meta("is_badge", true)
	n.add_child(badge)
	var tw := create_tween()
	tw.tween_property(badge, "scale", Vector2(target / psc, target / psc), 0.30) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Turns a cleared set into the real one, chaining bomb / rainbow specials.
func _expand_specials(cells_in: Array) -> Array:
	var work: Array = cells_in.duplicate()
	var seen := {}
	for c in work:
		seen[c] = true
	var out: Array = []
	var i := 0
	while i < work.size():
		var c: Vector2i = work[i]
		i += 1
		out.append(c)
		if not _is_special(c):
			continue
		var n = piece_nodes.get(c)
		var kind := String(n.get_meta("special", ""))
		var extra: Array = []
		if kind == "bomb":
			extra.append(c)
			for nb in neighbours.get(c, []):
				extra.append(nb)
				for nb2 in neighbours.get(nb, []):
					extra.append(nb2)
		elif kind == "rainbow":
			var t: int = grid.get(c, -1)
			for cc in cells:
				if grid.get(cc, -1) == t:
					extra.append(cc)
		for e in extra:
			if not seen.has(e) and not stones.has(e):
				seen[e] = true
				work.append(e)
	return out


func _apply_level_start_bonus() -> void:
	var lv := LevelData.get_level(current_level)
	cur_bonus = String(lv.get("bonus", "none"))
	match cur_bonus:
		"moves2":
			moves_left += 2
		"moves3":
			moves_left += 3
		"bomb", "rainbow":
			# mark one random piece as a special
			var pool: Array = []
			for c in cells:
				if stones.has(c) or ice.has(c):
					continue
				if grid.get(c, -1) != -1:
					pool.append(c)
			if not pool.is_empty():
				var pick: Vector2i = pool[randi() % pool.size()]
				_make_special(pick, cur_bonus)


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

	var bg_path := "res://assets/bg/background.png"
	if ResourceLoader.exists(bg_path):
		var art := TextureRect.new()
		art.texture = load(bg_path)
		art.size = Vector2(720, 1280)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(art)
		bg_art = art

		# slow "breathing" zoom, matching the reference loop's parallax
		art.pivot_offset = Vector2(360, 640)
		var breathe := create_tween().set_loops()
		breathe.tween_property(art, "scale", Vector2(1.035, 1.035), 5.0).set_trans(Tween.TRANS_SINE)
		breathe.tween_property(art, "scale", Vector2.ONE, 5.0).set_trans(Tween.TRANS_SINE)

		# optional looping chapter video sits above the still artwork
		bg_video = VideoStreamPlayer.new()
		bg_video.size = Vector2(720, 1280)
		bg_video.expand = true
		bg_video.loop = true
		bg_video.volume_db = -80.0
		bg_video.visible = false
		bg_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(bg_video)

		# calm the artwork so the board and the HUD stay readable
		var veil := ColorRect.new()
		veil.color = Color(0.06, 0.035, 0.12, 0.46)
		veil.size = Vector2(720, 1280)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(veil)
		bg_veil = veil
	else:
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

	# animated star field, pulsing glow and drifting bokeh on top of the artwork
	_build_animated_bg(cl)

	# top and bottom scrims keep the HUD and the buttons readable on the artwork
	_add_scrim(cl, 0.0, 250.0, true)
	_add_scrim(cl, 940.0, 340.0, false)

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


func _build_animated_bg(cl: CanvasLayer) -> void:
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# pulsing central glow
	var rg := Gradient.new()
	rg.offsets = PackedFloat32Array([0.0, 1.0])
	rg.colors = PackedColorArray([
		Color(0.55, 0.32, 0.85, 0.30),
		Color(0.55, 0.32, 0.85, 0.0),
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
	glow.material = add_mat
	glow.position = Vector2(360, 590)
	glow.scale = Vector2(3.0, 3.8)
	glow.modulate = Color(1, 1, 1, 0.55)
	cl.add_child(glow)
	var gtw := create_tween().set_loops()
	gtw.tween_property(glow, "modulate:a", 0.9, 4.2).set_trans(Tween.TRANS_SINE)
	gtw.tween_property(glow, "modulate:a", 0.45, 4.2).set_trans(Tween.TRANS_SINE)

	# twinkling stars
	var star_warm: Texture2D = load("res://assets/alchemy/star4.png")
	var star_cool: Texture2D = load("res://assets/alchemy/star4_cool.png")
	if star_warm != null and star_cool != null:
		for i in range(46):
			var s := Sprite2D.new()
			s.texture = star_cool if i % 3 == 0 else star_warm
			s.material = add_mat
			s.position = Vector2(randf() * 720.0, randf() * 1280.0)
			var k: float = 0.06 + randf() * 0.15
			s.scale = Vector2(k, k)
			s.rotation = randf() * TAU
			var base_a: float = 0.22 + randf() * 0.55
			s.modulate = Color(1, 1, 1, base_a)
			cl.add_child(s)
			var dur: float = 1.3 + randf() * 2.8
			var tw := create_tween().set_loops()
			tw.tween_property(s, "modulate:a", base_a * 0.12, dur).set_trans(Tween.TRANS_SINE)
			tw.tween_property(s, "modulate:a", base_a, dur).set_trans(Tween.TRANS_SINE)

	# drifting bokeh
	var bokeh: Texture2D = load("res://assets/alchemy/bokeh.png")
	if bokeh != null:
		for i in range(13):
			var b := Sprite2D.new()
			b.texture = bokeh
			b.material = add_mat
			var kb: float = 0.45 + randf() * 1.3
			b.scale = Vector2(kb, kb)
			b.modulate = Color(1.0, 0.82, 1.0, 0.05 + randf() * 0.06)
			b.position = Vector2(randf() * 720.0, randf() * 1280.0)
			cl.add_child(b)
			_bokeh_loop(b)


func _bokeh_loop(b: Sprite2D) -> void:
	while is_instance_valid(b):
		var dur: float = 9.0 + randf() * 10.0
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(b, "position:y", -120.0, dur)
		tw.tween_property(b, "position:x", b.position.x + randf_range(-70.0, 70.0), dur)
		await tw.finished
		if not is_instance_valid(b):
			return
		b.position = Vector2(randf() * 720.0, 1340.0)


func _add_scrim(cl: CanvasLayer, y: float, h: float, fade_down: bool) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var strong := Color(0.05, 0.03, 0.10, 0.78)
	var clear := Color(0.05, 0.03, 0.10, 0.0)
	g.colors = PackedColorArray([strong, clear] if fade_down else [clear, strong])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.0, 0.0)
	gt.fill_to = Vector2(0.0, 1.0)
	gt.width = 8
	gt.height = 128
	var tr := TextureRect.new()
	tr.texture = gt
	tr.position = Vector2(0.0, y)
	tr.size = Vector2(720.0, h)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(tr)


# ================================================================== AMBIENT
func _build_ambient() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	ambient_root = Node2D.new()
	cl.add_child(ambient_root)

	var pool: Array = []
	pool.append_array(petal_tex)
	pool.append_array(leaf_tex)
	if pool.is_empty():
		return

	for i in range(16):
		var s := Sprite2D.new()
		s.texture = pool[i % pool.size()]
		var k: float = 0.09 + randf() * 0.10
		s.scale = Vector2(k, k)
		s.rotation = randf() * TAU
		s.modulate = Color(1, 1, 1, 0.10 + randf() * 0.12)
		s.position = Vector2(randf() * 760.0 - 20.0, randf() * 1340.0)
		ambient_root.add_child(s)
		_ambient_loop(s)


func _ambient_loop(s: Sprite2D) -> void:
	while is_instance_valid(s):
		var dur: float = 10.0 + randf() * 9.0
		var tw := create_tween()
		tw.tween_property(s, "position:y", 1350.0, dur).set_trans(Tween.TRANS_SINE)
		tw.parallel().tween_property(s, "rotation", s.rotation + randf_range(-4.0, 4.0), dur)
		await tw.finished
		if not is_instance_valid(s):
			return
		s.position = Vector2(randf() * 760.0 - 20.0, -70.0 - randf() * 140.0)
		s.rotation = randf() * TAU
		s.modulate.a = 0.10 + randf() * 0.12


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


## Campaign cells use the hexagonal element frame of the chapter; arcade keeps
## the stone tiles from Kenney.
func _apply_chapter_tiles() -> void:
	if tile_nodes.is_empty():
		return
	var ch := -1
	if mode == MODE_LEVEL:
		ch = LevelData.chapter_of(current_level)

	var tex: Texture2D
	var tint := CELL_TINT
	var rim_tint := RIM_TINT
	if ch >= 0 and ch < CHAPTER_FRAMES.size() and ResourceLoader.exists(CHAPTER_FRAMES[ch]):
		tex = load(CHAPTER_FRAMES[ch])
		tint = Color(1, 1, 1, 1)
		rim_tint = Color(0.05, 0.03, 0.09)
	else:
		tex = load(BOARD_TILE)

	var ts: float = HEX_W / float(tex.get_width())
	for pair in tile_nodes:
		var rim = pair[0]
		var tile = pair[1]
		if is_instance_valid(rim):
			rim.texture = tex
			rim.modulate = rim_tint
			rim.scale = Vector2(ts * 1.09, ts * 1.09)
		if is_instance_valid(tile):
			tile.texture = tex
			tile.modulate = tint
			tile.scale = Vector2(ts, ts)
	if is_instance_valid(sel_marker):
		sel_marker.texture = tex
		sel_marker.scale = Vector2(ts * 1.10, ts * 1.10)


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
		tile_nodes.append([rim, s])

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

	# timer bar (timed mode only)
	bar_bg = Panel.new()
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

	lbl_mode = _label("БЕЗ ТАЙМЕРА   ∞", 24, Color(1.0, 0.82, 0.40))
	lbl_mode.position = Vector2(0, 152)
	lbl_mode.size = Vector2(720, 30)
	lbl_mode.visible = false
	root.add_child(lbl_mode)

	lbl_hint = _label("Меняй местами соседние конфеты", 22, Color(0.70, 0.63, 0.92))
	lbl_hint.position = Vector2(0, 1030)
	lbl_hint.size = Vector2(720, 30)
	lbl_hint.visible = false
	root.add_child(lbl_hint)

	btn_menu = _button("Меню", Vector2(70, 1078), Vector2(200, 74), _on_menu)
	btn_menu.add_theme_font_size_override("font_size", 26)
	btn_menu.visible = false
	root.add_child(btn_menu)

	btn_restart = _button("Заново", Vector2(450, 1078), Vector2(200, 74), _on_restart)
	btn_restart.add_theme_font_size_override("font_size", 26)
	btn_restart.visible = false
	root.add_child(btn_restart)

	hud_fx = Control.new()
	hud_fx.size = Vector2(720, 1280)
	hud_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_fx)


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
	t1.position = Vector2(0, 232)
	t1.size = Vector2(720, 100)
	root.add_child(t1)
	var t2 := _label("HEX", 92, Color("#7fe3ff"))
	t2.position = Vector2(0, 318)
	t2.size = Vector2(720, 100)
	root.add_child(t2)

	var sub := _label("Гексагональная три-в-ряд", 28, Color(0.80, 0.74, 0.98))
	sub.position = Vector2(0, 432)
	sub.size = Vector2(720, 40)
	root.add_child(sub)

	var rules := _label("Собирай по 3 и больше в линию.\nКаскады дают множитель, серии из 4+ — время.", 22,
		Color(0.72, 0.66, 0.90))
	rules.position = Vector2(0, 486)
	rules.size = Vector2(720, 84)
	root.add_child(rules)

	var camp := _button("КАМПАНИЯ · 10 УРОВНЕЙ", Vector2(360 - 175, 596), Vector2(350, 92), _open_level_select)
	camp.add_theme_font_size_override("font_size", 26)
	root.add_child(camp)

	var play := _button("90 СЕКУНД", Vector2(360 - 160, 702), Vector2(320, 80), _on_play_timed)
	play.add_theme_font_size_override("font_size", 32)
	play.add_theme_color_override("font_color", Color(0.95, 0.90, 1.0))
	play.add_theme_stylebox_override("normal", _btn_style(Color(0.24, 0.17, 0.40), Color(0.55, 0.42, 0.85)))
	play.add_theme_stylebox_override("hover", _btn_style(Color(0.31, 0.22, 0.50), Color(0.68, 0.53, 0.98)))
	play.add_theme_stylebox_override("pressed", _btn_style(Color(0.19, 0.13, 0.33), Color(0.45, 0.35, 0.72)))
	root.add_child(play)

	var zen := _button("БЕЗ ТАЙМЕРА", Vector2(360 - 160, 794), Vector2(320, 74), _on_play_zen)
	zen.add_theme_font_size_override("font_size", 26)
	zen.add_theme_color_override("font_color", Color(0.95, 0.90, 1.0))
	zen.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	zen.add_theme_color_override("font_pressed_color", Color(0.8, 0.75, 0.9))
	zen.add_theme_stylebox_override("normal", _btn_style(Color(0.19, 0.13, 0.32), Color(0.45, 0.35, 0.72)))
	zen.add_theme_stylebox_override("hover", _btn_style(Color(0.26, 0.18, 0.42), Color(0.58, 0.45, 0.90)))
	zen.add_theme_stylebox_override("pressed", _btn_style(Color(0.15, 0.10, 0.26), Color(0.38, 0.29, 0.60)))
	root.add_child(zen)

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

	var again := _button("ЕЩЁ РАЗ", Vector2(70 + 290 - 160, 760), Vector2(320, 92), _on_restart)
	again.add_theme_font_size_override("font_size", 38)
	root.add_child(again)


# ================================================================== LEVEL SELECT
func _build_level_select() -> void:
	level_select_layer = CanvasLayer.new()
	level_select_layer.layer = 18
	level_select_layer.visible = false
	add_child(level_select_layer)

	var root := Control.new()
	root.size = Vector2(720, 1280)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_select_layer.add_child(root)

	var bgp := "res://assets/alchemy/lab_cauldron.png"
	if ResourceLoader.exists(bgp):
		var bg := TextureRect.new()
		bg.texture = load(bgp)
		bg.size = Vector2(720, 1280)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)

	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.10, 0.66)
	veil.size = Vector2(720, 1280)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(veil)

	var title := _label("АЛХИМИЯ", 52, Color("#ffd166"))
	title.position = Vector2(0, 26)
	title.size = Vector2(720, 64)
	root.add_child(title)

	var sub := _label("10 уровней · усложнения и бонусы", 22, Color(0.82, 0.76, 1.0))
	sub.position = Vector2(0, 92)
	sub.size = Vector2(720, 30)
	root.add_child(sub)

	var star_total := 0
	for i in range(LevelData.count()):
		star_total += int(level_stars.get(i, 0))
	var stars_lbl := _label("★ %d / %d" % [star_total, LevelData.count() * 3], 20, Color("#ffd166"))
	stars_lbl.position = Vector2(0, 124)
	stars_lbl.size = Vector2(720, 26)
	root.add_child(stars_lbl)

	var cards_root := Control.new()
	cards_root.name = "Cards"
	cards_root.size = Vector2(720, 1000)
	cards_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cards_root)
	level_cards_root = cards_root

	var back := _button("Назад", Vector2(360 - 110, 1186), Vector2(220, 70), _on_menu)
	back.add_theme_font_size_override("font_size", 28)
	root.add_child(back)


func _refresh_level_cards() -> void:
	if level_cards_root == null:
		return
	for c in level_cards_root.get_children():
		c.queue_free()

	var cols := 2
	var cw := 322.0
	var chh := 168.0
	var gap := 12.0
	var x0 := (720.0 - (cols * cw + gap)) / 2.0
	var y0 := 0.0
	var cards_root_use := level_cards_root
	cards_root_use.position = Vector2(0, 162)
	for i in range(LevelData.count()):
		var r := int(i / cols)
		var c := i % cols
		cards_root_use.add_child(_make_level_card(i,
			Vector2(x0 + c * (cw + gap), y0 + r * (chh + gap)), Vector2(cw, chh)))


func _make_level_card(idx: int, pos: Vector2, size: Vector2) -> Control:
	var card := Control.new()
	card.position = pos
	card.size = size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var locked: bool = idx + 1 > unlocked
	var lv := LevelData.get_level(idx)

	var pnl := Panel.new()
	var sb := _style(Color(0.14, 0.10, 0.24, 0.94) if not locked else Color(0.09, 0.07, 0.14, 0.94), 22)
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.border_color = Color(0.42, 0.31, 0.66) if not locked else Color(0.22, 0.18, 0.32)
	pnl.add_theme_stylebox_override("panel", sb)
	pnl.size = size
	pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(pnl)

	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = alchemy.get(String(lv.get("emblem", "lv01_fire")))
	icon.position = Vector2(12, 12)
	icon.size = Vector2(102, 102)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = Color(1, 1, 1, 1) if not locked else Color(0.45, 0.45, 0.55)
	card.add_child(icon)

	var num := _label("УРОВЕНЬ %d · %s" % [idx + 1, LevelData.chapter_name(idx)], 15, Color(0.74, 0.67, 0.95))
	num.position = Vector2(124, 10)
	num.size = Vector2(190, 20)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.add_child(num)

	var nm := _label(String(lv.get("name", "")), 19, Color(1, 1, 1) if not locked else Color(0.55, 0.52, 0.65))
	nm.position = Vector2(124, 30)
	nm.size = Vector2(190, 52)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	nm.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(nm)

	var goals_arr: Array = lv.get("goals", [])
	var gtxt := ""
	if not goals_arr.is_empty():
		gtxt = LevelData.goal_text(goals_arr[0] as Dictionary, idx)
	var gl := _label(gtxt, 14, Color(0.72, 0.86, 1.0) if not locked else Color(0.45, 0.45, 0.55))
	gl.position = Vector2(124, 86)
	gl.size = Vector2(190, 30)
	gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(gl)

	var bonus := LevelData.bonus_text(String(lv.get("bonus", "none")))
	if bonus != "":
		var bl := _label("＋ " + bonus, 14, Color("#ffd166") if not locked else Color(0.45, 0.45, 0.55))
		bl.position = Vector2(124, 120)
		bl.size = Vector2(190, 20)
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.add_child(bl)

	# stars
	var got: int = int(level_stars.get(idx, 0))
	for s in range(3):
		var st := TextureRect.new()
		st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		st.texture = alchemy.get("icon_star")
		st.position = Vector2(14 + s * 26, 124)
		st.size = Vector2(24, 24)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st.modulate = Color("#ffd166") if s < got else Color(0.30, 0.27, 0.40)
		card.add_child(st)

	var btn := Button.new()
	btn.position = Vector2.ZERO
	btn.size = size
	btn.flat = true
	btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.pressed.connect(_on_level_click.bind(idx))
	card.add_child(btn)

	if locked:
		var lock := TextureRect.new()
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.texture = alchemy.get("icon_lock")
		lock.position = Vector2(44, 34)
		lock.size = Vector2(48, 48)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.modulate = Color(1, 0.95, 0.85, 0.95)
		card.add_child(lock)

	return card


func _open_level_select() -> void:
	_play("click")
	gen += 1
	playing = false
	busy = false
	menu_layer.visible = false
	over_layer.visible = false
	if level_result_layer != null:
		level_result_layer.visible = false
	btn_restart.visible = false
	btn_menu.visible = false
	lbl_hint.visible = false
	selected = Vector2i(-999, -999)
	if is_instance_valid(sel_marker):
		sel_marker.visible = false
	_refresh_level_cards()
	level_select_layer.visible = true


func _on_level_click(idx: int) -> void:
	if idx + 1 > unlocked:
		_play("fail")
		_shake(3.0)
		return
	_start_level(idx)


# ================================================================== LEVEL RESULT
func _build_level_result() -> void:
	level_result_layer = CanvasLayer.new()
	level_result_layer.layer = 24
	level_result_layer.visible = false
	add_child(level_result_layer)

	var root := Control.new()
	root.size = Vector2(720, 1280)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_result_layer.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.10, 0.88)
	dim.size = Vector2(720, 1280)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var panel := Panel.new()
	var sb := _style(Color(0.16, 0.11, 0.28, 0.99), 34)
	sb.border_width_left = 4
	sb.border_width_right = 4
	sb.border_width_top = 4
	sb.border_width_bottom = 4
	sb.border_color = Color(0.60, 0.45, 0.92)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(60, 300)
	panel.size = Vector2(600, 640)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)

	lbl_res_title = _label("УРОВЕНЬ ПРОЙДЕН", 40, Color("#ffd166"))
	lbl_res_title.position = Vector2(60, 330)
	lbl_res_title.size = Vector2(600, 56)
	root.add_child(lbl_res_title)

	res_stars.clear()
	for i in range(3):
		var st := TextureRect.new()
		st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		st.texture = alchemy.get("icon_star")
		st.position = Vector2(360 - 100 + i * 70, 396)
		st.size = Vector2(56, 56)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(st)
		res_stars.append(st)

	lbl_res_score = _label("0", 74, Color(1, 1, 1))
	lbl_res_score.position = Vector2(60, 470)
	lbl_res_score.size = Vector2(600, 86)
	root.add_child(lbl_res_score)

	lbl_res_info = _label("", 22, Color(0.80, 0.74, 0.98))
	lbl_res_info.position = Vector2(60, 556)
	lbl_res_info.size = Vector2(600, 60)
	root.add_child(lbl_res_info)

	btn_res_next = _button("ДАЛЕЕ", Vector2(60 + 300 - 150, 634), Vector2(300, 78), _on_next_level)
	btn_res_next.add_theme_font_size_override("font_size", 32)
	root.add_child(btn_res_next)

	btn_res_retry = _button("ЗАНОВО", Vector2(60 + 40, 736), Vector2(240, 70), _on_restart)
	btn_res_retry.add_theme_font_size_override("font_size", 26)
	btn_res_retry.add_theme_color_override("font_color", Color(0.95, 0.90, 1.0))
	btn_res_retry.add_theme_stylebox_override("normal", _btn_style(Color(0.24, 0.17, 0.40), Color(0.55, 0.42, 0.85)))
	btn_res_retry.add_theme_stylebox_override("hover", _btn_style(Color(0.31, 0.22, 0.50), Color(0.68, 0.53, 0.98)))
	btn_res_retry.add_theme_stylebox_override("pressed", _btn_style(Color(0.19, 0.13, 0.33), Color(0.45, 0.35, 0.72)))
	root.add_child(btn_res_retry)

	btn_res_menu = _button("К УРОВНЯМ", Vector2(60 + 320, 736), Vector2(240, 70), _open_level_select)
	btn_res_menu.add_theme_font_size_override("font_size", 24)
	btn_res_menu.add_theme_color_override("font_color", Color(0.95, 0.90, 1.0))
	btn_res_menu.add_theme_stylebox_override("normal", _btn_style(Color(0.24, 0.17, 0.40), Color(0.55, 0.42, 0.85)))
	btn_res_menu.add_theme_stylebox_override("hover", _btn_style(Color(0.31, 0.22, 0.50), Color(0.68, 0.53, 0.98)))
	btn_res_menu.add_theme_stylebox_override("pressed", _btn_style(Color(0.19, 0.13, 0.33), Color(0.45, 0.35, 0.72)))
	root.add_child(btn_res_menu)


func _show_level_result(win: bool) -> void:
	var lv := LevelData.get_level(current_level)
	lbl_res_title.text = "УРОВЕНЬ ПРОЙДЕН" if win else "ХОДЫ КОНЧИЛИСЬ"
	lbl_res_title.add_theme_color_override("font_color",
		Color("#7dffa8") if win else Color("#ff8a8a"))
	lbl_res_score.text = str(score)

	for i in range(res_stars.size()):
		var lit: bool = win and i < stars_earned
		(res_stars[i] as TextureRect).modulate = Color("#ffd166") if lit else Color(0.28, 0.25, 0.38)

	var info := ""
	var chap := LevelData.chapter_name(current_level)
	if win:
		info = "%s · глава «%s»\nОсталось ходов: %d из %d" % [String(lv.get("name", "")), chap, moves_left, moves_total]
	else:
		var g := _primary_goal()
		info = "%s · глава «%s»\n%s" % [String(lv.get("name", "")), chap, _goal_line(g)]
	lbl_res_info.text = info

	btn_res_next.visible = win and current_level + 1 < LevelData.count()
	btn_res_next.position = Vector2(60 + 300 - 150, 634)
	level_result_layer.visible = true


func _on_next_level() -> void:
	if level_result_layer != null:
		level_result_layer.visible = false
	var nxt := current_level + 1
	if nxt >= LevelData.count():
		_open_level_select()
		return
	_start_level(nxt)


# ================================================================== GAME FLOW
func _on_play_timed() -> void:
	_start(MODE_TIMED)


func _on_play_zen() -> void:
	_start(MODE_ZEN)


func _start(m: int) -> void:
	mode = m
	_play("click")
	menu_layer.visible = false
	over_layer.visible = false
	lbl_hint.visible = true
	lbl_hint.text = "Меняй местами соседние конфеты" if m == MODE_TIMED \
		else "Без таймера — играй сколько хочешь"
	btn_restart.visible = true
	btn_menu.visible = true
	_new_game()


func _populate_backdrop() -> void:
	for c in cells:
		grid[c] = randi() % piece_tex.size()
	_fix_initial_matches()
	for c in cells:
		_spawn_piece(c, grid[c], _cell_pos(c))


func _new_game() -> void:
	gen += 1
	busy = false
	playing = false
	_apply_backdrop_for_mode()

	for c in piece_nodes.keys():
		var n = piece_nodes[c]
		if is_instance_valid(n):
			n.queue_free()
	piece_nodes.clear()
	for c in stone_nodes.keys():
		var sn = stone_nodes[c]
		if is_instance_valid(sn):
			sn.queue_free()
	stone_nodes.clear()
	grid.clear()
	selected = Vector2i(-999, -999)
	if is_instance_valid(sel_marker):
		sel_marker.visible = false

	if mode == MODE_LEVEL:
		_prepare_level_blockers(current_level)
		var ch: int = LevelData.chapter_of(current_level)
		piece_tex = chapter_tex[ch] if ch < chapter_tex.size() and not chapter_tex[ch].is_empty() else candy_tex
		piece_labels = LevelData.labels_for(current_level)
		piece_box = 106.0
	else:
		stones.clear()
		ice.clear()
		ice_total = 0
		stones_total = 0
		piece_tex = candy_tex
		piece_labels = LevelData.CANDY_LABELS
		piece_box = 64.0
	_apply_chapter_tiles()

	for c in cells:
		if stones.has(c):
			grid[c] = -1
		else:
			grid[c] = randi() % piece_tex.size()
	_fix_initial_matches()

	var guard := 0
	while not _has_move() and guard < 40:
		guard += 1
		for c in cells:
			if stones.has(c):
				continue
			grid[c] = randi() % piece_tex.size()
		_fix_initial_matches()

	for c in cells:
		if stones.has(c):
			_spawn_stone(c)
			continue
		var s := _spawn_piece(c, grid[c], _cell_pos(c))
		if ice.has(c):
			_apply_ice_visual(c)
		s.scale = Vector2.ZERO
		var tw := create_tween()
		tw.tween_property(s, "scale", s.get_meta("base_scale"), 0.32) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT) \
			.set_delay(0.012 * float(c.x + BOARD_RADIUS) + 0.010 * float(c.y + BOARD_RADIUS))

	score = 0
	combo = 0
	matches_done = 0
	collected.clear()
	for t in range(piece_tex.size()):
		collected[t] = 0
	time_left = START_TIME
	best_at_start = best
	best_celebrated = false
	level_result = 0
	playing = true

	if mode == MODE_LEVEL:
		_apply_level_start_bonus()

	_update_hud()


# ================================================================== LEVEL FLOW
func _goal_progress(goal: Dictionary) -> float:
	var target: float = maxf(1.0, float(int(goal.get("target", 1))))
	var cur := 0.0
	match String(goal.get("type", "")):
		"score":
			cur = float(score)
		"collect":
			cur = float(int(collected.get(int(goal.get("candy", 0)), 0)))
		"ice":
			cur = float(ice_total - ice.size())
		"stones":
			cur = float(stones_total - stones.size())
	return clampf(cur / target, 0.0, 1.0)


func _goal_line(goal: Dictionary) -> String:
	var target: int = int(goal.get("target", 0))
	match String(goal.get("type", "")):
		"score":
			return "Очки: %d / %d" % [score, target]
		"collect":
			var c: int = int(goal.get("candy", 0))
			var label: String = String(piece_labels[c]) if c >= 0 and c < piece_labels.size() else "?"
			return "%s: %d / %d" % [label, int(collected.get(c, 0)), target]
		"ice":
			return "Лёд: %d / %d" % [ice_total - ice.size(), ice_total]
		"stones":
			return "Камни: %d / %d" % [stones_total - stones.size(), stones_total]
	return ""


func _goals_met() -> bool:
	if goals.is_empty():
		return false
	for g in goals:
		if _goal_progress(g) < 1.0:
			return false
	return true


func _primary_goal() -> Dictionary:
	for g in goals:
		if _goal_progress(g) < 1.0:
			return g
	if not goals.is_empty():
		return goals[goals.size() - 1]
	return {}


func _avg_goal_progress() -> float:
	if goals.is_empty():
		return 0.0
	var s := 0.0
	for g in goals:
		s += _goal_progress(g)
	return s / float(goals.size())


func _check_level_end(g: int) -> void:
	if not playing or mode != MODE_LEVEL:
		return
	if _goals_met():
		_win_level()
	elif moves_left <= 0:
		_fail_level()


func _win_level() -> void:
	if level_result != 0:
		return
	level_result = 1
	playing = false
	gen += 1
	stars_earned = LevelData.stars_for(moves_left, moves_total)
	if stars_earned > int(level_stars.get(current_level, 0)):
		level_stars[current_level] = stars_earned
	if current_level + 1 < LevelData.count():
		unlocked = maxi(unlocked, current_level + 2)
	unlocked = clampi(unlocked, 1, LevelData.count())
	_save_progress()
	_play("big", 1.15)
	_haptic(60)
	_vfx("vfx_confetti", Vector2.ZERO, 1.7)
	_show_level_result(true)
	_update_hud()


func _fail_level() -> void:
	if level_result != 0:
		return
	level_result = 2
	playing = false
	gen += 1
	_play("over")
	_show_level_result(false)
	_update_hud()


func _start_level(idx: int) -> void:
	var lv := LevelData.get_level(idx)
	if lv.is_empty():
		return
	current_level = idx
	mode = MODE_LEVEL
	moves_total = int(lv.get("moves", 18))
	moves_left = moves_total
	goals = (lv.get("goals", []) as Array).duplicate(true)
	collected.clear()
	level_result = 0
	stars_earned = 0

	menu_layer.visible = false
	if level_select_layer != null:
		level_select_layer.visible = false
	if level_result_layer != null:
		level_result_layer.visible = false
	over_layer.visible = false
	lbl_hint.visible = true
	lbl_hint.text = "Цель: " + LevelData.goal_text(goals[0] if not goals.is_empty() else {}, current_level)
	btn_restart.visible = true
	btn_menu.visible = true
	_play("click")
	_new_game()


func _on_restart() -> void:
	if busy:
		return
	_play("click")
	over_layer.visible = false
	if level_result_layer != null:
		level_result_layer.visible = false
	_new_game()


func _on_menu() -> void:
	_play("click")
	gen += 1
	playing = false
	busy = false
	over_layer.visible = false
	if level_result_layer != null:
		level_result_layer.visible = false
	btn_restart.visible = false
	btn_menu.visible = false
	lbl_hint.visible = false
	selected = Vector2i(-999, -999)
	if is_instance_valid(sel_marker):
		sel_marker.visible = false
	menu_layer.visible = true


func _game_over() -> void:
	if not playing:
		return
	playing = false
	gen += 1
	_play("over")
	if score > best:
		best = score
		_save_progress()
	lbl_over_score.text = str(score)
	lbl_over_best.text = "Рекорд: %d" % best
	lbl_over_combo.text = "Совпадений: %d" % matches_done if matches_done > 0 else ""
	over_layer.visible = true
	_update_hud()


func _on_restart_btn() -> void:
	_on_restart()


# ================================================================== PROCESS
func _process(delta: float) -> void:
	# freeze the chapter video while menus or overlays are up (saves battery)
	if bg_video != null and bg_video.visible:
		var want_pause: bool = not playing
		if bg_video.paused != want_pause:
			bg_video.paused = want_pause

	# gentle pulse on stone blocks (cheap: at most a handful of nodes)
	if not stone_nodes.is_empty():
		_stone_phase += delta * 1.5
		var sa: float = 0.86 + 0.14 * sin(_stone_phase)
		for sc in stone_nodes.keys():
			var sn = stone_nodes[sc]
			if is_instance_valid(sn):
				sn.modulate.a = sa

	if playing:
		if mode == MODE_TIMED:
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

	if mode == MODE_LEVEL:
		var g := _primary_goal()
		lbl_best.text = _goal_line(g) if not g.is_empty() else "Цель выполнена!"
		lbl_mode.visible = true
		lbl_mode.text = "Ходы: %d" % moves_left
		bar_bg.visible = true
		bar_fill.visible = true
		lbl_time.visible = false
		var p: float = _avg_goal_progress()
		bar_fill.size = Vector2(maxf(2.0, bar_width * p), 30)
		var col := Color("#ffd166")
		if p >= 1.0:
			col = Color("#7dffa8")
		elif p >= 0.6:
			col = Color("#ffe08a")
		if col != _bar_col:
			_bar_col = col
			bar_fill.add_theme_stylebox_override("panel", _style(col, 15))
		return

	lbl_best.text = "Рекорд: %d" % best
	var timed: bool = mode == MODE_TIMED
	bar_bg.visible = timed
	bar_fill.visible = timed
	lbl_time.visible = timed
	lbl_mode.visible = not timed
	if not timed:
		return

	var frac: float = clampf(time_left / START_TIME, 0.0, 1.0)
	bar_fill.size = Vector2(maxf(2.0, bar_width * frac), 30)
	var col2 := Color("#ffd166")
	if frac < 0.30:
		col2 = Color("#ff6b6b")
	elif frac < 0.60:
		col2 = Color("#ffa94d")
	if col2 != _bar_col:
		_bar_col = col2
		bar_fill.add_theme_stylebox_override("panel", _style(col2, 15))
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
	if stones.has(a) or stones.has(b) or ice.has(a) or ice.has(b):
		_play("fail")
		_shake(4.0)
		return
	if not piece_nodes.has(a) or not piece_nodes.has(b):
		return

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

	if mode == MODE_LEVEL:
		moves_left = maxi(0, moves_left - 1)
		_update_hud()

	await _resolve(g)
	if g != gen:
		return
	busy = false
	if mode == MODE_LEVEL:
		if playing:
			_check_level_end(g)
		return
	if playing and not _has_move():
		await _reshuffle(g)


# ================================================================== RESOLVE
## All 3+ runs as separate objects, needed to decide where specials appear.
func _find_runs() -> Array:
	var runs: Array = []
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
				runs.append({"dir": d, "cells": run})
	return runs


func _resolve(g: int) -> void:
	combo = 0
	while g == gen:
		var runs := _find_runs()
		if runs.is_empty():
			break
		combo += 1

		var to_clear := {}
		var new_specials := {}
		for r in runs:
			var run: Array = r["cells"]
			for c in run:
				to_clear[c] = true
			if run.size() >= 4:
				var kind := "rainbow" if run.size() >= 5 else "bomb"
				var mid: Vector2i = run[int(run.size() / 2)]
				if not new_specials.has(mid) and not ice.has(mid):
					new_specials[mid] = kind
		for c in new_specials.keys():
			to_clear.erase(c)

		var list: Array = to_clear.keys()
		if list.is_empty():
			break

		await _clear_cells(list, g, new_specials)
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


func _clear_cells(cells_in: Array, g: int, new_specials: Dictionary = {}) -> void:
	var m: Array = _expand_specials(cells_in)
	var count := m.size()
	var mult: int = maxi(combo, 1)
	var gained: int = count * 20 * mult
	score += gained
	matches_done += count
	if mode != MODE_LEVEL and score > best:
		best = score

	var pitch: float = clampf(1.0 + 0.09 * float(mult - 1), 0.8, 1.9)
	if count >= 4:
		_play("big", clampf(pitch, 0.9, 1.7))
	else:
		_play("match", pitch)

	if mult >= 3:
		_haptic(25 + 10 * mini(mult, 4))

	if score > best_at_start and not best_celebrated:
		_celebrate_best(m)

	if mode != MODE_LEVEL and count >= 4:
		time_left = minf(MAX_TIME, time_left + (1.0 if count < 5 else 2.0))

	# count goals, thaw ice and crack neighbouring stones
	var to_break := {}
	for c in m:
		var t: int = grid.get(c, -1)
		if t == -1:
			continue
		collected[t] = int(collected.get(t, 0)) + 1
		if ice.has(c):
			ice.erase(c)
			_vfx("vfx_snow", _cell_pos(c), 0.72)
		for nb in neighbours.get(c, []):
			if stones.has(nb):
				to_break[nb] = true

	# clear animation, one tween for everything
	var first_type: int = -1
	var tw := create_tween()
	tw.set_parallel(true)
	for c in m:
		var t: int = grid.get(c, -1)
		if t == -1:
			continue
		if first_type == -1:
			first_type = t
		_boom(c, t)
		_orb_pop(c, t)
		if _is_special(c):
			_special_blast(c)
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

	var centroid := Vector2.ZERO
	for c in m:
		centroid += _cell_pos(c)
	centroid /= float(maxi(m.size(), 1))

	# chapter-flavoured burst: splash / leaves / sparks
	if mode == MODE_LEVEL:
		var vfx_name := ""
		match LevelData.chapter_of(current_level):
			0:
				vfx_name = "vfx_splash"
			1:
				vfx_name = "vfx_leaves"
			2:
				vfx_name = "vfx_sparks"
		if vfx_name != "":
			_vfx(vfx_name, centroid, 0.85 + 0.05 * float(mini(count, 8)))

	if count >= 4:
		_explosion(centroid, first_type, 0.72)
	if mult >= 3:
		_combo_burst(centroid, count, mult)
		_shake(4.0 + 2.0 * float(mini(mult, 5)))
	elif count >= 5:
		_shake(3.0)

	# promote the chosen cells into bomb / rainbow pieces
	for c in new_specials.keys():
		if grid.get(c, -1) != -1 and piece_nodes.has(c):
			_make_special(c, String(new_specials[c]))
			_play("click", 1.3)

	for c in to_break.keys():
		_break_stone(c)

	await _wait(CLEAR_TIME)


func _special_blast(c: Vector2i) -> void:
	var n = piece_nodes.get(c)
	if not is_instance_valid(n):
		return
	var kind := String(n.get_meta("special", ""))
	var at := _cell_pos(c)
	_shake(6.0 if kind == "rainbow" else 4.0)
	_haptic(40)
	if kind == "bomb":
		_explosion(at, 0, 1.15)
	else:
		_combo_burst(at, 8, 5)
		var t: int = grid.get(c, -1)
		if t >= 0:
			_orb_pop(c, t)


func _apply_gravity(g: int) -> void:
	var moves: Array = []
	for col in columns:
		var write: int = col.size() - 1
		for i in range(col.size() - 1, -1, -1):
			var c: Vector2i = col[i]
			if stones.has(c):
				# stone blocks the column: candies above settle just on top of it
				write = i - 1
				continue
			if grid.get(c, -1) != -1:
				if write >= 0 and i != write:
					var dst: Vector2i = col[write]
					grid[dst] = grid[c]
					grid[c] = -1
					piece_nodes[dst] = piece_nodes[c]
					piece_nodes.erase(c)
					moves.append([piece_nodes[dst], _cell_pos(dst)])
				write -= 1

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
			if stones.has(c):
				idx += 1
				continue
			if grid.get(c, -1) == -1:
				var t: int = randi() % piece_tex.size()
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
			(n as Sprite2D).texture = piece_tex[grid[c]]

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
		if ice.has(c):
			continue
		for n in neighbours.get(c, []):
			if ice.has(n):
				continue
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
	var tex: Texture2D = piece_tex[type]
	s.texture = tex
	var m: float = maxf(float(tex.get_width()), float(tex.get_height()))
	var k: float = piece_box / m
	s.scale = Vector2(k, k)
	s.set_meta("base_scale", Vector2(k, k))
	s.position = at
	s.z_index = 2
	piece_root.add_child(s)
	piece_nodes[c] = s
	grid[c] = type
	return s


# ================================================================== FX
func _haptic(ms: int) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


## Per-candy burst orb: a short 12-frame animation in the candy's colour family.
func _orb_pop(c: Vector2i, type: int) -> void:
	if type < 0 or type >= ORB_KEYS.size():
		return
	var key: String = ORB_KEYS[type]
	if not orb_frames.has(key):
		return
	var a := AnimatedSprite2D.new()
	a.sprite_frames = orb_frames[key]
	a.animation = "default"
	a.position = _cell_pos(c) + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
	a.scale = Vector2(ORB_SCALE, ORB_SCALE)
	a.z_index = 9
	fx_root.add_child(a)
	a.play("default")
	a.animation_finished.connect(func():
		if is_instance_valid(a):
			a.queue_free()
	)


## Additive sprite VFX (strips drawn on black, so BLEND_MODE_ADD blends cleanly).
func _vfx(name: String, at: Vector2, k: float = 1.0) -> void:
	if not vfx_frames.has(name):
		return
	var a := AnimatedSprite2D.new()
	a.sprite_frames = vfx_frames[name]
	a.animation = "default"
	a.position = at
	a.scale = Vector2(k, k)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	a.material = mat
	a.z_index = 11
	fx_root.add_child(a)
	a.play("default")
	a.animation_finished.connect(func():
		if is_instance_valid(a):
			a.queue_free()
	)


## Expanding star burst for big cascades.
## The "dark" sheet is invisible on our dark board, so the red one is used and
## recoloured per cascade depth instead.
func _combo_burst(at: Vector2, cleared: int, mult: int) -> void:
	if not burst_frames.has("red"):
		return
	var a := AnimatedSprite2D.new()
	a.sprite_frames = burst_frames["red"]
	a.animation = "default"
	a.position = at
	var k: float = clampf(0.55 + 0.08 * float(cleared), 0.55, 1.05)
	a.scale = Vector2(k, k)
	a.z_index = 11
	var tint := Color(1.0, 0.85, 0.45) if mult >= 5 else Color(1.0, 1.0, 1.0)
	a.modulate = tint
	fx_root.add_child(a)
	a.play("default")
	a.animation_finished.connect(func():
		if is_instance_valid(a):
			a.queue_free()
	)


## Fireworks in the HUD when the run beats the personal record.
func _celebrate_best(m: Array) -> void:
	if best_celebrated:
		return
	best_celebrated = true
	_play("big", 1.45)
	_haptic(80)
	if hud_fx == null:
		return

	# pill behind the banner so it reads over the board
	var pill := Panel.new()
	var psb := _style(Color(0.10, 0.06, 0.18, 0.88), 26)
	psb.border_width_top = 3
	psb.border_width_bottom = 3
	psb.border_color = Color(0.95, 0.78, 0.36)
	pill.add_theme_stylebox_override("panel", psb)
	pill.position = Vector2(150, 566)
	pill.size = Vector2(420, 104)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.pivot_offset = Vector2(210, 52)
	pill.scale = Vector2(0.5, 0.5)
	pill.modulate.a = 0.0
	hud_fx.add_child(pill)

	var title := Label.new()
	title.text = "НОВЫЙ РЕКОРД!"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	title.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.12))
	title.add_theme_constant_override("outline_size", 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size = Vector2(420, 104)
	title.position = Vector2(150, 566)
	title.pivot_offset = Vector2(210, 52)
	title.scale = Vector2(0.5, 0.5)
	title.modulate.a = 0.0
	hud_fx.add_child(title)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(title, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pill, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(title, "modulate:a", 1.0, 0.20)
	tw.tween_property(pill, "modulate:a", 1.0, 0.20)
	tw.chain().tween_interval(1.15)
	tw.chain().tween_property(title, "modulate:a", 0.0, 0.45)
	tw.parallel().tween_property(pill, "modulate:a", 0.0, 0.45)
	var title_node: Node = title
	var pill_node: Node = pill
	tw.chain().tween_callback(func():
		if is_instance_valid(title_node):
			title_node.queue_free()
		if is_instance_valid(pill_node):
			pill_node.queue_free()
	)

	if coin_frames == null:
		return
	for i in range(12):
		var c := AnimatedSprite2D.new()
		c.sprite_frames = coin_frames
		c.animation = "spin"
		c.position = Vector2(360.0 + randf_range(-130.0, 130.0), 620.0 + randf_range(-30.0, 30.0))
		var k: float = 0.34 + randf() * 0.28
		c.scale = Vector2(k, k)
		c.z_index = 5
		hud_fx.add_child(c)
		c.play("spin")
		var tw2 := create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(c, "position",
			Vector2(c.position.x + randf_range(-170.0, 170.0), c.position.y - randf_range(120.0, 260.0)),
			1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw2.tween_property(c, "modulate:a", 0.0, 1.0).set_delay(0.25)
		var coin_node: CanvasItem = c
		tw2.tween_callback(func():
			if is_instance_valid(coin_node):
				coin_node.queue_free()
		).set_delay(1.3)


## Light sparks flying off a cleared candy (kept small so the board stays readable).
func _boom(c: Vector2i, type: int) -> void:
	for i in range(3):
		var p := Sprite2D.new()
		p.texture = particle_tex[randi() % particle_tex.size()]
		p.position = _cell_pos(c)
		var k: float = 0.11 + randf() * 0.07
		p.scale = Vector2(k, k)
		p.modulate = Color(1, 1, 1, 0.9)
		p.z_index = 10
		fx_root.add_child(p)
		var ang: float = randf() * TAU
		var dist: float = 26.0 + randf() * 20.0
		var target: Vector2 = _cell_pos(c) + Vector2(cos(ang), sin(ang)) * dist
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(p, "position", target, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "modulate:a", 0.0, 0.34)
		tw.tween_property(p, "scale", Vector2.ZERO, 0.34)
		var node: Node2D = p
		tw.tween_callback(func():
			if is_instance_valid(node):
				node.queue_free()
		).set_delay(0.36)


## Colour-matched ring burst, reserved for 4+ matches so it stays special.
func _explosion(at: Vector2, type: int, k: float) -> void:
	if type < 0 or type >= BOOM_COLORS.size():
		return
	var colour: String = BOOM_COLORS[type]
	if not boom_frames.has(colour):
		return
	var a := AnimatedSprite2D.new()
	var sf := SpriteFrames.new()
	sf.set_animation_speed("default", 30.0)
	sf.set_animation_loop("default", false)
	for f in boom_frames[colour]:
		sf.add_frame("default", f)
	a.sprite_frames = sf
	a.animation = "default"
	a.position = at
	a.scale = Vector2(k, k)
	a.z_index = 9
	fx_root.add_child(a)
	a.play("default")
	a.animation_finished.connect(func():
		if is_instance_valid(a):
			a.queue_free()
	)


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
			grid[c] = randi() % piece_tex.size()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _load_progress() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		best = int(cf.get_value("score", "best", 0))
		unlocked = int(cf.get_value("campaign", "unlocked", 1))
		for i in range(LevelData.count()):
			level_stars[i] = int(cf.get_value("stars", "l%d" % i, 0))
	unlocked = clampi(unlocked, 1, LevelData.count())
	_update_hud()


func _save_progress() -> void:
	var cf := ConfigFile.new()
	cf.set_value("score", "best", best)
	cf.set_value("campaign", "unlocked", unlocked)
	for i in range(LevelData.count()):
		cf.set_value("stars", "l%d" % i, int(level_stars.get(i, 0)))
	cf.save(SAVE_PATH)


func _has_cli(flag: String) -> bool:
	return OS.get_cmdline_args().has(flag) or OS.get_cmdline_user_args().has(flag)


# ================================================================== FX CHECK
## Dev helper: renders every effect at once so they can be eyeballed in a shot.
func _fxcheck() -> void:
	get_window().size = Vector2i(720, 1280)
	await _wait(0.3)
	_start(MODE_ZEN)
	await _wait(1.6)

	# orb pops for each candy colour, laid out across the middle rows
	var row_cells: Array = []
	for c in cells:
		if c.x == 0:
			row_cells.append(c)
	row_cells.sort_custom(func(a, b): return a.y < b.y)
	for i in range(mini(row_cells.size(), 6)):
		var c: Vector2i = row_cells[i]
		_orb_pop(c, i)

	await _wait(0.18)
	await _shot("08_fx_orbs")
	await _wait(1.0)

	# explosion for a 4+ match look and a big-cascade star burst
	_explosion(_cell_pos(Vector2i(0, 0)), 0, 1.0)
	_combo_burst(_cell_pos(Vector2i(1, -1)), 6, 6)
	await _wait(0.38)
	await _shot("09_fx_burst")
	await _wait(1.2)

	# new-record fireworks in the HUD
	best_at_start = 0
	best_celebrated = false
	_celebrate_best([])
	await _wait(0.45)
	await _shot("10_fx_record")

	print("[fxcheck] done")
	get_tree().quit()


# ================================================================== SELFTEST
func _invariants_ok(step: int) -> bool:
	var problems: Array = []
	for c in cells:
		if stones.has(c):
			if piece_nodes.has(c):
				problems.append("piece on stone %s" % str(c))
			if grid.get(c, -1) != -1:
				problems.append("grid on stone %s" % str(c))
			continue
		if grid.get(c, -1) == -1:
			problems.append("empty cell %s" % str(c))
		if not piece_nodes.has(c) or not is_instance_valid(piece_nodes[c]):
			problems.append("missing piece %s" % str(c))
	var m := _find_matches()
	if not m.is_empty():
		problems.append("leftover match (%d cells)" % m.size())
	if piece_nodes.size() != cells.size() - stones.size():
		problems.append("piece_nodes=%d expected=%d" % [piece_nodes.size(), cells.size() - stones.size()])
	if not problems.is_empty():
		print("[test] FAIL step ", step, ": ", problems.slice(0, 4))
		return false
	return true


## Greedy bot used only by --leveltest: it plays toward the current goal so the
## balance can be judged the way a real player would approach a level.
func _score_runs(runs: Array) -> float:
	var s := 0.0
	var g := _primary_goal()
	var gtype := String(g.get("type", ""))
	var gcandy := int(g.get("candy", -1))
	for r in runs:
		var run: Array = r["cells"]
		s += float(run.size())
		if run.size() >= 4:
			s += 6.0
		for c in run:
			if gtype == "ice" and ice.has(c):
				s += 9.0
			if gtype == "collect" and int(grid.get(c, -1)) == gcandy:
				s += 3.0
			if gtype == "stones":
				for nb in neighbours.get(c, []):
					if stones.has(nb):
						s += 7.0
	return s


func _find_best_move() -> Array:
	var best_score := -1.0
	var best: Array = []
	for c in cells:
		if ice.has(c) or stones.has(c):
			continue
		for n in neighbours.get(c, []):
			if ice.has(n) or stones.has(n):
				continue
			var a: int = grid.get(c, -1)
			var b: int = grid.get(n, -1)
			if a == -1 or b == -1 or a == b:
				continue
			grid[c] = b
			grid[n] = a
			var runs := _find_runs()
			if not runs.is_empty():
				var sc := _score_runs(runs)
				if sc > best_score:
					best_score = sc
					best = [c, n]
			grid[c] = a
			grid[n] = b
	return best


func _leveltest() -> void:
	Engine.time_scale = 6.0
	print("[leveltest] start, levels=", LevelData.count())
	var fails := 0
	for idx in range(LevelData.count()):
		_start_level(idx)
		await _wait(1.0)
		print("[leveltest] L%d stones=%d ice=%d moves=%d has_move=%s" % [
			idx + 1, stones.size(), ice.size(), moves_left, str(_has_move())])
		if not _invariants_ok(idx):
			fails += 1
		var guard := 0
		while playing and guard < 260:
			guard += 1
			if busy:
				await _wait(0.05)
				continue
			var mv := _find_best_move()
			if mv.is_empty():
				await _reshuffle(gen)
				continue
			await _try_swap(mv[0], mv[1])
			if not _invariants_ok(idx):
				fails += 1
				break
		print("[leveltest] L%d finished result=%d stars=%d moves_left=%d score=%d" % [
			idx + 1, level_result, stars_earned, moves_left, score])
		if level_result == 0:
			print("[leveltest] WARN: L%d did not finish", idx + 1)
	print("[leveltest] fails=", fails, " -> ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit()


func _selftest() -> void:
	Engine.time_scale = 8.0
	print("[selftest] start")
	_start(MODE_TIMED)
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
		if ice.has(c) or stones.has(c):
			continue
		for n in neighbours.get(c, []):
			if ice.has(n) or stones.has(n):
				continue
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

	_start(MODE_TIMED)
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

	# zen mode (no timer, restart button stays)
	_start(MODE_ZEN)
	await _wait(1.8)
	for i in range(4):
		if not _do_move():
			break
		await _wait_idle()
	await _wait(0.7)
	await _shot("07_zen")

	# campaign: level map, a level with stone blocks, and a level result
	unlocked = LevelData.count()  # for the shots: show every card unlocked
	_open_level_select()
	await _wait(0.8)
	await _shot("08_levels")

	_start_level(4)
	await _wait(1.5)
	await _shot("09_level_play")
	for i in range(6):
		if not _do_move():
			break
		await _wait_idle()
	await _wait(0.5)
	await _shot("10_level_play2")

	# force a win screen for the shot, using the score actually earned
	goals = [{"type": "score", "target": maxi(1, score)}]
	_check_level_end(gen)
	await _wait(0.9)
	await _shot("11_level_win")

	print("[shots] done")
	get_tree().quit()
