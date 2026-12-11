extends RefCounted
## 讀取 data/defs.json：所有建築、物品、敵人與規則都由資料定義（資料驅動）。

const DEFS_PATH := "res://data/defs.json"
## 關卡可以覆寫的 rules 欄位；沒寫的一律沿用 rules。wave_list 只有關卡有。
const LEVEL_RULE_KEYS := ["start_resources", "first_wave_delay", "wave_interval", "max_wave", "spawn_interval", "hp_growth", "waves", "ore_layout", "wave_list", "unit_cap", "unit_group", "unit_group_wait"]
## 建造選單的分類（依顯示順序）：id -> 顯示名稱。每個可建造的建築要有 category。
const CATEGORIES := {"transport": "Transport", "mining": "Mining", "liquid": "Liquid", "power": "Power", "crafting": "Crafting", "turret": "Turrets", "defense": "Defense"}
const FACTORY_TYPES := ["factory", "heavy_factory"]   ## 內建的兵工廠；新加的建築類型寫了 unit 也是兵工廠
const ENEMY_BASE_TYPES := ["wall", "turret", "cannon"]   ## 敵方基地可以放的建築（核心另外用 core 指定）
const LEVEL_MODES := ["defense", "assault"]   ## defense：撐過最後一波並清光蟲子；assault：打爆所有敵方核心（要有 enemy_base）


