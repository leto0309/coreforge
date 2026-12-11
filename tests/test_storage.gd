extends SceneTree
## 倉儲（Issue #23）測試：godot --headless --path . -s res://tests/test_storage.gd
## 倉庫（container）收物品、卸貨器（unloader）把選定的物品送給鄰居。驗收條件見 docs/acceptance.md 的 W1–W7。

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
		"test_container_fills_and_refuses",
		"test_container_fed_by_any_source",
		"test_container_does_not_push",
		"test_unloader_moves_chosen_item",
		"test_unloader_rate",
		"test_unloader_never_into_containers_or_from_core",
		"test_unloader_any_mode_round_robin",
		"test_unloader_sources_and_targets",
		"test_unloader_respects_target_rules",
		"test_build_order_independent",
		"test_teams_and_sites",
		"test_destroyed_container_loses_items",
		"test_cycle_and_levels",
		"test_validation",
		"test_no_water_into_storage",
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


## 30×12 的空白地圖（沒有無人機：放下就蓋好），玩家核心在 (26..28, 5..7)。
func blank_world() -> World:
	var w := World.new(defs, 30, 12, 1, false)
	w.place_core(Vector2i(26, 5))
	w.recompute_flow()
	w.wave_timer = 1.0e6
	w.resources.copper = 5000
	w.resources.ingot = 500
	return w


func run(w: World, seconds: float) -> void:
	for i in int(round(seconds / World.TICK)):
		w.step()


func put(w: World, type: String, c: Vector2i, rot: int = 0) -> World.Building:
	check(w.place(type, c, rot), "蓋 %s 於 %s：%s" % [type, c, w.can_place(type, c)])
	return w.building_at(c)


## 直接交給 b，n 個；回傳收下幾個（來源格沒有建築，當作玩家的）。
func fill(w: World, b: World.Building, item: String, n: int) -> int:
	var taken := 0
	for i in n:
		if w.offer(b, item, Vector2i(-1, -1)):
			taken += 1
	return taken


func cap() -> int:
	return int(defs.buildings.container.capacity)


# ---------------------------------------------------------------- W1 倉庫

func test_container_fills_and_refuses() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(10, 5))
	check(fill(w, box, "copper", cap() + 5) == cap(), "銅最多收 %d 個" % cap())
	check(fill(w, box, "coal", 7) == 7 and fill(w, box, "ingot", 3) == 3, "每種物品分開算：銅滿了照樣收煤和合金")
	# 輸送帶接上滿了的倉庫：貨卡在輸送帶上
	put(w, "conveyor", Vector2i(9, 5), 0)
	var belt := w.building_at(Vector2i(9, 5))
	belt.items.append({"item": "copper", "p": 1.0, "from": 2})
	run(w, 2.0)
	check(belt.items.size() == 1 and box.inv.copper == cap(), "倉庫滿了：銅卡在輸送帶上 (%d 個)" % belt.items.size())
	belt.items[0].item = "coal"
	run(w, 1.0)
	check(belt.items.is_empty() and box.inv.coal == 8, "換成煤就送得進去 (煤 %d)" % box.inv.get("coal", 0))


func test_container_fed_by_any_source() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(10, 5))
	# 鑽頭貼著倉庫：挖到的銅直接進倉庫
	w.set_terrain(Vector2i(10, 4), World.T_COPPER)
	put(w, "drill", Vector2i(10, 4))
	# 分流器貼著倉庫
	var router := put(w, "router", Vector2i(11, 5))
	check(fill(w, router, "coal", 1) == 1, "分流器收到煤")
	# 交叉器：從左邊進來，直走到右邊的倉庫
	var junction := put(w, "junction", Vector2i(9, 5))
	check(w.offer(junction, "ingot", Vector2i(8, 5)), "交叉器收到合金")
	run(w, float(defs.buildings.drill.time) * 2.0 + 0.5)
	check(box.inv.get("copper", 0) >= 1 and box.inv.get("coal", 0) == 1 and box.inv.get("ingot", 0) == 1,
			"鑽頭、分流器、交叉器都能送進倉庫 (%s)" % box.inv)


