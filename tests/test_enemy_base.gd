extends SceneTree
## 敵方基地（突擊關）測試：godot --headless --path . -s res://tests/test_enemy_base.gd
## 內容對應 issue「Level 3 (1/4)」；格式和 tests/test_world.gd 相同，之後可以直接併進去。

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")
const Game = preload("res://scripts/game.gd")

var defs: Dictionary
var checks := 0
var failures := 0


func _initialize() -> void:
	defs = Defs.load_defs()
	var tests := [
		"test_level3_has_enemy_base",
		"test_levels_1_and_2_unchanged",
		"test_player_cannot_touch_enemy_buildings",
		"test_nothing_feeds_enemy_buildings",
		"test_no_water_into_enemy_buildings",
		"test_bugs_walk_around_and_never_attack",
		"test_sealed_off_bugs_still_do_not_attack",
		"test_enemy_buildings_can_be_destroyed",
		"test_enemy_turrets_have_unlimited_ammo_and_no_targets",
		"test_enemy_base_validation",
		"test_enemy_base_placement_errors",
		"test_hover_and_drag_rules",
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


## 30×12 的空白地圖，玩家核心在 (26..28, 5..7)。
func blank_world() -> World:
	var w := World.new(defs, 30, 12, 1, false)
	w.place_core(Vector2i(26, 5))
	w.recompute_flow()
	w.wave_timer = 1.0e6
	return w


func run(w: World, seconds: float) -> void:
	for i in int(seconds / World.TICK):
		w.step()


func level3_world(map_seed: int = World.DEFAULT_SEED) -> World:
	return World.new(defs, World.DEFAULT_W, World.DEFAULT_H, map_seed, true, defs.levels[2])


func enemy_buildings(w: World) -> Array:
	return w.buildings.values().filter(func(b): return b.team != World.TEAM_PLAYER)


func test_level3_has_enemy_base() -> void:
	var w := level3_world()
	check(w.error == "", "第 3 關可以建立：%s" % w.error)
	check(w.enemy_cores.size() == 1, "有一個敵方核心 (%d)" % w.enemy_cores.size())
	check(w.core != null and w.core.team == World.TEAM_PLAYER and not w.enemy_cores.has(w.core), "world.core 仍是玩家的核心")
	var counts := {}
	for b in enemy_buildings(w):
		check(b.team == World.TEAM_ENEMY, "敵方建築的陣營是 enemy")
		counts[b.type] = counts.get(b.type, 0) + 1
	check(counts.get("core", 0) == 1 and counts.get("turret", 0) >= 1 and counts.get("cannon", 0) >= 1 and counts.get("wall", 0) >= 1, "有敵方核心、砲塔、加農砲和牆 %s" % [counts])
	var base: Dictionary = defs.levels[2].enemy_base
	var center := Vector2i(int(base.core[0]), int(base.core[1]))
	check(w.building_at(center) == w.enemy_cores[0], "敵方核心在關卡指定的位置")
	for entry in base.buildings:
		var b := w.building_at(Vector2i(int(entry[1]), int(entry[2])))
		check(b != null and b.type == entry[0] and b.team == World.TEAM_ENEMY, "%s 在 (%d, %d)" % [entry[0], entry[1], entry[2]])
	# 不論地圖怎麼隨機，每個出生點都走得到玩家核心，敵方基地不會把路堵死
	for map_seed in range(1, 9):
		var m := level3_world(map_seed)
		check(m.error == "" and m.enemy_cores.size() == 1, "種子 %d 可以建立 (%s)" % [map_seed, m.error])
		for s in m.spawns:
			check(m.flow_at(s) < World.INF, "種子 %d：出生點 %s 走得到玩家核心" % [map_seed, s])
		check(m.core != null and m.core.team == World.TEAM_PLAYER, "種子 %d：玩家核心還在" % map_seed)


func test_levels_1_and_2_unchanged() -> void:
	for i in 2:
		var w := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[i])
		check(w.error == "" and w.enemy_cores.is_empty(), "第 %d 關沒有敵方核心" % (i + 1))
		check(enemy_buildings(w).is_empty(), "第 %d 關沒有敵方建築" % (i + 1))
	var plain := World.new(defs)
	check(plain.enemy_cores.is_empty() and enemy_buildings(plain).is_empty(), "沒有關卡的世界也沒有")
	check(Defs.validate(defs) == "", "正式定義檔通過驗證：%s" % Defs.validate(defs))


