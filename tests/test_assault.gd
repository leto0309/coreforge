extends SceneTree
## 第 3 關（突擊關）的勝負與 HUD 文字（#12）：godot --headless --path . -s res://tests/test_assault.gd
## 格式和 tests/test_world.gd 相同，之後可以直接併進去。

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")
const Hud = preload("res://scripts/hud.gd")

var defs: Dictionary
var checks := 0
var failures := 0


func _initialize() -> void:
	defs = Defs.load_defs()
	var problem := Defs.validate(defs)
	if problem != "":
		printerr("FAILED: " + problem)
		quit(1)
		return
	var tests := [
		"test_win_when_last_enemy_core_falls",
		"test_loss_when_player_core_falls",
		"test_waves_do_not_win_level_3",
		"test_defense_levels_unchanged",
		"test_waves_keep_coming_in_level_3",
		"test_balance_numbers_in_data",
		"test_stats_counters",
		"test_hud_texts",
		"test_validation",
	]
	for t in tests:
		var before := failures
		call(t)
		print(("PASS  " if failures == before else "FAIL  ") + t)
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("    ✗ " + msg)


func level_world(i: int) -> World:
	return World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[i])


func run(w: World, seconds: float) -> void:
	for i in int(seconds / World.TICK):
		w.step()


func test_win_when_last_enemy_core_falls() -> void:
	var w := level_world(2)
	check(w.is_assault() and w.enemy_cores.size() == 1 and w.state == "playing", "第 3 關開局：突擊關、一個敵方核心、進行中")
	var extra := w.add_enemy_building("core", Vector2i(58, 1))   # 再來一個核心：要全部打爆才贏
	check(extra != null and w.enemy_cores.size() == 2, "有第二個敵方核心")
	var first: World.Building = w.enemy_cores[0]
	w.damage_building(first, first.max_hp)
	check(w.enemy_cores.size() == 1 and w.state == "playing", "打爆第一個還沒贏")
	run(w, 1.0)
	check(w.state == "playing", "過幾步還是進行中")
	w.damage_building(extra, extra.max_hp - 1.0)
	check(w.state == "playing", "最後一個核心只剩 1 點耐久，還沒贏")
	w.damage_building(extra, 1.0)
	check(w.enemy_cores.is_empty() and w.state == "won", "最後一個敵方核心被打爆，贏了")
	var time := w.time
	run(w, 1.0)
	check(w.state == "won" and w.time == time, "贏了之後模擬停止")
	check(w.can_place("wall", w.core.pos + Vector2i(-3, 0)) == "The game is over", "贏了不能再蓋東西")


func test_loss_when_player_core_falls() -> void:
	var w := level_world(2)
	w.damage_building(w.core, w.core.max_hp)
	check(w.state == "lost", "我方核心被打爆就輸")
	# 輸了之後，敵方核心再倒也不會變成贏
	for c in w.enemy_cores.duplicate():
		w.damage_building(c, c.max_hp)
	check(w.enemy_cores.is_empty() and w.state == "lost", "已經輸了就一直是輸")
	# 同一步：先輸先算
	var w2 := level_world(2)
	w2.damage_building(w2.core, w2.core.max_hp)
	run(w2, 0.5)
	check(w2.state == "lost", "輸了停在 lost")
	# 同一步：兵種的子彈先打爆最後一個敵方核心（贏了），同一批裡蟲子的子彈再打爆我方核心，不會改成輸
	var w3 := level_world(2)
	w3.wave_timer = 1.0e9
	var ec: World.Building = w3.enemy_cores[0]
	ec.hp = 1.0
	w3.core.hp = 1.0
	var home: Vector2 = w3.core.center()
	w3.projectiles = [
		{"pos": ec.center(), "from": ec.center(), "tid": ec.id, "dmg": 50.0, "kind": "unit_light", "team": World.TEAM_PLAYER},
		{"pos": home, "from": home, "tid": w3.core.id, "dmg": 50.0, "kind": "crawler"}]
	w3.step()
	check(w3.state == "won" and w3.enemy_cores.is_empty() and w3.core.hp > 0.0,
			"先贏先算：同一步後面的子彈不再算 (state=%s, 我方核心 %.1f)" % [w3.state, w3.core.hp])
	w3.damage_building(w3.core, w3.core.max_hp)   # 贏了之後我方核心才倒（例如別的程式路徑）：還是贏
	check(w3.state == "won", "贏了之後我方核心再倒也不會變成輸 (state=%s)" % w3.state)


func test_waves_do_not_win_level_3() -> void:
	var w := level_world(2)
	w.wave = w.max_wave
	w.spawn_queue.clear()
	w.enemies.clear()
	run(w, 3.0)
	check(w.state == "playing", "撐過所有波次、清光蟲子也不算贏 (state = %s)" % w.state)
	check(not w.enemy_cores.is_empty(), "敵方核心還在")


