extends SceneTree
## 兵工廠與我方兵種（#11）的測試：godot --headless --path . -s res://tests/test_units.gd
## 格式和 tests/test_world.gd 相同，之後可以直接併進去。

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")
const Game = preload("res://scripts/game.gd")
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
		"test_factory_only_in_level_3",
		"test_production_light",
		"test_production_heavy",
		"test_timer_needs_full_stock",
		"test_unit_cap",
		"test_blocked_spawn_tile",
		"test_units_walk_around_walls_to_enemy_core",
		"test_units_gather_in_groups",
		"test_custom_factory_type",
		"test_units_break_through_without_a_gap",
		"test_units_attack_buildings_and_bugs",
		"test_enemy_turrets_attack_units",
		"test_bugs_ignore_units",
		"test_conveyor_feeds_factory",
		"test_level_3_integration",
		"test_enemy_core_reachable_for_all_seeds",
		"test_validation",
		"test_hover_text",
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


## 空白地圖，玩家核心在右邊 (core_x .. core_x+2, core_y .. core_y+2)。
func blank_world(width: int = 30, height: int = 12, core_y: int = 5) -> World:
	var w := World.new(defs, width, height, 1, false)
	w.place_core(Vector2i(width - 4, core_y))
	w.recompute_flow()
	w.wave_timer = 1.0e6
	w.resources.copper = 1000
	w.resources.ingot = 100
	return w


func level3() -> World:
	return World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[2])


func run(w: World, seconds: float) -> void:
	for i in int(seconds / World.TICK):
		w.step()


## 一個一個交給兵工廠（來源格沒有建築，當作玩家的）；回傳收下幾個。
func fill(w: World, f: World.Building, item: String, n: int) -> int:
	var taken := 0
	for i in n:
		if w.offer(f, item, Vector2i(-1, -1)):
			taken += 1
	return taken


func put_factory(w: World, type: String, c: Vector2i) -> World.Building:
	check(w.place(type, c), "蓋 %s 於 %s" % [type, c])
	return w.building_at(c)


func test_factory_only_in_level_3() -> void:
	for i in 2:
		var types := Defs.buildable_types(defs, defs.levels[i])
		check(not types.has("factory") and not types.has("heavy_factory"), "第 %d 關的建造清單沒有兵工廠" % (i + 1))
		var w := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[i])
		check(w.can_place("factory", w.core.pos + Vector2i(-3, 0)) == "This cannot be built", "第 %d 關不能蓋兵工廠：%s" % [i + 1, w.can_place("factory", w.core.pos + Vector2i(-3, 0))])
		check(w.units.is_empty() and w.enemy_cores.is_empty(), "第 %d 關沒有兵種也沒有敵方核心" % (i + 1))
		run(w, 5.0)
		check(w.units.is_empty() and w.unit_flow_at(w.core.pos) >= World.INF, "第 %d 關跑幾秒也沒有兵種（兵種的路徑場是空的）" % (i + 1))
	var types3 := Defs.buildable_types(defs, defs.levels[2])
	check(types3.has("factory") and types3.has("heavy_factory"), "第 3 關可以蓋兩種兵工廠")
	var w3 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[2])
	var spot: Vector2i = w3.core.pos + Vector2i(-3, 0)
	check(w3.can_place("factory", spot) == "", "第 3 關核心旁可以蓋兵工廠：%s" % w3.can_place("factory", spot))
	w3.resources.copper = 0
	check(w3.can_place("factory", spot) == "Not enough resources", "錢不夠不能蓋")
	var plain := World.new(defs)   # 沒有關卡的測試地圖不設限
	check(plain.units.is_empty(), "沒有關卡的世界也沒有兵種")


func test_production_light() -> void:
	var w := blank_world()
	var f := put_factory(w, "factory", Vector2i(5, 5))
	check(fill(w, f, "coal", 3) == 0, "兵工廠不收煤")
	check(fill(w, f, "ingot", 3) == 0, "輕型兵工廠不收合金")
	check(f.inv.get("copper", 0) == 0 and fill(w, f, "copper", 15) == 10, "銅最多收 10 個")
	run(w, 4.9)
	check(w.units.is_empty(), "計時器還沒到 5 秒，不出兵")
	check(f.inv.get("copper", 0) == 10, "還沒出兵，不扣材料")
	run(w, 0.3)
	check(w.units.size() == 1, "5 秒到了出一個兵 (%d)" % w.units.size())
	check(f.inv.get("copper", 0) == 0, "出兵扣掉成本 10 銅 (剩 %d)" % f.inv.get("copper", 0))
	var u: World.Unit = w.units[0]
	check(u.type == "light" and absf(u.hp - float(defs.units.light.hp)) < 0.01, "輕型兵種，%d HP" % int(defs.units.light.hp))
	check(u.pos == Vector2(5.5, 4.5), "出在相鄰的第一個空格 (%s)" % u.pos)
	run(w, 6.0)
	check(w.units.size() == 1, "材料用完不再出兵")