## 讀取失敗（檔案不存在或 JSON 不合法）時回傳空字典，由呼叫端用 validate() 顯示原因。
static func load_defs(path: String = DEFS_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data


## 檢查遊戲需要的欄位、型別與互相引用；回傳空字串代表沒問題，否則回傳含欄位路徑的問題描述。
## strict = false 只檢查舊版（v0.4.1）就有的內容：不要求 levels 和建築的 category，
## 幫浦、水管、儲水槽有寫才檢查。平衡工具讀舊版基準資料時用它。
static func validate(defs: Dictionary, strict: bool = true) -> String:
	if defs.is_empty():
		return "The definitions file is missing or is not valid JSON"
	for key in ["items", "buildings", "enemies", "rules"]:
		if typeof(defs.get(key)) != TYPE_DICTIONARY:
			return "Missing the \"%s\" section" % key
	for item in ["copper", "coal", "ingot"]:
		if not defs.items.has(item):
			return "Missing item items.%s" % item
	for item in defs.items:
		var err := _need(defs.items[item], "items.%s" % item, {"name": TYPE_STRING, "color": TYPE_STRING})
		if err != "":
			return err
		if not Color.html_is_valid(defs.items[item].color):
			return "items.%s.color is not a valid color" % item
	var units_err := _units(defs)   # 兵工廠（buildings 的 unit 欄位）要參照它，所以先檢查
	if units_err != "":
		return units_err
	var common := {"name": TYPE_STRING, "hp": TYPE_FLOAT, "desc": TYPE_STRING}
	var extra := {
		"conveyor": {"speed": TYPE_FLOAT},
		"drill": {"time": TYPE_FLOAT},
		"smelter": {"time": TYPE_FLOAT, "input": TYPE_DICTIONARY, "output": TYPE_DICTIONARY},
		"turret": {"range": TYPE_FLOAT, "reload": TYPE_FLOAT, "damage": TYPE_FLOAT, "ammo": TYPE_DICTIONARY},
		"cannon": {"range": TYPE_FLOAT, "reload": TYPE_FLOAT, "damage": TYPE_FLOAT, "splash": TYPE_FLOAT, "ammo": TYPE_DICTIONARY},
		"router": {}, "wall": {}, "core": {"size": TYPE_FLOAT},
		"junction": {"time": TYPE_FLOAT, "capacity": TYPE_FLOAT},
		"pump": {"rate": TYPE_FLOAT}, "pipe": {"capacity": TYPE_FLOAT},
		"tank": {"capacity": TYPE_FLOAT, "rate": TYPE_FLOAT},
		"generator": {"time": TYPE_FLOAT, "power": TYPE_FLOAT},
		"power_node": {"laser_range": TYPE_FLOAT, "max_links": TYPE_FLOAT},
		"spark_tower": {"range": TYPE_FLOAT, "reload": TYPE_FLOAT, "damage": TYPE_FLOAT, "chain": TYPE_FLOAT, "chain_range": TYPE_FLOAT, "chain_falloff": TYPE_FLOAT, "power_use": TYPE_FLOAT},
		"mender": {"range": TYPE_FLOAT, "reload": TYPE_FLOAT, "heal": TYPE_FLOAT, "power_use": TYPE_FLOAT},
		"factory": {"unit": TYPE_STRING}, "heavy_factory": {"unit": TYPE_STRING},
		"container": {"capacity": TYPE_FLOAT}, "unloader": {"rate": TYPE_FLOAT},
	}
	var optional := ["pump", "pipe", "tank", "junction", "generator", "power_node", "spark_tower", "mender", "factory", "heavy_factory", "container", "unloader"]   # 後來加的建築：沒寫就是沒有（舊版資料）
	for type in extra:
		if not defs.buildings.has(type) and not optional.has(type):
			return "Missing building definition buildings.%s" % type
	for type in defs.buildings:
		var d = defs.buildings[type]
		var path := "buildings.%s" % type
		if typeof(d) != TYPE_DICTIONARY:
			return "%s must be an object" % path
		var fields: Dictionary = common.duplicate()
		fields.merge(extra.get(type, {}))
		if d.get("buildable", true):
			fields.merge({"cost": TYPE_DICTIONARY})
			if strict:
				fields["category"] = TYPE_STRING
		var err := _need(d, path, fields)
		if err != "":
			return err
		if float(d.hp) <= 0.0:
			return "%s.hp must be greater than 0" % path
		if d.has("build_time") and (typeof(d.build_time) != TYPE_FLOAT or d.build_time < 0.0):
			return "%s.build_time must be a number of seconds (0 or more)" % path
		if d.has("unit"):   # 兵工廠：生產 units 裡的哪一種兵種
			if typeof(d.unit) != TYPE_STRING or typeof(defs.get("units")) != TYPE_DICTIONARY or not defs.units.has(d.unit):
				return "%s.unit must name an entry of the units section" % path
			if extra.has(type) and not FACTORY_TYPES.has(type):   # 有自己行為的建築（核心、砲塔、輸送帶……）不能兼當兵工廠
				return "%s cannot be a unit factory" % path
		if (type == "drill" or type == "smelter" or type == "junction") and float(d.time) <= 0.0:   # 動畫以它當除數
			return "%s.time must be greater than 0" % path
		if type == "container" and (d.capacity != floorf(d.capacity) or d.capacity < 1 or d.capacity > 10000):
			return "%s.capacity must be a whole number from 1 to 10000" % path
		if type == "junction" and (d.capacity != floorf(d.capacity) or d.capacity < 1 or d.capacity > 10):
			return "%s.capacity must be a whole number from 1 to 10" % path
		if d.has("category") and not CATEGORIES.has(d.category):
			return "%s.category must be one of: %s" % [path, ", ".join(CATEGORIES.keys())]
		if d.has("ammo") and typeof(d.ammo) == TYPE_DICTIONARY and d.ammo.is_empty():
			return "%s.ammo must list at least one item" % path
		for key in ["rate", "capacity", "time", "power", "laser_range", "range", "reload", "damage", "chain_range", "power_use"]:
			if extra.get(type, {}).has(key) and d[key] <= 0.0:
				return "%s.%s must be greater than 0" % [path, key]
		for key in ["power", "power_use", "laser_range"]:   # 任何建築寫了電力欄位都要合法（遊戲照欄位判斷是不是電力建築）
			if d.has(key) and (typeof(d[key]) != TYPE_FLOAT or d[key] <= 0.0):
				return "%s.%s must be greater than 0" % [path, key]
		if d.has("laser_range") != d.has("max_links"):
			return "%s needs both laser_range and max_links (a power node)" % path
		if d.has("max_links") and (typeof(d.max_links) != TYPE_FLOAT or d.max_links != floorf(d.max_links) or d.max_links < 1):
			return "%s.max_links must be a whole number of at least 1" % path
		if d.has("power") and (not d.has("time") or typeof(d.time) != TYPE_FLOAT or d.time <= 0.0):
			return "%s needs time (seconds per coal, greater than 0) to make power" % path
		if type == "spark_tower" and (d.chain != floorf(d.chain) or d.chain < 0):
			return "%s.chain must be a whole number (0 or more)" % path
		if type == "spark_tower" and (d.chain_falloff <= 0.0 or d.chain_falloff > 1.0):
			return "%s.chain_falloff must be greater than 0 and at most 1" % path
		if type == "mender" and (d.heal <= 0.0 or d.heal > 1.0):
			return "%s.heal must be greater than 0 and at most 1" % path
		if d.has("water_use") or d.has("water_tank") or d.has("water_boost"):
			err = _need(d, path, {"water_use": TYPE_FLOAT, "water_tank": TYPE_FLOAT, "water_boost": TYPE_FLOAT})
			if err != "":
				return err
			if d.water_use <= 0.0 or d.water_tank <= 0.0:
				return "%s.water_use and water_tank must be greater than 0" % path
			if d.water_boost <= 0.0 or d.water_boost > 1.0:
				return "%s.water_boost must be greater than 0 and at most 1" % path
		for key in ["cost", "input", "output", "ammo"]:
			if d.has(key):
				var e := _item_counts(defs, d[key], "%s.%s" % [path, key], 0 if key == "cost" else 1)
				if e != "":
					return e
	for type in ["crawler", "brute"]:
		if not defs.enemies.has(type):
			return "Missing enemy definition enemies.%s" % type
	for type in defs.enemies:
		var err := _need(defs.enemies[type], "enemies.%s" % type, {"name": TYPE_STRING, "hp": TYPE_FLOAT, "speed": TYPE_FLOAT, "dps": TYPE_FLOAT, "radius": TYPE_FLOAT, "reward": TYPE_FLOAT, "color": TYPE_STRING})
		if err != "":
			return err
		if not Color.html_is_valid(defs.enemies[type].color):
			return "enemies.%s.color is not a valid color" % type
	var core_size: float = defs.buildings.core.size
	if core_size != floorf(core_size) or core_size < 1 or core_size > 5:
		return "buildings.core.size must be an integer from 1 to 5"
	if defs.rules.has("wave_list"):   # 全域 wave_list 會讓第 1 關讀到不符 max_wave 的清單
		return "rules.wave_list is not allowed; put wave_list in a level (levels[i].wave_list)"
	var rules_err := _rules(defs, defs.rules, "rules")
	if rules_err != "":
		return rules_err
	return _levels(defs) if strict else ""


const UNIT_KEYS := ["name", "hp", "speed", "radius", "range", "reload", "damage", "build_time", "cost", "color"]


## 我方兵種（選填的 units 區塊）：每種要有名稱、數值、成本（至少一種物品）和顏色。
static func _units(defs: Dictionary) -> String:
	if not defs.has("units"):
		return ""
	if typeof(defs.units) != TYPE_DICTIONARY or defs.units.is_empty():
		return "units must be a non-empty object"
	for type in defs.units:
		var path := "units.%s" % type
		var u = defs.units[type]
		var err := _need(u, path, {"name": TYPE_STRING, "hp": TYPE_FLOAT, "speed": TYPE_FLOAT, "radius": TYPE_FLOAT, "range": TYPE_FLOAT,
				"reload": TYPE_FLOAT, "damage": TYPE_FLOAT, "build_time": TYPE_FLOAT, "cost": TYPE_DICTIONARY, "color": TYPE_STRING})
		if err != "":
			return err
		for key in u:
			if not UNIT_KEYS.has(key):
				return "Unknown field %s.%s" % [path, key]
		for key in ["hp", "speed", "radius", "range", "reload", "damage", "build_time"]:
			if u[key] <= 0.0:
				return "%s.%s must be greater than 0" % [path, key]
		if not Color.html_is_valid(u.color):
			return "%s.color is not a valid color" % path
		if u.cost.is_empty():
			return "%s.cost must list at least one item" % path
		err = _item_counts(defs, u.cost, "%s.cost" % path, 1)
		if err != "":
			return err
	return ""


static func _rules(defs: Dictionary, rules: Dictionary, path: String) -> String:
	var err := _need(rules, path, {"start_resources": TYPE_DICTIONARY, "first_wave_delay": TYPE_FLOAT, "wave_interval": TYPE_FLOAT, "max_wave": TYPE_FLOAT, "spawn_interval": TYPE_FLOAT, "max_ammo": TYPE_FLOAT, "hp_growth": TYPE_FLOAT, "waves": TYPE_DICTIONARY})
	if err != "":
		return err
	err = _item_counts(defs, rules.start_resources, "%s.start_resources" % path, 0)
	if err != "":
		return err
	if float(rules.max_wave) < 1 or float(rules.max_wave) != floorf(rules.max_wave):
		return "%s.max_wave must be a positive integer" % path
	if rules.has("drone"):   # 建造無人機（#16）：沒寫就沒有無人機，到處都能蓋（舊資料）
		var dr = rules.drone
		if typeof(dr) != TYPE_DICTIONARY:
			return "%s.drone must be an object" % path
		var derr := _need(dr, "%s.drone" % path, {"speed": TYPE_FLOAT, "range": TYPE_FLOAT})
		if derr != "":
			return derr
		if dr.speed <= 0.0 or dr.range <= 0.0:
			return "%s.drone.speed and range must be greater than 0" % path
	if rules.has("spawn_radius"):   # 敵人出生區半徑（格）：區內不能建造、無人機飛不進去；0 = 沒有
		var sr = rules.spawn_radius
		if typeof(sr) != TYPE_FLOAT or sr < 0.0:
			return "%s.spawn_radius must be a number of tiles (0 or more)" % path
	if rules.has("refund_ratio"):
		var r = rules.refund_ratio
		if typeof(r) != TYPE_FLOAT or r < 0.0 or r > 1.0:
			return "%s.refund_ratio must be a number from 0 to 1" % path
		if absf(r * 100.0 - roundf(r * 100.0)) > 1.0e-6:
			return "%s.refund_ratio must be a whole percent (a multiple of 0.01)" % path
	if rules.has("unit_cap") and (typeof(rules.unit_cap) != TYPE_FLOAT or rules.unit_cap != floorf(rules.unit_cap) or rules.unit_cap < 1 or rules.unit_cap > 200):
		return "%s.unit_cap must be a whole number from 1 to 200" % path
	if rules.has("unit_group") and (typeof(rules.unit_group) != TYPE_FLOAT or rules.unit_group != floorf(rules.unit_group) or rules.unit_group < 1 or rules.unit_group > 200):
		return "%s.unit_group must be a whole number from 1 to 200" % path
	if rules.has("unit_group_wait") and (typeof(rules.unit_group_wait) != TYPE_FLOAT or rules.unit_group_wait <= 0.0 or rules.unit_group_wait > 600.0):
		return "%s.unit_group_wait must be a number of seconds above 0 and at most 600" % path
	if rules.has("ore_layout"):
		err = _ore_layout(rules.ore_layout, "%s.ore_layout" % path)
		if err != "":
			return err
	return _need(rules.waves, "%s.waves" % path, {"crawler_base": TYPE_FLOAT, "crawler_per_wave": TYPE_FLOAT, "brute_start_wave": TYPE_FLOAT, "brute_per_wave": TYPE_FLOAT, "final_bonus_brutes": TYPE_FLOAT})


## 檢查 levels：非空的清單，每關要有不重複的 id，以及 name、description、mode；
## 其他欄位選填，打錯的欄位名稱會回報。
static func _levels(defs: Dictionary) -> String:
	if not defs.has("levels"):
		return "Missing the \"levels\" section"
	var levels = defs.levels
	if typeof(levels) != TYPE_ARRAY or levels.is_empty():
		return "levels must be a non-empty list"
	var ids: Array = []
	for i in levels.size():
		var path := "levels[%d]" % i
		var level = levels[i]
		var err := _need(level, path, {"id": TYPE_STRING, "name": TYPE_STRING, "description": TYPE_STRING, "mode": TYPE_STRING})
		if err != "":
			return err
		for key in ["id", "name", "description"]:
			if level[key].strip_edges() == "":
				return "%s.%s must not be empty" % [path, key]
		if ids.has(level.id):
			return "%s.id \"%s\" is already used by another level" % [path, level.id]
		ids.append(level.id)
		for key in level:
			if not (key in ["id", "name", "description", "mode", "buildable", "water", "map_size", "core_pos", "rock_count", "map_seed", "spawns", "walls", "enemy_base", "terrain"] or key in LEVEL_RULE_KEYS):
				return "Unknown field %s.%s" % [path, key]
		if not LEVEL_MODES.has(level.mode):
			return "%s.mode must be one of: %s" % [path, ", ".join(LEVEL_MODES)]
		if level.mode == "assault" and not level.has("enemy_base"):
			return "%s.enemy_base is required in an assault level (the level is won by destroying its core)" % path
		if level.has("buildable"):
			err = _buildable_list(defs, level.buildable, "%s.buildable" % path)
			if err != "":
				return err
		if level.has("water"):
			err = _water(level.water, "%s.water" % path)
			if err != "":
				return err
		err = _map_fields(level, path)
		if err != "":
			return err
		if level.has("enemy_base"):
			err = _enemy_base(defs, level, "%s.enemy_base" % path)
			if err != "":
				return err
		var merged: Dictionary = defs.rules.duplicate()
		for key in LEVEL_RULE_KEYS:
			if level.has(key):
				merged[key] = level[key]
		err = _rules(defs, merged, path)
		if err != "":
			return err
		if level.has("wave_list"):
			if level.has("max_wave") or level.has("waves"):
				return "%s.wave_list cannot be combined with max_wave or waves" % path
			err = _wave_list(defs, level.wave_list, "%s.wave_list" % path)
			if err != "":
				return err
	return ""


## 關卡的地圖欄位（全部選填）：map_size、core_pos、rock_count、map_seed、spawns、walls。
static func _map_fields(level: Dictionary, path: String) -> String:
	if level.has("map_size"):
		var size = level.map_size
		var ok: bool = typeof(size) == TYPE_ARRAY and size.size() == 2
		if ok:
			for v in size:
				ok = ok and typeof(v) == TYPE_FLOAT and v == floorf(v) and v >= 16 and v <= 200
		if not ok:
			return "%s.map_size must be [width, height], integers from 16 to 200" % path
	if level.has("core_pos") and not _is_position(level.core_pos):
		return "%s.core_pos must be [x, y] between 0 and 1" % path
	if level.has("map_seed"):
		var seed_value = level.map_seed
		if typeof(seed_value) != TYPE_FLOAT or seed_value != floorf(seed_value):
			return "%s.map_seed must be an integer" % path
	if level.has("rock_count"):
		var n = level.rock_count
		if typeof(n) != TYPE_FLOAT or n != floorf(n) or n < 0:
			return "%s.rock_count must be an integer >= 0" % path
	if level.has("spawns"):
		if typeof(level.spawns) != TYPE_ARRAY or level.spawns.is_empty():
			return "%s.spawns must be a non-empty list" % path
		for i in level.spawns.size():
			var spawn = level.spawns[i]
			var spawn_path := "%s.spawns[%d]" % [path, i]
			if typeof(spawn) != TYPE_DICTIONARY or not _is_position(spawn.get("pos")):
				return "%s.pos must be [x, y] between 0 and 1" % spawn_path
			var routes = spawn.get("routes", [])
			if typeof(routes) != TYPE_ARRAY:
				return "%s.routes must be a list of routes" % spawn_path
			for route in routes:
				if typeof(route) != TYPE_ARRAY or route.is_empty() or not _all_positions(route):
					return "%s.routes must contain non-empty lists of [x, y] between 0 and 1" % spawn_path
	if level.has("walls"):
		if typeof(level.walls) != TYPE_ARRAY:
			return "%s.walls must be a list of polygons" % path
		for i in level.walls.size():
			var wall = level.walls[i]
			if typeof(wall) != TYPE_ARRAY or wall.size() < 3 or not _all_positions(wall):
				return "%s.walls[%d] must list at least 3 [x, y] points between 0 and 1" % [path, i]
	if level.has("terrain"):
		return _terrain(level, "%s.terrain" % path)
	return ""


## 雜訊地形：{"scale": 特徵大小（格）, "rock"/"water": 佔全圖的比例, "copper"/"coal": 礦佔空地的比例}，全部選填。
## 和 rock_count、ore_layout 擇一（地形用雜訊產生，那兩個設定不會生效，寫了容易誤會）。
static func _terrain(level: Dictionary, path: String) -> String:
	if typeof(level.terrain) != TYPE_DICTIONARY:
		return "%s must be an object" % path
	if level.has("rock_count") or level.has("ore_layout"):
		return "%s cannot be combined with rock_count or ore_layout" % path
	var limits := {"scale": [4.0, 64.0], "rock": [0.0, 0.6], "water": [0.0, 0.3], "copper": [0.005, 0.3], "coal": [0.005, 0.3]}
	for key in level.terrain:
		if not limits.has(key):
			return "Unknown field %s.%s" % [path, key]
		var v = level.terrain[key]
		if typeof(v) != TYPE_FLOAT or v < limits[key][0] or v > limits[key][1]:
			return "%s.%s must be a number from %s to %s" % [path, key, limits[key][0], limits[key][1]]
	return ""


## 突擊關的敵方基地：{"core": [x, y], "buildings": [["turret", x, y], ...]}，座標是格子（核心給中心格）。
## 只檢查格式和互相重疊；放不放得下地圖由 World 產生地圖時回報。
static func _enemy_base(defs: Dictionary, level: Dictionary, path: String) -> String:
	if level.mode != "assault":
		return "%s is only allowed in an assault level" % path
	var base = level.enemy_base
	var err := _need(base, path, {"core": TYPE_ARRAY})
	if err != "":
		return err
	for key in base:
		if not key in ["core", "buildings", "hp_scale", "core_hp"]:
			return "Unknown field %s.%s" % [path, key]
	for key in ["hp_scale", "core_hp"]:   # 選填：敵方牆和砲塔的耐久倍率、敵方核心的耐久
		if base.has(key) and (typeof(base[key]) != TYPE_FLOAT or base[key] <= 0.0 or base[key] > 100000.0):
			return "%s.%s must be a number greater than 0 and at most 100000" % [path, key]
	if not _is_cell(base.core, 2):
		return "%s.core must be [x, y]: whole tile numbers, 0 or more" % path
	var size := int(defs.buildings.core.size)
	var used := {}
	for y in size:
		for x in size:
			used[Vector2i(int(base.core[0]) - size / 2 + x, int(base.core[1]) - size / 2 + y)] = true
	var list = base.get("buildings", [])
	if typeof(list) != TYPE_ARRAY:
		return "%s.buildings must be a list" % path
	for i in list.size():
		var entry = list[i]
		var entry_path := "%s.buildings[%d]" % [path, i]
		if typeof(entry) != TYPE_ARRAY or entry.size() != 3 or typeof(entry[0]) != TYPE_STRING or not _is_cell(entry.slice(1), 2):
			return "%s must be [type, x, y]" % entry_path
		if not ENEMY_BASE_TYPES.has(entry[0]) or not defs.buildings.has(entry[0]):
			return "%s: the enemy base can only use: %s" % [entry_path, ", ".join(ENEMY_BASE_TYPES)]
		var cell := Vector2i(int(entry[1]), int(entry[2]))
		if used.has(cell):
			return "%s overlaps the enemy core or another enemy building" % entry_path
		used[cell] = true
	return ""


## 一串非負的整數（格子座標）。
static func _is_cell(p, count: int) -> bool:
	if typeof(p) != TYPE_ARRAY or p.size() != count:
		return false
	for v in p:
		if typeof(v) != TYPE_FLOAT or v != floorf(v) or v < 0.0:
			return false
	return true


static func _all_positions(list: Array) -> bool:
	for p in list:
		if not _is_position(p):
			return false
	return true


static func _is_position(p) -> bool:
	if typeof(p) != TYPE_ARRAY or p.size() != 2:
		return false
	for v in p:
		if typeof(v) != TYPE_FLOAT or v < 0.0 or v > 1.0:
			return false
	return true


## 關卡的 water：每一項是一塊橢圓水域 {"pos": [0..1, 0..1], "radius": [x 格, y 格]}。
static func _water(list, path: String) -> String:
	if typeof(list) != TYPE_ARRAY or list.is_empty():
		return "%s must be a non-empty list of lakes" % path
	for i in list.size():
		var lake_path := "%s[%d]" % [path, i]
		var err := _need(list[i], lake_path, {"pos": TYPE_ARRAY, "radius": TYPE_ARRAY})
		if err != "":
			return err
		for key in ["pos", "radius"]:
			var pair: Array = list[i][key]
			if pair.size() != 2 or typeof(pair[0]) != TYPE_FLOAT or typeof(pair[1]) != TYPE_FLOAT:
				return "%s.%s must be two numbers" % [lake_path, key]
		for v in list[i].pos:
			if v < 0.0 or v > 1.0:
				return "%s.pos must be between 0 and 1" % lake_path
		for v in list[i].radius:
			if v <= 0.0:
				return "%s.radius must be greater than 0" % lake_path
		if list[i].has("angle") and typeof(list[i].angle) != TYPE_FLOAT:
			return "%s.angle must be a number" % lake_path
	return ""


static func _buildable_list(defs: Dictionary, list, path: String) -> String:
	if typeof(list) != TYPE_ARRAY or list.is_empty():
		return "%s must be a non-empty list of building types" % path
	var seen: Array = []
	for i in list.size():
		var type = list[i]
		if typeof(type) != TYPE_STRING or not defs.buildings.has(type):
			return "%s[%d] refers to an unknown building \"%s\"" % [path, i, str(type)]
		if not defs.buildings[type].get("buildable", true):
			return "%s[%d]: \"%s\" cannot be built by the player" % [path, i, type]
		if seen.has(type):
			return "%s lists \"%s\" twice" % [path, type]
		seen.append(type)
	return ""


## wave_list：每一項是一波 {"enemies": {類型: 數量}, "hp": 血量倍率（選填）}。
static func _wave_list(defs: Dictionary, list, path: String) -> String:
	if typeof(list) != TYPE_ARRAY or list.is_empty():
		return "%s must be a non-empty list of waves" % path
	for i in list.size():
		var wave_path := "%s[%d]" % [path, i]
		var entry = list[i]
		var err := _need(entry, wave_path, {"enemies": TYPE_DICTIONARY})
		if err != "":
			return err
		for key in entry:
			if not key in ["enemies", "hp"]:
				return "Unknown field %s.%s" % [wave_path, key]
		if entry.enemies.is_empty():
			return "%s.enemies must list at least one enemy" % wave_path
		for type in entry.enemies:
			if not defs.enemies.has(type):
				return "%s.enemies refers to an unknown enemy \"%s\"" % [wave_path, type]
			var n = entry.enemies[type]
			if typeof(n) != TYPE_FLOAT or n != floorf(n) or n < 1:
				return "%s.enemies.%s must be an integer >= 1" % [wave_path, type]
		if entry.has("hp") and (typeof(entry.hp) != TYPE_FLOAT or entry.hp <= 0.0):
			return "%s.hp must be a number greater than 0" % wave_path
	return ""


## 這一關實際使用的規則。關卡沒有覆寫任何欄位時直接回傳 defs.rules（和沒有關卡時完全相同）。
static func level_rules(defs: Dictionary, level: Dictionary) -> Dictionary:
	var overrides: Array = LEVEL_RULE_KEYS.filter(func(key): return level.has(key))
	if overrides.is_empty():
		return defs.rules
	var result: Dictionary = defs.rules.duplicate()
	for key in overrides:
		result[key] = level[key]
	if result.has("wave_list"):
		result["max_wave"] = float(result.wave_list.size())
	return result


## 檢查 rules.ore_layout：copper 和 coal 各是一串 [x, y]，數值是 0..1 的地圖比例，至少一個。
static func _ore_layout(layout, base: String) -> String:
	if typeof(layout) != TYPE_DICTIONARY:
		return "%s must be an object" % base
	for ore in ["copper", "coal"]:
		var path := "%s.%s" % [base, ore]
		var list = layout.get(ore)
		if typeof(list) != TYPE_ARRAY or list.is_empty():
			return "%s must be a non-empty list of [x, y] positions" % path
		for i in list.size():
			var p = list[i]
			if typeof(p) != TYPE_ARRAY or (p.size() != 2 and p.size() != 4):
				return "%s[%d] must be [x, y] or [x, y, radius_x, radius_y]" % [path, i]
			for k in p.size():
				var v = p[k]
				if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
					return "%s[%d] must contain numbers" % [path, i]
				if k < 2 and (float(v) < 0.0 or float(v) > 1.0):
					return "%s[%d] must be between 0 and 1 (a fraction of the map size)" % [path, i]
				if k >= 2 and float(v) <= 0.0:
					return "%s[%d] radius must be greater than 0" % [path, i]
	return ""


## 檢查「物品 -> 數量」字典：物品必須存在，數量必須是 >= min_count 的整數。
static func _item_counts(defs: Dictionary, counts, path: String, min_count: int) -> String:
	if typeof(counts) != TYPE_DICTIONARY:
		return "%s must be an object" % path
	for item in counts:
		if not defs.items.has(item):
			return "%s refers to an unknown item \"%s\"" % [path, item]
		var n = counts[item]
		if typeof(n) != TYPE_FLOAT or n != floorf(n) or n < min_count:
			return "%s.%s must be an integer >= %d" % [path, item, min_count]
	return ""


## JSON 的數字一律是 float。
static func _need(obj, path: String, fields: Dictionary) -> String:
	if typeof(obj) != TYPE_DICTIONARY:
		return "%s must be an object" % path
	for key in fields:
		if not obj.has(key):
			return "Missing field %s.%s" % [path, key]
		if typeof(obj[key]) != fields[key]:
			return "Field %s.%s has the wrong type" % [path, key]
	return ""


## 關卡有 buildable 時只能蓋清單裡的；沒有清單時，level_only 的建築（幫浦、水管）不開放。
## 空字典代表沒有關卡（測試用的世界），不設限。
static func allowed_in_level(defs: Dictionary, type: String, level: Dictionary) -> bool:
	if level.has("buildable"):
		return level.buildable.has(type)
	return level.is_empty() or not defs.buildings[type].get("level_only", false)


## 可由玩家建造的建築清單（依 defs.json 的順序，也是建造選單每個分類裡的順序）。
## 不指定關卡時不含 level_only 的建築。
static func buildable_types(defs: Dictionary, level: Dictionary = {}) -> Array:
	var result: Array = []
	for type in defs.buildings:
		var d: Dictionary = defs.buildings[type]
		var listed: bool = level.buildable.has(type) if level.has("buildable") else not d.get("level_only", false)
		if d.get("buildable", true) and listed:
			result.append(type)
	return result


static func cost_text(defs: Dictionary, cost: Dictionary) -> String:
	var parts: Array = []
	for item in cost:
		parts.append("%d %s" % [int(cost[item]), defs.items[item].name])
	return " + ".join(parts)


## UI font: Segoe UI on Windows, with CJK system fonts as fallbacks.
static func make_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"Segoe UI", "Microsoft JhengHei UI", "Microsoft JhengHei", "Microsoft YaHei UI", "Microsoft YaHei",
		"PingFang TC", "Noto Sans CJK TC", "Noto Sans TC", "sans-serif",
	])
	return f