func test_player_cannot_touch_enemy_buildings() -> void:
	var w := blank_world()
	var wall := w.add_enemy_building("wall", Vector2i(10, 2))
	var turret := w.add_enemy_building("turret", Vector2i(12, 2))
	var core := w.add_enemy_building("core", Vector2i(2, 8))
	check(wall != null and turret != null and core != null and w.enemy_cores == [core], "敵方建築放好了")
	w.resources.copper = 1000
	w.resources.ingot = 100
	for type in ["wall", "turret", "conveyor", "router", "cannon", "drill"]:
		check(w.can_place(type, Vector2i(10, 2)) == World.MSG_ENEMY_BUILDING, "不能在敵方牆上蓋 %s：%s" % [type, w.can_place(type, Vector2i(10, 2))])
		check(not w.place(type, Vector2i(12, 2)) and w.building_at(Vector2i(12, 2)) == turret, "place(%s) 不能取代敵方砲塔" % type)
	check(w.can_place("wall", Vector2i(3, 9)) == World.MSG_ENEMY_BUILDING, "敵方核心的每一格都不能蓋")
	check(not w.place("conveyor", Vector2i(10, 2), 2) and wall.rot == 0, "不能改敵方建築的方向")
	var copper: int = w.resources.copper
	for c in [Vector2i(10, 2), Vector2i(12, 2), Vector2i(2, 8), Vector2i(4, 10)]:
		check(not w.demolish(c) and w.building_at(c) != null, "不能拆 %s" % c)
	check(w.resources.copper == copper, "拆不掉也不會退費")
	check(w.buildings.size() == 4, "所有建築都還在 (%d)" % w.buildings.size())
	check(World.MSG_ENEMY_BUILDING != "" and World.MSG_ENEMY_BUILDING.to_ascii_buffer().size() == World.MSG_ENEMY_BUILDING.length(), "拒絕訊息是英文")


func test_nothing_feeds_enemy_buildings() -> void:
	var w := blank_world()
	var core := w.add_enemy_building("core", Vector2i(2, 8))
	var turret := w.add_enemy_building("turret", Vector2i(12, 2))
	w.resources.copper = 500
	# 玩家的輸送帶指向敵方核心
	w.place("conveyor", Vector2i(5, 9), 2)
	var belt := w.building_at(Vector2i(5, 9))
	belt.items.append({"item": "copper", "p": 1.0})
	check(not w.offer(core, "copper", Vector2i(5, 9)), "敵方核心不收玩家輸送帶的貨")
	check(not w.offer(turret, "copper", Vector2i(12, 3)), "敵方砲塔不收來源格沒有建築的貨（當作玩家的）")
	w.place("conveyor", Vector2i(12, 3), 3)
	check(not w.offer(turret, "copper", Vector2i(12, 3)), "敵方砲塔不收玩家輸送帶的貨")
	w.place("conveyor", Vector2i(25, 6), 0)   # 對照組：同樣的輸送帶接到玩家核心
	var before: int = w.resources.copper
	run(w, 2.0)
	check(belt.items.size() == 1 and w.resources.copper == before, "貨卡在輸送帶上，沒有送進敵方核心 (%d 個)" % belt.items.size())
	w.building_at(Vector2i(25, 6)).items.append({"item": "copper", "p": 1.0})
	run(w, 1.0)
	check(w.resources.copper == before + 1, "玩家核心照常收貨 (+%d)" % (w.resources.copper - before))
	# 鑽頭也一樣
	w.set_terrain(Vector2i(3, 7), World.T_COPPER)
	w.place("drill", Vector2i(3, 7))
	var stock: int = w.resources.copper
	run(w, 10.0)
	check(w.building_at(Vector2i(3, 7)).out.size() > 0 and w.resources.copper == stock, "貼著敵方核心的鑽頭送不出去，貨留在自己身上")


