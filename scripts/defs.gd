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
		return "定義檔不存在或不是合法的 JSON"
	for key in ["items", "buildings", "enemies", "rules"]:
		if typeof(defs.get(key)) != TYPE_DICTIONARY:
			return "缺少「%s」區塊" % key
	for item in ["copper", "coal", "ingot"]:
		if not defs.items.has(item):
			return "缺少物品 items.%s" % item
	for item in defs.items:
		var err := _need(defs.items[item], "items.%s" % item, {"name": TYPE_STRING, "color": TYPE_STRING})
		if err != "":
			return err
		if not Color.html_is_valid(defs.items[item].color):
			return "items.%s.color 不是合法的色碼" % item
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
			return "缺少建築定義 buildings.%s" % type
	for type in defs.buildings:
		var d = defs.buildings[type]
		var path := "buildings.%s" % type
		if typeof(d) != TYPE_DICTIONARY:
			return "%s 必須是物件" % path
		var fields: Dictionary = common.duplicate()
		fields.merge(extra.get(type, {}))
		if d.get("buildable", true):
			fields.merge({"key": TYPE_FLOAT, "cost": TYPE_DICTIONARY})
		var err := _need(d, path, fields)
		if err != "":
			return err
		for key in ["cost", "input", "output", "ammo"]:
			if d.has(key):
				for item in d[key]:
					if not defs.items.has(item):
						return "%s.%s 引用了不存在的物品「%s」" % [path, key, item]
	for type in ["crawler", "brute"]:
		if not defs.enemies.has(type):
			return "缺少敵人定義 enemies.%s" % type
	for type in defs.enemies:
		var err := _need(defs.enemies[type], "enemies.%s" % type, {"name": TYPE_STRING, "hp": TYPE_FLOAT, "speed": TYPE_FLOAT, "dps": TYPE_FLOAT, "radius": TYPE_FLOAT, "reward": TYPE_FLOAT, "color": TYPE_STRING})
		if err != "":
			return err
		if not Color.html_is_valid(defs.enemies[type].color):
			return "enemies.%s.color 不是合法的色碼" % type
	var err := _need(defs.rules, "rules", {"start_resources": TYPE_DICTIONARY, "first_wave_delay": TYPE_FLOAT, "wave_interval": TYPE_FLOAT, "max_wave": TYPE_FLOAT, "spawn_interval": TYPE_FLOAT, "max_ammo": TYPE_FLOAT, "hp_growth": TYPE_FLOAT, "waves": TYPE_DICTIONARY})
	if err != "":
		return err
	return _need(defs.rules.waves, "rules.waves", {"crawler_base": TYPE_FLOAT, "crawler_per_wave": TYPE_FLOAT, "brute_start_wave": TYPE_FLOAT, "brute_per_wave": TYPE_FLOAT, "final_bonus_brutes": TYPE_FLOAT})


## JSON 的數字一律是 float。
static func _need(obj, path: String, fields: Dictionary) -> String:
	if typeof(obj) != TYPE_DICTIONARY:
		return "%s 必須是物件" % path
	for key in fields:
		if not obj.has(key):
			return "缺少欄位 %s.%s" % [path, key]
		if typeof(obj[key]) != fields[key]:
			return "欄位 %s.%s 的型別不對" % [path, key]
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
		parts.append("%s%d" % [defs.items[item].name, int(cost[item])])
	return " ".join(parts)


## 中文字型：優先使用系統的正體中文字型。
static func make_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"Microsoft JhengHei UI", "Microsoft JhengHei", "Microsoft YaHei UI", "Microsoft YaHei",
		"PingFang TC", "Noto Sans CJK TC", "Noto Sans TC", "sans-serif",
	])
	return f
