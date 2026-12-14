class_name LevelData
extends RefCounted
## Campaign definition: 10 levels of rising difficulty.
##
## goals   — list of objectives; a level is won when every goal is met
##           {"type": "score",   "target": N}
##           {"type": "collect", "candy": 0..5, "target": N}
##           {"type": "ice",     "target": N}
##           {"type": "stones",  "target": N}
## moves   — move budget for the level
## bonus   — perk granted on start: "none" | "moves2" | "moves3" | "bomb" | "rainbow"
## ice     — how many cells get covered in frost (placed on lower rows)
## stones  — columns whose bottom cell becomes a stone block; a "stones" goal
##           must equal stones.size() to stay winnable
## stone_hp — how many adjacent matches a stone needs (default 1)

const CANDY_LABELS := ["Бобы", "Желе", "Леденец", "Драже", "Звезда", "Спираль"]

const LEVELS := [
	{
		"name": "Первая искра",
		"emblem": "lv01_fire",
		"moves": 16,
		"bonus": "none",
		"goals": [{"type": "score", "target": 4000}],
		"ice": 0,
		"stones": [],
	},
	{
		"name": "Капля силы",
		"emblem": "lv02_water",
		"moves": 18,
		"bonus": "none",
		"goals": [{"type": "collect", "candy": 1, "target": 22}],
		"ice": 4,
		"stones": [],
	},
	{
		"name": "Каменный порог",
		"emblem": "lv03_earth",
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
		"moves": 21,
		"bonus": "bomb",
		"goals": [{"type": "score", "target": 4500}],
		"ice": 6,
		"stones": [],
	},
	{
		"name": "Гроза",
		"emblem": "lv05_storm",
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
		"moves": 24,
		"bonus": "moves2",
		"goals": [{"type": "collect", "candy": 4, "target": 28}],
		"ice": 8,
		"stones": [],
	},
	{
		"name": "Солнечный синтез",
		"emblem": "lv07_sun",
		"moves": 24,
		"bonus": "rainbow",
		"goals": [{"type": "score", "target": 7000}],
		"ice": 10,
		"stones": [-1, 1, 3],
	},
	{
		"name": "Драконья жила",
		"emblem": "lv08_dragon",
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
		"moves": 20,
		"bonus": "bomb",
		"goals": [{"type": "collect", "candy": 3, "target": 18}],
		"ice": 12,
		"stones": [-3, -1, 1, 3],
	},
	{
		"name": "Философский камень",
		"emblem": "lv10_sigil",
		"moves": 26,
		"bonus": "rainbow",
		"goals": [{"type": "score", "target": 10000}, {"type": "ice", "target": 8}],
		"ice": 8,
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


static func goal_text(goal: Dictionary) -> String:
	var t: String = goal.get("type", "")
	var target: int = int(goal.get("target", 0))
	match t:
		"score":
			return "Набери %d очков" % target
		"collect":
			var c: int = int(goal.get("candy", 0))
			var label: String = CANDY_LABELS[c] if c >= 0 and c < CANDY_LABELS.size() else "конфеты"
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
