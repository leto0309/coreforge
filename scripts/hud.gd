extends CanvasLayer
## HUD：資源列、建造工具列、說明、標題畫面與結束畫面（全部用程式建立）。

const Defs = preload("res://scripts/defs.gd")
const BLOCK_COLUMNS := 3
const BLOCK_SIZE := Vector2(92, 52)

var game: Node2D
var root: Control
var resource_counts: Dictionary = {}
var core_label: Label
var enemy_label: Label    ## 突擊關：敵方核心的耐久
var units_label: Label    ## 突擊關：我方兵種數量
var top_row: HBoxContainer
var wave_label: Label
var btn_pause: Button
var btn_speed: Button
var btn_wave: Button
var tool_buttons: Dictionary = {}
var block_holder: VBoxContainer       ## 目前分類的建築按鈕（每個分類一個 GridContainer）
var category_col: VBoxContainer       ## 分類按鈕和拆除按鈕
var block_grids: Dictionary = {}      ## 分類 id -> GridContainer
var category_buttons: Dictionary = {}
var open_category := ""
var info_color := Color(0, 0, 0, 0)   ## info_label 目前的字色
var last_selected := ""
var help_label: Label
var level_buttons: Array[Button] = []
var btn_restart: Button
var btn_levels: Button
var info_label: Label
var help_panel: PanelContainer
var menu_panel: PanelContainer   ## 右下角的建造選單（說明面板不能蓋到它）
var title_layer: Control
var end_layer: Control
var end_title: Label
var end_stats: Label


func setup(g: Node2D) -> void:
	game = g
	var theme := Theme.new()
	theme.default_font = g.font
	theme.default_font_size = 16
	root = Control.new()
	root.theme = theme
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_build_top_bar()
	_build_bottom()
	_build_help()
	_build_title()
	_build_end()
	update_view()


