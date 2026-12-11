extends SceneTree
## 第 3 關的畫面（#12）：頂欄、說明面板、結束畫面；用真正的 Game 場景節點跑。
## godot --headless --path . -s res://tests/test_assault_ui.gd

const Game = preload("res://scripts/game.gd")
const Defs = preload("res://scripts/defs.gd")

var checks := 0
var failures := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("    ✗ " + msg)


func contains_cjk(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 0x2E80 and c <= 0x9FFF) or (c >= 0xAC00 and c <= 0xD7FF) or (c >= 0xFF00 and c <= 0xFFEF) or (c >= 0x3000 and c <= 0x303F):
			return true
	return false


func _initialize() -> void:
	var game := Game.new()
	root.add_child(game)
	await process_frame
	var hud = game.hud
	check(hud != null and hud.enemy_label != null, "HUD 建立了")
	game.start_level(2)
	hud.update_view()
	check(hud.enemy_label.visible and hud.units_label.visible, "第 3 關頂欄有敵方核心和兵種數")
	var full := int(game.defs.levels[2].enemy_base.core_hp)
	check(hud.enemy_label.text == "Enemy core %d/%d" % [full, full], "敵方核心：%s" % hud.enemy_label.text)
	check(hud.units_label.text == "Units 0/30", "兵種：%s" % hud.units_label.text)
	check(not hud.wave_label.text.contains("Final wave"), "波次文字：%s" % hud.wave_label.text)
	# headless 的 root 視窗只有 64 像素寬，不是真正的遊戲視窗；改用專案設定的視窗寬度
	var width := float(ProjectSettings.get_setting("display/window/size/viewport_width", 1152))
	check(hud.top_row.get_combined_minimum_size().x <= width, "頂欄放得下：需要 %d，視窗 %d" % [hud.top_row.get_combined_minimum_size().x, width])
	# 最長的兵種文字（上限、整隊在集結）也放得下
	game.world.unit_group = 99
	for i in game.world.unit_cap:
		game.world.spawn_unit("light", Vector2(game.world.core.pos) + Vector2(-1.5, 0.5))
	hud.update_view()
	check(hud.units_label.text == "Units 30/30 (30 gathering)", "兵種：%s" % hud.units_label.text)
	check(hud.top_row.get_combined_minimum_size().x <= width, "集結中也放得下：需要 %d，視窗 %d" % [hud.top_row.get_combined_minimum_size().x, width])
	var help3: String = hud.help_label.text
	check(help3.contains("Factories:") and help3.contains("Destroy every enemy core to win"), "第 3 關說明有兵工廠和目標")
	var lines3 := help3.split("\n").size()
	game.start_level(1)
	hud.update_view()
	check(not hud.enemy_label.visible and not hud.units_label.visible, "第 2 關頂欄沒有敵方核心和兵種數")
	var help2: String = hud.help_label.text
	check(not help2.contains("Factories:") and help2.contains("Survive %d waves to win" % game.world.max_wave), "第 2 關說明不變")
	check(lines3 <= help2.split("\n").size(), "第 3 關說明不比第 2 關長（%d 行 vs %d 行），不會壓到建造選單" % [lines3, help2.split("\n").size()])
	game.start_level(0)
	hud.update_view()
	check(not hud.enemy_label.visible and hud.help_label.text.contains("Survive 10 waves to win"), "第 1 關不變")
	check(hud.wave_label.text.begins_with("Wave 0/10"), "第 1 關波次文字：%s" % hud.wave_label.text)
	# 第 3 關結束畫面
	game.start_level(2)
	game.world.units_built = 7
	game.world.units_lost = 2
	for c in game.world.enemy_cores.duplicate():
		game.world.damage_building(c, c.max_hp)
	hud.update_view()
	check(game.world.state == "won" and hud.end_layer.visible, "打爆敵方核心：出現結束畫面")
	check(hud.end_title.text == "Enemy core destroyed!" and hud.end_stats.text.contains("Units built 7") and hud.end_stats.text.contains("Units lost 2"), "勝利文字：%s / %s" % [hud.end_title.text, hud.end_stats.text])
	check(hud.btn_restart.visible and hud.btn_levels.visible and hud.btn_restart.text == "Restart" and hud.btn_levels.text == "Level select", "有 Restart 和 Level select")
	hud.btn_restart.pressed.emit()
	check(game.world.state == "playing" and not hud.end_layer.visible and game.level_index == 2, "Restart 重玩第 3 關")
	game.world.damage_building(game.world.core, game.world.core.max_hp)
	hud.update_view()
	check(hud.end_layer.visible and hud.end_title.text == "Your core was destroyed", "輸的文字：%s" % hud.end_title.text)
	hud.btn_levels.pressed.emit()
	check(not game.started and not hud.end_layer.visible, "Level select 回到選關畫面")
	# 每一個玩家看得到的字都沒有中文
	var texts: Array = [hud.enemy_label.text, hud.units_label.text, hud.wave_label.text, help3, help2, hud.end_title.text, hud.end_stats.text]
	for i in game.defs.levels.size():
		texts.append(game.defs.levels[i].description)
	for s in texts:
		check(not contains_cjk(s), "只有英文：%s" % s.substr(0, 50))
	print("%d checks, %d failures" % [checks, failures])
	game.free()
	quit(1 if failures > 0 else 0)
