extends SceneTree
## 水、幫浦、水管與加速的模擬測試。
## 用法：godot --headless --path . -s res://tests/test_water.gd

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")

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
		"test_levels_water_and_placement",
		"test_pump_output_and_capacity",
		"test_pipe_flow",
		"test_water_moves_one_tile_per_step",
		"test_water_is_conserved_in_any_build_order",
		"test_water_never_mixes_with_items",
		"test_drill_boost_and_running_dry",
		"test_turret_boost_and_running_dry",
		"test_pipe_delivers_to_consumers",
		"test_water_validation",
		"test_tank",
		"test_categories",
		"test_route_detours_around_walls",
		"test_route_two_wall_layers",
		"test_shot_heading_while_moving",
		"test_death_keeps_attack_facing",
		"test_short_reload_keeps_full_pose",
		"test_level_map_seed",
		"test_validate_baseline",
		"test_boost_mark_with_partial_water",
		"test_building_groups",
		"test_enemies_do_not_cross_water",
		"test_level_2_map",
		"test_level_2_routes",
		"test_map_validation",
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


## 空地圖，(2, 2) 是水。
func _world() -> World:
	var w := World.new(defs, 20, 12, 1, false)
	w.place_core(Vector2i(15, 5))
	w.recompute_flow()
	w.wave_timer = 1.0e6
	w.resources.copper = 1000
	w.resources.ingot = 100
	w.set_terrain(Vector2i(2, 2), World.T_WATER)
	return w


func _put(w: World, type: String, c: Vector2i, rot: int = 0) -> World.Building:
	check(w.place(type, c, rot), "放置 %s 於 %s" % [type, c])
	return w.building_at(c)


func _run(w: World, ticks: int) -> void:
	for i in ticks:
		w.step()


func _level_world(i: int) -> World:
	return World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[i])


func test_levels_water_and_placement() -> void:
	var one := _level_world(0)
	var two := _level_world(1)
	check(not one.terrain.has(World.T_WATER), "第 1 關沒有水")
	check(two.error == "" and two.terrain.has(World.T_WATER), "第 2 關有水")
	for type in ["pump", "pipe", "tank"]:
		check(one.can_place(type, Vector2i(1, 1)) == "This cannot be built", "第 1 關不能蓋 %s" % type)
	check(two.can_place("tank", Vector2i(1, 1)) != "This cannot be built", "第 2 關可以蓋儲水槽")
	var w := _world()
	check(w.can_place("pump", Vector2i(2, 2)) == "", "幫浦可以蓋在水上")
	check(w.can_place("pump", Vector2i(3, 2)) == "Pumps must be placed on water", "幫浦不能蓋在陸地")
	var others: Array = Defs.buildable_types(defs)
	others.append("pipe")
	others.append("tank")
	for type in others:
		check(w.can_place(type, Vector2i(2, 2)) == "Cannot build on water", "%s 不能蓋在水上" % type)


func test_pump_output_and_capacity() -> void:
	var w := _world()
	_put(w, "pump", Vector2i(2, 2))
	var east := _put(w, "pipe", Vector2i(3, 2), 0)
	_run(w, 30)
	check(absf(east.water - 6.0) < 0.01, "每秒 6 單位 (%.2f)" % east.water)
	_run(w, 60)
	check(absf(east.water - 10.0) < 0.01, "水管上限 10 (%.2f)" % east.water)
	w = _world()
	_put(w, "pump", Vector2i(2, 2))
	east = _put(w, "pipe", Vector2i(3, 2), 0)
	var south := _put(w, "pipe", Vector2i(2, 3), 1)
	_run(w, 30)
	check(absf(east.water - 3.0) < 0.01 and absf(south.water - 3.0) < 0.01, "兩條水管平分 (%.2f, %.2f)" % [east.water, south.water])


func test_pipe_flow() -> void:
	var w := _world()
	_put(w, "pump", Vector2i(2, 2))
	var a := _put(w, "pipe", Vector2i(3, 2), 0)
	var b := _put(w, "pipe", Vector2i(4, 2), 0)
	var c := _put(w, "pipe", Vector2i(5, 2), 0)
	_run(w, 60)
	check(absf(c.water - 10.0) < 0.01, "水流到最後一段 (%.2f)" % c.water)
	check(a.water <= 10.0 and b.water <= 10.0, "每段都不超過上限")
	check(a.water + b.water + c.water <= 12.0 + 0.01, "水不會憑空變多")
	w = _world()
	_put(w, "pump", Vector2i(2, 2))
	var back := _put(w, "pipe", Vector2i(3, 2), 2)   # 出口朝著幫浦
	_run(w, 30)
	check(back.water == 0.0, "不從出口倒灌")
	var copper: int = w.resources.copper
	check(w.place("pipe", Vector2i(3, 2), 0) and back.rot == 0 and w.resources.copper == copper, "原地改方向、不扣款")
	_run(w, 30)
	check(back.water > 0.0, "改方向後收得到水")