func test_production_heavy() -> void:
	var w := blank_world()
	var f := put_factory(w, "heavy_factory", Vector2i(5, 5))
	check(fill(w, f, "copper", 30) == 25, "銅收到一份的量 25 (實際 %d)" % f.inv.get("copper", 0))
	var alloy := int(defs.units.heavy.cost.ingot)
	var total := float(defs.units.heavy.build_time)
	check(fill(w, f, "ingot", alloy - 1) == alloy - 1, "合金 %d 個" % (alloy - 1))
	run(w, total + 2.0)
	check(w.units.is_empty(), "合金不夠 %d 個，不出兵" % alloy)
	check(fill(w, f, "ingot", 1) == 1, "再補 1 個合金")
	run(w, total - 0.2)
	check(w.units.is_empty(), "要等 %.0f 秒" % total)
	run(w, 0.5)
	check(w.units.size() == 1 and w.units[0].type == "heavy", "出一個重型兵種")
	check(f.inv.get("copper", 0) == 0 and f.inv.get("ingot", 0) == 0, "成本 25 銅 + %d 合金扣掉了" % alloy)
	check(absf(w.units[0].max_hp - float(defs.units.heavy.hp)) < 0.01 and w.units[0].max_hp > float(defs.units.light.hp) * 2.0 \
			and w.units[0].speed < float(defs.units.light.speed), "重型兵種血厚、走得慢")


func test_timer_needs_full_stock() -> void:
	var w := blank_world()
	var f := put_factory(w, "factory", Vector2i(5, 5))
	fill(w, f, "copper", 9)
	run(w, 8.0)
	check(w.units.is_empty() and f.progress == 0.0, "材料不夠 10 個，計時器不走 (%.2f)" % f.progress)
	check(w.factory_status(f) == "Waiting for resources", "狀態：等材料")
	fill(w, f, "copper", 1)
	run(w, 4.9)
	check(w.units.is_empty(), "材料齊了才開始算 5 秒")
	run(w, 0.3)
	check(w.units.size() == 1, "出兵")
	# 連續生產：20 個銅 = 2 個兵
	for i in 2:
		fill(w, f, "copper", 10)
		run(w, 5.2)
	check(w.units.size() == 3, "一份一份扣，補給不斷就一直出 (%d)" % w.units.size())


func test_unit_cap() -> void:
	var w := blank_world()
	w.unit_cap = 2
	var f := put_factory(w, "factory", Vector2i(5, 5))
	for i in 5:
		fill(w, f, "copper", 10)
		run(w, 5.5)
	check(w.units.size() == 2, "到上限 2 就停 (%d)" % w.units.size())
	check(f.inv.get("copper", 0) == 10 and w.factory_status(f) == "Unit cap reached", "上限滿了：材料留在廠裡，狀態顯示 cap (%s)" % w.factory_status(f))
	var kept := f.progress
	run(w, 5.0)
	check(w.units.size() == 2 and f.progress == kept, "上限滿時計時器也停住")
	w.units[0].hp = 0.0
	w.step()
	check(w.units.size() == 1, "兵種陣亡就移除")
	run(w, 4.9)
	check(w.units.size() == 1, "計時器停在 0，空出位置後重新算 5 秒")
	run(w, 0.3)
	check(w.units.size() == 2, "有空位之後補一個 (%d)" % w.units.size())
	check(Defs.validate(defs) == "" and int(defs.rules.unit_cap) == 30 and World.new(defs, 30, 12, 1, false).unit_cap == 30, "正式設定的上限是 30")