func test_container_does_not_push() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(10, 5))
	fill(w, box, "copper", 50)
	put(w, "conveyor", Vector2i(11, 5), 0)   # 從倉庫旁邊往外走的輸送帶
	var turret := put(w, "turret", Vector2i(10, 6))
	run(w, 3.0)
	check(box.inv.copper == 50 and w.building_at(Vector2i(11, 5)).items.is_empty() and turret.ammo == 0, "倉庫自己不往外送")


# ---------------------------------------------------------------- W2、W3 卸貨器

func test_unloader_moves_chosen_item() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(10, 5))
	fill(w, box, "copper", 20)
	fill(w, box, "coal", 20)
	var un := put(w, "unloader", Vector2i(11, 5))
	check(un.unload_item == "", "新的卸貨器是「任何」")
	un.unload_item = "coal"
	for x in range(12, 16):   # 輸送帶往右，把貨一直送走
		put(w, "conveyor", Vector2i(x, 5), 0)
	var end := put(w, "container", Vector2i(16, 5))
	run(w, 6.0)
	check(box.inv.copper == 20, "沒選的銅不動 (%d)" % box.inv.copper)
	check(box.inv.coal < 20 and end.inv.get("coal", 0) > 0 and end.inv.get("copper", 0) == 0,
			"選了煤：只送煤 (原本的倉庫剩 %d，另一頭收到 %d 煤、%d 銅)" % [box.inv.coal, end.inv.get("coal", 0), end.inv.get("copper", 0)])
	var moved: int = 20 - box.inv.coal
	var on_belts := 0
	for x in range(12, 16):
		on_belts += w.building_at(Vector2i(x, 5)).items.size()
	check(moved == end.inv.coal + on_belts, "取出的數量 = 送到的 + 還在路上的 (%d = %d + %d)" % [moved, end.inv.coal, on_belts])


func test_unloader_rate() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(24, 6))
	fill(w, box, "copper", 100)
	var un := put(w, "unloader", Vector2i(25, 6))   # 右邊就是核心：核心什麼都收，所以只受卸貨器的速度限制
	un.unload_item = "copper"
	var before: int = w.resources.copper
	run(w, 1.0)
	var per_second := int(w.resources.copper - before)
	var rate := int(defs.buildings.unloader.rate)
	check(per_second >= rate - 1 and per_second <= rate, "每秒 %d 個左右 (%d)" % [rate, per_second])
	run(w, 2.0)
	var three := int(w.resources.copper - before)
	check(three >= rate * 3 - 1 and three <= rate * 3, "連續 3 秒剛好約 %d 個（零頭不會丟掉）(%d)" % [rate * 3, three])


func test_unloader_never_into_containers_or_from_core() -> void:
	var w := blank_world()
	var a := put(w, "container", Vector2i(10, 5))
	var b := put(w, "container", Vector2i(12, 5))
	fill(w, a, "copper", 30)
	put(w, "unloader", Vector2i(11, 5))
	run(w, 3.0)
	check(a.inv.copper == 30 and b.inv.get("copper", 0) == 0, "不會從一個倉庫搬到另一個倉庫")
	# 卸貨器貼著核心和一條輸送帶，旁邊沒有倉庫：核心的銅不會被取出（#23 的決定）
	var w2 := blank_world()
	put(w2, "unloader", Vector2i(25, 6))
	put(w2, "conveyor", Vector2i(25, 7), 1)
	var copper: int = w2.resources.copper
	run(w2, 3.0)
	check(w2.resources.copper == copper and w2.building_at(Vector2i(25, 7)).items.is_empty(), "不從核心拿")


