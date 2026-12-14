class_name LevelData
extends RefCounted
## Campaign definition: 10 levels grouped into element chapters.
##
## Each chapter swaps the board pieces for an alchemy set: water, earth, fire,
## and water again — the alchemical cycle closes on the last level.
##
## goals   — list of objectives; a level is won when every goal is met
##           {"type": "score",   "target": N}
##           {"type": "collect", "candy": 0..5, "target": N}   (index into the chapter set)
##           {"type": "ice",     "target": N}
##           {"type": "stones",  "target": N}
## moves   — move budget for the level
## bonus   — perk granted on start: "none" | "moves2" | "moves3" | "bomb" | "rainbow"
## ice     — how many cells get covered in frost (placed on lower rows)
## stones  — columns whose bottom cell becomes a stone block; a "stones" goal
##           must equal stones.size() to stay winnable
## stone_hp — how many adjacent matches a stone needs (default 1)

const CANDY_LABELS := ["Бобы", "Желе", "Леденец", "Драже", "Звезда", "Спираль"]

const CHAPTERS := [
	{
		"name": "Вода",
		"icons": [
			"hex_water_0_drop", "hex_water_1_wave", "hex_water_2_rain",
			"hex_water_3_tornado", "hex_water_4_potion", "hex_water_5_ice",
		],
		"labels": ["Капля", "Волна", "Дождь", "Смерч", "Зелье", "Лёд"],
	},
	{
		"name": "Земля",
		"icons": [
			"hex_earth_0_sprout", "hex_earth_1_leaf", "hex_earth_2_tree",
			"hex_earth_3_mushroom", "hex_earth_4_wheat", "hex_earth_5_apple",
		],
		"labels": ["Росток", "Лист", "Дерево", "Гриб", "Колос", "Яблоко"],
	},
	{
		"name": "Огонь",
		"icons": [
			"hex_fire_0_flame", "hex_fire_1_volcano", "hex_fire_2_meteor",
			"hex_fire_3_sun", "hex_fire_4_potion", "hex_fire_5_comet",
		],
		"labels": ["Пламя", "Вулкан", "Метеор", "Солнце", "Зелье", "Комета"],
	},
]

const LEVELS := [
	{
		"name": "Первая искра",
		"emblem": "lv01_fire",
		"chapter": 0,
		"moves": 16,
		"bonus": "none",
		"goals": [{"type": "score", "target": 4000}],
		"ice": 0,
		"stones": [],
	},
	{
		"name": "Капля силы",
		"emblem": "lv02_water",
		"chapter": 0,
		"moves": 18,
		"bonus": "none",
		"goals": [{"type": "collect", "candy": 1, "target": 22}],
		"ice": 4,
		"stones": [],
	},
	{
		"name": "Каменный порог",
		"emblem": "lv03_earth",
		"chapter": 0,
		"moves": 20,
		"bonus": "moves2",
		"goals": [{"type": "stones", "target": 5}],
		"ice": 0,
		"stones": [-4, -2, 0, 2, 4],
		"stone_hp": 2,
	},
	{
		"name": "Ветер перемен",
		"emblem": "lv04_air",
		"chapter": 1,
		"moves": 21,
		"bonus": "bomb",
		"goals": [{"type": "score", "target": 4500}],
		"ice": 6,
		"stones": [],
	},
	{
		"name": "Гроза",
		"emblem": "lv05_storm",
		"chapter": 1,
		"moves": 22,
		"bonus": "none",
		"goals": [{"type": "stones", "target": 6}],
		"ice": 4,
		"stones": [-4, -2, -1, 1, 2, 4],
		"stone_hp": 2,
	},
	{
		"name": "Затмение",
		"emblem": "lv06_eclipse",
		"chapter": 1,
		"moves": 24,
		"bonus": "moves2",
		"goals": [{"type": "collect", "candy": 4, "target": 28}],
		"ice": 8,
		"stones": [],
	},
	{
		"name": "Солнечный синтез",
		"emblem": "lv07_sun",
		"chapter": 2,
		"moves": 24,
		"bonus": "rainbow",
		"goals": [{"type": "score", "target": 7000}],
		"ice": 10,
		"stones": [-1, 1, 3],
	},
	{
		"name": "Драконья жила",
		"emblem": "lv08_dragon",
		"chapter": 2,
		"moves": 24,
		"bonus": "moves3",
		"goals": [{"type": "stones", "target": 7}],
		"ice": 8,
		"stones": [-4, -3, -2, -1, 1, 2, 4],
		"stone_hp": 2,
	},
	{
		"name": "Сфера провидца",
		"emblem": "lv09_orb",
		"chapter": 2,
		"moves": 20,
		"bonus": "bomb",
		"goals": [{"type": "collect", "candy": 3, "target": 18}],
		"ice": 12,
		"stones": [-3, -1, 1, 3],
	},
	{
		"name": "Философский камень",
		"emblem": "lv10_sigil",
		"chapter": 0,
		"moves": 28,
		"bonus": "rainbow",
		"goals": [{"type": "score", "target": 10000}, {"type": "ice", "target": 6}],
		"ice": 6,
		"stones": [-4, -2, 0, 2, 4],
		"stone_hp": 2,
	},
]


static func count() -> int:
	return LEVELS.size()


static func get_level(index: int) -> Dictionary:
	if index < 0 or index >= LEVELS.size():
		return {}
	return LEVELS[index]


static func chapter_of(index: int) -> int:
	if index < 0 or index >= LEVELS.size():
		return 0
	return int(LEVELS[index].get("chapter", 0))


static func chapter_name(index: int) -> String:
	return String(CHAPTERS[chapter_of(index)].get("name", ""))


static func labels_for(index: int) -> Array:
	return CHAPTERS[chapter_of(index)].get("labels", CANDY_LABELS)


static func icons_for(index: int) -> Array:
	return CHAPTERS[chapter_of(index)].get("icons", [])


static func goal_text(goal: Dictionary, level_index: int = -1) -> String:
	var t: String = goal.get("type", "")
	var target: int = int(goal.get("target", 0))
	match t:
		"score":
			return "Набери %d очков" % target
		"collect":
			var c: int = int(goal.get("candy", 0))
			var labels: Array = labels_for(level_index) if level_index >= 0 else CANDY_LABELS
			var label: String = String(labels[c]) if c >= 0 and c < labels.size() else "предметы"
			return "Собери %d × %s" % [target, label]
		"ice":
			return "Разбей весь лёд (%d)" % target
		"stones":
			return "Разбей все камни (%d)" % target
	return "?"


static func bonus_text(bonus: String) -> String:
	match bonus:
		"moves2":
			return "+2 хода"
		"moves3":
			return "+3 хода"
		"bomb":
			return "стартовая бомба"
		"rainbow":
			return "стартовая радуга"
	return ""


## Star rating from leftover moves: 1 star for finishing, more for efficiency.
static func stars_for(moves_left: int, moves_total: int) -> int:
	if moves_total <= 0:
		return 1
	var frac := float(moves_left) / float(moves_total)
	if frac >= 0.42:
		return 3
	if frac >= 0.20:
		return 2
	return 1