func test_defense_levels_unchanged() -> void:
	for i in 2:
		var w := level_world(i)
		check(not w.is_assault() and w.enemy_cores.is_empty(), "第 %d 關不是突擊關" % (i + 1))
		w.wave = w.max_wave
		w.spawn_queue.clear()
		w.enemies.clear()
		check(w.state == "playing", "第 %d 關：還沒走一步，進行中" % (i + 1))
		run(w, 0.5)
		check(w.state == "won", "第 %d 關：撐過最後一波、清光蟲子就贏 (state = %s)" % [i + 1, w.state])
		var l := level_world(i)
		l.damage_building(l.core, l.core.max_hp)
		check(l.state == "lost", "第 %d 關：核心被打爆就輸" % (i + 1))
		# 最後一波還有蟲子時不贏
		var busy := level_world(i)
		busy.wave = busy.max_wave
		busy.spawn_queue.clear()
		busy.spawn_enemy("crawler", Vector2(1.5, 1.5))
		run(busy, 0.3)
		check(busy.state == "playing", "第 %d 關：還有蟲子，不算贏" % (i + 1))
	# 沒有關卡的測試地圖：和第 1 關一樣；敵方核心不影響勝負
	var plain := World.new(defs, 30, 12, 1, false)
	plain.place_core(Vector2i(26, 5))
	plain.wave_timer = 1.0e6
	var ec := plain.add_enemy_building("core", Vector2i(1, 5))
	plain.damage_building(ec, ec.max_hp)
	run(plain, 0.5)
	check(plain.state == "playing" and not plain.is_assault(), "防守關打爆（測試用的）敵方核心不會贏")
	plain.wave = plain.max_wave
	run(plain, 0.5)
	check(plain.state == "won", "沒有關卡的世界照舊：最後一波打完就贏")


func test_waves_keep_coming_in_level_3() -> void:
	var w := level_world(2)
	check(absf(w.wave_timer - float(defs.levels[2].first_wave_delay)) < 0.001, "第一波的時間來自關卡設定 (%.0f s)" % w.wave_timer)
	check(w.max_wave == int(defs.levels[2].max_wave), "波數來自關卡設定 (%d)" % w.max_wave)
	run(w, float(defs.levels[2].first_wave_delay) + 5.0)
	check(w.wave == 1 and (w.enemies.size() + w.spawn_queue.size()) > 0, "蟲子照樣一波一波來 (波 %d，場上 %d 隻)" % [w.wave, w.enemies.size() + w.spawn_queue.size()])
	check(w.state == "playing", "沒蓋防禦也還沒輸（蟲子還在路上）")


func test_balance_numbers_in_data() -> void:
	var w := level_world(2)
	var core: World.Building = w.enemy_cores[0]
	check(absf(core.max_hp - float(defs.levels[2].enemy_base.core_hp)) < 0.01 and core.hp == core.max_hp, "敵方核心耐久 %d（core_hp）" % core.max_hp)
	var scale := float(defs.levels[2].enemy_base.hp_scale)
	var seen := {}
	for b in w.buildings.values():
		if b.team == World.TEAM_ENEMY and b.type != "core":
			seen[b.type] = true
			check(absf(b.max_hp - float(defs.buildings[b.type].hp) * scale) < 0.01 and b.hp == b.max_hp, "敵方 %s 耐久 = 一般耐久 x %.1f" % [b.type, scale])
	check(seen.has("wall") and seen.has("turret") and seen.has("cannon"), "敵方基地有牆、砲塔、加農砲")
	# 玩家的核心和建築不受影響
	check(w.core.max_hp == float(defs.buildings.core.hp), "我方核心耐久照 buildings.core.hp")
	var l1 := level_world(0)
	check(l1.enemy_hp_scale == 1.0 and l1.enemy_core_hp == 0.0, "第 1 關沒有任何敵方耐久設定")
	# 一局大約 10-15 分鐘：最後一波的時間（波數 x 間隔）要落在合理範圍
	var last_wave_s := float(defs.levels[2].first_wave_delay) + (float(defs.levels[2].max_wave) - 1.0) * float(defs.levels[2].wave_interval)
	check(last_wave_s >= 600.0 and last_wave_s <= 900.0, "最後一波在 %.0f 秒（10-15 分鐘）" % last_wave_s)


func test_stats_counters() -> void:
	var w := World.new(defs, 30, 12, 1, false)
	w.place_core(Vector2i(26, 5))
	w.wave_timer = 1.0e6
	check(w.units_built == 0 and w.units_lost == 0, "一開始是 0")
	var a := w.spawn_unit("light", Vector2(5.5, 5.5))
	w.spawn_unit("heavy", Vector2(6.5, 5.5))
	check(w.units_built == 2, "生產 2 個")
	a.hp = 0.0
	w.step()
	check(w.units_lost == 1 and w.units.size() == 1, "陣亡 1 個")
	w.resources.copper = 500
	check(w.place("factory", Vector2i(10, 5)), "蓋兵工廠")
	var f := w.building_at(Vector2i(10, 5))
	for i in 10:
		w.offer(f, "copper", Vector2i(9, 5))
	run(w, 5.5)
	check(w.units_built == 3, "兵工廠出的也算 (%d)" % w.units_built)