func test_blocked_spawn_tile() -> void:
	var w := blank_world()
	var f := put_factory(w, "factory", Vector2i(5, 5))
	w.set_terrain(Vector2i(5, 4), World.T_ROCK)
	w.set_terrain(Vector2i(4, 5), World.T_WATER)
	w.set_terrain(Vector2i(5, 6), World.T_ROCK)
	check(w.place("wall", Vector2i(6, 5)), "右邊蓋一面牆")
	check(w.factory_exit(f) == Vector2i(-1, -1), "四邊都被擋住")
	fill(w, f, "copper", 10)
	run(w, 9.0)
	check(w.units.is_empty(), "沒有空格不出兵")
	check(f.inv.get("copper", 0) == 10, "材料沒被扣")
	check(w.factory_status(f) == "No free tile next to it", "狀態：沒有空格 (%s)" % w.factory_status(f))
	check(w.demolish(Vector2i(6, 5)), "拆掉那面牆")
	run(w, 0.2)
	check(w.units.size() == 1, "有空格的那一步馬上出兵")
	check(Vector2i(floori(w.units[0].pos.x), floori(w.units[0].pos.y)) == Vector2i(6, 5) or w.units[0].pos.x > 5.9, "出在空出來的那一格 (%s)" % w.units[0].pos)
	check(f.inv.get("copper", 0) == 0, "這時才扣材料")
	# 相鄰格有我方建築（輸送帶、牆）也算被占住
	var g := put_factory(w, "factory", Vector2i(15, 2))
	for c in [Vector2i(15, 1), Vector2i(14, 2), Vector2i(15, 3)]:
		w.set_terrain(c, World.T_ROCK)
	check(w.place("conveyor", Vector2i(16, 2), 2), "右邊蓋輸送帶")
	check(w.factory_exit(g) == Vector2i(-1, -1), "輸送帶占住的格子不能出兵")


## 敵方核心在左邊 (0..2, 5..7)，我方核心在右邊。
func enemy_side_world(width: int = 30, height: int = 12, core_y: int = 5) -> World:
	var w := blank_world(width, height, core_y)
	w.add_enemy_building("core", Vector2i(0, core_y))
	w.recompute_flow()
	return w


func test_units_walk_around_walls_to_enemy_core() -> void:
	var w := enemy_side_world()
	for y in range(0, 8):
		w.add_enemy_building("wall", Vector2i(12, y))   # 缺口在 y = 8..11
	w.recompute_flow()
	var u := w.spawn_unit("light", Vector2(20.5, 1.5))
	check(w.unit_flow_at(Vector2i(2, 6)) == 0.0, "敵方核心是路徑場的終點")
	check(w.unit_flow_at(Vector2i(20, 1)) < World.INF, "起點走得到敵方核心")
	check(w.unit_flow_at(Vector2i(28, 6)) < World.INF, "我方核心那邊也走得到（我方建築不擋路）")
	var crossed_y := -1.0
	var last_x := u.pos.x
	for i in int(60.0 / World.TICK):
		w.step()
		if last_x >= 12.5 and u.pos.x < 12.5 and crossed_y < 0.0:
			crossed_y = u.pos.y
		last_x = u.pos.x
	check(crossed_y >= 8.0, "從缺口過牆 (y = %.1f)" % crossed_y)
	check(u.pos.x < 6.0, "走到敵方核心附近 (x = %.1f)" % u.pos.x)
	check(w.buildings.values().filter(func(b): return b.type == "wall").size() == 8, "沿途只打到靠近的牆，8 面牆都還在")
	var core: World.Building = w.enemy_cores[0]
	check(core.hp < core.max_hp, "到了之後開始打敵方核心 (HP %d)" % core.hp)
	# 我方建築不擋路：核心前蓋一排我方牆，兵種照樣走過
	var w2 := enemy_side_world()
	for y in range(0, 12):
		w2.place("wall", Vector2i(15, y))
	var v := w2.spawn_unit("light", Vector2(20.5, 6.5))
	run(w2, 15.0)
	check(v.pos.x < 14.0, "我方的牆不擋路 (x = %.1f)" % v.pos.x)