func test_unloader_any_mode_round_robin() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(24, 6))
	fill(w, box, "copper", 5)
	fill(w, box, "coal", 5)
	fill(w, box, "ingot", 5)
	put(w, "unloader", Vector2i(25, 6))
	var start: Dictionary = w.resources.duplicate()
	var moved := 0
	for i in 300:   # 有上限：卸貨器壞掉時測試會失敗，不會卡住
		w.step()
		moved = 15 - (box.inv.copper + box.inv.coal + box.inv.ingot)
		if moved >= 9:
			break
	check(box.inv.copper == 2 and box.inv.coal == 2 and box.inv.ingot == 2, "「任何」輪流取三種物品 (%s)" % box.inv)
	check(w.resources.coal - start.coal == 3 and w.resources.ingot - start.ingot == 3, "核心收到每種 3 個")
	# 跳過倉庫沒有的物品：只剩煤也照樣送
	var w2 := blank_world()
	var only := put(w2, "container", Vector2i(24, 6))
	fill(w2, only, "coal", 6)
	put(w2, "unloader", Vector2i(25, 6))
	run(w2, 1.0)
	check(only.inv.coal == 0, "只有煤：煤照樣送完 (剩 %d)" % only.inv.coal)
	# 跳過下游收不下的物品：下游是只收煤的發電機，倉庫有銅也有煤
	var w3 := blank_world()
	var mix := put(w3, "container", Vector2i(10, 5))
	fill(w3, mix, "copper", 10)
	fill(w3, mix, "coal", 4)
	put(w3, "unloader", Vector2i(11, 5))
	var gen := put(w3, "generator", Vector2i(12, 5))
	run(w3, 1.0)
	check(mix.inv.copper == 10 and mix.inv.coal == 0 and gen.inv.get("coal", 0) + (1 if gen.burning else 0) >= 3,
			"銅送不出去就跳過，煤照樣送 (倉庫 %s，發電機 %s)" % [mix.inv, gen.inv])


func test_unloader_sources_and_targets() -> void:
	# 兩個倉庫：從存量多的那個拿
	var w := blank_world()
	var a := put(w, "container", Vector2i(24, 5))
	var b := put(w, "container", Vector2i(25, 4))
	fill(w, a, "copper", 4)    # 先掃到的 a 比較少：一定要比較存量，不是拿第一個
	fill(w, b, "copper", 10)
	var un := put(w, "unloader", Vector2i(25, 5))   # 左邊 a、上面 b、右邊核心
	un.unload_item = "copper"
	var start: int = w.resources.copper
	for i in 300:
		if w.resources.copper - start >= 6:
			break
		w.step()
	check(a.inv.copper == 4 and b.inv.copper == 4, "先從多的拿，拿到一樣多 (%d, %d)" % [a.inv.copper, b.inv.copper])
	# 額度最多存 1 個：卸貨器空等很久之後，也不會一下子送一大堆
	var w3 := blank_world()
	var idle := put(w3, "unloader", Vector2i(25, 6))
	idle.unload_item = "copper"
	run(w3, 3.0)   # 旁邊沒有倉庫：空等 3 秒
	var late := put(w3, "container", Vector2i(24, 6))
	fill(w3, late, "copper", 100)
	var before: int = w3.resources.copper
	run(w3, 1.0)
	var burst := int(w3.resources.copper - before)
	check(burst <= int(defs.buildings.unloader.rate) + 1, "空等之後第一秒最多多 1 個（存著的額度）：不超過 %d 個 (%d)" % [int(defs.buildings.unloader.rate) + 1, burst])
	# 兩個下游：輪流送
	var w2 := blank_world()
	var box := put(w2, "container", Vector2i(10, 5))
	fill(w2, box, "copper", 40)
	put(w2, "unloader", Vector2i(11, 5)).unload_item = "copper"
	var t1 := put(w2, "turret", Vector2i(12, 5))
	var t2 := put(w2, "turret", Vector2i(11, 4))
	run(w2, 0.5)
	check(t1.ammo > 0 and t2.ammo > 0 and absi(t1.ammo - t2.ammo) <= int(defs.buildings.turret.ammo.copper), "兩座砲塔輪流裝彈 (%d, %d)" % [t1.ammo, t2.ammo])