func test_water_never_mixes_with_items() -> void:
	var w := _world()
	var pipe := _put(w, "pipe", Vector2i(5, 5), 0)
	var belt := _put(w, "conveyor", Vector2i(6, 5), 0)
	var router := _put(w, "router", Vector2i(5, 6))
	pipe.water = 10.0
	_run(w, 10)
	check(belt.water == 0.0 and belt.items.is_empty() and router.water == 0.0, "水不進輸送帶和分流器")
	check(not w.offer(pipe, "copper", Vector2i(4, 5)), "物品不進水管")


func test_drill_boost_and_running_dry() -> void:
	var w := _world()
	w.set_terrain(Vector2i(6, 6), World.T_COPPER)
	w.set_terrain(Vector2i(8, 8), World.T_COPPER)
	var dry := _put(w, "drill", Vector2i(6, 6))
	var wet := _put(w, "drill", Vector2i(8, 8))
	wet.water = 100.0
	_run(w, 170)
	check(dry.out.size() == 2 and wet.out.size() == 4, "有水時快一倍 (%d, %d)" % [dry.out.size(), wet.out.size()])
	check(absf(wet.water - (100.0 - 170.0 / 30.0)) < 0.01, "每秒耗 1 單位 (%.2f)" % wet.water)
	w = _world()
	w.set_terrain(Vector2i(6, 6), World.T_COPPER)
	var drill := _put(w, "drill", Vector2i(6, 6))
	drill.water = 1.4
	_run(w, 45)
	check(drill.out.size() == 1 and drill.water == 0.0, "水用完")
	_run(w, 75)
	check(drill.out.size() == 1, "沒水後回到原速")
	_run(w, 15)
	check(drill.out.size() == 2, "沒水後仍繼續挖")


## 只更新砲塔，讓敵人固定在射程內。回傳 ticks 步內的開火次數。
func _shots(w: World, turret: World.Building, ticks: int) -> int:
	var before := turret.shots
	for i in ticks:
		w._update_turret(turret, World.TICK)
	return turret.shots - before


func test_turret_boost_and_running_dry() -> void:
	for type in ["turret", "cannon"]:
		var w := _world()
		var turret := _put(w, type, Vector2i(6, 6))
		var enemy := w.spawn_enemy("brute", Vector2(8.5, 6.5))
		enemy.hp = 1.0e9
		turret.ammo = 1000
		var ticks := roundi(defs.buildings[type].reload * 30.0) * 30
		var dry := _shots(w, turret, ticks)
		turret.cooldown = 0.0
		turret.water = 1000.0
		var wet := _shots(w, turret, ticks)
		check(dry == 30, "%s 沒水時照原本射速 (%d)" % [type, dry])
		check(absi(wet - 50) <= 1, "%s 有水時裝填時間 x0.6 (%d)" % [type, wet])
		check(turret.water < 1000.0, "%s 裝填時耗水" % type)
		turret.water = 0.0
		turret.cooldown = 0.0
		check(_shots(w, turret, ticks) == 30, "%s 沒水後回到原速" % type)
	var idle_world := _world()
	var idle := _put(idle_world, "turret", Vector2i(6, 6))
	idle.water = 5.0
	_run(idle_world, 60)
	check(idle.water == 5.0, "閒置的砲塔不耗水")


func test_pipe_delivers_to_consumers() -> void:
	var w := _world()
	_put(w, "pump", Vector2i(2, 2))
	_put(w, "pipe", Vector2i(3, 2), 0)
	var turret := _put(w, "turret", Vector2i(4, 2))
	_put(w, "pipe", Vector2i(2, 3), 1)
	var cannon := _put(w, "cannon", Vector2i(2, 4))
	w.set_terrain(Vector2i(2, 1), World.T_COPPER)
	var drill := _put(w, "drill", Vector2i(2, 1))   # 直接貼著幫浦
	_run(w, 90)
	check(turret.water > 0.0 and cannon.water > 0.0 and drill.water > 0.0, "砲塔、加農砲、鑽頭都收到水")
	check(turret.water <= 5.0 and cannon.water <= 5.0 and drill.water <= 5.0, "不超過水槽容量")