## 集結（unit_group）：兵種留在出生的地方，湊滿一隊、等太久或到了上限才一起出發；集結中照樣打射程內的目標。
func test_units_gather_in_groups() -> void:
	var w := blank_world()
	w.add_enemy_building("core", Vector2i(1, 4))
	w.unit_group = 3
	w.unit_group_wait = 10.0
	var a := w.spawn_unit("light", Vector2(20.5, 5.5))
	var b := w.spawn_unit("light", Vector2(20.5, 6.5))
	check(a.waiting and b.waiting and w.waiting_units() == 2, "新的兵種先集結")
	check(Hud.units_text(w) == "Units 2/30 (2 gathering)", "頂欄顯示集結中的數量：%s" % Hud.units_text(w))
	run(w, 3.0)
	check(a.pos == Vector2(20.5, 5.5) and b.pos == Vector2(20.5, 6.5), "還沒湊滿：留在原地 %s %s" % [a.pos, b.pos])
	var c := w.spawn_unit("light", Vector2(21.5, 5.5))
	run(w, 2.0)
	check(not a.waiting and not b.waiting and not c.waiting, "湊滿 3 個：一起出發")
	check(a.pos.x < 20.0 and c.pos.x < 21.0, "出發後往敵方核心走 (%.1f, %.1f)" % [a.pos.x, c.pos.x])
	check(Hud.units_text(w) == "Units 3/30", "沒有集結中的就不顯示：%s" % Hud.units_text(w))
	# 等太久：人數不夠也出發
	var lone := w.spawn_unit("light", Vector2(22.5, 8.5))
	run(w, 9.0)
	check(lone.waiting and lone.pos == Vector2(22.5, 8.5), "等了 9 秒還在集結")
	run(w, 1.5)
	check(not lone.waiting, "等滿 10 秒就出發")
	# 到了兵種上限：湊不滿一隊也出發（不然會卡住）
	var w2 := blank_world()
	w2.add_enemy_building("core", Vector2i(1, 4))
	w2.unit_group = 5
	w2.unit_cap = 2
	var p := w2.spawn_unit("light", Vector2(20.5, 5.5))
	var dead := w2.spawn_unit("light", Vector2(20.5, 7.5))
	dead.hp = 0.0   # 已陣亡、這一步結尾才移除的兵種不算在上限裡
	w2.step()
	check(p.waiting and w2.waiting_units() == 1, "陣亡的不算：還沒到上限，繼續集結 (集結中 %d)" % w2.waiting_units())
	var q := w2.spawn_unit("light", Vector2(20.5, 6.5))
	w2.step()
	check(not p.waiting and not q.waiting, "到上限 2 個就出發")
	# 集結中照樣打射程內的敵方建築和蟲子
	var w3 := blank_world()
	w3.unit_group = 4
	var wall := w3.add_enemy_building("wall", Vector2i(10, 5))
	var guard := w3.spawn_unit("light", Vector2(12.5, 5.5))
	var bug := w3.spawn_enemy("crawler", Vector2(12.5, 8.5))
	bug.speed = 0.0
	run(w3, 3.0)
	check(guard.waiting and guard.pos == Vector2(12.5, 5.5), "還在集結、沒有移動")
	check(wall.hp < wall.max_hp or bug.hp < bug.max_hp, "集結中的兵種打射程內的目標 (牆 %d/%d，蟲 %d/%d)" % [wall.hp, wall.max_hp, bug.hp, bug.max_hp])
	# unit_group = 1（第 1、2 關和沒寫的關卡）：生出來就走
	var w4 := blank_world()
	check(w4.unit_group == 1 and not w4.spawn_unit("light", Vector2(5.5, 5.5)).waiting, "沒有集結設定：不用等")
	check(level3().unit_group == int(defs.levels[2].unit_group) and level3().unit_group > 1, "第 3 關要集結 %d 個" % level3().unit_group)


## 新的建築類型寫了 unit 也是兵工廠：通過檢查、會生產、滑鼠提示照常（遊戲照 unit 欄位判斷，不看名字）。
func test_custom_factory_type() -> void:
	var custom: Dictionary = defs.duplicate(true)
	custom.buildings["drone_bay"] = defs.buildings.factory.duplicate(true)
	custom.buildings.drone_bay.name = "Drone Bay"
	custom.levels[2].buildable.append("drone_bay")
	check(Defs.validate(custom) == "", "自訂兵工廠通過檢查：%s" % Defs.validate(custom))
	var w := World.new(custom, 30, 12, 1, false)
	w.place_core(Vector2i(26, 5))
	w.recompute_flow()
	w.wave_timer = 1.0e6
	w.resources.copper = 1000
	check(w.place("drone_bay", Vector2i(5, 5)), "蓋得下")
	var bay := w.building_at(Vector2i(5, 5))
	check(fill(w, bay, "copper", 10) == 10, "收銅")
	run(w, float(custom.units.light.build_time) + 0.3)
	check(w.units.size() == 1, "會生產兵種 (%d)" % w.units.size())
	var g := Game.new()
	g.defs = custom
	g.world = w
	g.hover = Vector2i(5, 5)
	check(g.hover_text().contains("Drone Bay") and g.hover_text().contains("Builds Light Unit"), "滑鼠提示照兵工廠顯示：%s" % g.hover_text())
	g.free()


