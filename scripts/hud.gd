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
var tool_row: HBoxContainer
var help_label: Label
var level_buttons: Array[Button] = []
var btn_restart: Button
var btn_levels: Button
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
	btn_wave = _button("Next wave (N)", func(): game.world.start_next_wave())
	btn_pause = _button("Pause (Space)", func(): game.toggle_pause())
	btn_speed = _button("Speed 1x (F)", func(): game.toggle_speed())
	var btn_help := _button("Help (H)", func(): toggle_help())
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
	tool_row = HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 6)
	panel.add_child(tool_row)
	_fill_tools()


## 建造列只放目前關卡可以蓋的建築。
func _fill_tools() -> void:
	for child in tool_row.get_children():
		tool_row.remove_child(child)
		child.queue_free()
	tool_buttons.clear()
	var types := Defs.buildable_types(game.defs, game.world.level)
	types.append("demolish")
	for type in types:
		var label := "[X] Demolish\nFull refund"
		if type != "demolish":
			var d: Dictionary = game.defs.buildings[type]
			label = "[%d] %s\n%s" % [int(d.key), d.name, Defs.cost_text(game.defs, d.cost)]
		var b := _button(label, func(): game.select(type))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(92, 52)
		b.add_theme_font_size_override("font_size", 14)
		tool_row.add_child(b)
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
	help_label = Label.new()
	help_label.add_theme_font_size_override("font_size", 14)
	help_label.text = _help_text()
	help_panel.add_child(help_label)


func _help_text() -> String:
	var types := Defs.buildable_types(game.defs, game.world.level)
	var keys := "1–7"
	if types.size() < Defs.buildable_types(game.defs).size():
		keys = ", ".join(types.map(func(t): return str(int(game.defs.buildings[t].key))))
	return "\n".join([
		"Controls",
		"WASD / arrows / middle drag: move camera",
		"Mouse wheel: zoom (rotates a selected conveyor)",
		"Ctrl + wheel: always zoom",
		"%s: select building   R: rotate" % keys,
		"Left click: place (drag for conveyors and walls)",
		"Right click: cancel / demolish",
		"X: demolish tool   Q: cancel",
		"Space: pause   F: 2x speed",
		"N: start the next wave early",
		"G: show the enemy path field",
		"",
		"Goal: drills mine ore → conveyors carry it to the core",
		"Turrets need ammo delivered by conveyor",
		"Survive %d waves to win" % game.world.max_wave,
	])


## 換關卡後更新建造列與說明。
func refresh_level() -> void:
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
	parts.append("Core %d/%d" % [ceili(w.core.hp), int(w.core.max_hp)])
	res_label.text = "   ".join(parts)
	var remaining: int = w.enemies.size() + w.spawn_queue.size()
	var wave_text := "Wave %d/%d" % [w.wave, w.max_wave]
	if w.wave < w.max_wave:
		wave_text += "   Next wave in %d s" % ceili(maxf(w.wave_timer, 0.0))
	else:
		wave_text += "   Final wave"
	wave_text += "   Enemies %d   Kills %d" % [remaining, w.kills]
	wave_label.text = wave_text
	btn_wave.disabled = w.wave >= w.max_wave
	btn_pause.text = "Resume (Space)" if game.paused else "Pause (Space)"
	btn_speed.text = "Speed %dx (F)" % game.speed_mult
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
			text = "%s: %s (R to rotate)" % [defs.buildings[game.selected].name, defs.buildings[game.selected].desc]
		info_label.text = text
		info_label.add_theme_color_override("font_color", Color("e6edf5"))
	if w.state != "playing" and not end_layer.visible:
		end_layer.visible = true
		var won: bool = w.state == "won"
		end_title.text = "Victory! The core is safe" if won else "The core was destroyed"
		end_title.add_theme_color_override("font_color", Color("7dffa0") if won else Color("ff6b6b"))
		end_stats.text = "Reached wave %d   Kills %d   Time %d s" % [w.wave, w.kills, int(w.time)]