func test_unloader_respects_target_rules() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(10, 5))
	fill(w, box, "copper", 20)
	put(w, "unloader", Vector2i(11, 5)).unload_item = "copper"
	put(w, "conveyor", Vector2i(12, 5), 2)   # 輸送帶朝卸貨器（往左）：前方不收貨
	var smelter := put(w, "smelter", Vector2i(11, 6))
	run(w, 2.0)
	check(w.building_at(Vector2i(12, 5)).items.is_empty(), "輸送帶不從前方收貨")
	check(smelter.inv.get("copper", 0) == World.BUFFER_CAP or smelter.out.size() > 0 or smelter.progress > 0.0, "熔爐照它的規則收銅 (%s)" % smelter.inv)
	check(box.inv.copper == 20 - smelter.inv.get("copper", 0) - _used_by_smelter(smelter), "取出的都進了熔爐")


func _used_by_smelter(s: World.Building) -> int:
	return 0 if s.progress <= 0.0 and s.out.is_empty() else int(defs.buildings.smelter.input.get("copper", 0))


# ---------------------------------------------------------------- W4

## 同一個佈局用兩種建造順序蓋好，每一步的狀態都要一樣。
func test_build_order_independent() -> void:
	var layout := [
		["container", Vector2i(8, 5), 0], ["container", Vector2i(10, 4), 0],
		["unloader", Vector2i(9, 5), 0], ["unloader", Vector2i(10, 5), 0],
		["conveyor", Vector2i(9, 6), 1], ["conveyor", Vector2i(9, 7), 0], ["conveyor", Vector2i(10, 7), 0], ["conveyor", Vector2i(11, 7), 3],
		["conveyor", Vector2i(11, 6), 3], ["conveyor", Vector2i(11, 5), 0], ["turret", Vector2i(12, 5), 0], ["turret", Vector2i(10, 6), 0],
	]
	var worlds: Array = []
	for order in [layout, _reversed(layout)]:
		var w := blank_world()
		for e in order:
			put(w, e[0], e[1], e[2])
		fill(w, w.building_at(Vector2i(8, 5)), "copper", 60)
		fill(w, w.building_at(Vector2i(10, 4)), "copper", 30)
		w.building_at(Vector2i(10, 5)).unload_item = "copper"
		worlds.append(w)
	var same := true
	for i in 300:
		for w in worlds:
			w.step()
		if _signature(worlds[0]) != _signature(worlds[1]):
			same = false
			check(false, "第 %d 步不一樣：\n%s\n%s" % [i, _signature(worlds[0]), _signature(worlds[1])])
			break
	check(same, "兩種建造順序，300 步每一步都一樣")
	check(worlds[0].building_at(Vector2i(12, 5)).ammo > 0, "砲塔真的拿到彈藥")


func _reversed(a: Array) -> Array:
	var r := a.duplicate()
	r.reverse()
	return r


func _signature(w: World) -> String:
	var parts: Array = []
	for b in w.ordered_buildings():
		parts.append("%s%s inv%s items%d ammo%d" % [b.type, b.pos, b.inv, b.items.size(), b.ammo])
	return " | ".join(parts)