func test_units_break_through_without_a_gap() -> void:
	# 有缺口但很遠：牆擋在中間，繞路成本比打穿牆高 -> 直接打牆
	var w := enemy_side_world(30, 40, 18)
	for y in range(0, 39):
		w.add_enemy_building("wall", Vector2i(12, y))   # 唯一的缺口在 y = 39
	w.recompute_flow()
	var u := w.spawn_unit("light", Vector2(14.5, 18.5))
	run(w, 6.0)
	check(u.pos.x > 12.5 and absf(u.pos.y - 18.5) < 2.0, "停在牆前面打牆，沒去繞遠路 (%s)" % u.pos)
	var hurt := 0
	for b in w.buildings.values():
		if b.type == "wall" and b.hp < b.max_hp:
			hurt += 1
	check(hurt >= 1, "牆被打到了 (%d 面)" % hurt)
	var walls_before := w.buildings.values().filter(func(b): return b.type == "wall").size()
	run(w, 40.0)
	var walls_after := w.buildings.values().filter(func(b): return b.type == "wall").size()
	check(walls_after < walls_before, "牆被打穿 (%d -> %d)" % [walls_before, walls_after])
	check(u.pos.x < 12.0 and absf(u.pos.y - 18.5) < 6.0, "從被打穿的地方過去，不是從遠處的缺口 (%s)" % u.pos)
	# 完全封死（連缺口都沒有）也一樣：打穿
	var w2 := enemy_side_world()
	for y in range(0, 12):
		w2.add_enemy_building("wall", Vector2i(12, y))
	w2.recompute_flow()
	check(w2.unit_flow_at(Vector2i(20, 6)) < World.INF, "封死的牆有限成本，不是走不到")
	var v := w2.spawn_unit("light", Vector2(18.5, 6.5))
	run(w2, 70.0)
	check(v.pos.x < 12.0, "打穿封死的牆 (x = %.1f)" % v.pos.x)


func test_units_attack_buildings_and_bugs() -> void:
	var w := blank_world()
	var wall := w.add_enemy_building("wall", Vector2i(10, 5))
	var u := w.spawn_unit("light", Vector2(12.5, 5.5))
	run(w, 2.0)
	check(wall.hp < wall.max_hp, "兵種打射程內的敵方建築 (HP %d)" % wall.hp)
	var before := wall.hp
	check(wall.max_hp - before >= 6.0, "至少命中一發，每發 6 點 (%d)" % (wall.max_hp - before))
	run(w, 40.0)
	check(w.building_at(Vector2i(10, 5)) == null, "打到歸零就移除")
	# 射程外不打
	var far := w.add_enemy_building("wall", Vector2i(2, 2))
	var h0 := far.hp
	run(w, 3.0)
	check(far.hp == h0, "射程外的建築不打")
	# 蟲子
	var w2 := blank_world()
	var unit := w2.spawn_unit("light", Vector2(10.5, 5.5))
	var bug := w2.spawn_enemy("crawler", Vector2(12.5, 5.5))
	bug.speed = 0.0
	var copper := int(w2.resources.copper)
	run(w2, 1.0)
	check(bug.hp < bug.max_hp, "兵種打射程內的蟲子 (HP %d)" % bug.hp)
	run(w2, 4.0)
	check(w2.enemies.is_empty() and w2.kills == 1, "蟲子被打死，算擊殺")
	check(int(w2.resources.copper) > copper, "擊殺照常給銅")
	check(unit.hp == unit.max_hp, "蟲子沒有打兵種")
	# 重型兵種的射程比輕型長：約 4.8 格外的牆只有它打得到
	var w3 := blank_world()
	var tw := w3.add_enemy_building("wall", Vector2i(10, 5))
	var light := w3.spawn_unit("light", Vector2(15.3, 5.5))
	var heavy := w3.spawn_unit("heavy", Vector2(15.3, 4.9))
	check(light.attack_range + 0.5 < 4.8 and heavy.attack_range + 0.5 >= 4.85, "輕型 %.1f、重型 %.1f 格" % [light.attack_range, heavy.attack_range])
	run(w3, 2.0)
	check(tw.hp < tw.max_hp, "重型兵種打得到約 4.8 格外的牆 (HP %d)" % tw.hp)
	check(heavy.hp == heavy.max_hp and light.hp == light.max_hp, "敵方的牆不會還手")


