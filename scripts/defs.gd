extends RefCounted
## 讀取 data/defs.json：所有建築、物品、敵人與規則都由資料定義（資料驅動）。

const DEFS_PATH := "res://data/defs.json"


## 讀取失敗（檔案不存在或 JSON 不合法）時回傳空字典，由呼叫端用 validate() 顯示原因。
static func load_defs(path: String = DEFS_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data


## 檢查遊戲需要的欄位、型別與互相引用；回傳空字串代表沒問題，否則回傳含欄位路徑的問題描述。
static func validate(defs: Dictionary) -> String:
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
	var common := {"name": TYPE_STRING, "hp": TYPE_FLOAT, "desc": TYPE_STRING}
	var extra := {
		"conveyor": {"speed": TYPE_FLOAT},
		"drill": {"time": TYPE_FLOAT},
		"smelter": {"time": TYPE_FLOAT, "input": TYPE_DICTIONARY, "output": TYPE_DICTIONARY},
		"turret": {"range": TYPE_FLOAT, "reload": TYPE_FLOAT, "damage": TYPE_FLOAT, "ammo": TYPE_DICTIONARY},
		"cannon": {"range": TYPE_FLOAT, "reload": TYPE_FLOAT, "damage": TYPE_FLOAT, "splash": TYPE_FLOAT, "ammo": TYPE_DICTIONARY},
		"router": {}, "wall": {}, "core": {"size": TYPE_FLOAT},
	}
	for type in extra:
		if not defs.buildings.has(type):
			return "Missing building definition buildings.%s" % type
	for type in defs.buildings:
		var d = defs.buildings[type]
		var path := "buildings.%s" % type
		if typeof(d) != TYPE_DICTIONARY:
			return "%s must be an object" % path
		var fields: Dictionary = common.duplicate()
		fields.merge(extra.get(type, {}))
		if d.get("buildable", true):
			fields.merge({"key": TYPE_FLOAT, "cost": TYPE_DICTIONARY})
		var err := _need(d, path, fields)
		if err != "":
			return err
		if float(d.hp) <= 0.0:
			return "%s.hp must be greater than 0" % path
		if d.has("ammo") and typeof(d.ammo) == TYPE_DICTIONARY and d.ammo.is_empty():
			return "%s.ammo must list at least one item" % path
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
	var err := _need(defs.rules, "rules", {"start_resources": TYPE_DICTIONARY, "first_wave_delay": TYPE_FLOAT, "wave_interval": TYPE_FLOAT, "max_wave": TYPE_FLOAT, "spawn_interval": TYPE_FLOAT, "max_ammo": TYPE_FLOAT, "hp_growth": TYPE_FLOAT, "waves": TYPE_DICTIONARY})
	if err != "":
		return err
	err = _item_counts(defs, defs.rules.start_resources, "rules.start_resources", 0)
	if err != "":
		return err
	if float(defs.rules.max_wave) < 1 or float(defs.rules.max_wave) != floorf(defs.rules.max_wave):
		return "rules.max_wave must be a positive integer"
	if defs.rules.has("ore_layout"):
		err = _ore_layout(defs.rules.ore_layout)
		if err != "":
			return err
	return _need(defs.rules.waves, "rules.waves", {"crawler_base": TYPE_FLOAT, "crawler_per_wave": TYPE_FLOAT, "brute_start_wave": TYPE_FLOAT, "brute_per_wave": TYPE_FLOAT, "final_bonus_brutes": TYPE_FLOAT})


## 檢查 rules.ore_layout：copper 和 coal 各是一串 [x, y]，數值是 0..1 的地圖比例，至少一個。
static func _ore_layout(layout) -> String:
	if typeof(layout) != TYPE_DICTIONARY:
		return "rules.ore_layout must be an object"
	for ore in ["copper", "coal"]:
		var path := "rules.ore_layout.%s" % ore
		var list = layout.get(ore)
		if typeof(list) != TYPE_ARRAY or list.is_empty():
			return "%s must be a non-empty list of [x, y] positions" % path
		for i in list.size():
			var p = list[i]
			if typeof(p) != TYPE_ARRAY or p.size() != 2:
				return "%s[%d] must be [x, y]" % [path, i]
			for v in p:
				if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
					return "%s[%d] must contain numbers" % [path, i]
				if float(v) < 0.0 or float(v) > 1.0:
					return "%s[%d] must be between 0 and 1 (a fraction of the map size)" % [path, i]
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


## 依數字鍵排序、可由玩家建造的建築清單。
static func buildable_types(defs: Dictionary) -> Array:
	var result: Array = []
	for type in defs.buildings:
		if defs.buildings[type].get("buildable", true):
			result.append(type)
	result.sort_custom(func(a, b): return defs.buildings[a].key < defs.buildings[b].key)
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