func test_water_validation() -> void:
	var cases := [
		[func(d): d.buildings.pump.rate = 0.0, "buildings.pump.rate"],
		[func(d): d.buildings.pipe.erase("capacity"), "buildings.pipe.capacity"],
		[func(d): d.buildings.drill.water_boost = 2.0, "buildings.drill.water_boost"],
		[func(d): d.buildings.turret.erase("water_tank"), "buildings.turret.water_tank"],
		[func(d): d.buildings.tank.capacity = 0.0, "buildings.tank.capacity"],
		[func(d): d.buildings.tank.erase("rate"), "buildings.tank.rate"],
		[func(d): d.levels[1].water = [], "levels[1].water"],
		[func(d): d.levels[1].water = [{"pos": [2.0, 0.5], "radius": [1.0, 1.0]}], "levels[1].water[0].pos"],
		[func(d): d.levels[1].water = [{"pos": [0.5, 0.5], "radius": [0.0, 1.0]}], "levels[1].water[0].radius"],
	]
	for c in cases:
		var bad: Dictionary = defs.duplicate(true)
		c[0].call(bad)
		var message := Defs.validate(bad)
		check(message.contains(c[1]), "預期「%s」，得到「%s」" % [c[1], message])


func test_enemies_do_not_cross_water() -> void:
	var w := _world()
	for y in range(0, 11):   # 只在最下面一列留缺口
		w.set_terrain(Vector2i(8, y), World.T_WATER)
	w.recompute_flow()
	check(w.flow_at(Vector2i(8, 5)) >= World.INF, "水格沒有路徑")
	var e := w.spawn_enemy("crawler", Vector2(4.5, 5.5))
	var wet := false
	for i in 900:
		w._update_enemy(e, World.TICK)
		wet = wet or w.get_terrain(Vector2i(floori(e.pos.x), floori(e.pos.y))) == World.T_WATER
	check(not wet, "敵人不踩進水裡")
	check(e.pos.x > 9.0, "敵人從缺口繞過去 (%s)" % e.pos)


func test_level_2_map() -> void:
	var w := _level_world(1)
	check(w.error == "", "地圖產生成功：%s" % w.error)
	check(w.w == 48 and w.h == 48, "48x48")
	check(w.core.pos == Vector2i(19, 21), "核心位置 %s" % w.core.pos)
	check(w.spawns.size() == 2 and w.spawn_routes[0].size() == 2 and w.spawn_routes[1].size() == 3, "兩個出生點、5 條路線")
	var info: Dictionary = defs.levels[1]
	check(w.get_terrain(w.ore_cell(info.water[0].pos)) == World.T_WATER, "大水域")
	for patch in info.ore_layout.copper:
		check(w.get_terrain(w.ore_cell(patch)) == World.T_COPPER, "銅礦 %s" % [patch])
	for patch in info.ore_layout.coal:
		check(w.get_terrain(w.ore_cell(patch)) == World.T_COAL, "煤礦 %s" % [patch])
	for pair in [["copper", World.T_COPPER], ["coal", World.T_COAL]]:   # 靠近核心的小礦點是 3x3
		var small: Array = info.ore_layout[pair[0]][0]
		var origin: Vector2i = w.ore_cell(small) - Vector2i(1, 1)
		var count := 0
		for y in 3:
			for x in 3:
				count += int(w.get_terrain(origin + Vector2i(x, y)) == pair[1])
		check(small.size() == 4 and count == 9, "%s 小礦點是 3x3 (%d 格)" % [pair[0], count])
	for probe in [Vector2i(26, 38), Vector2i(39, 32)]:
		check(w.get_terrain(probe) == World.T_ROCK, "畫上的牆 %s" % probe)
	var three := _level_world(2)
	check(three.error == "" and three.w == 64 and three.h == 40, "第 3 關是 64x40（雜訊地形）")


## 每條路線各放一隻敵人：要依序經過路線點、不踩水和岩石，最後走到核心附近。
func test_level_2_routes() -> void:
	var w := _level_world(1)
	for at in w.spawns.size():
		for route in w.spawn_routes[at]:
			var e := w.spawn_enemy("crawler", Vector2(w.spawns[at]) + Vector2(0.5, 0.5))
			e.route = route.duplicate()
			var passed := 0
			var blocked := false
			var arrived := false
			for i in 9000:
				w._update_enemy(e, World.TICK)
				var cell := Vector2i(floori(e.pos.x), floori(e.pos.y))
				blocked = blocked or w.get_terrain(cell) == World.T_WATER or w.get_terrain(cell) == World.T_ROCK
				passed = maxi(passed, route.size() - e.route.size())
				if e.pos.distance_to(w.core.center()) < 4.5:
					arrived = true
					break
			check(passed == route.size(), "走過路線點 %s" % [route])
			check(not blocked, "不穿過水和牆 %s" % [route])
			check(arrived, "最後到達核心 %s" % [route])


