extends CanvasLayer
## HUD：資源列、建造工具列、說明、標題畫面與結束畫面（全部用程式建立）。

const Defs = preload("res://scripts/defs.gd")

var game: Node2D
var root: Control
var res_label: Label
var wave_label: Label
var btn_pause: Button
var btn_speed: Button
var btn_wave: Button
var tool_buttons: Dictionary = {}
var info_label: Label
var help_panel: PanelContainer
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
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	res_label = Label.new()
	row.add_child(res_label)
	wave_label = Label.new()
	wave_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(wave_label)
	btn_wave = _button("下一波 (N)", func(): game.world.start_next_wave())
	btn_pause = _button("暫停 (Space)", func(): game.toggle_pause())
	btn_speed = _button("速度 1x (F)", func(): game.toggle_speed())
	var btn_help := _button("說明 (H)", func(): toggle_help())
	for b in [btn_wave, btn_pause, btn_speed, btn_help]:
		row.add_child(b)


func _build_bottom() -> void:
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.offset_bottom = -8
	root.add_child(holder)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_END
	holder.add_child(col)
	info_label = Label.new()
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	info_label.add_theme_constant_override("shadow_offset_x", 1)
	info_label.add_theme_constant_override("shadow_offset_y", 1)
	col.add_child(info_label)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	col.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	var types := Defs.buildable_types(game.defs)
	types.append("demolish")
	for type in types:
		var label := "[X] 拆除\n退還全額"
		if type != "demolish":
			var d: Dictionary = game.defs.buildings[type]
			label = "[%d] %s\n%s" % [int(d.key), d.name, Defs.cost_text(game.defs, d.cost)]
		var b := _button(label, func(): game.select(type))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(92, 52)
		b.add_theme_font_size_override("font_size", 14)
		row.add_child(b)
		tool_buttons[type] = b


func _build_help() -> void:
	help_panel = PanelContainer.new()
	help_panel.add_theme_stylebox_override("panel", _panel_style(0.65))
	help_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	help_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_panel.offset_top = 52
	help_panel.offset_right = -8
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(help_panel)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 14)
	l.text = "\n".join([
		"操作說明",
		"WASD／方向鍵／中鍵拖曳：移動鏡頭",
		"滾輪：縮放",
		"1–7：選擇建築　R：旋轉",
		"左鍵：放置（輸送帶、牆可拖曳）",
		"右鍵：取消選擇／拆除",
		"X：拆除工具　Q：取消",
		"Space：暫停　F：2 倍速",
		"N：提前開始下一波",
		"G：顯示敵人路徑場",
		"",
		"目標：鑽頭挖礦 → 輸送帶送進核心",
		"砲塔要用輸送帶餵彈藥",
		"撐過 %d 波即勝利" % int(game.defs.rules.max_wave),
	])
	help_panel.add_child(l)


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
	t.text = "CoreForge 核心熔爐"
	t.add_theme_font_size_override("font_size", 52)
	t.add_theme_color_override("font_color", Color("8fd8ff"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var sub := Label.new()
	var rules: Dictionary = game.defs.rules
	sub.text = "挖礦、鋪設輸送帶、建造砲塔，守住核心撐過 %d 波蟲群。\n第一波在 %d 秒後來襲，先把銅送進核心！" % [int(rules.max_wave), int(rules.first_wave_delay)]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var start := _button("開始遊戲", func(): game.start_game())
	start.custom_minimum_size = Vector2(220, 52)
	start.add_theme_font_size_override("font_size", 22)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(start)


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
	var again := _button("重新開始", func():
		end_layer.visible = false
		game.restart())
	again.custom_minimum_size = Vector2(200, 48)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(again)


func toggle_help() -> void:
	help_panel.visible = not help_panel.visible


func update_view() -> void:
	if root == null:
		return
	title_layer.visible = not game.started
	var w = game.world
	var defs: Dictionary = game.defs
	var parts: Array = []
	for item in defs.items:
		parts.append("%s %d" % [defs.items[item].name, w.resources.get(item, 0)])
	parts.append("核心 %d/%d" % [ceili(w.core.hp), int(w.core.max_hp)])
	res_label.text = "   ".join(parts)
	var remaining: int = w.enemies.size() + w.spawn_queue.size()
	var wave_text := "第 %d/%d 波" % [w.wave, w.max_wave]
	if w.wave < w.max_wave:
		wave_text += "　下一波 %d 秒" % ceili(maxf(w.wave_timer, 0.0))
	else:
		wave_text += "　最終波"
	wave_text += "　敵人 %d　擊殺 %d" % [remaining, w.kills]
	wave_label.text = wave_text
	btn_wave.disabled = w.wave >= w.max_wave
	btn_pause.text = "繼續 (Space)" if game.paused else "暫停 (Space)"
	btn_speed.text = "速度 %dx (F)" % game.speed_mult
	for type in tool_buttons:
		var b: Button = tool_buttons[type]
		b.set_pressed_no_signal(game.selected == type)
		if type != "demolish":
			b.modulate = Color.WHITE if w.can_afford(defs.buildings[type].cost) else Color(1, 0.55, 0.55)
	if game.message_t > 0.0:
		info_label.text = game.message
		info_label.add_theme_color_override("font_color", Color("ff7b7b"))
	else:
		var text: String = game.hover_text()
		if text == "" and game.selected != "" and game.selected != "demolish":
			text = "%s：%s（R 旋轉）" % [defs.buildings[game.selected].name, defs.buildings[game.selected].desc]
		info_label.text = text
		info_label.add_theme_color_override("font_color", Color("e6edf5"))
	if w.state != "playing" and not end_layer.visible:
		end_layer.visible = true
		var won: bool = w.state == "won"
		end_title.text = "勝利！核心守住了" if won else "核心被摧毀"
		end_title.add_theme_color_override("font_color", Color("7dffa0") if won else Color("ff6b6b"))
		end_stats.text = "撐到第 %d 波　擊殺 %d　時間 %d 秒" % [w.wave, w.kills, int(w.time)]