func test_enemy_turrets_attack_units() -> void:
	var w := blank_world()
	var turret := w.add_enemy_building("turret", Vector2i(10, 5))
	var u := w.spawn_unit("light", Vector2(15.5, 5.5))   # 距離 5：在砲塔射程 6 內，在自己射程 4 外
	var u_far := w.spawn_unit("light", Vector2(1.5, 1.5))
	check(u.attack_range + 0.5 < 5.0 and float(defs.buildings.turret.range) > 5.0, "兵種射程比砲塔短")
	u.speed = 0.0
	run(w, 1.0)
	check(u.hp < u.max_hp, "敵方砲塔打射程內的兵種 (HP %d)" % u.hp)
	check(u_far.hp == u_far.max_hp, "射程外的兵種沒事")
	check(turret.ammo == int(w.rules.max_ammo), "敵方砲塔彈藥不會減少")
	run(w, 8.0)
	check(not w.units.has(u) and w.units.has(u_far), "陣亡的兵種移除")
	check(w.projectiles.is_empty(), "目標死了，飛行中的子彈消失")
	# 加農砲：範圍傷害
	var w2 := blank_world()
	w2.add_enemy_building("cannon", Vector2i(10, 5))
	var a := w2.spawn_unit("light", Vector2(14.5, 5.5))
	var b := w2.spawn_unit("light", Vector2(14.9, 5.5))
	var c := w2.spawn_unit("light", Vector2(14.5, 9.5))
	for x in [a, b, c]:
		x.speed = 0.0
	run(w2, 1.0)
	check(a.hp < a.max_hp and b.hp < b.max_hp, "加農砲的範圍傷害打到並排的兩個兵種 (%d, %d)" % [a.hp, b.hp])
	check(c.hp == c.max_hp, "範圍外的沒事")
	# 敵方砲塔不打我方建築，也不打蟲子
	var w3 := blank_world()
	w3.add_enemy_building("turret", Vector2i(10, 5))
	w3.place("wall", Vector2i(12, 5))
	var bug := w3.spawn_enemy("brute", Vector2(13.5, 6.5))
	bug.speed = 0.0
	run(w3, 3.0)
	check(bug.hp == bug.max_hp, "蟲子 HP 沒變")


func test_bugs_ignore_units() -> void:
	var w := blank_world()
	var u := w.spawn_unit("heavy", Vector2(5.5, 5.5))
	u.speed = 0.0
	var bug := w.spawn_enemy("brute", Vector2(6.5, 5.5))
	bug.speed = 0.0
	bug.hp = 100000.0
	bug.max_hp = 100000.0
	run(w, 5.0)
	check(u.hp == u.max_hp, "蟲子不打兵種")
	check(bug.hp < bug.max_hp and w.enemies.size() == 1, "兵種照樣打蟲子 (HP %d)" % bug.hp)


func test_conveyor_feeds_factory() -> void:
	var w := blank_world()
	var f := put_factory(w, "factory", Vector2i(10, 5))
	check(w.place("conveyor", Vector2i(9, 5), 0), "輸送帶指向兵工廠")
	var belt := w.building_at(Vector2i(9, 5))
	for i in 12:
		belt.items.append({"item": "copper", "p": 1.0})
		run(w, 0.5)
	check(f.inv.get("copper", 0) + 10 * w.units.size() >= 10, "輸送帶把銅送進兵工廠 (庫存 %d，兵 %d)" % [f.inv.get("copper", 0), w.units.size()])
	run(w, 6.0)
	check(w.units.size() >= 1, "輸送帶供料，兵工廠出兵")
	# 熔爐的產出也能直接送進重型兵工廠
	var g := put_factory(w, "heavy_factory", Vector2i(20, 8))
	check(w.offer(g, "ingot", Vector2i(19, 8)) and w.offer(g, "copper", Vector2i(19, 8)), "重型兵工廠收合金和銅")
	var game := Game.new()
	game.defs = defs
	game.world = w
	game.selected = "conveyor"
	check(game._accepts_from_line(f) and game._accepts_from_line(g), "拖曳輸送帶碰到兵工廠會接上")
	game.free()