func contains_cjk(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 0x2E80 and c <= 0x9FFF) or (c >= 0xAC00 and c <= 0xD7FF) or (c >= 0xFF00 and c <= 0xFFEF) or (c >= 0x3000 and c <= 0x303F):
			return true
	return false


func test_hud_texts() -> void:
	var w := level_world(2)
	check(Hud.enemy_core_text(w) == "Enemy core %d/%d" % [int(w.enemy_cores[0].max_hp), int(w.enemy_cores[0].max_hp)], "敵方核心：%s" % Hud.enemy_core_text(w))
	w.damage_building(w.enemy_cores[0], 600.0)
	var full := int(defs.levels[2].enemy_base.core_hp)
	check(Hud.enemy_core_text(w) == "Enemy core %d/%d" % [full - 600, full], "耐久會更新：%s" % Hud.enemy_core_text(w))
	var second := w.add_enemy_building("core", Vector2i(58, 1))
	check(Hud.enemy_core_text(w).begins_with("Enemy cores (2) "), "兩個核心加總：%s" % Hud.enemy_core_text(w))
	w.damage_building(second, second.max_hp)
	w.damage_building(w.enemy_cores[0], w.enemy_cores[0].max_hp)
	check(Hud.enemy_core_text(w) == "Enemy core destroyed", "全部打爆：%s" % Hud.enemy_core_text(w))
	check(Hud.units_text(w) == "Units 0/30", "兵種：%s" % Hud.units_text(w))
	w.spawn_unit("light", Vector2(5.5, 5.5))
	check(Hud.units_text(w) == "Units 1/30 (1 gathering)", "兵種數會更新，第 3 關的新兵先集結：%s" % Hud.units_text(w))
	# 波次文字
	var w3 := level_world(2)
	w3.wave = w3.max_wave
	check(not Hud.wave_text(w3).contains("Final wave") and Hud.wave_text(w3).begins_with("Wave 14/14"), "第 3 關最後一波不寫 Final wave：%s" % Hud.wave_text(w3))
	var w1 := level_world(0)
	w1.wave = w1.max_wave
	check(Hud.wave_text(w1).contains("Final wave"), "第 1 關照舊：%s" % Hud.wave_text(w1))
	check(Hud.wave_text(level_world(2)).contains("Next wave in 120 s"), "第 3 關的倒數來自關卡設定：%s" % Hud.wave_text(level_world(2)))
	# 目標
	check(Hud.goal_text(level_world(0)) == "Survive 10 waves to win", "第 1 關目標：%s" % Hud.goal_text(level_world(0)))
	check(Hud.goal_text(level_world(2)).begins_with("Destroy every enemy core"), "第 3 關目標：%s" % Hud.goal_text(level_world(2)))
	# 結束畫面
	var win := level_world(2)
	win.time = 754.0
	win.units_built = 41
	win.units_lost = 17
	win.kills = 130
	win.wave = 12
	win.state = "won"
	var t := Hud.end_text(win)
	check(t[0] == "Enemy core destroyed!" and t[2] == true, "第 3 關勝利標題：%s" % t[0])
	check(t[1] == "Time 12:34   Units built 41   Units lost 17   Kills 130   Wave 12/14", "第 3 關勝利統計：%s" % t[1])
	win.state = "lost"
	t = Hud.end_text(win)
	check(t[0] == "Your core was destroyed" and t[2] == false, "第 3 關失敗標題：%s" % t[0])
	var d := level_world(0)
	d.state = "won"
	d.wave = 10
	d.kills = 99
	d.time = 321.0
	t = Hud.end_text(d)
	check(t[0] == "Victory! The core is safe" and t[1] == "Reached wave 10   Kills 99   Time 321 s", "第 1 關勝利文字不變：%s / %s" % [t[0], t[1]])
	d.state = "lost"
	check(Hud.end_text(d)[0] == "The core was destroyed", "第 1 關失敗文字不變")
	for s in [Hud.goal_text(w), Hud.goal_text(w1), Hud.wave_text(w3), Hud.units_text(w), Hud.enemy_core_text(w), Hud.end_text(win)[0], Hud.end_text(win)[1], defs.levels[2].description]:
		check(not contains_cjk(s), "只有英文：%s" % s)


func test_validation() -> void:
	var bad: Dictionary = defs.duplicate(true)
	bad.levels[2].erase("enemy_base")
	check(Defs.validate(bad).contains("enemy_base is required"), "突擊關沒有敵方基地：%s" % Defs.validate(bad))
	bad = defs.duplicate(true)
	bad.levels[0].mode = "assault"
	check(Defs.validate(bad).contains("levels[0].enemy_base is required"), "把第 1 關改成突擊關但沒寫基地：%s" % Defs.validate(bad))
	check(Defs.validate(defs) == "", "正式設定通過驗證")