func test_map_validation() -> void:
	var cases := [
		[func(d): d.levels[1].map_size = [8.0, 96.0], "levels[1].map_size"],
		[func(d): d.levels[1].core_pos = [2.0, 0.5], "levels[1].core_pos"],
		[func(d): d.levels[1].rock_count = -1.0, "levels[1].rock_count"],
		[func(d): d.levels[1].spawns = [], "levels[1].spawns"],
		[func(d): d.levels[1].spawns[0].routes = [[]], "levels[1].spawns[0].routes"],
		[func(d): d.levels[1].walls = [[[0.1, 0.1], [0.2, 0.2]]], "levels[1].walls[0]"],
	]
	for c in cases:
		var bad: Dictionary = defs.duplicate(true)
		c[0].call(bad)
		var message := Defs.validate(bad)
		check(message.contains(c[1]), "預期「%s」，得到「%s」" % [c[1], message])


func test_tank() -> void:
	var w := _world()
	_put(w, "pump", Vector2i(2, 2))
	var tank := _put(w, "tank", Vector2i(3, 2))
	_run(w, 300)
	check(absf(tank.water - 60.0) < 0.5, "幫浦 10 秒灌進 60 單位 (%.2f)" % tank.water)
	tank.water = 999.5
	_run(w, 60)
	check(tank.water == 1000.0, "最多儲存 1000 (%.3f)" % tank.water)
	check(w.water_room(tank, Vector2i(2, 2)) == 0.0, "滿了就不再收水")
	# 幫浦 -> 水管 -> 儲水槽
	w = _world()
	_put(w, "pump", Vector2i(2, 2))
	_put(w, "pipe", Vector2i(3, 2), 0)
	_put(w, "pipe", Vector2i(4, 2), 0)
	tank = _put(w, "tank", Vector2i(5, 2))
	_run(w, 300)
	check(tank.water > 30.0, "水管把水送進儲水槽 (%.2f)" % tank.water)
	# 儲水槽放水：給相鄰的水管和鑽頭，不給幫浦、另一個儲水槽，也不倒灌進指向它的水管
	w = _world()
	w.set_terrain(Vector2i(7, 6), World.T_COPPER)
	tank = _put(w, "tank", Vector2i(6, 6))
	tank.water = 100.0
	var drill := _put(w, "drill", Vector2i(7, 6))
	var out_pipe := _put(w, "pipe", Vector2i(6, 7), 1)
	var in_pipe := _put(w, "pipe", Vector2i(6, 5), 1)   # 出口朝著儲水槽
	var other := _put(w, "tank", Vector2i(5, 6))
	_run(w, 30)
	check(drill.water > 0.0 and out_pipe.water > 0.0, "放水給鑽頭和水管")
	check(in_pipe.water == 0.0 and other.water == 0.0, "不倒灌、不給另一個儲水槽")
	check(tank.water < 100.0, "儲水槽的水減少 (%.2f)" % tank.water)
	var rate: float = defs.buildings.tank.rate
	check(100.0 - tank.water <= rate * 1.0 + 0.01, "放水速度不超過每秒 %d" % int(rate))
	_run(w, 30 * 60)   # 鑽頭的產出沒人收，滿了就停工、不再耗水，所以水不會用完，但也不會增加
	check(tank.water >= 0.0 and tank.water <= 100.0, "儲水槽的水不會憑空變多 (%.2f)" % tank.water)


func test_categories() -> void:
	var expected := {"conveyor": "transport", "router": "transport", "drill": "mining", "pump": "liquid", "pipe": "liquid", "tank": "liquid",
			"smelter": "crafting", "turret": "turret", "cannon": "turret", "wall": "defense"}
	for type in expected:
		check(defs.buildings[type].category == expected[type], "%s 的分類是 %s" % [type, expected[type]])
	var cases := [
		[func(d): d.buildings.wall.erase("category"), "buildings.wall.category"],
		[func(d): d.buildings.wall.category = "magic", "buildings.wall.category must be one of"],
	]
	for c in cases:
		var bad: Dictionary = defs.duplicate(true)
		c[0].call(bad)
		var message := Defs.validate(bad)
		check(message.contains(c[1]), "預期「%s」，得到「%s」" % [c[1], message])