func test_level_3_integration() -> void:
	var w := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[2])
	check(w.error == "", "第 3 關建立成功：%s" % w.error)
	var spot: Vector2i = w.core.pos + Vector2i(-3, 1)
	check(w.place("factory", spot), "核心旁蓋兵工廠")
	w.finish_all_sites()
	var f := w.building_at(spot)
	check(not f.site, "工地完工")
	var start_flow := w.unit_flow_at(spot)
	var seen := {}
	var step_fn := func(seconds: float):
		for i in int(seconds / World.TICK):
			if f.inv.get("copper", 0) < 10 and w.resources.copper > 0:
				w.resources.copper -= 1
				w.offer(f, "copper", spot + Vector2i(-1, 0))
			w.step()
			for u in w.units:
				seen[u.id] = true
	step_fn.call(20.0)
	check(w.units.size() >= 3, "20 秒內出了好幾個兵 (%d)" % w.units.size())
	# 第 3 關要湊滿一隊才出發：還沒滿的時候都留在兵工廠旁邊
	var group: int = w.unit_group
	check(group > 1 and w.units.size() < group and w.waiting_units() == w.units.size(), "還沒湊滿 %d 個：全部在集結 (%d/%d)" % [group, w.waiting_units(), w.units.size()])
	var near_flow := INF
	for u in w.units:
		near_flow = minf(near_flow, w.unit_flow_at(Vector2i(u.pos.floor())))
	check(near_flow > start_flow - 4.0, "集結中的兵沒有離開兵工廠 (路徑距離 %.1f，起點 %.1f)" % [near_flow, start_flow])
	step_fn.call(float(defs.units.light.build_time) * group - 20.0 + 15.0)   # 湊滿一隊，再走一段路
	check(w.waiting_units() < group, "湊滿一隊就出發 (集結中 %d)" % w.waiting_units())
	# 地圖是雜訊產生的，通道會彎：不能假設兵一直往右，改看「離敵方核心的路徑距離」有沒有變近
	var best_flow := INF
	for u in w.units:
		best_flow = minf(best_flow, w.unit_flow_at(Vector2i(u.pos.floor())))
	check(best_flow < start_flow - 8.0, "最前面的兵離敵方核心近了一段路 (路徑距離 %.1f，起點 %.1f)" % [best_flow, start_flow])
	step_fn.call(40.0)
	var hurt := enemy_hurt(w)
	var died := seen.size() - w.units.size()
	check(hurt > 0 or died > 0, "兵種到了敵方基地：敵方建築受傷 %d 棟、陣亡 %d 個" % [hurt, died])
	check(w.state == "playing", "遊戲還在進行")


func enemy_hurt(w: World) -> int:
	var n := 0
	for b in w.buildings.values():
		if b.team == World.TEAM_ENEMY and b.hp < b.max_hp:
			n += 1
	return n


func test_enemy_core_reachable_for_all_seeds() -> void:
	for map_seed in range(1, 13):
		var w := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, map_seed, true, defs.levels[2])
		check(w.error == "", "種子 %d：%s" % [map_seed, w.error])
		if w.error != "":
			continue
		var home: Vector2i = w.core.pos + Vector2i(1, 1)
		check(w.unit_flow_at(home) < World.INF, "種子 %d：兵種從我方核心走得到敵方核心" % map_seed)