## 水和物品一樣不能送進敵方建築：水管、儲水槽、幫浦都只灌同陣營的建築。
func test_no_water_into_enemy_buildings() -> void:
	var w := blank_world()
	w.resources.copper = 2000
	w.resources.ingot = 200
	var turret := w.add_enemy_building("turret", Vector2i(12, 2))
	var cannon := w.add_enemy_building("cannon", Vector2i(6, 2))
	var spare := w.add_enemy_building("turret", Vector2i(18, 2))
	check(not w.accepts_water(turret) and not w.accepts_water(cannon), "拖曳水管不會接上敵方砲塔和加農砲")
	# 水管指向敵方砲塔
	check(w.place("pipe", Vector2i(11, 2), 0), "水管放得下")
	var pipe := w.building_at(Vector2i(11, 2))
	pipe.water = 5.0
	# 儲水槽貼著敵方加農砲
	check(w.place("tank", Vector2i(6, 3)), "儲水槽放得下")
	var tank := w.building_at(Vector2i(6, 3))
	tank.water = 20.0
	# 幫浦（站在水上）貼著另一座敵方砲塔
	w.set_terrain(Vector2i(18, 3), World.T_WATER)
	check(w.place("pump", Vector2i(18, 3)), "幫浦放得下")
	run(w, 2.0)
	check(turret.water == 0.0 and cannon.water == 0.0 and spare.water == 0.0,
			"敵方砲塔、加農砲一滴水都沒收到 (%.2f, %.2f, %.2f)" % [turret.water, cannon.water, spare.water])
	check(is_equal_approx(pipe.water, 5.0), "水留在水管裡 (%.2f)" % pipe.water)
	# 對照組：同一條水管改指向玩家的砲塔，水照常流過去
	check(w.place("turret", Vector2i(11, 1)), "玩家砲塔放得下")
	w.place("pipe", Vector2i(11, 2), 3)
	run(w, 1.0)
	var mine := w.building_at(Vector2i(11, 1))
	check(mine.water > 0.0, "玩家砲塔照常收水 (%.2f)" % mine.water)


func test_bugs_walk_around_and_never_attack() -> void:
	var w := blank_world()
	for y in range(0, 9):
		w.add_enemy_building("wall", Vector2i(14, y))   # 缺口在 y = 9..11
	w.add_enemy_building("turret", Vector2i(12, 9))
	w.add_enemy_building("cannon", Vector2i(16, 9))
	w.recompute_flow()
	check(w.flow_at(Vector2i(5, 5)) < World.INF, "有缺口，從左邊走得到核心")
	var e := w.spawn_enemy("crawler", Vector2(5.5, 5.5))
	var brute := w.spawn_enemy("brute", Vector2(5.5, 6.5))
	var max_x := 0.0
	for i in 900:
		w.step()
		max_x = maxf(max_x, e.pos.x)
	check(max_x > 15.0, "蟲子繞過敵方的牆走到另一邊 (最遠 x = %.1f)" % max_x)
	for b in enemy_buildings(w):
		check(b.hp == b.max_hp, "敵方 %s 完全沒受傷" % b.type)
	var only_player := true
	for p in w.projectiles:
		var target = w.buildings.get(p.tid)
		only_player = only_player and target != null and target.team == World.TEAM_PLAYER
	check(only_player, "子彈只會打玩家的建築")
	check(brute.hp > 0.0, "敵方砲塔沒有打蟲子")


func test_sealed_off_bugs_still_do_not_attack() -> void:
	var w := blank_world()
	for y in range(0, 12):
		w.add_enemy_building("wall", Vector2i(14, y))   # 完全封死
	w.recompute_flow()
	check(w.flow_at(Vector2i(5, 5)) >= World.INF, "封死時沒有路")
	var e := w.spawn_enemy("brute", Vector2(13.5, 5.5))
	run(w, 15.0)
	for b in enemy_buildings(w):
		check(b.hp == b.max_hp, "封死也不會打敵方的牆")
	check(e.pos.x < 14.0, "蟲子沒有穿過牆 (x = %.1f)" % e.pos.x)