## 沿路線走時和第一關一樣：有缺口就繞過去，沒有缺口才停下來打牆。
## 牆耐久固定 400 的資料：路線幾何測試的數字（牆格成本 26）不跟著平衡調整變。
func _wall400() -> Dictionary:
	var d := defs.duplicate(true)
	d.buildings.wall.hp = 400.0
	return d


func test_route_detours_around_walls() -> void:
	var results := []
	for closed in [false, true]:
		var w := World.new(_wall400(), 20, 12, 1, false)
		w.place_core(Vector2i(15, 5))
		w.recompute_flow()
		w.wave_timer = 1.0e6
		w.resources.copper = 1000
		for y in (range(0, 12) if closed else range(2, 9)):
			w.place("wall", Vector2i(8, y))
		var waypoint := Vector2i(12, 5)
		w.recompute_flow()
		w.route_fields[waypoint] = w._bfs_field(waypoint)
		var e := w.spawn_enemy("crawler", Vector2(4.5, 5.5))
		var route: Array[Vector2i] = [waypoint]
		e.route = route
		var fired := false
		for i in 450:
			w._update_enemy(e, World.TICK)
			w._update_projectiles(World.TICK)
			fired = fired or not w.projectiles.is_empty()
		results.append([e.route.is_empty(), e.pos.x, fired])
	check(results[0][0] and results[0][1] > 10.0, "有缺口：繞過牆到達路線點 %s" % [results[0]])
	check(not results[1][0] and results[1][1] < 8.6 and results[1][2], "沒有缺口：停下來打牆 %s" % [results[1]])


func test_level_map_seed() -> void:
	var level: Dictionary = defs.levels[1].duplicate(true)
	level.map_seed = 7.0
	var a := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, level)
	var b := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, level)
	check(a.error == "" and a.terrain == b.terrain, "同一個種子產生相同地圖")
	check(a.terrain != _level_world(1).terrain, "不同種子產生不同地圖")
	var bad: Dictionary = defs.duplicate(true)
	bad.levels[0].map_seed = 1.5
	check(Defs.validate(bad).contains("levels[0].map_seed"), "種子必須是整數")
	var good: Dictionary = defs.duplicate(true)
	good.levels[0].map_seed = 5.0
	check(Defs.validate(good) == "", "整數種子通過檢查：%s" % Defs.validate(good))


## 舊版（沒有 levels、水的建築、category）的基準資料：非嚴格檢查要能通過，完整檢查要擋下來。
func test_validate_baseline() -> void:
	var base: Dictionary = defs.duplicate(true)
	base.erase("levels")
	for type in ["pump", "pipe", "tank"]:
		base.buildings.erase(type)
	for type in base.buildings.keys():
		base.buildings[type].erase("category")
		for key in ["water_use", "water_tank", "water_boost"]:
			base.buildings[type].erase(key)
	check(Defs.validate(base, false) == "", "舊版資料通過非嚴格檢查：%s" % Defs.validate(base, false))
	check(Defs.validate(base) != "", "完整檢查仍要求 levels 和 category")
	var world := World.new(base, 48, 32)
	check(world.error == "" and world.core != null, "舊版資料可以建立世界")
	for i in 300:
		world.step()
	check(world.state == "playing", "舊版資料可以模擬")


## 供水不足、水在同一步被用完時，仍然顯示加速標記。
func test_boost_mark_with_partial_water() -> void:
	var w := _world()
	w.set_terrain(Vector2i(6, 6), World.T_COPPER)
	var drill := _put(w, "drill", Vector2i(6, 6))
	drill.water = 0.01
	w.step()
	check(drill.water == 0.0 and drill.boost > 0.0, "水用完的那一步仍有加速標記 (%.3f)" % drill.boost)
	_run(w, 10)
	check(drill.boost == 0.0, "沒水之後標記消失")


## 效能用的分組（依類型、物流、砲塔）要和位置順序的建築清單一致，蓋或拆之後也要更新。
func test_building_groups() -> void:
	var w := _world()
	w.resources.copper = 1000
	w.resources.ingot = 100
	for c in [Vector2i(3, 2), Vector2i(1, 2), Vector2i(2, 4)]:
		w.place("conveyor", c, 0)
	w.place("turret", Vector2i(5, 1))
	w.place("cannon", Vector2i(4, 1))
	w.place("pipe", Vector2i(8, 8), 0)
	check(w.buildings_of("conveyor").size() == 3, "三條輸送帶")
	var xs: Array = w.buildings_of("conveyor").map(func(b): return b.pos)
	check(xs == [Vector2i(1, 2), Vector2i(3, 2), Vector2i(2, 4)], "輸送帶依位置（列、行）順序 %s" % [xs])
	check(w._turrets.size() == 2 and w._turrets[0].type == "cannon", "砲塔與加農砲依位置順序")
	w.demolish(Vector2i(3, 2))
	check(w.buildings_of("conveyor").size() == 2 and w.buildings_of("pipe").size() == 1, "拆除後分組更新")
	check(w.buildings_of("laser").is_empty(), "沒有的類型回傳空陣列")


