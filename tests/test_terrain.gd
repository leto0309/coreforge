extends SceneTree
## 第 3 關的雜訊地形測試：godot --headless --path . -s res://tests/test_terrain.gd
## 對應 level.terrain（像 Mindustry 的地圖產生）：岩壁、湖、一簇簇的礦、外圍岩石邊界、彎曲通道。

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")

var defs: Dictionary
var checks := 0
var failures := 0

const SEEDS := 12


func _initialize() -> void:
	defs = Defs.load_defs()
	var tests := [
		"test_only_level_3_uses_noise_terrain",
		"test_noise_helpers",
		"test_same_seed_same_map",
		"test_makeup_for_many_seeds",
		"test_everything_open_is_reachable",
		"test_ore_is_in_clusters_and_near_the_core",
		"test_ore_top_up_only_uses_ground",
		"test_spawn_zones_and_core_area",
		"test_terrain_options",
		"test_winding_carve",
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


func level3(map_seed: int, terrain_override: Dictionary = {}) -> World:
	var level: Dictionary = defs.levels[2].duplicate(true)
	for key in terrain_override:
		level.terrain[key] = terrain_override[key]
	return World.new(defs, World.DEFAULT_W, World.DEFAULT_H, map_seed, true, level)


func count(w: World, t: int) -> int:
	var n := 0
	for v in w.terrain:
		if v == t:
			n += 1
	return n


func test_only_level_3_uses_noise_terrain() -> void:
	check(defs.levels[2].has("terrain"), "第 3 關有 terrain 設定")
	check(not defs.levels[2].has("rock_count") and not defs.levels[2].has("ore_layout") and not defs.levels[2].has("water"), "第 3 關不再用圓形岩石、固定礦區和橢圓水域")
	check(not defs.levels[0].has("terrain") and not defs.levels[1].has("terrain"), "第 1、2 關不用雜訊地形（地圖和以前一樣）")
	check(Defs.validate(defs) == "", "正式定義檔通過驗證：%s" % Defs.validate(defs))


func test_noise_helpers() -> void:
	var w := World.new(defs, 30, 12, 1, false)
	var lo := 1.0
	var hi := 0.0
	for i in 400:
		var v := w._hash(i, i * 7 - 50, 3)
		lo = minf(lo, v)
		hi = maxf(hi, v)
		var n := w._vnoise(i * 0.37, i * 0.11 - 4.0, 5)
		check(n >= 0.0 and n <= 1.0, "平滑雜訊落在 0..1 (%.3f)" % n)
		var f := w._fbm(i * 0.21, i * 0.17, 9, 4)
		check(f >= 0.0 and f <= 1.0, "多層雜訊落在 0..1 (%.3f)" % f)
	check(lo < 0.1 and hi > 0.9, "雜湊亂數涵蓋整個 0..1 範圍 (%.2f..%.2f)" % [lo, hi])
	check(w._hash(4, 5, 6) == w._hash(4, 5, 6) and w._hash(4, 5, 6) != w._hash(5, 4, 6), "雜湊是固定的，而且 x、y 不能對調")
	# 平滑：相鄰兩個取樣點差很小（和白噪音不同）
	var smooth := true
	for i in 100:
		smooth = smooth and absf(w._vnoise(i * 0.05, 2.0, 1) - w._vnoise(i * 0.05 + 0.05, 2.0, 1)) < 0.2
	check(smooth, "雜訊是平滑的")
	var values := PackedFloat32Array([0.9, 0.1, 0.5, 0.3, 0.7, 0.2, 0.8, 0.4, 0.6, 0.0])
	check(absf(w._quantile(values, 0.5) - 0.5) < 0.001, "中位數是 0.5 (%.2f)" % w._quantile(values, 0.5))
	check(absf(w._quantile(values, 0.0)) < 0.001 and absf(w._quantile(values, 1.0) - 0.9) < 0.001, "比例 0 和 1 回傳最小與最大值")
	check(w._quantile(PackedFloat32Array(), 0.5) == 0.0, "空陣列不會出錯")


func test_same_seed_same_map() -> void:
	var a := level3(5)
	var b := level3(5)
	check(a.error == "" and b.error == "", "建立成功：%s %s" % [a.error, b.error])
	check(a.terrain == b.terrain, "同一個種子永遠是同一張圖")
	var c := level3(6)
	var diff := 0
	for i in a.terrain.size():
		if a.terrain[i] != c.terrain[i]:
			diff += 1
	check(diff > 200, "不同種子的地圖明顯不同 (%d 格不一樣)" % diff)
	var d := level3(World.DEFAULT_SEED)
	var e := level3(World.DEFAULT_SEED)
	check(d.terrain == e.terrain, "預設種子也固定（關卡沒寫 map_seed 時）")


func test_makeup_for_many_seeds() -> void:
	for map_seed in range(1, SEEDS + 1):
		var w := level3(map_seed)
		check(w.error == "", "種子 %d 可以建立：%s" % [map_seed, w.error])
		if w.error != "":
			continue
		var total := w.w * w.h
		var rock := float(count(w, World.T_ROCK)) / total
		check(rock >= 0.15 and rock <= 0.55, "種子 %d：岩石佔 %.0f%%（15–55%%）" % [map_seed, rock * 100.0])
		var water := count(w, World.T_WATER)
		check(water > 0 and water <= total * 0.15, "種子 %d：有湖，而且不超過 15%%（%d 格）" % [map_seed, water])
		check(count(w, World.T_COPPER) >= 25 and count(w, World.T_COAL) >= 12, "種子 %d：銅 %d 格、煤 %d 格" % [map_seed, count(w, World.T_COPPER), count(w, World.T_COAL)])
		# 最外圈大部分是岩石（不規則的邊界），不是一道直線也不是完全開放
		var ring := 0
		var ring_rock := 0
		for y in w.h:
			for x in w.w:
				if x == 0 or y == 0 or x == w.w - 1 or y == w.h - 1:
					ring += 1
					if w.get_terrain(Vector2i(x, y)) == World.T_ROCK:
						ring_rock += 1
		check(float(ring_rock) / ring >= 0.8, "種子 %d：外圈 %d%% 是岩石" % [map_seed, 100 * ring_rock / ring])
		check(w.enemy_cores.size() == 1 and w.core != null, "種子 %d：兩個核心都在" % map_seed)
		for s in w.spawns:
			check(w.flow_at(s) < World.INF, "種子 %d：出生點 %s 走得到我方核心" % [map_seed, s])
		check(w.unit_flow_at(w.core.pos + Vector2i(1, 1)) < World.INF, "種子 %d：兵種走得到敵方核心" % map_seed)


## 沒有看得到卻去不了的死角：每格空地和礦都「走得到」核心（不能涉水，和輸送帶、兵種、蟲子的規則一樣），
## 每格水都連著走得到的陸地（湖不會被岩石封死，也不會只隔著水看到一塊陸地）。
func test_everything_open_is_reachable() -> void:
	# 種子 47、80：以前敵方基地旁會留下被岩石圍住的空地、被湖隔開的外圍建築
	for map_seed in range(1, SEEDS + 1) + [47, 80]:
		var w := level3(map_seed)
		if w.error != "":
			check(false, "種子 %d：%s" % [map_seed, w.error])
			continue
		var home: Vector2i = w.core.pos + Vector2i(1, 1)
		var walk := {home: true}
		var queue: Array[Vector2i] = [home]
		var head := 0
		while head < queue.size():
			var c := queue[head]
			head += 1
			for dir in World.DIRS:
				var n := c + dir
				var t := w.get_terrain(n)
				if w.in_bounds(n) and not walk.has(n) and t != World.T_ROCK and t != World.T_WATER:
					walk[n] = true
					queue.append(n)
		var wet := {}
		var lakes: Array[Vector2i] = []
		for c in walk:
			for dir in World.DIRS:
				var n: Vector2i = c + dir
				if w.in_bounds(n) and not wet.has(n) and w.get_terrain(n) == World.T_WATER:
					wet[n] = true
					lakes.append(n)
		head = 0
		while head < lakes.size():
			var c := lakes[head]
			head += 1
			for dir in World.DIRS:
				var n := c + dir
				if w.in_bounds(n) and not wet.has(n) and w.get_terrain(n) == World.T_WATER:
					wet[n] = true
					lakes.append(n)
		var land := 0
		var water := 0
		for y in w.h:
			for x in w.w:
				var t := w.get_terrain(Vector2i(x, y))
				if t == World.T_WATER:
					water += 1
				elif t != World.T_ROCK:
					land += 1
		check(walk.size() == land, "種子 %d：%d 格空地和礦全部走得到核心（走得到 %d）" % [map_seed, land, walk.size()])
		check(wet.size() == water, "種子 %d：%d 格水全部連著走得到的陸地（連著 %d）" % [map_seed, water, wet.size()])


func test_ore_is_in_clusters_and_near_the_core() -> void:
	for map_seed in range(1, SEEDS + 1):
		var w := level3(map_seed)
		if w.error != "":
			check(false, "種子 %d：%s" % [map_seed, w.error])
			continue
		var home: Vector2i = w.core.pos + Vector2i(1, 1)
		var reach := w._bfs_field(home)
		var copper_near := 0
		var coal_near := 0
		var same := 0
		var ore := 0
		for y in w.h:
			for x in w.w:
				var c := Vector2i(x, y)
				var t := w.get_terrain(c)
				if t != World.T_COPPER and t != World.T_COAL:
					continue
				ore += 1
				for dir in World.DIRS:
					if w.get_terrain(c + dir) == t:
						same += 1
				var d := Vector2(c - home).length()
				if reach[y * w.w + x] < World.INF:
					if t == World.T_COPPER and d <= World.NOISE_COPPER_RANGE:
						copper_near += 1
					if t == World.T_COAL and d <= World.NOISE_COAL_RANGE:
						coal_near += 1
		check(copper_near >= World.NOISE_ORE_NEAR_COPPER, "種子 %d：核心附近走得到的銅 %d 格" % [map_seed, copper_near])
		check(coal_near >= World.NOISE_ORE_NEAR_COAL, "種子 %d：核心附近走得到的煤 %d 格" % [map_seed, coal_near])
		check(float(same) / maxf(ore, 1.0) >= 1.2, "種子 %d：礦是一簇一簇的（每格平均 %.1f 個同種鄰居）" % [map_seed, float(same) / maxf(ore, 1.0)])


## 礦太少時補礦：只把空地改成礦，不碰出生區、水、岩石和另一種礦。
func test_ore_top_up_only_uses_ground() -> void:
	for map_seed in range(1, SEEDS + 1):
		var lean := level3(map_seed, {"copper": 0.005, "coal": 0.005})   # 雜訊幾乎不放礦：一定要補
		var rich := level3(map_seed, {"copper": 0.005, "coal": 0.005, "water": 0.0})
		for w in [lean, rich]:
			if w.error != "":
				check(false, "種子 %d：%s" % [map_seed, w.error])
				continue
			var home: Vector2i = w.core.pos + Vector2i(1, 1)
			var copper := 0
			var coal := 0
			var zone_ore := 0
			for y in w.h:
				for x in w.w:
					var c := Vector2i(x, y)
					var t: int = w.get_terrain(c)
					var d := Vector2(c - home).length()
					if t == World.T_COPPER and d <= World.NOISE_COPPER_RANGE:
						copper += 1
					if t == World.T_COAL and d <= World.NOISE_COAL_RANGE:
						coal += 1
					if (t == World.T_COPPER or t == World.T_COAL) and w.in_spawn_zone(Vector2(x, y) + Vector2(0.5, 0.5)):
						zone_ore += 1
			check(copper >= World.NOISE_ORE_NEAR_COPPER and coal >= World.NOISE_ORE_NEAR_COAL, "種子 %d：補礦後核心附近銅 %d、煤 %d" % [map_seed, copper, coal])
			check(zone_ore == 0, "種子 %d：補的礦不在出生區裡 (%d 格)" % [map_seed, zone_ore])
		check(lean.error != "" or lean.terrain.has(World.T_WATER), "種子 %d：補礦沒有蓋掉所有的水" % map_seed)
	# 直接檢查：補礦只改空地。先記下地形，再對核心叫一次補礦，比較前後
	var w2 := level3(3)
	var before := w2.terrain.duplicate()
	var keep := Rect2i(w2.core.pos - Vector2i(5, 5), Vector2i(13, 13))
	w2._ensure_ore_near(w2.core.pos + Vector2i(1, 1), World.T_COAL, 9999, World.NOISE_COAL_RANGE, keep, 7)
	var changed := 0
	var wrong := 0
	for i in before.size():
		if before[i] != w2.terrain[i]:
			changed += 1
			if before[i] != World.T_GROUND or w2.terrain[i] != World.T_COAL:
				wrong += 1
	check(changed > 0 and wrong == 0, "補礦改了 %d 格，全部是空地變煤（改錯 %d 格）" % [changed, wrong])


func test_spawn_zones_and_core_area() -> void:
	for map_seed in range(1, SEEDS + 1):
		var w := level3(map_seed)
		if w.error != "":
			check(false, "種子 %d：%s" % [map_seed, w.error])
			continue
		var bad := 0
		for y in w.h:
			for x in w.w:
				var t := w.get_terrain(Vector2i(x, y))
				if (t == World.T_COPPER or t == World.T_COAL or t == World.T_WATER) and w.in_spawn_zone(Vector2(x, y) + Vector2(0.5, 0.5)):
					bad += 1
		check(bad == 0, "種子 %d：出生區裡沒有銅、煤或水 (%d 格)" % [map_seed, bad])
		var cs := int(defs.buildings.core.size)
		var dirty := 0
		for y in range(w.core.pos.y - 2, w.core.pos.y + cs + 2):
			for x in range(w.core.pos.x - 2, w.core.pos.x + cs + 2):
				if w.get_terrain(Vector2i(x, y)) != World.T_GROUND:
					dirty += 1
		check(dirty == 0, "種子 %d：核心周圍 2 格都是空地 (%d 格不是)" % [map_seed, dirty])
		# 起手要蓋東西的地方：核心左邊 3 格的兵工廠、右邊的鑽頭不會卡在岩石上
		check(w.can_place("factory", w.core.pos + Vector2i(-3, 1)) == "", "種子 %d：核心旁可以蓋兵工廠：%s" % [map_seed, w.can_place("factory", w.core.pos + Vector2i(-3, 1))])


func test_terrain_options() -> void:
	var no_water := level3(3, {"water": 0.0})
	check(no_water.error == "" and count(no_water, World.T_WATER) == 0, "water 0：沒有湖 (%s)" % no_water.error)
	var open := level3(3, {"rock": 0.0})
	var rock_open := float(count(open, World.T_ROCK)) / (open.w * open.h)
	check(open.error == "" and rock_open < 0.25, "rock 0：只剩外圍邊界 (%.0f%%)" % [rock_open * 100.0])
	var rocky := level3(3, {"rock": 0.5})
	var rock_heavy := float(count(rocky, World.T_ROCK)) / (rocky.w * rocky.h)
	check(rocky.error == "" and rock_heavy > rock_open + 0.15, "rock 0.5：岩石多很多 (%.0f%% 對 %.0f%%)" % [rock_heavy * 100.0, rock_open * 100.0])
	var rich := level3(3, {"copper": 0.15})
	var poor := level3(3, {"copper": 0.02})
	check(count(rich, World.T_COPPER) > count(poor, World.T_COPPER) * 2, "copper 比例越高銅越多 (%d 對 %d)" % [count(rich, World.T_COPPER), count(poor, World.T_COPPER)])
	var big := level3(3, {"scale": 24.0})
	var small := level3(3, {"scale": 6.0})
	check(big.error == "" and small.error == "", "scale 6 和 24 都建得起來")
	check(big.terrain != small.terrain, "scale 不同，地形不同")


func test_winding_carve() -> void:
	var w := World.new(defs, 40, 20, 1, false)
	w.terrain.fill(World.T_ROCK)
	w._carve_winding(Vector2i(3, 10), Vector2i(36, 10), 5)
	var seen := {Vector2i(3, 10): true}
	var queue: Array[Vector2i] = [Vector2i(3, 10)]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for dir in World.DIRS:
			var n := c + dir
			if w.in_bounds(n) and not seen.has(n) and w.get_terrain(n) != World.T_ROCK:
				seen[n] = true
				queue.append(n)
	check(seen.has(Vector2i(36, 10)), "全是岩石的地圖也挖得通")
	check(seen.size() < 40 * 20 * 0.5, "只挖一條通道，不是整張圖 (%d 格)" % seen.size())
	var rows := {}
	for c in seen:
		rows[c.y] = true
	check(rows.size() >= 3, "通道至少有 3 格寬或會彎 (%d 列)" % rows.size())
	# 一整道水牆：通道會涉水過去（只有非過不可才涉）
	var lake := World.new(defs, 40, 20, 1, false)
	for y in lake.h:
		lake.set_terrain(Vector2i(20, y), World.T_WATER)
	lake._carve_winding(Vector2i(3, 10), Vector2i(36, 10), 7)
	var ford := false
	for y in lake.h:
		if lake.get_terrain(Vector2i(20, y)) == World.T_GROUND:
			ford = true
	check(ford, "水牆上開出一個淺灘")
	check(lake._bfs_field(Vector2i(3, 10))[lake.idx(Vector2i(36, 10))] < World.INF, "涉水之後走得過去")
	var before := lake.terrain.duplicate()
	lake._carve_winding(Vector2i(-5, 3), Vector2i(10, 10), 1)
	check(lake.terrain == before, "起點在地圖外就什麼都不做")


func test_validation() -> void:
	check(Defs.validate(defs) == "", "正式設定通過")
	var cases := {
		"levels[2].terrain must be an object": func(d): d.levels[2].terrain = 5,
		"Unknown field levels[2].terrain.foo": func(d): d.levels[2].terrain.foo = 1.0,
		"levels[2].terrain.scale must be a number from 4.0 to 64.0": func(d): d.levels[2].terrain.scale = 2.0,
		"levels[2].terrain.scale must be a number": func(d): d.levels[2].terrain.scale = "big",
		"levels[2].terrain.rock must be a number from 0.0 to 0.6": func(d): d.levels[2].terrain.rock = 0.9,
		"levels[2].terrain.water must be a number from 0.0 to 0.3": func(d): d.levels[2].terrain.water = -0.1,
		"levels[2].terrain.copper must be a number from 0.005 to 0.3": func(d): d.levels[2].terrain.copper = 0.0,
		"levels[2].terrain.coal must be a number from 0.005 to 0.3": func(d): d.levels[2].terrain.coal = 2.0,
		"cannot be combined with rock_count or ore_layout": func(d): d.levels[2].rock_count = 30.0,
	}
	for expect in cases:
		var d := Defs.load_defs()
		cases[expect].call(d)
		var problem := Defs.validate(d)
		check(problem.contains(expect), "「%s」被擋下：%s" % [expect, problem])
	var ok := Defs.load_defs()
	ok.levels[2].terrain = {}
	check(Defs.validate(ok) == "", "terrain 可以全部用預設值")
	var defense := Defs.load_defs()
	defense.levels[0].terrain = {"rock": 0.2}
	check(Defs.validate(defense) == "", "防守關也可以用雜訊地形：%s" % Defs.validate(defense))
	var w := World.new(defense, World.DEFAULT_W, World.DEFAULT_H, 4, true, defense.levels[0])
	check(w.error == "" and count(w, World.T_COPPER) > 0 and count(w, World.T_COAL) > 0, "第 1 關改用雜訊地形也建得起來 (%s)" % w.error)
