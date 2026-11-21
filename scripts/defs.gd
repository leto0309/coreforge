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


## 檢查遊戲需要的欄位；回傳空字串代表沒問題，否則回傳問題描述。
static func validate(defs: Dictionary) -> String:
	if defs.is_empty():
		return "定義檔不存在或不是合法的 JSON"
	for key in ["items", "buildings", "enemies", "rules"]:
		if typeof(defs.get(key)) != TYPE_DICTIONARY:
			return "缺少「%s」區塊" % key
	for type in ["conveyor", "drill", "router", "smelter", "turret", "cannon", "wall", "core"]:
		if not defs.buildings.has(type):
			return "缺少建築定義「%s」" % type
	for key in ["start_resources", "first_wave_delay", "wave_interval", "max_wave", "spawn_interval", "max_ammo", "hp_growth", "waves"]:
		if not defs.rules.has(key):
			return "rules 缺少「%s」" % key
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