func test_teams_and_sites() -> void:
	# 來源：敵方的倉庫比玩家的多，也不從它拿
	var w := blank_world()
	var enemy_box := w.add_enemy_building("container", Vector2i(10, 4))
	enemy_box.inv["copper"] = 30
	var box := put(w, "container", Vector2i(10, 6))
	fill(w, box, "copper", 20)
	put(w, "unloader", Vector2i(10, 5)).unload_item = "copper"
	put(w, "conveyor", Vector2i(9, 5), 2)   # 下游：往左走的輸送帶
	run(w, 2.0)
	check(enemy_box.inv.copper == 30 and box.inv.copper < 20, "不從敵方的倉庫拿，只拿自己的 (敵方 %d，自己 %d)" % [enemy_box.inv.copper, box.inv.copper])
	check(not w.offer(enemy_box, "copper", Vector2i(-1, -1)), "敵方倉庫不收玩家的貨")
	# 下游：唯一的鄰居是有空間的敵方建築（敵方的倉庫不算下游，所以用敵方輸送帶），不會送過去
	var w1 := blank_world()
	var mine := put(w1, "container", Vector2i(10, 5))
	fill(w1, mine, "copper", 20)
	put(w1, "unloader", Vector2i(11, 5)).unload_item = "copper"
	var enemy_belt := w1.add_enemy_building("conveyor", Vector2i(12, 5))
	run(w1, 1.0)
	check(mine.inv.copper == 20 and enemy_belt.items.is_empty(), "不送給敵方建築 (倉庫 %d，敵方輸送帶 %d 個)" % [mine.inv.copper, enemy_belt.items.size()])
	# 工地（第 2 關，有無人機）：三種情況分開測，無人機飛遠，工地不會途中完工
	check(_site_case("container") == 20, "倉庫是工地：不取貨")
	check(_site_case("turret") == 20, "下游是工地：不出貨")
	check(_site_case("unloader") == 20, "卸貨器是工地：不運作")
	check(_site_case("") < 20, "對照組：全部蓋好就會卸貨")


## 第 2 關：倉庫（20 銅）、卸貨器、砲塔排成一列，site_type 那一棟留在工地，其他蓋好；跑 1 秒，回傳倉庫剩的銅。
func _site_case(site_type: String) -> int:
	var w := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[1])
	w.wave_timer = 1.0e6
	w.resources.copper = 5000
	w.resources.ingot = 500
	var row := Vector2i(-1, -1)
	var home: Vector2i = w.core.pos
	for y in range(home.y - 6, home.y + 9):
		for x in range(home.x - 8, home.x + 8):
			var ok := true
			for dx in 3:
				ok = ok and w.can_place("wall", Vector2i(x + dx, y)) == ""
			if ok and row.x < 0:
				row = Vector2i(x, y)
	var layout := [["container", row], ["unloader", row + Vector2i(1, 0)], ["turret", row + Vector2i(2, 0)]]
	for e in layout:
		if e[0] != site_type:
			w.place(e[0], e[1])
	w.finish_all_sites()
	for e in layout:
		if e[0] == site_type:
			w.place(e[0], e[1])
	w.drone_pos = Vector2(home) + Vector2(1.5, 1.5)
	w.drone_range = 0.5   # 工地都在範圍外：不會途中完工
	var box := w.building_at(row)
	box.inv["copper"] = 20
	w.building_at(row + Vector2i(1, 0)).unload_item = "copper"
	check(site_type == "" or w.building_at(layout.filter(func(e): return e[0] == site_type)[0][1]).site, "%s 是工地" % site_type)
	run(w, 1.0)
	return box.inv.copper


func test_destroyed_container_loses_items() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(10, 5))
	fill(w, box, "copper", 40)
	w.damage_building(box, box.max_hp)
	check(w.building_at(Vector2i(10, 5)) == null, "倉庫被打爆")
	var again := put(w, "container", Vector2i(10, 5))
	check(again.inv.get("copper", 0) == 0, "重蓋的倉庫是空的：裡面的東西沒了")
	fill(w, again, "copper", 10)
	var copper: int = w.resources.copper
	check(w.demolish(Vector2i(10, 5)), "拆掉")
	check(w.resources.copper - copper == int(floor(float(defs.buildings.container.cost.copper) * w.refund_ratio)), "拆除只退建築的錢，不退裡面的東西")


