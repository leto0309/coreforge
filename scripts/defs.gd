extends RefCounted
## 讀取 data/defs.json：所有建築、物品、敵人與規則都由資料定義（資料驅動）。

const DEFS_PATH := "res://data/defs.json"


static func load_defs(path: String = DEFS_PATH) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("無法讀取定義檔：%s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("定義檔格式錯誤：%s" % path)
		return {}
	return parsed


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