func test_validation() -> void:
	var cases := {
		"units.light.hp must be greater than 0": func(d): d.units.light.hp = 0.0,
		"units.light.cost must list at least one item": func(d): d.units.light.cost = {},
		"units.light.cost refers to an unknown item": func(d): d.units.light.cost = {"gold": 3.0},
		"Unknown field units.light.rage": func(d): d.units.light.rage = 3.0,
		"Missing field units.light.range": func(d): d.units.light.erase("range"),
		"units.heavy.color is not a valid color": func(d): d.units.heavy.color = "nope",
		"units must be a non-empty object": func(d): d.units = {},
		"buildings.factory.unit must name an entry of the units section": func(d): d.buildings.factory.unit = "tank",
		"Field buildings.factory.unit has the wrong type": func(d): d.buildings.factory.unit = 5,
		"Missing field buildings.factory.unit": func(d): d.buildings.factory.erase("unit"),
		"buildings.turret cannot be a unit factory": func(d): d.buildings.turret.unit = "light",
		"buildings.core cannot be a unit factory": func(d): d.buildings.core.unit = "light",
		"levels[2].enemy_base.core_hp must be a number greater than 0 and at most 100000": func(d): d.levels[2].enemy_base.core_hp = 200000.0,
		"rules.unit_cap must be a whole number from 1 to 200": func(d): d.rules.unit_cap = 0.0,
		"levels[2].unit_cap must be a whole number": func(d): d.levels[2].unit_cap = 2.5,
		"levels[2].unit_group must be a whole number from 1 to 200": func(d): d.levels[2].unit_group = 0.0,
		"rules.unit_group must be a whole number": func(d): d.rules.unit_group = 1.5,
		"levels[2].unit_group_wait must be a number of seconds above 0 and at most 600": func(d): d.levels[2].unit_group_wait = 0.0,
		"rules.unit_group_wait must be a number of seconds": func(d): d.rules.unit_group_wait = 900.0,
	}
	for expected in cases:
		var bad: Dictionary = defs.duplicate(true)
		cases[expected].call(bad)
		var err := Defs.validate(bad)
		check(err != "" and err.contains(expected), "%s -> %s" % [expected, err])
	var ok: Dictionary = defs.duplicate(true)
	ok.levels[2].unit_cap = 12.0
	check(Defs.validate(ok) == "", "關卡可以覆寫上限：%s" % Defs.validate(ok))
	check(World.new(ok, 64, 40, 1, false, ok.levels[2]).unit_cap == 12, "關卡的 unit_cap 生效")
	var no_units: Dictionary = defs.duplicate(true)
	no_units.erase("units")
	for type in ["factory", "heavy_factory"]:
		no_units.buildings.erase(type)
	for lv in no_units.levels:
		if lv.has("buildable"):
			lv.buildable = lv.buildable.filter(func(t): return t != "factory" and t != "heavy_factory")
	check(Defs.validate(no_units) == "", "沒有 units 的舊資料照樣通過：%s" % Defs.validate(no_units))
	check(Defs.validate(no_units, false) == "", "舊版驗證（strict = false）也通過")
	for type in ["factory", "heavy_factory"]:
		var fd: Dictionary = defs.buildings[type]
		check(fd.get("level_only", false) and fd.category == "crafting", "%s 是 level_only，在 Crafting 分類" % type)


func test_hover_text() -> void:
	var w := blank_world()
	var f := put_factory(w, "factory", Vector2i(5, 5))
	var g := Game.new()
	g.defs = defs
	g.world = w
	g.hover = Vector2i(5, 5)
	var t := g.hover_text()
	check(t.contains("Light Factory") and t.contains("Builds Light Unit") and t.contains("Copper 0/10") and t.contains("Waiting for resources") and t.contains("Units 0/30"), "兵工廠的說明：%s" % t)
	fill(w, f, "copper", 10)
	check(g.hover_text().contains("Copper 10/10"), "庫存會更新")
	var u := w.spawn_unit("heavy", Vector2(8.5, 8.5))
	u.hp = 100.0
	g.hover = Vector2i(8, 8)
	check(g.hover_text().begins_with("Heavy Unit  HP 100/%d" % int(defs.units.heavy.hp)), "兵種的說明：%s" % g.hover_text())
	var heavy_text := g.hover_text()
	# 集結中的兵種：說明寫出集結了幾個、要幾個
	w.unit_group = 3
	w.spawn_unit("light", Vector2(12.5, 8.5))
	g.hover = Vector2i(12, 8)
	var gather_text := g.hover_text()
	check(gather_text.begins_with("Light Unit") and gather_text.contains("Gathering (1/3)"), "集結中的說明：%s" % gather_text)
	# 全部玩家看得到的字都是英文
	var all_text: Array = [t, heavy_text, gather_text, defs.units.light.name, defs.units.heavy.name, defs.buildings.factory.desc, defs.buildings.heavy_factory.desc, defs.levels[2].description,
			w.factory_status(f), "Unit cap reached", "No free tile next to it"]
	for s in all_text:
		var ascii_only := true
		for i in s.length():
			if s.unicode_at(i) > 0x2014:
				ascii_only = false
		check(ascii_only, "沒有中文字：%s" % s.substr(0, 40))
	g.free()