func _panel_style(alpha: float = 0.72) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, alpha)
	sb.border_color = Color(0.35, 0.55, 0.75, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	return sb


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE   # 避免空白鍵觸發按鈕
	b.pressed.connect(cb)
	return b


func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	root.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var resources := HBoxContainer.new()
	resources.add_theme_constant_override("separation", 12)
	row.add_child(resources)
	for item in game.defs.items:
		resources.add_child(_resource_counter(item))
	top_row = row
	core_label = Label.new()
	row.add_child(core_label)
	enemy_label = Label.new()
	enemy_label.add_theme_color_override("font_color", Color("ff8a80"))
	enemy_label.visible = false
	row.add_child(enemy_label)
	units_label = Label.new()
	units_label.add_theme_color_override("font_color", Color("7ff5ff"))
	units_label.visible = false
	row.add_child(units_label)
	wave_label = Label.new()
	wave_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wave_label.clip_text = true   # 波次文字很長：視窗不夠寬時裁掉尾巴，不要把整個頂欄撐出視窗外
	wave_label.mouse_filter = Control.MOUSE_FILTER_PASS   # 讓 tooltip 看得到完整文字
	row.add_child(wave_label)
	btn_wave = _button("Next wave (N)", func(): game.world.start_next_wave())
	btn_pause = _button("Pause (Space)", func(): game.toggle_pause())
	btn_speed = _button("Speed 1x (F)", func(): game.toggle_speed())
	var btn_help := _button("Help (H)", func(): toggle_help())
	for b in [btn_wave, btn_pause, btn_speed, btn_help]:
		row.add_child(b)


## 頂欄的一種資源：圖示 + 數量。沒有圖示的資源改顯示名稱。
func _resource_counter(item: String) -> HBoxContainer:
	var counter := HBoxContainer.new()
	counter.add_theme_constant_override("separation", 4)
	var name_text := str(game.defs.items[item].name)
	var texture: Texture2D = game.item_icons.get(item)
	if texture != null:
		var icon := TextureRect.new()
		icon.texture = texture
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(24, 24)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = name_text
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		counter.add_child(icon)
	else:
		var name_label := Label.new()
		name_label.text = name_text
		counter.add_child(name_label)
	var count := Label.new()
	counter.add_child(count)
	resource_counts[item] = count
	return counter

func _build_bottom() -> void:
	# 底部一列：左邊是說明文字（會換行），右下角是建造選單
	var holder := HBoxContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.offset_left = 8
	holder.offset_right = -8
	holder.offset_bottom = -8
	root.add_child(holder)
	info_label = Label.new()
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_label.size_flags_vertical = Control.SIZE_SHRINK_END
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	info_label.add_theme_constant_override("shadow_offset_x", 1)
	info_label.add_theme_constant_override("shadow_offset_y", 1)
	holder.add_child(info_label)
	menu_panel = PanelContainer.new()
	menu_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	menu_panel.add_theme_stylebox_override("panel", _panel_style())
	holder.add_child(menu_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	menu_panel.add_child(row)
	block_holder = VBoxContainer.new()
	row.add_child(block_holder)
	category_col = VBoxContainer.new()
	category_col.add_theme_constant_override("separation", 4)
	row.add_child(category_col)
	_fill_tools()


func _types_in(category: String, types: Array) -> Array:
	var result: Array = []
	for type in types:
		if game.defs.buildings[type].category == category:
			result.append(type)
	return result


## 建造選單（像 Mindustry）：右邊是分類按鈕，左邊是目前分類的建築。只列目前關卡可以蓋的建築。
func _fill_tools() -> void:
	for box in [block_holder, category_col]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	tool_buttons.clear()
	block_grids.clear()
	category_buttons.clear()
	var types := Defs.buildable_types(game.defs, game.world.level)
	var rows := 1
	for category in Defs.CATEGORIES:
		var members := _types_in(category, types)
		if members.is_empty():
			continue
		var grid := GridContainer.new()
		grid.columns = BLOCK_COLUMNS
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		block_holder.add_child(grid)
		block_grids[category] = grid
		rows = maxi(rows, ceili(members.size() / float(BLOCK_COLUMNS)))
		var cb := _button(Defs.CATEGORIES[category], func(): open_category = category)
		cb.toggle_mode = true
		cb.custom_minimum_size = Vector2(104, 40)
		category_col.add_child(cb)
		category_buttons[category] = cb
	# 固定大小：換分類時選單不會跳動
	block_holder.custom_minimum_size = Vector2(BLOCK_COLUMNS * BLOCK_SIZE.x + (BLOCK_COLUMNS - 1) * 6, rows * BLOCK_SIZE.y + (rows - 1) * 6)
	var counts := {}   # 每個分類的編號都從 1 開始
	for type in types:
		var d: Dictionary = game.defs.buildings[type]
		var number: int = counts.get(d.category, 0) + 1
		counts[d.category] = number
		var label := "[%d] %s\n%s" % [number, d.name, Defs.cost_text(game.defs, d.cost)]
		var b := _tool_button(label, func(): game.select(type))
		block_grids[d.category].add_child(b)
		tool_buttons[type] = b
	var pct: int = game.world.refund_percent
	var refund_text := "Full refund" if pct >= 100 else ("No refund" if pct <= 0 else "%d%% refund" % pct)
	var demolish := _tool_button("[X] Demolish\n" + refund_text, func(): game.select("demolish"))
	demolish.custom_minimum_size = Vector2(104, 52)
	category_col.add_child(demolish)
	tool_buttons["demolish"] = demolish
	if not block_grids.has(open_category):
		open_category = block_grids.keys()[0]
	last_selected = ""


## Tab / Shift+Tab：切換到下一個（上一個）分類，只用鍵盤也能選到每個建築。
func cycle_category(step: int) -> void:
	var keys: Array = block_grids.keys()
	if keys.is_empty():
		return
	var i := keys.find(open_category)
	open_category = keys[posmod(i + step, keys.size())]
	last_selected = game.selected   # 目前的選取已經處理過，update_view 不要再切回它的分類


## 數字鍵：選目前打開的分類裡的第 n 個建築。
func select_by_number(n: int) -> void:
	var members := _types_in(open_category, Defs.buildable_types(game.defs, game.world.level))
	if n >= 1 and n <= members.size():
		game.select(members[n - 1])


func _tool_button(label: String, cb: Callable) -> Button:
	var b := _button(label, cb)
	b.toggle_mode = true
	b.custom_minimum_size = BLOCK_SIZE
	b.add_theme_font_size_override("font_size", 14)
	return b


func _build_help() -> void:
	help_panel = PanelContainer.new()
	help_panel.add_theme_stylebox_override("panel", _panel_style(0.65))
	help_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_panel.offset_top = 52
	help_panel.offset_right = -8
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(help_panel)
	help_label = Label.new()
	help_label.add_theme_font_size_override("font_size", 14)
	help_label.text = _help_text()
	help_panel.add_child(help_label)


## 精簡的說明（同類的按鍵併成一行），高度要留給右下角的建造選單。
func _help_text() -> String:
	var types := Defs.buildable_types(game.defs, game.world.level)
	var water := types.has("pipe")
	var factories := types.any(func(t): return game.defs.buildings[t].has("unit"))
	var lines: Array = [
		"G: enemy paths    H / F1: hide help    Zoom: wheel (Ctrl + wheel always)",   # 縮放併進第一行：第 2 關多了 Power 分類，選單變高
		("Drone: WASD / arrows; it builds inside its circle, one at a time    Pan: middle drag" if game.world.has_drone else "Move: WASD / arrows / middle drag"),
		"Build: Tab / Shift+Tab picks a category, 1–9 a building    I: show/hide menu",
		"Rotate: R / Shift+R, or wheel with a %s selected" % ("conveyor or pipe" if water else "conveyor"),
		"Left click: place; drag for %s" % ("conveyors, pipes and walls" if water else "conveyors and walls"),
	]
	if factories:   # 兵工廠多一行說明：拆除的兩行併成一行，說明面板的高度和第 2 關差不多
		lines.append("Right click: cancel, or demolish with nothing selected    X: demolish tool    Q / Esc: cancel")
	else:
		lines.append("Right click: cancel; with nothing selected, demolish (drag for more)")
		lines.append("X: demolish tool (click or drag)    Q / Esc: cancel")
	lines += [
		"Space / P: pause    F: 2x speed    N: next wave",
		"Goal: drills → conveyors → core; turrets need ammo by conveyor",
		goal_text(game.world),
	]
	if factories:
		lines.insert(lines.size() - 1, "Factories: feed copper (heavy: copper + alloy) by conveyor; their units attack the enemy base on their own")
	if types.has("pump") and types.has("generator"):   # 同一行，說明面板不會壓到建造選單
		lines.insert(lines.size() - 1, "Water boosts drills and turrets; coal generators + nodes power spark towers")
	elif types.has("pump"):
		lines.insert(lines.size() - 1, "Water: pumps and pipes speed up drills and turrets")
	elif types.has("generator"):
		lines.insert(lines.size() - 1, "Power: coal generators + nodes run spark towers and repair beacons")
	return "
".join(lines)


## 這一關的目標（說明面板最後一行）。
static func goal_text(w) -> String:
	if w.is_assault():
		return "Destroy every enemy core to win; bugs keep attacking your base"
	return "Survive %d waves to win" % w.max_wave


## 頂欄的波次文字。突擊關的波次只是壓力，打完不會獲勝，所以不寫 "Final wave"。
static func wave_text(w) -> String:
	var remaining: int = w.enemies.size() + w.spawn_queue.size()
	var text := "Wave %d/%d" % [w.wave, w.max_wave]
	if w.wave < w.max_wave:
		text += "   Next wave in %d s" % ceili(maxf(w.wave_timer, 0.0))
	elif not w.is_assault():
		text += "   Final wave"
	return text + "   Enemies %d   Kills %d" % [remaining, w.kills]


## 突擊關頂欄：敵方核心耐久（有好幾個核心時加總）。
static func enemy_core_text(w) -> String:
	if w.enemy_cores.is_empty():
		return "Enemy core destroyed"
	var hp := 0.0
	var max_hp := 0.0
	for c in w.enemy_cores:
		hp += c.hp
		max_hp += c.max_hp
	var label := "Enemy core" if w.enemy_cores.size() == 1 else "Enemy cores (%d)" % w.enemy_cores.size()
	return "%s %d/%d" % [label, ceili(hp), int(max_hp)]


static func units_text(w) -> String:
	var text := "Units %d/%d" % [w.units.size(), w.unit_cap]
	var gathering: int = w.waiting_units()
	if gathering > 0:   # 集結中的兵種：湊滿一隊才出發
		text += " (%d gathering)" % gathering
	return text


## 結束畫面的標題和統計 [title, stats, won]。
static func end_text(w) -> Array:
	var won: bool = w.state == "won"
	if w.is_assault():
		var seconds := int(w.time)
		return ["Enemy core destroyed!" if won else "Your core was destroyed",
				"Time %d:%02d   Units built %d   Units lost %d   Kills %d   Wave %d/%d" % [seconds / 60, seconds % 60, w.units_built, w.units_lost, w.kills, w.wave, w.max_wave], won]
	return ["Victory! The core is safe" if won else "The core was destroyed",
			"Reached wave %d   Kills %d   Time %d s" % [w.wave, w.kills, int(w.time)], won]


## 換關卡後更新建造列與說明。
func refresh_level() -> void:
	end_layer.visible = false
	_fill_tools()
	help_label.text = _help_text()


func _overlay() -> Control:
	var layer := ColorRect.new()
	layer.color = Color(0.02, 0.03, 0.05, 0.82)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(layer)
	return layer


func _build_title() -> void:
	title_layer = _overlay()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title_layer.add_child(center)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	var t := Label.new()
	t.text = "CoreForge"
	t.add_theme_font_size_override("font_size", 52)
	t.add_theme_color_override("font_color", Color("8fd8ff"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var sub := Label.new()
	sub.text = "Mine ore, lay conveyors and build turrets to protect your core from waves of bugs.\nChoose a level. Get copper flowing into the core!"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var levels: Array = game.defs.levels
	for i in levels.size():
		var text := "%s\n%s" % [levels[i].name, levels[i].description]
		var b := _button(text, func(): game.start_level(i))
		b.custom_minimum_size = Vector2(360, 58)
		b.add_theme_font_size_override("font_size", 18)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(b)
		level_buttons.append(b)


func _build_end() -> void:
	end_layer = _overlay()
	end_layer.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_layer.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	end_title = Label.new()
	end_title.add_theme_font_size_override("font_size", 46)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(end_title)
	end_stats = Label.new()
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(end_stats)
	btn_restart = _button("Restart", func():
		end_layer.visible = false
		game.restart())
	btn_levels = _button("Level select", func():
		end_layer.visible = false
		game.level_select())
	for b in [btn_restart, btn_levels]:
		b.custom_minimum_size = Vector2(200, 48)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(b)


## H / F1：顯示或隱藏說明面板。
func toggle_help() -> void:
	help_panel.visible = not help_panel.visible


## I：顯示或隱藏右下角的建造選單（看清楚整個畫面）。藏起來時數字鍵、Tab 照樣選建築，換關卡也保持藏著。
func toggle_menu() -> void:
	menu_panel.visible = not menu_panel.visible


## 只在顏色真的改變時才設定（每次設定都會讓控制項重新排版）。
func _set_info_color(c: Color) -> void:
	if info_color != c:
		info_color = c
		info_label.add_theme_color_override("font_color", c)


func update_view() -> void:
	if root == null:
		return
	title_layer.visible = not game.started
	var w = game.world
	var defs: Dictionary = game.defs
	for item in resource_counts:
		var count: Label = resource_counts[item]
		count.text = str(w.resources.get(item, 0))
	core_label.text = "Core %d/%d" % [ceili(w.core.hp), int(w.core.max_hp)]
	var assault: bool = w.is_assault()
	enemy_label.visible = assault
	units_label.visible = assault
	if assault:
		enemy_label.text = enemy_core_text(w)
		units_label.text = units_text(w)
	wave_label.text = wave_text(w)
	wave_label.tooltip_text = wave_label.text
	btn_wave.disabled = w.wave >= w.max_wave
	btn_pause.text = "Resume (Space)" if game.paused else "Pause (Space)"
	btn_speed.text = "Speed %dx (F)" % game.speed_mult
	if game.selected != last_selected:   # 用數字鍵選了別的分類的建築：自動打開那個分類
		last_selected = game.selected
		if defs.buildings.has(game.selected) and block_grids.has(defs.buildings[game.selected].category):
			open_category = defs.buildings[game.selected].category
	for category in block_grids:
		block_grids[category].visible = category == open_category
		category_buttons[category].set_pressed_no_signal(category == open_category)
	for type in tool_buttons:
		var b: Button = tool_buttons[type]
		b.set_pressed_no_signal(game.selected == type)
		if type != "demolish":
			b.modulate = Color.WHITE if w.can_afford(defs.buildings[type].cost) else Color(1, 0.55, 0.55)
	if game.message_t > 0.0:
		info_label.text = game.message
		_set_info_color(Color("ff7b7b"))
	else:
		var text: String = game.hover_text()
		if text == "" and game.selected != "" and game.selected != "demolish":
			text = "%s: %s (R to rotate)" % [defs.buildings[game.selected].name, defs.buildings[game.selected].desc]
		info_label.text = text
		_set_info_color(Color("e6edf5"))
	if w.state != "playing" and not end_layer.visible:
		end_layer.visible = true
		var texts := end_text(w)
		end_title.text = texts[0]
		end_title.add_theme_color_override("font_color", Color("7dffa0") if texts[2] else Color("ff6b6b"))
		end_stats.text = texts[1]