## 水每步最多前進一格：幫浦 → 水管 → 水管，以及幫浦 → 儲水槽 → 水管、水管 → 儲水槽 → 水管。
func test_water_moves_one_tile_per_step() -> void:
	var per_step: float = float(defs.buildings.pump.rate) * World.TICK
	var rate_step: float = float(defs.buildings.tank.rate) * World.TICK
	var pipe_cap: float = float(defs.buildings.pipe.capacity)
	var w := _world()
	_put(w, "pump", Vector2i(2, 2))
	var a := _put(w, "pipe", Vector2i(3, 2), 0)
	var b := _put(w, "pipe", Vector2i(4, 2), 0)
	_run(w, 1)
	check(absf(a.water - per_step) < 1e-6 and b.water == 0.0, "第 1 步：只有第一段有水 (%.3f, %.3f)" % [a.water, b.water])
	_run(w, 1)
	check(absf(a.water - per_step) < 1e-6 and absf(b.water - per_step) < 1e-6, "第 2 步：水前進到第二段 (%.3f, %.3f)" % [a.water, b.water])
	w = _world()
	_put(w, "pump", Vector2i(2, 2))
	var tank := _put(w, "tank", Vector2i(3, 2))
	var out := _put(w, "pipe", Vector2i(4, 2), 0)
	_run(w, 1)
	check(absf(tank.water - per_step) < 1e-6 and out.water == 0.0, "第 1 步：幫浦灌進儲水槽，水還沒出槽 (%.3f, %.3f)" % [tank.water, out.water])
	_run(w, 1)
	var sent := minf(minf(rate_step, per_step), pipe_cap)   # 只送出步首存量，也不超過放水速度
	check(absf(out.water - sent) < 1e-6 and absf(tank.water - (2.0 * per_step - sent)) < 1e-6, "第 2 步：儲水槽送出上一步的水 (%.3f, %.3f)" % [tank.water, out.water])
	w = _world()
	var src := _put(w, "pipe", Vector2i(5, 5), 0)
	tank = _put(w, "tank", Vector2i(6, 5))
	out = _put(w, "pipe", Vector2i(7, 5), 0)
	src.water = 10.0
	_run(w, 1)
	check(tank.water == 10.0 and out.water == 0.0, "第 1 步：水管送進儲水槽，水還沒出槽 (%.3f, %.3f)" % [tank.water, out.water])
	_run(w, 1)
	check(absf(out.water - minf(rate_step, pipe_cap)) < 1e-6, "第 2 步：儲水槽依放水速度送出 (%.3f)" % out.water)


## 封閉的分岔水路（沒有幫浦、沒有耗水建築）：每一步總水量都不變；反向建造結果完全相同。
func _branching_network(reverse: bool) -> World:
	var w := _world()
	var parts := [
		["tank", Vector2i(5, 5), 0], ["pipe", Vector2i(6, 5), 0], ["pipe", Vector2i(7, 5), 0], ["tank", Vector2i(8, 5), 0],
		["pipe", Vector2i(5, 6), 1], ["pipe", Vector2i(5, 7), 0], ["pipe", Vector2i(6, 7), 0], ["tank", Vector2i(7, 7), 0],
	]
	if reverse:
		parts.reverse()
	for part in parts:
		_put(w, part[0], part[1], part[2])
	w.building_at(Vector2i(5, 5)).water = 100.0
	return w


func _total_water(w: World) -> float:
	var total := 0.0
	for b in w.buildings.values():
		total += b.water
	return total


func test_water_is_conserved_in_any_build_order() -> void:
	var fwd := _branching_network(false)
	var rev := _branching_network(true)
	var cells := [Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5), Vector2i(5, 6), Vector2i(5, 7), Vector2i(6, 7), Vector2i(7, 7)]
	var worst := 0.0
	var first_diff := ""
	for i in 150:
		fwd.step()
		rev.step()
		worst = maxf(worst, maxf(absf(_total_water(fwd) - 100.0), absf(_total_water(rev) - 100.0)))
		for c in cells:
			if first_diff == "" and fwd.building_at(c).water != rev.building_at(c).water:
				first_diff = "第 %d 步 %s：%.4f vs %.4f" % [i + 1, c, fwd.building_at(c).water, rev.building_at(c).water]
	check(worst < 1e-6, "兩個世界的總水量每一步都是 100（最大誤差 %.9f）" % worst)
	check(first_diff == "", "反向建造的每格水量每一步都相同 %s" % first_diff)
	check(fwd.building_at(Vector2i(8, 5)).water > 0.0 and fwd.building_at(Vector2i(7, 7)).water > 0.0, "兩個分支的儲水槽都收到水")
	check(fwd.building_at(Vector2i(5, 5)).water < 100.0, "來源儲水槽的水減少")