func test_enemy_buildings_can_be_destroyed() -> void:
	var w := blank_world()
	var turret := w.add_enemy_building("turret", Vector2i(10, 2))
	var core := w.add_enemy_building("core", Vector2i(2, 8))
	w.damage_building(turret, turret.max_hp - 1.0)
	check(w.building_at(Vector2i(10, 2)) == turret and turret.hp == 1.0, "敵方建築會受傷")
	w.damage_building(turret, 5.0)
	check(w.building_at(Vector2i(10, 2)) == null and not w.buildings.has(turret.id), "耐久歸零就被移除")
	check(w.can_place("wall", Vector2i(10, 2)) == "", "原地又可以蓋了")
	w.damage_building(core, core.max_hp)
	check(w.enemy_cores.is_empty() and w.building_at(Vector2i(3, 9)) == null, "敵方核心被打爆：從 enemy_cores 移除，整塊清空")
	check(w.state == "playing", "打爆敵方核心不會直接結束遊戲（勝利判定在 #12）")
	var other := w.add_enemy_building("core", Vector2i(2, 8))
	check(other != null and w.enemy_cores == [other], "可以再放一個敵方核心")
	w.damage_building(w.core, w.core.max_hp)
	check(w.state == "lost", "玩家的核心歸零照舊判輸")


func test_enemy_turrets_have_unlimited_ammo_and_no_targets() -> void:
	var w := blank_world()
	var turret := w.add_enemy_building("turret", Vector2i(12, 6))
	var cannon := w.add_enemy_building("cannon", Vector2i(12, 8))
	var max_ammo := int(w.rules.max_ammo)
	check(turret.ammo == max_ammo and cannon.ammo == max_ammo, "敵方砲塔一開始就是滿彈藥")
	var e := w.spawn_enemy("brute", Vector2(14.5, 7.5))
	e.speed = 0.0
	run(w, 5.0)
	check(e.hp == e.max_hp, "敵方砲塔不會打蟲子（目標是玩家的單位，#11 才有）")
	check(turret.ammo == max_ammo and cannon.ammo == max_ammo, "彈藥不會減少")
	turret.ammo = 0
	w.step()
	check(turret.ammo == max_ammo, "彈藥用完也會補滿（無限彈藥）")


func test_enemy_base_validation() -> void:
	var cases := {
		"levels[2].enemy_base.core": func(d): d.levels[2].enemy_base.erase("core"),
		"levels[2].enemy_base must be an object": func(d): d.levels[2].enemy_base = 5,
		"levels[2].enemy_base.core must be": func(d): d.levels[2].enemy_base.core = [1.5, 2.0],
		"Unknown field levels[2].enemy_base.foo": func(d): d.levels[2].enemy_base.foo = 1,
		"levels[2].enemy_base.buildings[0] must be [type, x, y]": func(d): d.levels[2].enemy_base.buildings[0] = ["wall", 1.0],
		"can only use": func(d): d.levels[2].enemy_base.buildings[0] = ["laser", 1.0, 1.0],
		"can only use ": func(d): d.levels[2].enemy_base.buildings[0] = ["router", 1.0, 1.0],
		"overlaps the enemy core": func(d): d.levels[2].enemy_base.buildings[0] = ["wall", 56.0, 20.0],
		"overlaps the enemy core or another": func(d): d.levels[2].enemy_base.buildings[1] = d.levels[2].enemy_base.buildings[0].duplicate(),
		"must be [type, x, y] ": func(d): d.levels[2].enemy_base.buildings[0] = ["wall", -1.0, 3.0],
		"only allowed in an assault level": func(d): d.levels[0].enemy_base = {"core": [30.0, 15.0]},
		"levels[2].enemy_base.buildings must be a list": func(d): d.levels[2].enemy_base.buildings = 3,
	}
	var seen := {}
	for expected in cases:
		var bad: Dictionary = defs.duplicate(true)
		cases[expected].call(bad)
		var err := Defs.validate(bad)
		check(err != "" and err.contains(expected.strip_edges()), "%s -> %s" % [expected, err])
		seen[err] = true
	check(seen.size() >= cases.size() - 2, "不同的錯誤有不同的訊息")
	var ok: Dictionary = defs.duplicate(true)
	ok.levels[2].enemy_base.erase("buildings")
	check(Defs.validate(ok) == "", "只有核心也合法：%s" % Defs.validate(ok))
	var no_base: Dictionary = defs.duplicate(true)
	no_base.levels[2].erase("enemy_base")
	check(Defs.validate(no_base).contains("levels[2].enemy_base is required"), "突擊關一定要有敵方基地（不然沒有勝利條件）：%s" % Defs.validate(no_base))
	var scaled: Dictionary = defs.duplicate(true)
	check(Defs.validate(scaled) == "" and scaled.levels[2].enemy_base.core_hp > 0.0, "正式設定有 core_hp 和 hp_scale")
	for key in ["hp_scale", "core_hp"]:
		var bad: Dictionary = defs.duplicate(true)
		bad.levels[2].enemy_base[key] = 0.0
		check(Defs.validate(bad).contains("enemy_base.%s must be a number greater than 0" % key), "%s 不能是 0：%s" % [key, Defs.validate(bad)])