# ---------------------------------------------------------------- W6、W7

func test_cycle_and_levels() -> void:
	var w := blank_world()
	var un := put(w, "unloader", Vector2i(10, 5))
	var seen: Array = []
	for i in 5:
		seen.append(w.cycle_unloader(un))
	check(seen == ["copper", "coal", "ingot", "", "copper"], "Copper → Coal → Alloy → Any → Copper (%s)" % [seen])
	for i in 3:
		var lw := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[i])
		var types := Defs.buildable_types(defs, lw.level)
		var expect := i > 0
		check(types.has("container") == expect and types.has("unloader") == expect, "第 %d 關%s倉儲" % [i + 1, "有" if expect else "沒有"])
	for type in ["container", "unloader"]:
		var d: Dictionary = defs.buildings[type]
		check(d.category == "transport" and d.get("level_only", false), "%s 在 Transport 分類、level_only" % type)
		for s in [d.name, d.desc]:
			var ascii_only := true
			for k in s.length():
				if s.unicode_at(k) > 0x2014:
					ascii_only = false
			check(ascii_only, "英文：%s" % s.substr(0, 40))


func test_validation() -> void:
	var cases := {
		"buildings.container.capacity must be a whole number from 1 to 10000": func(d): d.buildings.container.capacity = 0.0,
		"buildings.container.capacity must be a whole number": func(d): d.buildings.container.capacity = 2.5,
		"buildings.unloader.rate must be greater than 0": func(d): d.buildings.unloader.rate = 0.0,
		"Missing field buildings.unloader.rate": func(d): d.buildings.unloader.erase("rate"),
		"Missing field buildings.container.capacity": func(d): d.buildings.container.erase("capacity"),
	}
	for expected in cases:
		var bad: Dictionary = defs.duplicate(true)
		cases[expected].call(bad)
		var err := Defs.validate(bad)
		check(err.contains(expected), "%s -> %s" % [expected, err])
	var old: Dictionary = defs.duplicate(true)   # 沒有倉儲的舊資料照樣通過
	old.buildings.erase("container")
	old.buildings.erase("unloader")
	for lv in old.levels:
		if lv.has("buildable"):
			lv.buildable = lv.buildable.filter(func(t): return t != "container" and t != "unloader")
	check(Defs.validate(old) == "", "沒有倉儲的舊資料通過：%s" % Defs.validate(old))


## 倉庫和交叉器的 capacity 是物品，不是水：幫浦、儲水槽、水管都不會把水灌進去。
func test_no_water_into_storage() -> void:
	var w := blank_world()
	var box := put(w, "container", Vector2i(10, 5))
	var junction := put(w, "junction", Vector2i(14, 5))
	check(w.water_room(box, Vector2i(9, 5)) == 0.0 and w.water_room(junction, Vector2i(13, 5)) == 0.0, "倉庫、交叉器不收水")
	check(not w.accepts_water(box) and not w.accepts_water(junction), "拖曳水管不會接上倉庫和交叉器")
	w.set_terrain(Vector2i(10, 4), World.T_WATER)
	put(w, "pump", Vector2i(10, 4))             # 幫浦在倉庫上面
	var tank := put(w, "tank", Vector2i(11, 5))  # 儲水槽在倉庫右邊
	tank.water = 20.0
	var pipe := put(w, "pipe", Vector2i(9, 5), 0)   # 水管指向倉庫
	pipe.water = 5.0
	var pipe2 := put(w, "pipe", Vector2i(13, 5), 0)   # 水管指向交叉器
	pipe2.water = 5.0
	run(w, 2.0)
	check(box.water == 0.0 and junction.water == 0.0, "一滴水都沒進去 (倉庫 %.2f，交叉器 %.2f)" % [box.water, junction.water])
	check(is_equal_approx(pipe.water, 5.0) and is_equal_approx(pipe2.water, 5.0), "水留在水管裡")