## 牆列 wall_xs（整列，只在 gap_y 留缺口）。敵人從 (start_x, 10) 沿路線走向 (12, 10)，用 World.step() 推進。
## 回傳 {arrived: 在抵達範圍內走完路線, max_y: 走到的最大 y, broken: 被打掉的牆的 x}。
func _wall_run(wall_xs: Array, gap_y: int, build_reverse: bool = false, start_x: int = 4) -> Dictionary:
	var w := World.new(_wall400(), 40, 40, 1, false)
	w.place_core(Vector2i(35, 10))
	w.wave_timer = 1.0e6
	w.resources.copper = 100000
	var cells: Array = []
	for x in wall_xs:
		for y in 40:
			if y != gap_y:
				cells.append(Vector2i(x, y))
	if build_reverse:
		cells.reverse()
	for c in cells:
		_put(w, "wall", c)
	w.recompute_flow()
	var waypoint := Vector2i(12, 10)
	w.route_fields[waypoint] = w._bfs_field(waypoint)
	var e := w.spawn_enemy("crawler", Vector2(start_x + 0.5, 10.5))
	var route: Array[Vector2i] = [waypoint]
	e.route = route
	var max_y := 0.0
	var arrived := false
	for i in 3600:
		if e.route.is_empty() or e.hp <= 0.0:
			break
		var cell := Vector2i(floori(e.pos.x), floori(e.pos.y))   # 路線在這一步被清掉時，敵人所在的格子
		w.step()
		max_y = maxf(max_y, e.pos.y)
		if e.route.is_empty():
			arrived = Vector2(cell).distance_to(Vector2(waypoint)) <= World.WAYPOINT_RADIUS
	var broken: Array = []
	for c in cells:
		if w.building_at(c) == null and not broken.has(c.x):
			broken.append(c.x)
	broken.sort()
	return {"arrived": arrived, "max_y": max_y, "broken": broken}


## 第 2 關的路線和第 1 關同一張成本規則（像 Mindustry）：牆格成本 = 1 + 5 + 400 × 0.05 = 26（這裡固定牆耐久 400），選總成本低的路。
## 成本算到抵達範圍（最近的是 (10, 10)）。兩層牆 x = 7、8：打穿兩層 = 4 + 2 × 26 = 56。繞路 = 6 + 2 × (缺口 y − 10)：
## y = 25 → 36 繞過去；y = 34 → 54 < 56 仍然繞；y = 37 → 60 > 56，兩層都打穿。
## 第二層在抵達範圍內（x = 7、11）：只需打穿第一層 = 5 + 26 = 31，繞路 36 > 31，打第一層、不碰第二層。
func test_route_two_wall_layers() -> void:
	var near := _wall_run([7, 8], 25)
	check(near.arrived and near.max_y > 24.0 and near.broken.is_empty(), "兩層牆、缺口不遠：從缺口繞到路線點 %s" % [near])
	var near_rev := _wall_run([7, 8], 25, true)
	check(near_rev == near, "反向建造牆，走法相同 %s vs %s" % [near_rev, near])
	var edge_gap := _wall_run([7, 8], 34)
	check(edge_gap.arrived and edge_gap.max_y > 33.0 and edge_gap.broken.is_empty(), "繞路 54 只比打穿兩層 56 便宜一點：仍然繞 %s" % [edge_gap])
	var far := _wall_run([7, 8], 37)
	check(far.arrived and far.max_y < 13.0 and far.broken == [7, 8], "兩層牆、缺口太遠：打穿兩層到達路線點 %s" % [far])
	var inside := _wall_run([7, 11], 25)
	check(inside.arrived and inside.max_y < 13.0 and inside.broken == [7], "第二層在抵達範圍內：只打第一層 %s" % [inside])
	# 牆在抵達格 (10, 10) 上，敵人在旁邊 (9, 10)：打穿它的成本是 1 + 25 = 26，繞缺口要 29，所以打牆
	var w := World.new(_wall400(), 40, 40, 1, false)
	w.place_core(Vector2i(35, 10))
	w.resources.copper = 100000
	for y in 40:
		if y != 24:
			check(w.place("wall", Vector2i(10, y)), "放牆 (10, %d)" % y)
	var cost := w._route_cost_field(Vector2i(12, 10))
	var expect := 1.0 + w.building_path_cost(w.building_at(Vector2i(10, 10)))
	check(cost[w.idx(Vector2i(9, 10))] == expect, "旁邊的空格打穿抵達格的牆，成本 = %.1f (%.1f)" % [expect, cost[w.idx(Vector2i(9, 10))]])
	var edge := _wall_run([10], 24, false, 9)
	check(edge.arrived and edge.max_y < 13.0 and edge.broken == [10], "牆在抵達格上：打牆，不繞缺口 %s" % [edge])
	# 抵達格貼著水：比空曠的抵達格貴 1。路線點 (8, 8)、敵人在 (6, 7)、水在 (7, 6)：往南（不貼水）比往東便宜
	var lake := World.new(defs, 20, 20, 1, false)
	lake.place_core(Vector2i(16, 16))
	lake.set_terrain(Vector2i(7, 6), World.T_WATER)
	var to_wp := lake._route_cost_field(Vector2i(8, 8))
	check(to_wp[lake.idx(Vector2i(7, 7))] > to_wp[lake.idx(Vector2i(6, 8))], "貼水的抵達格比較貴 (%.1f vs %.1f)" % [to_wp[lake.idx(Vector2i(7, 7))], to_wp[lake.idx(Vector2i(6, 8))]])
	check(lake._best_neighbor(Vector2i(6, 7), func(c): return to_wp[lake.idx(c)] if lake.in_bounds(c) else World.INF) == Vector2i(6, 8), "敵人往南走，不走貼水的那格")