func test_enemy_base_placement_errors() -> void:
	var cases := {
		"outside": [[100, 20], []],
		"overlaps": [[7, 20], []],   # 壓在玩家核心上
		"outside ": [[56, 20], [["wall", 70, 3]]],
	}
	for name in cases:
		var level: Dictionary = defs.levels[2].duplicate(true)
		level.enemy_base = {"core": cases[name][0], "buildings": cases[name][1]}
		var w := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, level)
		check(w.error.contains(name.strip_edges()), "%s：%s" % [name, w.error])
	var level2: Dictionary = defs.levels[2].duplicate(true)
	level2.enemy_base = {"core": [56, 20], "buildings": [["wall", 39, 4]]}   # 壓在出生點上
	var w2 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, level2)
	check(w2.error.contains("overlaps"), "壓在出生點上：%s" % w2.error)
	# 不用雜訊地形的突擊關：敵方基地蓋在湖中間的小島上，兵種過不去 → 產生地圖時就回報，不會變成贏不了的關卡
	var island: Dictionary = defs.levels[2].duplicate(true)
	island.erase("terrain")
	island.rock_count = 0.0
	island.spawns = [{"pos": [0.05, 0.1]}, {"pos": [0.05, 0.9]}]
	island.core_pos = [0.3, 0.5]
	island.water = [{"pos": [0.875, 0.5], "radius": [7.0, 7.0]}]
	island.enemy_base = {"core": [56, 20], "buildings": [["wall", 54, 18]]}
	var w3 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, island)
	check(w3.error.contains("Your units cannot reach the enemy core"), "敵方基地在小島上：%s" % w3.error)
	# 對照組：湖小一點、基地在岸上就沒事
	island.water = [{"pos": [0.6, 0.15], "radius": [3.0, 2.0]}]
	var w4 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, island)
	check(w4.error == "" and w4.unit_flow_at(w4.core.pos + Vector2i(1, 1)) < World.INF, "基地在岸上：兵種走得到 (%s)" % w4.error)
	# 唯一的湖整個在敵方基地範圍裡：基地把它填成地面，地圖就沒有水了 → 回報，不會默默變成沒水的關卡
	island.water = [{"pos": [0.875, 0.5], "radius": [1.0, 1.0]}]
	var w5 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, island)
	check(w5.error.contains("No room for water"), "湖在基地裡被填掉：%s" % w5.error)


func test_hover_and_drag_rules() -> void:
	var w := blank_world()
	var enemy := w.add_enemy_building("turret", Vector2i(12, 2))
	var mine := w.add_enemy_building("wall", Vector2i(13, 2))
	w.place("turret", Vector2i(5, 5))
	var g := Game.new()
	g.defs = defs
	g.world = w
	g.hover = Vector2i(12, 2)
	check(g.hover_text().begins_with("Enemy Turret"), "提示寫出是敵方：%s" % g.hover_text())
	g.hover = Vector2i(13, 2)
	check(g.hover_text().begins_with("Enemy Wall"), "敵方的牆也一樣：%s" % g.hover_text())
	g.hover = Vector2i(5, 5)
	check(g.hover_text().begins_with("Turret"), "玩家的砲塔照舊：%s" % g.hover_text())
	g.selected = "demolish"
	g._demolish_cell(Vector2i(12, 2))
	check(g.message == World.MSG_ENEMY_BUILDING and g.message_t > 0.0 and w.building_at(Vector2i(12, 2)) == enemy, "拆敵方建築：顯示拒絕訊息、建築還在")
	g.selected = "conveyor"
	check(not g._accepts_from_line(enemy) and g._accepts_from_line(w.building_at(Vector2i(5, 5))), "拖曳輸送帶不會接上敵方建築")
	g.free()
	check(mine != null, "（保持引用）")