## 敵人邊走邊打側面的建築：攻擊方向朝目標，行進方向朝前，同一步移動不會蓋掉攻擊方向。
func test_shot_heading_while_moving() -> void:
	var w := _world()
	_put(w, "wall", Vector2i(5, 6))
	w.recompute_flow()
	var e := w.spawn_enemy("crawler", Vector2(5.5, 5.5))
	w._update_enemy(e, World.TICK)
	check(e.cooldown > 0.0, "同一步開火了")
	check(e.is_moving, "同一步也在移動")
	check(absf(absf(e.shot_heading) - PI) < 0.01, "攻擊方向朝南邊的牆 (%.2f)" % e.shot_heading)
	check(absf(e.heading - PI * 0.5) < 0.3, "行進方向朝東邊的核心 (%.2f)" % e.heading)


## Brute 邊走邊側射、下一步被打死：死亡特效延續攻擊方向（不跳回行進方向）。
func test_death_keeps_attack_facing() -> void:
	var w := _world()
	_put(w, "wall", Vector2i(5, 6))
	w.recompute_flow()
	var e := w.spawn_enemy("brute", Vector2(5.5, 5.5))
	w._update_enemy(e, World.TICK)
	check(e.cooldown > 0.0 and absf(absf(World.facing(e)) - PI) < 0.01, "剛開火：面向南邊的牆 (%.2f)" % World.facing(e))
	e.hp = 0.0
	w.effects.clear()
	w.step()
	var deaths: Array = w.effects.filter(func(fx): return fx.type == "flower_death")
	check(deaths.size() == 1 and absf(absf(deaths[0].heading) - PI) < 0.01, "死亡特效延續攻擊方向 %s" % [deaths])


## 裝填 0.1 秒的敵人開火後目標被拆掉：攻擊姿勢仍維持 SHOT_POSE_TIME（0.24 秒），之後才轉回行進方向。
func test_short_reload_keeps_full_pose() -> void:
	var w := _world()
	_put(w, "wall", Vector2i(5, 6))
	w.recompute_flow()
	var e := w.spawn_enemy("crawler", Vector2(5.5, 5.5))
	e.reload = 0.1
	w._update_enemy(e, World.TICK)
	check(e.cooldown > 0.0, "開火了")
	w.demolish(Vector2i(5, 6))
	for i in 5:   # 約 0.17 秒：冷卻已歸零，但仍在攻擊姿勢內
		w._update_enemy(e, World.TICK)
	check(e.cooldown == 0.0 and absf(absf(World.facing(e)) - PI) < 0.01, "0.17 秒：仍面向剛才的目標 (%.2f)" % World.facing(e))
	for i in 5:   # 約 0.33 秒
		w._update_enemy(e, World.TICK)
	check(absf(World.facing(e) - e.heading) < 1e-6 and absf(absf(e.heading) - PI) > 0.5, "0.33 秒：轉回行進方向 (%.2f)" % World.facing(e))
