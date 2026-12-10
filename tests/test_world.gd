extends SceneTree
## 模擬層自動測試：godot --headless --path . -s res://tests/test_world.gd

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")

var defs: Dictionary
var checks := 0
var failures := 0


func _initialize() -> void:
	defs = Defs.load_defs()
	var tests := [
		"test_map_generation",
		"test_placement_rules",
		"test_refund_ratio",
		"test_junction_crossing",
		"test_junction_blocked_lane",
		"test_junction_never_turns",
		"test_junction_delay_and_capacity",
		"test_junction_chain",
		"test_junction_build_order",
		"test_junction_validation",
		"test_drone_build_range",
		"test_drone_blocks_rotate_swap_demolish",
		"test_drone_movement",
		"test_spawn_zone",
		"test_spawn_zone_drone",
		"test_generator_fuel",
		"test_power_auto_links",
		"test_power_grids_and_satisfaction",
		"test_power_order_independent",
		"test_spark_tower",
		"test_mender",
		"test_power_level_and_validation",
		"test_drone_validation",
		"test_site_builds_in_time",
		"test_site_queue_and_range",
		"test_site_does_nothing",
		"test_site_cancel_swap_destroy",
		"test_site_instant_without_drone",
		"test_building_site_cleared",
		"test_site_keeps_damage",
		"test_junction_chain_mirror",
		"test_junction_direct_feeds",
		"test_junction_to_router_mirror",
		"test_spawn_interval_not_rounded",
		"test_no_build_on_enemies",
		"test_drill_conveyor_to_core",
		"test_conveyor_backflow_and_spacing",
		"test_smelter",
		"test_router_distribution",
		"test_flow_field_detour",
		"test_enemy_attacks_blocking_wall",
		"test_enemy_damages_core_and_defeat",
		"test_turret_needs_ammo",
		"test_cannon_splash",
		"test_waves_and_victory",
		"test_no_victory_between_spawns",
		"test_dead_enemy_cannot_hit_core",
		"test_early_wave_keeps_spawn_interval",
		"test_conveyor_independent_of_build_order",
		"test_place_core_bounds",
		"test_no_rotation_after_game_over",
		"test_long_detour_vs_wall",
		"test_building_cost_scales_with_hp",
		"test_thicker_wall_longer_detour",
		"test_near_solid_cost",
		"test_flow_independent_of_build_order",
		"test_float_costs_keep_paths",
		"test_min_range_hits_blockers",
		"test_sealed_mixed_line_breaks_cheapest",
		"test_defs_validation",
		"test_router_holds_item_one_tick",
		"test_wave_after_last_spawn_keeps_interval",
		"test_wave_after_idle_spawns_immediately",
		"test_merge_independent_of_build_order",
		"test_merge_alternates_sources",
		"test_ammo_delivery_independent_of_build_order",
		"test_small_map_generation",
		"test_three_way_merge_is_fair",
		"test_spawn_interval_exact_ticks",
		"test_turret_reload_exact_ticks",
		"test_smelter_batch_respects_buffer",
		"test_ammo_from_later_building_still_in_time",
		"test_quantity_validation",
		"test_core_too_big_reports_error",
		"test_conveyor_shape",
		"test_items_remember_entry",
		"test_turret_barrels_alternate",
		"test_empty_ammo_rejected",
		"test_shot_records_aim",
		"test_router_replaces_conveyor",
		"test_conveyor_replaces_router",
		"test_swap_refused_without_resources",
		"test_only_router_conveyor_swap",
		"test_ore_layout_from_defs",
		"test_ore_layout_validation",
		"test_default_ore_away_from_core",
		"test_drill_line_cycle",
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


## 20×12 的空白地圖，核心在 (15..17, 5..7)。
func blank_world() -> World:
	var wd := World.new(defs, 20, 12, 1, false)
	wd.place_core(Vector2i(15, 5))
	wd.recompute_flow()
	wd.wave_timer = 1.0e6   # 測試中不自動出怪
	return wd


func run(wd: World, seconds: float) -> void:
	for i in int(seconds / World.TICK):
		wd.step()


func test_map_generation() -> void:
	var a := World.new(defs)
	var b := World.new(defs)
	check(a.core != null, "核心存在")
	check(a.terrain == b.terrain, "同一個種子產生相同地圖")
	check(a.spawns.size() == 3, "三個出生點")
	for s in a.spawns:
		check(a.flow_at(s) < World.INF, "出生點 %s 可以走到核心" % s)
	var copper := 0
	var coal := 0
	for t in a.terrain:
		copper += int(t == World.T_COPPER)
		coal += int(t == World.T_COAL)
	check(copper > 20 and coal > 10, "地圖有銅礦與煤礦 (%d, %d)" % [copper, coal])


func test_placement_rules() -> void:
	var wd := blank_world()
	wd.set_terrain(Vector2i(2, 2), World.T_ROCK)
	wd.set_terrain(Vector2i(3, 3), World.T_COPPER)
	check(wd.can_place("wall", Vector2i(2, 2)) == "Cannot build on rock", "岩石拒絕")
	check(wd.can_place("drill", Vector2i(4, 4)) == "Drills must be placed on ore", "鑽頭不在礦上拒絕")
	check(wd.can_place("wall", Vector2i(-1, 0)) == "Outside the map", "超出地圖拒絕")
	check(wd.can_place("core", Vector2i(4, 4)) == "This cannot be built", "核心不能由玩家建造")
	var copper0: int = wd.resources.copper
	check(wd.place("drill", Vector2i(3, 3)), "鑽頭放在礦上成功")
	check(wd.resources.copper == copper0 - 10, "扣除鑽頭費用")
	check(wd.can_place("wall", Vector2i(3, 3)) == "This tile is already occupied", "已占用拒絕")
	check(wd.demolish(Vector2i(3, 3)), "可以拆除")
	check(wd.resources.copper == copper0 - 10 + floori(10 * wd.refund_ratio), "拆除依比例退費 (%d)" % wd.resources.copper)
	check(not wd.demolish(Vector2i(16, 6)), "核心不能拆")
	wd.resources.copper = 0
	check(wd.can_place("wall", Vector2i(5, 5)) == "Not enough resources", "資源不足拒絕")
	wd.resources.copper = 5
	check(wd.place("conveyor", Vector2i(5, 5), 0), "放置輸送帶")
	var copper1: int = wd.resources.copper
	check(wd.place("conveyor", Vector2i(5, 5), 2), "對輸送帶再放輸送帶 = 改方向")
	check(wd.building_at(Vector2i(5, 5)).rot == 2 and wd.resources.copper == copper1, "改方向免費")


func test_drill_conveyor_to_core() -> void:
	var wd := blank_world()
	wd.set_terrain(Vector2i(5, 6), World.T_COPPER)
	check(wd.place("drill", Vector2i(5, 6)), "放鑽頭")
	for x in range(6, 15):
		check(wd.place("conveyor", Vector2i(x, 6), 0), "放輸送帶 %d" % x)
	var before: int = wd.resources.copper
	# 每個物品的週期取「鑽取」和「輸送帶入口間距」較慢的一方，都換成整數 tick。
	# 觀察至少 30 秒（太慢時拉長到 5 個週期 + 路程 + 1 秒），下限依實際觀察時間推算，至少 5 個。
	var t := float(defs.buildings.drill.time)
	var speed := float(defs.buildings.conveyor.speed)
	var cycle := cycle_secs(t, speed)
	var travel := 9.0 / speed
	var secs := maxf(30.0, 5.0 * cycle + travel + 1.0)
	run(wd, secs)
	var gained: int = wd.resources.copper - before
	var low := int(floorf((secs - travel - 1.0) / cycle + 1.0e-6))
	var high := int(ceil(secs / t))
	check(low >= 5, "觀察時間夠送到至少 5 個 (%d)" % low)
	check(gained >= low and gained <= high, "%.1f 秒內銅送進核心 (+%d，預期 %d..%d)" % [secs, gained, low, high])


## 一條「鑽頭 → 輸送帶」產線每個物品最少要幾秒：鑽取週期和輸送帶入口間距取較慢的一方（整數 tick）。
func cycle_secs(drill_t: float, speed: float) -> float:
	var drill_ticks := ceili(drill_t / World.TICK - 1.0e-6)
	var gap_ticks := ceili(World.CONVEYOR_SPACING / speed / World.TICK - 1.0e-6) + 1
	return maxi(drill_ticks, gap_ticks) * World.TICK


func test_drill_line_cycle() -> void:
	# 審查指出的兩組合法設定：6 秒鑽取 + 帶速 5、0.5 秒鑽取 + 帶速 0.5
	for pair in [[6.0, 5.0], [0.5, 0.5]]:
		var d := defs.duplicate(true)
		d.buildings.drill.time = pair[0]
		d.buildings.conveyor.speed = pair[1]
		var wd := World.new(d, 20, 12, 1, false)
		wd.resources.copper = 1000
		wd.wave_timer = 1.0e6   # 不自動出怪
		wd.place_core(Vector2i(15, 5))
		wd.recompute_flow()
		wd.set_terrain(Vector2i(5, 6), World.T_COPPER)
		wd.place("drill", Vector2i(5, 6))
		for x in range(6, 15):
			wd.place("conveyor", Vector2i(x, 6), 0)
		var before: int = wd.resources.copper
		var cycle := cycle_secs(float(pair[0]), float(pair[1]))
		var travel: float = 9.0 / float(pair[1])
		var secs := maxf(30.0, 5.0 * cycle + travel + 1.0)
		run(wd, secs)
		var gained: int = wd.resources.copper - before
		var low := int(floorf((secs - travel - 1.0) / cycle + 1.0e-6))
		check(low >= 5 and gained >= low, "drill %.1fs belt %.1f: +%d in %.1f s (expected at least %d)" % [pair[0], pair[1], gained, secs, low])


func test_conveyor_backflow_and_spacing() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(5, 5), 0)
	var b := wd.building_at(Vector2i(5, 5))
	check(not wd.offer(b, "copper", Vector2i(6, 5)), "不接受從前方來的物品")
	check(wd.offer(b, "copper", Vector2i(4, 5)), "接受從後方來的物品")
	check(not wd.offer(b, "copper", Vector2i(4, 5)), "入口太擠時拒絕（間距）")
	for i in 60:
		wd.offer(b, "copper", Vector2i(4, 5))
		wd.step()
	check(b.items.size() == World.CONVEYOR_CAP, "前方被擋住時塞滿到上限 (%d)" % b.items.size())
	for i in range(1, b.items.size()):
		check(b.items[i - 1].p - b.items[i].p >= World.CONVEYOR_SPACING - 0.001, "物品不重疊")


func test_smelter() -> void:
	var wd := blank_world()
	check(wd.place("smelter", Vector2i(14, 6)), "熔爐放在核心旁")
	var s := wd.building_at(Vector2i(14, 6))
	for i in 3:
		check(wd.offer(s, "copper", Vector2i(13, 6)), "熔爐收銅")
	check(not wd.offer(s, "ingot", Vector2i(13, 6)), "熔爐不收合金")
	run(wd, 5.0)
	check(wd.resources.ingot == 0, "只有銅時不產出")
	for i in 3:
		wd.offer(s, "coal", Vector2i(13, 6))
	run(wd, 8.0)
	check(wd.resources.ingot == 3, "3 銅 + 3 煤 → 3 合金送進核心 (%d)" % wd.resources.ingot)


func test_router_distribution() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(4, 5), 2)   # 來源格放一條「本來能收貨」的輸送帶（朝左，背對分流器）
	wd.place("router", Vector2i(5, 5))
	wd.place("conveyor", Vector2i(6, 5), 0)
	wd.place("conveyor", Vector2i(5, 6), 1)
	wd.place("conveyor", Vector2i(5, 4), 3)
	var router := wd.building_at(Vector2i(5, 5))
	var exits := [Vector2i(6, 5), Vector2i(5, 6), Vector2i(5, 4)]
	var order: Array = []
	for n in 6:
		check(wd.offer(router, "copper", Vector2i(4, 5)), "分流器收貨 %d" % n)
		var before: Array = exits.map(func(c): return wd.building_at(c).items.size())
		for t in 5:   # 讓出口輸送帶的入口淨空
			wd.step()
		for k in exits.size():
			if wd.building_at(exits[k]).items.size() > before[k]:
				order.append(k)
	check(order == [0, 1, 2, 0, 1, 2], "六件貨依序輪流送往三個出口 %s" % [order])
	check(wd.building_at(Vector2i(4, 5)).items.is_empty(), "不會送回來源格")


func test_flow_field_detour() -> void:
	var wd := blank_world()
	var open_cost := wd.flow_at(Vector2i(0, 6))
	check(open_cost < World.INF, "空地可以走到核心")
	wd.resources.copper = 10000
	for y in range(0, 12):
		if y != 2:
			wd.place("wall", Vector2i(10, y))
	wd.recompute_flow()
	var gap_cost := wd.flow_at(Vector2i(0, 6))
	var wall_extra := wd.building_path_cost(wd.building_at(Vector2i(10, 0)))
	check(gap_cost > open_cost and gap_cost < open_cost + wall_extra, "有缺口時繞路 (%.0f→%.0f)" % [open_cost, gap_cost])
	wd.place("wall", Vector2i(10, 2))
	wd.step()   # step 會因 flow_dirty 自動重算
	var blocked_cost := wd.flow_at(Vector2i(0, 6))
	check(blocked_cost < World.INF and blocked_cost >= open_cost + wall_extra, "完全封死時改為穿牆路徑 (%.0f)" % blocked_cost)


func test_enemy_attacks_blocking_wall() -> void:
	var wd := blank_world()
	wd.resources.copper = 10000
	for y in range(0, 12):
		wd.place("wall", Vector2i(10, y))
	var e := wd.spawn_enemy("crawler", Vector2(8.5, 6.5))
	run(wd, 6.0)
	var damaged := false
	for y in range(0, 12):
		var b := wd.building_at(Vector2i(10, y))
		if b == null or b.hp < b.max_hp:
			damaged = true
	check(damaged, "被擋住的敵人會攻擊牆")
	check(e.pos.x < 10.0, "敵人沒有穿牆")


func test_enemy_damages_core_and_defeat() -> void:
	var wd := blank_world()
	wd.spawn_enemy("brute", Vector2(13.5, 6.5))
	run(wd, 3.0)
	check(wd.core.hp < wd.core.max_hp, "敵人攻擊核心")
	wd.core.hp = 1.0
	run(wd, 1.0)
	check(wd.state == "lost", "核心歸零即失敗")
	var t := wd.time
	wd.step()
	check(wd.time == t, "失敗後模擬停止")
	check(wd.can_place("wall", Vector2i(2, 2)) == "The game is over", "失敗後不能建造")


func test_turret_needs_ammo() -> void:
	var wd := blank_world()
	wd.place("turret", Vector2i(5, 6))
	var t := wd.building_at(Vector2i(5, 6))
	var e := wd.spawn_enemy("crawler", Vector2(8.5, 6.5))
	e.speed = 0.0
	var far := wd.spawn_enemy("crawler", Vector2(5.5, 0.5) + Vector2(-5.0, 0))
	far.speed = 0.0
	run(wd, 1.0)
	check(e.hp == e.max_hp, "沒有彈藥不開火")
	check(not wd.offer(t, "coal", Vector2i(4, 6)), "機槍塔不收煤")
	check(wd.offer(t, "copper", Vector2i(4, 6)) and t.ammo == 3, "1 銅 = 3 發")
	run(wd, 0.5)
	check(e.hp < e.max_hp, "有彈藥後射擊射程內的敵人")
	check(far.hp == far.max_hp, "不打射程外的敵人")
	for i in 5:
		wd.offer(t, "copper", Vector2i(4, 6))
	run(wd, 3.0)
	check(not wd.enemies.has(e) and wd.kills == 1, "敵人被擊殺並計數")


func test_cannon_splash() -> void:
	var wd := blank_world()
	wd.resources.ingot = 100
	check(wd.place("cannon", Vector2i(5, 6)), "放置加農砲（需要合金）")
	var c := wd.building_at(Vector2i(5, 6))
	check(not wd.offer(c, "copper", Vector2i(4, 6)), "加農砲不收銅")
	check(wd.offer(c, "ingot", Vector2i(4, 6)), "加農砲收合金")
	var a := wd.spawn_enemy("brute", Vector2(10.5, 6.5))
	var b := wd.spawn_enemy("brute", Vector2(11.0, 7.0))
	a.speed = 0.0
	b.speed = 0.0
	wd.step()
	check(a.hp < a.max_hp and b.hp < b.max_hp, "範圍傷害同時打到兩隻")


func test_waves_and_victory() -> void:
	var wd := blank_world()
	wd.spawns = [Vector2i(1, 6)]
	wd.max_wave = 2
	wd.wave_timer = 0.5
	run(wd, 1.0)
	check(wd.wave == 1, "倒數結束開始第 1 波")
	run(wd, 10.0)
	var first := int(defs.rules.waves.crawler_base) + int(defs.rules.waves.crawler_per_wave)   # 第 1 波只有爬蟲
	check(wd.spawn_queue.is_empty() and wd.enemies.size() == first, "第 1 波出生 %d 隻 (%d)" % [first, wd.enemies.size()])
	var copper0: int = wd.resources.copper
	for e in wd.enemies:
		e.hp = 0.0
	wd.step()
	check(wd.kills == first and wd.resources.copper == copper0 + first * int(defs.enemies.crawler.reward), "擊殺給予銅獎勵")
	wd.start_next_wave()
	check(wd.wave == 2, "可以提前開始下一波")
	wd.start_next_wave()
	check(wd.wave == 2, "不超過最大波數")
	run(wd, 10.0)
	check(wd.state == "playing", "敵人還在時不算勝利")
	for e in wd.enemies:
		e.hp = 0.0
	wd.step()
	wd.step()
	check(wd.state == "won", "最後一波清空即勝利")


func test_no_victory_between_spawns() -> void:
	var wd := blank_world()
	wd.spawns = [Vector2i(1, 6)]
	wd.max_wave = 1
	wd.start_next_wave()
	wd.step()   # 第一隻出生
	check(wd.enemies.size() == 1 and not wd.spawn_queue.is_empty(), "第一隻出生後佇列還有敵人")
	wd.enemies[0].hp = 0.0
	wd.step()
	check(wd.enemies.is_empty() and not wd.spawn_queue.is_empty(), "場上清空但仍有待出生敵人")
	check(wd.state == "playing", "出生間隔中不會提早判勝")
	for i in 200:
		for e in wd.enemies:
			e.hp = 0.0
		wd.step()
	check(wd.state == "won", "全部出生並清空後勝利")


func test_dead_enemy_cannot_hit_core() -> void:
	var wd := blank_world()
	wd.max_wave = 1
	wd.wave = 1
	wd.place("turret", Vector2i(14, 4))
	wd.offer(wd.building_at(Vector2i(14, 4)), "copper", Vector2i(13, 4))
	var e := wd.spawn_enemy("brute", Vector2(14.5, 6.5))   # 緊鄰核心
	e.hp = 1.0
	wd.core.hp = 0.5
	var copper: int = wd.resources.copper
	wd.step()
	check(wd.core.hp > 0.0 and wd.state == "won", "同一步被擊殺的敵人不能再攻擊核心 (%s)" % wd.state)
	check(wd.kills == 1 and wd.resources.copper == copper + e.reward, "獎勵只發一次")


func test_early_wave_keeps_spawn_interval() -> void:
	var wd := blank_world()
	wd.spawns = [Vector2i(1, 6)]
	wd.start_next_wave()
	wd.step()
	check(wd.enemies.size() == 1, "第 1 波第一隻出生")
	var queued: int = wd.spawn_queue.size()
	wd.start_next_wave()
	check(wd.spawn_queue.size() > queued, "第 2 波排入佇列")
	wd.step()
	check(wd.enemies.size() == 1, "提前開波不會讓下一隻立刻出生")
	run(wd, float(defs.rules.spawn_interval))
	check(wd.enemies.size() == 2, "出生間隔照舊")


func _feed_line(order: Array, y: int) -> World:
	var wd := blank_world()
	for x in order:
		wd.place("conveyor", Vector2i(x, y), 0)
	return wd


func test_conveyor_independent_of_build_order() -> void:
	var a := _feed_line([3, 4, 5, 6], 3)
	var b := _feed_line([6, 5, 4, 3], 3)
	var same := true
	for t in 120:
		for wd in [a, b]:
			wd.offer(wd.building_at(Vector2i(3, 3)), "copper", Vector2i(2, 3))
			wd.step()
		for x in range(3, 7):
			var ia: Array = a.building_at(Vector2i(x, 3)).items
			var ib: Array = b.building_at(Vector2i(x, 3)).items
			if str(ia) != str(ib):
				same = false
	check(same, "相同產線不論建造順序，每一步的物品位置都相同")


func test_place_core_bounds() -> void:
	var wd := World.new(defs, 20, 12, 1, false)
	check(wd.place_core(Vector2i(19, 5)) == null, "核心跨出右界時拒絕")
	check(wd.buildings.is_empty() and wd.building_at(Vector2i(0, 6)) == null, "失敗時不寫入任何格子")
	check(wd.place_core(Vector2i(17, 9)) != null, "貼齊右下角可以放")


func test_no_rotation_after_game_over() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(5, 5), 0)
	wd.state = "won"
	check(not wd.place("conveyor", Vector2i(5, 5), 2), "結束後不能改方向")
	check(wd.building_at(Vector2i(5, 5)).rot == 0, "方向保持不變")


## 尋路依總成本選擇：缺口很近就繞路，缺口太遠（繞路成本 > 穿牆成本）就打牆。
func test_long_detour_vs_wall() -> void:
	var wd := World.new(defs, 40, 30, 1, false)
	wd.place_core(Vector2i(35, 14))
	wd.resources.copper = 100000
	for y in range(0, 30):
		if y != 0:
			wd.place("wall", Vector2i(20, y))   # 唯一缺口在最上方，離中線很遠
	wd.recompute_flow()
	var e := wd.spawn_enemy("crawler", Vector2(17.5, 15.5))
	run(wd, 4.0)
	var damaged := 0
	for y in range(1, 30):
		var b := wd.building_at(Vector2i(20, y))
		if b == null or b.hp < b.max_hp:
			damaged += 1
	check(damaged > 0, "缺口太遠時敵人打牆而不是長途繞路")
	check(e.pos.x < 20.0 and absf(e.pos.y - 15.5) < 3.0, "敵人停在牆前 (%.1f, %.1f)" % [e.pos.x, e.pos.y])
	var wd2 := World.new(defs, 40, 30, 1, false)
	wd2.place_core(Vector2i(35, 14))
	wd2.resources.copper = 100000
	for y in range(0, 30):
		if y != 13:
			wd2.place("wall", Vector2i(20, y))   # 缺口就在附近
	var e2 := wd2.spawn_enemy("crawler", Vector2(17.5, 15.5))
	run(wd2, 6.0)
	check(e2.pos.x > 20.0, "缺口在附近時直接繞過去 (x=%.1f)" % e2.pos.x)


func test_defs_validation() -> void:
	check(Defs.validate(defs) == "", "正式定義檔通過驗證")
	check(Defs.validate({}) != "", "空定義（檔案遺失或 JSON 錯誤）被拒絕")
	check(Defs.validate({"buildings": {}, "enemies": {}, "rules": {}}) != "", "缺少 items 被拒絕")
	check(Defs.load_defs("res://data/__missing__.json").is_empty(), "遺失的檔案回傳空字典")
	var no_color: Dictionary = defs.duplicate(true)
	no_color.items.copper.erase("color")
	check(Defs.validate(no_color).contains("items.copper.color"), "缺銅的色碼會回報欄位路徑：" + Defs.validate(no_color))
	var no_crawler: Dictionary = defs.duplicate(true)
	no_crawler.enemies.erase("crawler")
	check(Defs.validate(no_crawler).contains("enemies.crawler"), "缺 crawler 會回報：" + Defs.validate(no_crawler))
	var bad_ref: Dictionary = defs.duplicate(true)
	bad_ref.buildings.turret.ammo = {"gold": 3}
	check(Defs.validate(bad_ref).contains("gold"), "引用不存在的物品會回報")
	var bad_type: Dictionary = defs.duplicate(true)
	bad_type.buildings.wall.hp = "很多"
	check(Defs.validate(bad_type).contains("buildings.wall.hp"), "型別錯誤會回報")
	for type in ["drill", "smelter"]:
		var zero := defs.duplicate(true)
		zero.buildings[type].time = 0.0
		check(Defs.validate(zero) == "buildings.%s.time must be greater than 0" % type, "%s 時間為 0 被拒絕：%s" % [type, Defs.validate(zero)])


func test_router_holds_item_one_tick() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(4, 5), 0)   # 依位置順序，來源會在分流器之前更新
	wd.place("router", Vector2i(5, 5))
	wd.place("conveyor", Vector2i(6, 5), 0)
	wd.building_at(Vector2i(4, 5)).items.append({"item": "copper", "p": 1.0})
	wd.step()
	check(wd.building_at(Vector2i(5, 5)).out.size() == 1, "這一步貨物進到分流器")
	check(wd.building_at(Vector2i(6, 5)).items.is_empty(), "同一步不會直接穿過分流器")
	wd.step()
	check(wd.building_at(Vector2i(6, 5)).items.size() == 1, "下一步才送到出口")


func test_wave_after_last_spawn_keeps_interval() -> void:
	var wd := blank_world()
	wd.spawns = [Vector2i(1, 6)]
	wd.spawn_queue = [{"type": "crawler", "hp": 1.0}]
	wd.step()
	check(wd.enemies.size() == 1 and wd.spawn_queue.is_empty(), "上一波最後一隻剛出生")
	wd.start_next_wave()
	wd.step()
	check(wd.enemies.size() == 1, "立即開波不會讓下一隻馬上出生")
	run(wd, float(defs.rules.spawn_interval))
	check(wd.enemies.size() == 2, "等滿出生間隔才出生")


func test_wave_after_idle_spawns_immediately() -> void:
	var wd := blank_world()
	wd.spawns = [Vector2i(1, 6)]
	wd.spawn_queue = [{"type": "crawler", "hp": 1.0}]
	wd.step()
	check(wd.spawn_queue.is_empty() and wd.spawn_timer > 0.0, "唯一一隻出生後冷卻開始")
	run(wd, float(defs.rules.spawn_interval) + 0.2)   # 佇列空著也要繼續倒數
	wd.start_next_wave()
	wd.step()
	check(wd.enemies.size() == 2, "閒置超過冷卻後開波，第一隻立刻出生")


## 銅從西邊、煤從北邊同時匯入同一條輸送帶。
func _merge_world(order: Array) -> World:
	var wd := blank_world()
	for c in order:
		match c:
			"west": wd.place("conveyor", Vector2i(4, 5), 0)
			"north": wd.place("conveyor", Vector2i(5, 4), 1)
			"out": wd.place("conveyor", Vector2i(5, 5), 0)
			"sink": wd.place("conveyor", Vector2i(6, 5), 0)
	return wd


## 兩邊一直補貨、出口一直清空，回傳 [每一步匯流帶的內容, 出口收到的銅數, 煤數]。
func _merge_run(wd: World, steps: int) -> Array:
	var west := wd.building_at(Vector2i(4, 5))
	var north := wd.building_at(Vector2i(5, 4))
	var out := wd.building_at(Vector2i(5, 5))
	var sink := wd.building_at(Vector2i(6, 5))
	var trace: Array = []
	var got := {"copper": 0, "coal": 0}
	for t in steps:
		if west.items.is_empty():
			west.items.append({"item": "copper", "p": 0.9})
		if north.items.is_empty():
			north.items.append({"item": "coal", "p": 0.9})
		wd.step()
		trace.append(str(out.items))
		for it in sink.items:
			got[it.item] += 1
		sink.items.clear()
	return [trace, got.copper, got.coal]


func test_merge_independent_of_build_order() -> void:
	var a := _merge_run(_merge_world(["west", "north", "out", "sink"]), 90)
	var b := _merge_run(_merge_world(["sink", "out", "north", "west"]), 90)
	check(a[0] == b[0], "兩路匯流不論建造順序，每一步的結果都相同")


func test_merge_alternates_sources() -> void:
	var r := _merge_run(_merge_world(["west", "north", "out", "sink"]), 300)
	check(r[1] > 5 and absi(r[1] - r[2]) <= 1, "匯流時兩邊輪流收貨 (銅 %d、煤 %d)" % [r[1], r[2]])


func _ammo_case(turret_first: bool) -> Array:
	var wd := blank_world()
	wd.max_wave = 1
	wd.wave = 1
	if turret_first:
		wd.place("turret", Vector2i(14, 4))
		wd.place("conveyor", Vector2i(13, 4), 0)
	else:
		wd.place("conveyor", Vector2i(13, 4), 0)
		wd.place("turret", Vector2i(14, 4))
	wd.building_at(Vector2i(13, 4)).items.append({"item": "copper", "p": 1.0})
	var e := wd.spawn_enemy("brute", Vector2(14.5, 6.5))
	e.hp = 1.0
	wd.core.hp = 0.5
	wd.step()
	return [wd.state, wd.kills, wd.core.hp]


func test_ammo_delivery_independent_of_build_order() -> void:
	var a := _ammo_case(true)
	var b := _ammo_case(false)
	check(a == b, "補彈與開火不受建造順序影響 %s vs %s" % [a, b])
	check(a[0] == "won", "本步送到的彈藥可以立刻擊殺，守住核心")


func test_small_map_generation() -> void:
	var no_zone := defs.duplicate(true)   # 這裡只測地圖大小；小地圖的核心會落在出生區裡（另外在 test_spawn_zone 測）
	no_zone.rules.spawn_radius = 0.0
	for size in [Vector2i(20, 5), Vector2i(16, 8), Vector2i(20, 8), Vector2i(48, 32)]:
		var wd := World.new(no_zone, size.x, size.y)
		check(wd.error == "" and wd.core != null, "%s 地圖建立成功 (%dx%d)" % [size, wd.w, wd.h])
		check(wd.w >= World.MIN_W and wd.h >= World.MIN_H, "太小的地圖自動放大到最小尺寸")
		for s in wd.spawns:
			check(wd.in_bounds(s) and wd.flow_at(s) < World.INF, "出生點 %s 在界內且可到達核心" % s)
		var copper := 0
		var coal := 0
		for t in wd.terrain:
			copper += int(t == World.T_COPPER)
			coal += int(t == World.T_COAL)
		check(copper > 0 and coal > 0, "%s 地圖有銅礦與煤礦 (%d, %d)" % [size, copper, coal])



func test_three_way_merge_is_fair() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(4, 5), 0)   # 西
	wd.place("conveyor", Vector2i(5, 4), 1)   # 北
	wd.place("conveyor", Vector2i(5, 6), 3)   # 南
	wd.place("conveyor", Vector2i(5, 5), 0)   # 匯流
	wd.place("conveyor", Vector2i(6, 5), 0)   # 出口
	var feeders := {Vector2i(4, 5): "copper", Vector2i(5, 4): "coal", Vector2i(5, 6): "ingot"}
	var sink := wd.building_at(Vector2i(6, 5))
	var got := {"copper": 0, "coal": 0, "ingot": 0}
	for t in 450:
		for c in feeders:
			var f := wd.building_at(c)
			if f.items.is_empty():
				f.items.append({"item": feeders[c], "p": 0.9})
		wd.step()
		for it in sink.items:
			got[it.item] += 1
		sink.items.clear()
	var lo: int = mini(got.copper, mini(got.coal, got.ingot))
	var hi: int = maxi(got.copper, maxi(got.coal, got.ingot))
	check(lo > 5 and hi - lo <= 1, "三路匯流輪流收貨、沒有一路餓死 %s" % [got])


func test_spawn_interval_exact_ticks() -> void:
	var wd := blank_world()
	wd.spawns = [Vector2i(1, 6)]
	wd.spawn_queue = [{"type": "crawler", "hp": 1.0}, {"type": "crawler", "hp": 1.0}]
	wd.step()
	check(wd.enemies.size() == 1, "第一隻在第 1 個 tick 出生")
	var expected := int(round(float(defs.rules.spawn_interval) / World.TICK))
	var ticks := 0
	while wd.enemies.size() < 2 and ticks < 100:
		wd.step()
		ticks += 1
	check(ticks == expected, "第二隻正好隔 %d 個 tick 出生（實際 %d）" % [expected, ticks])


func test_turret_reload_exact_ticks() -> void:
	var wd := blank_world()
	wd.place("turret", Vector2i(5, 6))
	var t := wd.building_at(Vector2i(5, 6))
	t.ammo = 30
	var e := wd.spawn_enemy("brute", Vector2(8.5, 6.5))
	e.speed = 0.0
	e.hp = 1.0e6
	wd.step()
	check(t.ammo == 29, "第 1 個 tick 開火")
	var expected := int(round(float(defs.buildings.turret.reload) / World.TICK))
	var ticks := 0
	while t.ammo == 29 and ticks < 100:
		wd.step()
		ticks += 1
	check(ticks == expected, "裝填正好 %d 個 tick（實際 %d）" % [expected, ticks])


func test_smelter_batch_respects_buffer() -> void:
	var d2: Dictionary = defs.duplicate(true)
	d2.buildings.smelter.output = {"ingot": 3}
	var wd := World.new(d2, 20, 12, 1, false)
	wd.place_core(Vector2i(15, 5))
	wd.wave_timer = 1.0e6
	wd.place("smelter", Vector2i(3, 3))   # 四周沒有出口：產出全部堵住
	var s := wd.building_at(Vector2i(3, 3))
	for i in 40:
		s.inv["copper"] = World.BUFFER_CAP
		s.inv["coal"] = World.BUFFER_CAP
		run(wd, 2.5)
	check(s.out.size() <= World.BUFFER_CAP, "產出緩衝不超過上限 (%d)" % s.out.size())
	check(s.out.size() == 9, "放不下整批時停工 (%d)" % s.out.size())


## 供彈輸送帶在砲塔「之後」更新（位置排序），仍要在同一步補上彈藥並開火。
func test_ammo_from_later_building_still_in_time() -> void:
	var wd := blank_world()
	wd.max_wave = 1
	wd.wave = 1
	wd.place("turret", Vector2i(14, 4))
	wd.place("conveyor", Vector2i(15, 4), 2)   # 朝左供應砲塔
	wd.building_at(Vector2i(15, 4)).items.append({"item": "copper", "p": 1.0})
	var e := wd.spawn_enemy("brute", Vector2(14.5, 6.5))
	e.hp = 1.0
	wd.core.hp = 0.5
	wd.step()
	check(wd.state == "won" and wd.core.hp > 0.0, "物流先於戰鬥：同一步補彈就能守住核心 (%s)" % wd.state)


func test_quantity_validation() -> void:
	var neg: Dictionary = defs.duplicate(true)
	neg.buildings.wall.cost.copper = -1
	check(Defs.validate(neg).contains("buildings.wall.cost.copper"), "負的費用被拒絕：" + Defs.validate(neg))
	var frac: Dictionary = defs.duplicate(true)
	frac.buildings.turret.ammo.copper = 1.5
	check(Defs.validate(frac).contains("buildings.turret.ammo.copper"), "非整數彈藥被拒絕")
	var typo: Dictionary = defs.duplicate(true)
	typo.rules.start_resources = {"coppre": 220}
	check(Defs.validate(typo).contains("coppre"), "拼錯的起始資源被拒絕：" + Defs.validate(typo))
	var big: Dictionary = defs.duplicate(true)
	big.buildings.core.size = 10
	check(Defs.validate(big).contains("buildings.core.size"), "核心尺寸 10 被拒絕")


func test_core_too_big_reports_error() -> void:
	var big: Dictionary = defs.duplicate(true)
	big.buildings.core.size = 12
	var wd := World.new(big, 16, 8)
	check(wd.error != "" and wd.core == null, "核心放不下時回報錯誤而不是當掉：" + wd.error)


## 輸送帶外觀形狀（issue #3）：只有側邊輸入、後方沒有輸入時才是轉角。
func test_conveyor_shape() -> void:
	var cases := [
		# [名稱, 會放的輸送帶 [位置, 方向]..., 期望形狀]；目標輸送帶在 (5,5) 朝右
		["沒有輸入", [], "straight"],
		["從後方輸入", [[Vector2i(4, 5), 0]], "straight"],
		["從左側（上方）輸入", [[Vector2i(5, 4), 1]], "left"],
		["從右側（下方）輸入", [[Vector2i(5, 6), 3]], "right"],
		["後方加側邊（T 字）", [[Vector2i(4, 5), 0], [Vector2i(5, 4), 1]], "straight"],
		["兩側同時輸入", [[Vector2i(5, 4), 1], [Vector2i(5, 6), 3]], "straight"],
		["側邊輸送帶沒有指向這格", [[Vector2i(5, 4), 0]], "straight"],
	]
	for case in cases:
		var wd := blank_world()
		wd.place("conveyor", Vector2i(5, 5), 0)
		for f in case[1]:
			wd.place("conveyor", f[0], f[1])
		check(wd.conveyor_shape(wd.building_at(Vector2i(5, 5))) == case[2], "%s -> %s" % [case[0], case[2]])
	var wd := blank_world()
	wd.place("router", Vector2i(5, 4))
	wd.place("conveyor", Vector2i(5, 5), 0)
	check(wd.conveyor_shape(wd.building_at(Vector2i(5, 5))) == "straight", "分流器不算輸送帶輸入")
	# 朝下的輸送帶：面向南方時左手邊是東方
	var down := blank_world()
	down.place("conveyor", Vector2i(10, 5), 1)
	down.place("conveyor", Vector2i(11, 5), 2)
	check(down.conveyor_shape(down.building_at(Vector2i(10, 5))) == "left", "朝下時從東邊輸入是 left")
	# 朝上的輸送帶：面向北方時右手邊是東方
	down.place("conveyor", Vector2i(14, 8), 3)
	down.place("conveyor", Vector2i(15, 8), 2)
	check(down.conveyor_shape(down.building_at(Vector2i(14, 8))) == "right", "朝上時從東邊輸入是 right")


## 物品記住從哪一邊進入輸送帶（畫面用來決定走直線還是弧線）。
func test_items_remember_entry() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(5, 5), 0)
	var b := wd.building_at(Vector2i(5, 5))
	check(wd.offer(b, "copper", Vector2i(4, 5)), "從後方收貨")
	for t in 5:
		wd.step()
	check(wd.offer(b, "coal", Vector2i(5, 4)), "從左側（上方）收貨")
	check(b.items[0].from == World.DIRS.find(Vector2i(-1, 0)), "後方物品記下 from = 西")
	check(b.items[1].from == World.DIRS.find(Vector2i(0, -1)), "側邊物品記下 from = 北")


## 機槍塔兩根砲管輪流開火；兩發之間補彈不會打亂順序。
func test_turret_barrels_alternate() -> void:
	var wd := blank_world()
	wd.place("turret", Vector2i(5, 6))
	var t := wd.building_at(Vector2i(5, 6))
	t.ammo = 1   # 只夠一發，第二、三發一定要用補進來的彈藥
	var e := wd.spawn_enemy("brute", Vector2(8.5, 6.5))
	e.speed = 0.0
	e.hp = 1.0e6
	var barrels: Array = []
	for i in 40:
		wd.step()
		if i == 1:
			check(t.ammo == 0 and wd.offer(t, "copper", Vector2i(4, 6)), "第一發打完後補彈成功")
		for fx in wd.effects:
			if fx.type == "shot" and fx.t >= fx.max - World.TICK - 1.0e-6:
				barrels.append(fx.barrel)
	check(barrels.size() >= 3, "開了至少 3 發 (%d)" % barrels.size())
	check(barrels.slice(0, 3) == [0, 1, 0], "砲管依序 0、1、0 %s" % [barrels])
	check(t.shots == barrels.size(), "shots 計數等於開火次數")


func test_empty_ammo_rejected() -> void:
	var d: Dictionary = defs.duplicate(true)
	d.buildings.turret.ammo = {}
	check(Defs.validate(d).contains("buildings.turret.ammo"), "空的 ammo 被拒絕：" + Defs.validate(d))


## 開火特效記下當下的瞄準角度（目標剛好在塔心時，畫面仍能算出砲口方向）。
func test_shot_records_aim() -> void:
	var wd := blank_world()
	wd.place("turret", Vector2i(5, 6))
	var t := wd.building_at(Vector2i(5, 6))
	t.ammo = 3
	var e := wd.spawn_enemy("crawler", Vector2(5.5, 9.5))   # 目標在正下方
	e.speed = 0.0
	e.hp = 1.0e6
	wd.step()
	var shot: Dictionary = {}
	for fx in wd.effects:
		if fx.type == "shot":
			shot = fx
	check(not shot.is_empty() and shot.has("barrel"), "開火特效有 barrel")
	check(shot.has("aim") and absf(angle_difference(float(shot.aim), PI / 2.0)) < 0.01, "開火特效記下朝下的瞄準角度 (%s)" % [shot.get("aim")])


func _count(wd: World, type: String) -> int:
	var n := 0
	for b in wd.buildings.values():
		n += int(b.type == type)
	return n


## Issue #4：分流器直接取代輸送帶。付新建築費用、退回舊建築費用；舊建築上的物品清除（組內決定）。
func test_router_replaces_conveyor() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(5, 5), 0)
	wd.place("router", Vector2i(6, 5))   # 舊輸送帶出口的下游，可以收貨
	var belt := wd.building_at(Vector2i(5, 5))
	belt.items = [{"item": "copper", "p": 1.0}, {"item": "coal", "p": 0.4}]
	wd.ordered_buildings()   # 先建立更新順序快取，確認取代後快取也會更新
	wd.resources.copper = 10
	check(wd.can_place("router", Vector2i(5, 5)) == "", "可以把分流器放在輸送帶上")
	check(wd.place("router", Vector2i(5, 5)), "取代成功")
	var r := wd.building_at(Vector2i(5, 5))
	check(r != null and r.type == "router", "這格變成分流器")
	check(wd.resources.copper == 10 - 3 + wd.refund_amount(1), "付 3 銅、依比例退輸送帶的 1 銅 (%d)" % wd.resources.copper)
	check(_count(wd, "conveyor") == 0 and _count(wd, "router") == 2, "舊輸送帶已移除，這格只剩分流器")
	check(not wd.buildings.has(belt.id), "舊輸送帶不在建築清單")
	wd.step()
	check(wd.building_at(Vector2i(6, 5)).out.is_empty(), "舊輸送帶在模擬裡也不再運作：沒有把物品送到下游")
	check(r.out.is_empty(), "舊輸送帶上的物品被清除")
	check(wd.resources.coal == 0, "物品沒有被退回核心（組內決定：直接清除）")
	wd.step()   # 取代後模擬正常運作，不會出錯


func test_conveyor_replaces_router() -> void:
	var wd := blank_world()
	wd.place("router", Vector2i(5, 5))
	wd.building_at(Vector2i(5, 5)).out = ["copper"]
	wd.resources.copper = 10
	check(wd.place("conveyor", Vector2i(5, 5), 1), "把輸送帶放在分流器上")
	var b := wd.building_at(Vector2i(5, 5))
	check(b.type == "conveyor" and b.rot == 1, "這格變成朝下的輸送帶")
	check(wd.resources.copper == 10 - 1 + wd.refund_amount(3), "付 1 銅、依比例退分流器的 3 銅 (%d)" % wd.resources.copper)
	check(_count(wd, "router") == 0 and _count(wd, "conveyor") == 1, "只剩一個建築")
	check(b.items.is_empty(), "分流器裡的物品被清除")


## 資源不夠時完全不變：原本的建築和它上面的物品都保留，資源也不會變負數。
func test_swap_refused_without_resources() -> void:
	var wd := blank_world()
	wd.place("conveyor", Vector2i(5, 5), 0)
	var belt := wd.building_at(Vector2i(5, 5))
	belt.items = [{"item": "copper", "p": 0.5}]
	wd.resources.copper = 2   # 新建築要 3 銅
	check(wd.can_place("router", Vector2i(5, 5)) == "Not enough resources", "資源不足被拒絕")
	check(not wd.place("router", Vector2i(5, 5)), "place() 也拒絕")
	check(wd.building_at(Vector2i(5, 5)) == belt and belt.items.size() == 1, "原本的輸送帶和物品都保留")
	check(wd.resources.copper == 2 and _count(wd, "router") == 0, "資源不變、沒有多出分流器")
	wd.resources.copper = 0
	check(not wd.place("router", Vector2i(5, 5)) and wd.resources.copper == 0, "0 銅時不會變負數")


## 只有分流器和輸送帶可以互相取代；其他組合照舊拒絕。
func test_only_router_conveyor_swap() -> void:
	var wd := blank_world()
	wd.resources.copper = 1000
	wd.place("conveyor", Vector2i(5, 5), 0)
	wd.place("wall", Vector2i(6, 5))
	wd.place("router", Vector2i(7, 5))
	for case in [["wall", Vector2i(5, 5)], ["turret", Vector2i(5, 5)], ["router", Vector2i(6, 5)],
			["conveyor", Vector2i(6, 5)], ["router", Vector2i(7, 5)], ["wall", Vector2i(7, 5)]]:
		check(wd.can_place(case[0], case[1]) == "This tile is already occupied", "%s 不能取代 %s" % [case[0], case[1]])


## 礦區位置來自 defs 的 rules.ore_layout；沒寫時沿用 v0.4.1 的位置。
func test_ore_layout_from_defs() -> void:
	var custom := defs.duplicate(true)
	custom.rules.ore_layout = {"copper": [[0.25, 0.25]], "coal": [[0.25, 0.75]]}
	var wd := World.new(custom)
	check(wd.get_terrain(Vector2i(12, 8)) == World.T_COPPER, "銅礦中心在 ore_layout 指定的位置")
	check(wd.get_terrain(Vector2i(12, 24)) == World.T_COAL, "煤礦中心在 ore_layout 指定的位置")
	check(wd.get_terrain(Vector2i(int(48 * 0.69), int(32 * 0.28))) != World.T_COPPER, "沒有指定的舊位置不會有銅礦")
	var legacy := defs.duplicate(true)
	legacy.rules.erase("ore_layout")
	var old := World.new(legacy)
	# v0.4.1 在 48×32 地圖上的礦區中心（固定格位，不用新程式算）
	for c in [Vector2i(33, 8), Vector2i(32, 23), Vector2i(24, 16)]:
		check(old.get_terrain(c) == World.T_COPPER, "沒寫 ore_layout 時沿用 v0.4.1 的銅礦 %s" % c)
	for c in [Vector2i(25, 3), Vector2i(26, 27)]:
		check(old.get_terrain(c) == World.T_COAL, "沒寫 ore_layout 時沿用 v0.4.1 的煤礦 %s" % c)
	# v0.4.1 用 float32 換算：寬 50 時 0.52 落在 x = 25（float64 會算成 26）
	var old50 := World.new(legacy, 50, 32)
	check(old50.get_terrain(Vector2i(25, 16)) == World.T_COPPER, "寬 50 的舊版換算和 v0.4.1 相同")
	# (23,16) 離正確中心 (25,16) 2 格（半徑 2.4 內），離 float64 算出的 (26,16) 3 格：只有正確換算才是銅
	check(old50.get_terrain(Vector2i(23, 16)) == World.T_COPPER, "寬 50 的礦區以 x = 25 為中心")
	# 比例 1.0 不會落在地圖外
	var edge := defs.duplicate(true)
	edge.rules.ore_layout = {"copper": [[1, 1]], "coal": [[0.5, 0.1]]}
	var we := World.new(edge, 16, 8)
	check(we.ore_cell([1, 1]) == Vector2i(we.w - 1, we.h - 1), "比例 1 落在最後一格 %s" % we.ore_cell([1, 1]))
	check(we.terrain.has(World.T_COPPER), "比例 1 的銅礦還在地圖上")
	# 補礦不會蓋掉另一種礦唯一的一塊
	var clash := defs.duplicate(true)
	clash.rules.ore_layout = {"copper": [[0.125, 0.75]], "coal": [[0.5, 0.5]]}
	var wc := World.new(clash, 16, 8)
	check(wc.terrain.has(World.T_COPPER) and wc.terrain.has(World.T_COAL), "小地圖補煤後銅礦和煤礦都還在")
	# 煤礦蓋滿整張圖、銅礦落在核心區：沒地方補銅時回報錯誤，而不是產生零銅的地圖
	var full := defs.duplicate(true)
	var coal_all: Array = []
	for y in 8:
		for x in 16:
			coal_all.append([(x + 0.5) / 16.0, (y + 0.5) / 8.0])
	full.rules.ore_layout = {"copper": [[0.5, 0.5]], "coal": coal_all}
	var wf := World.new(full, 16, 8)
	check(wf.error.contains("No room"), "沒地方放銅礦時回報錯誤：%s" % wf.error)


func test_ore_layout_validation() -> void:
	check(Defs.validate(defs) == "", "目前的 defs 通過檢查")
	var cases := {
		"not an object": [1, 2],
		"missing coal": {"copper": [[0.5, 0.5]]},
		"empty copper": {"copper": [], "coal": [[0.5, 0.5]]},
		"not a pair": {"copper": [[0.5]], "coal": [[0.5, 0.5]]},
		"not a number": {"copper": [["a", 0.5]], "coal": [[0.5, 0.5]]},
		"out of range": {"copper": [[1.5, 0.5]], "coal": [[0.5, 0.5]]},
	}
	for name in cases:
		var bad := defs.duplicate(true)
		bad.rules.ore_layout = cases[name]
		var err := Defs.validate(bad)
		check(err.contains("rules.ore_layout"), "ore_layout %s 會回報：%s" % [name, err])


## 試玩回饋 (#14)：預設地圖的銅礦離核心遠一點、分散，而且每塊都走得到核心。
func test_default_ore_away_from_core() -> void:
	var wd := World.new(defs)
	var cc := wd.core.center()
	var nearest := INF
	for y in wd.h:
		for x in wd.w:
			if wd.get_terrain(Vector2i(x, y)) == World.T_COPPER:
				nearest = minf(nearest, (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(cc))
	check(nearest >= 12.0, "最近的銅礦離核心中心至少 12 格 (%.1f)" % nearest)
	var centers: Array = []
	for f in defs.rules.ore_layout.copper:
		centers.append(wd.ore_cell(f))
	for f in defs.rules.ore_layout.coal:
		centers.append(wd.ore_cell(f))
	for c in centers:
		check(wd.get_terrain(c) == World.T_COPPER or wd.get_terrain(c) == World.T_COAL, "礦區中心 %s 是礦" % c)
		var reach := wd._bfs_field(c, true)   # 建築當障礙：不必拆任何建築
		var touches_core := false
		for k in wd.core.size:   # 只算和核心共邊的格子（斜角碰不到核心）
			for n in [wd.core.pos + Vector2i(-1, k), wd.core.pos + Vector2i(wd.core.size, k), wd.core.pos + Vector2i(k, -1), wd.core.pos + Vector2i(k, wd.core.size)]:
				if wd.in_bounds(n) and wd.building_at(n) == null and reach[wd.idx(n)] < World.INF:
					touches_core = true
		check(touches_core, "礦區 %s 不用拆牆就連得到核心" % c)
	for i in centers.size():
		for j in range(i + 1, centers.size()):
			check(Vector2(centers[i]).distance_to(Vector2(centers[j])) >= 6.0, "礦區中心 %s 和 %s 分散（至少 6 格）" % [centers[i], centers[j]])


## #19：不能蓋在敵人身上（站在格子上，或身體蓋到格子）；敵人走開或死掉後就可以蓋。
## 已經有建築的格子照舊：輸送帶改方向、輸送帶與分流器互換不受影響。
func test_no_build_on_enemies() -> void:
	var wd := blank_world()
	wd.resources.copper = 1000
	var e := wd.spawn_enemy("crawler", Vector2(5.5, 5.5))
	e.radius = 0.28   # 固定的測試幾何，不跟著正式數值變
	for type in ["wall", "conveyor", "turret"]:
		check(wd.can_place(type, Vector2i(5, 5)) == "Enemies are in the way", "%s 不能蓋在敵人站的格子：%s" % [type, wd.can_place(type, Vector2i(5, 5))])
	check(not wd.place("wall", Vector2i(5, 5)) and wd.building_at(Vector2i(5, 5)) == null, "place() 也拒絕")
	check(wd.can_place("wall", Vector2i(6, 5)) == "", "隔壁格（身體沒蓋到）可以蓋")
	e.pos = Vector2(5.9, 5.5)   # 半徑 0.28：蓋到右邊那格
	check(wd.can_place("wall", Vector2i(6, 5)) == "Enemies are in the way", "身體蓋到的格子也不能蓋")
	check(wd.can_place("wall", Vector2i(6, 6)) == "", "斜對角沒蓋到")
	for edge in [6, 12]:   # 剛好碰到格線不算（兩條不同格線，浮點誤差方向不同）
		e.pos = Vector2(edge - e.radius, 5.5)
		check(wd.can_place("wall", Vector2i(edge, 5)) == "", "只碰到格線 x = %d 不算" % edge)
		e.pos = Vector2(edge - e.radius + 0.001, 5.5)
		check(wd.can_place("wall", Vector2i(edge, 5)) == "Enemies are in the way", "蓋到 0.001 格就擋（x = %d）" % edge)
	e.radius = 0.00005   # 半徑極小的自訂敵人：站的那一格仍然不能蓋
	e.pos = Vector2(7.5, 7.5)
	check(wd.can_place("wall", Vector2i(7, 7)) == "Enemies are in the way", "半徑極小的敵人站的格子也擋")
	e.pos = Vector2(8.0, 5.5)   # 極小敵人的中心剛好在格線上：兩邊都擋
	check(wd.can_place("wall", Vector2i(7, 5)) == "Enemies are in the way" and wd.can_place("wall", Vector2i(8, 5)) == "Enemies are in the way", "極小敵人在格線上：兩側都擋")
	e.radius = 0.28
	e.pos = Vector2(9.5, 9.5)   # 走開了
	check(wd.can_place("wall", Vector2i(5, 5)) == "" and wd.place("wall", Vector2i(5, 5)), "敵人走開後可以蓋")
	e.pos = Vector2(3.5, 3.5)
	e.hp = 0.0
	check(wd.can_place("wall", Vector2i(3, 3)) == "", "死掉的敵人不擋")
	e.hp = e.max_hp
	# 敵人站在既有輸送帶旁、身體蓋到它：改方向與互換照常
	check(wd.place("conveyor", Vector2i(8, 8), 0), "放輸送帶")
	e.pos = Vector2(8.1, 8.5)
	check(wd.place("conveyor", Vector2i(8, 8), 1) and wd.building_at(Vector2i(8, 8)).rot == 1, "敵人在上面仍可改輸送帶方向")
	check(wd.can_place("router", Vector2i(8, 8)) == "" and wd.place("router", Vector2i(8, 8)), "敵人在上面仍可把輸送帶換成分流器")


## #15（像 Mindustry）：建築是「可以打穿、但很貴」的格子，越硬越貴。
## 同一排、同一個缺口（多走 12 格）：輸送帶（打穿多 6.5）直接咬穿；牆（250 耐久，打穿多 17.5）就繞過去。
func test_building_cost_scales_with_hp() -> void:
	var results := {}
	for type in ["conveyor", "wall"]:
		var wd := blank_world()
		wd.resources.copper = 10000
		for y in range(0, 12):
			if y != 0:
				wd.place(type, Vector2i(10, y), 1)
		wd.recompute_flow()
		var b := wd.building_at(Vector2i(10, 6))
		check(wd._cell_cost(Vector2i(10, 6)) == 1.0 + World.BUILDING_BASE_COST + b.max_hp * World.BUILDING_HP_COST, "%s 格的成本依耐久 (%.2f)" % [type, wd._cell_cost(Vector2i(10, 6))])
		var e := wd.spawn_enemy("crawler", Vector2(7.5, 6.5))
		e.radius = 0.28
		var max_y_dev := 0.0
		for i in 240:
			wd.step()
			max_y_dev = maxf(max_y_dev, absf(e.pos.y - 6.5))
		var destroyed := 0
		for y in range(1, 12):
			if wd.building_at(Vector2i(10, y)) == null:
				destroyed += 1
		results[type] = [destroyed, max_y_dev, e.pos.x]
	check(results.conveyor[0] > 0 and results.conveyor[1] < 1.0 and results.conveyor[2] > 10.0, "輸送帶很薄：直接咬穿、走過去，不繞路 %s" % [results.conveyor])
	# 經過時順手打旁邊的牆沒關係（像 Mindustry），但不會停下來打穿
	check(results.wall[0] == 0 and results.wall[1] > 5.0 and results.wall[2] > 10.0, "牆很硬：從缺口繞過去，沒有打穿牆 %s" % [results.wall])


## 牆越厚，敵人願意繞的路越遠：缺口在最上方（多走約 30 格）。一層牆（250 耐久，打穿 +17.5）直接打；兩層（+35）就繞。
func test_thicker_wall_longer_detour() -> void:
	var results := []
	for layers in [[20], [20, 21]]:
		var wd := World.new(defs, 40, 30, 1, false)
		wd.place_core(Vector2i(35, 14))
		wd.resources.copper = 100000
		for x in layers:
			for y in range(1, 30):
				check(wd.place("wall", Vector2i(x, y)), "放牆 (%d, %d)" % [x, y])
		wd.recompute_flow()
		var e := wd.spawn_enemy("crawler", Vector2(17.5, 15.5))
		e.radius = 0.28
		var min_y := e.pos.y
		for i in 900:   # 30 秒
			wd.step()
			min_y = minf(min_y, e.pos.y)
		var destroyed := 0
		for x in layers:
			for y in range(1, 30):
				destroyed += int(wd.building_at(Vector2i(x, y)) == null)
		results.append({"destroyed": destroyed, "min_y": min_y, "x": e.pos.x})
	check(results[0].destroyed > 0 and results[0].min_y > 10.0, "一層牆：直接打穿，不繞 %s" % [results[0]])
	check(results[1].destroyed == 0 and results[1].min_y < 2.0 and results[1].x > 21.0, "兩層牆：繞到最上方的缺口過去 %s" % [results[1]])


## 緊貼岩石或水的格子成本多 NEAR_SOLID_COST，敵人不會貼著地形走。
func test_near_solid_cost() -> void:
	var wd := blank_world()
	for x in range(2, 9):
		wd.set_terrain(Vector2i(x, 3), World.T_ROCK)
	wd.set_terrain(Vector2i(4, 9), World.T_WATER)
	wd.recompute_flow()
	check(wd._cell_cost(Vector2i(5, 4)) == 1.0 + World.NEAR_SOLID_COST, "岩石旁的格子成本 %.1f" % wd._cell_cost(Vector2i(5, 4)))
	check(wd._cell_cost(Vector2i(4, 8)) == 1.0 + World.NEAR_SOLID_COST, "水旁的格子成本 %.1f" % wd._cell_cost(Vector2i(4, 8)))
	check(wd._cell_cost(Vector2i(5, 6)) == 1.0, "空曠的格子成本 1")
	check(wd._cell_cost(Vector2i(5, 5)) == 1.0, "斜對角、隔一格的不算 (%.1f)" % wd._cell_cost(Vector2i(5, 5)))
	check(wd._cell_cost(Vector2i(5, 3)) >= World.INF, "岩石走不了")
	# 到核心步數相同的兩格（核心 (15..17, 5..7)）：(13, 3) 和 (13, 9) 都是 4 步；只有 (13, 3) 貼岩石，正好貴 NEAR_SOLID_COST
	var rocky := blank_world()
	rocky.set_terrain(Vector2i(13, 2), World.T_ROCK)
	rocky.recompute_flow()
	var plain_cost := rocky.flow_at(Vector2i(13, 9))
	check(plain_cost == 4.0, "沒貼岩石的那格成本 = 步數 4 (%.1f)" % plain_cost)
	check(rocky.flow_at(Vector2i(13, 3)) == plain_cost + World.NEAR_SOLID_COST, "貼岩石的那格正好多 %.1f (%.1f)" % [World.NEAR_SOLID_COST, rocky.flow_at(Vector2i(13, 3))])


## 同樣的建築配置，不論建造順序，成本場和敵人的走法都一樣。
func test_flow_independent_of_build_order() -> void:
	var layout := [["wall", Vector2i(9, 2)], ["wall", Vector2i(9, 3)], ["conveyor", Vector2i(9, 4)], ["turret", Vector2i(9, 5)],
		["wall", Vector2i(9, 6)], ["router", Vector2i(9, 7)], ["wall", Vector2i(11, 8)], ["drill", Vector2i(12, 9)]]
	var worlds := []
	for reverse in [false, true]:
		var wd := blank_world()
		wd.resources.copper = 10000
		wd.set_terrain(Vector2i(12, 9), World.T_COPPER)
		var order := layout.duplicate()
		if reverse:
			order.reverse()
		for part in order:
			check(wd.place(part[0], part[1]), "放 %s %s" % part)
		wd.recompute_flow()
		var e := wd.spawn_enemy("crawler", Vector2(2.5, 5.5))
		for i in 300:
			wd.step()
		worlds.append([wd.flow.duplicate(), e.pos])
	check(worlds[0][0] == worlds[1][0], "成本場和建造順序無關")
	check(worlds[0][1] == worlds[1][1], "敵人走法和建造順序無關 %s vs %s" % [worlds[0][1], worlds[1][1]])


## 耐久換算出的成本不是整數（33 耐久的輸送帶 = 1 + 5 + 1.65 + 貼岩石 1 = 8.65）：成本場用雙精度，
## 擋在單格通道裡的建築後面仍然走得到，敵人會走到它前面開火。
func test_float_costs_keep_paths() -> void:
	var d := defs.duplicate(true)
	d.buildings.conveyor.hp = 33.0
	var wd := World.new(d, 20, 12, 1, false)
	wd.place_core(Vector2i(15, 5))
	wd.wave_timer = 1.0e6
	wd.resources.copper = 1000
	for x in range(0, 15):   # 一條單格通道 y = 6，上下都是岩石
		for y in 12:
			if y != 6:
				wd.set_terrain(Vector2i(x, y), World.T_ROCK)
	check(wd.place("conveyor", Vector2i(14, 6), 0), "輸送帶堵住通道出口")
	wd.recompute_flow()
	check(wd.flow_at(Vector2i(13, 6)) < World.INF and wd.flow_at(Vector2i(2, 6)) < World.INF, "輸送帶後方的格子走得到 (%.4f)" % wd.flow_at(Vector2i(13, 6)))
	var e := wd.spawn_enemy("crawler", Vector2(2.5, 6.5))
	run(wd, 12.0)
	check(wd.building_at(Vector2i(14, 6)) == null, "敵人走到輸送帶前打掉它")
	check(e.pos.x > 14.0, "打掉之後穿過去 (x = %.1f)" % e.pos.x)


## 射程有下限 ENEMY_MIN_RANGE：資料設得再短，站在擋路建築旁邊的格子（含最不利的出生偏移）也打得到它。
func test_min_range_hits_blockers() -> void:
	# 幾何保證：核心 1×1 到 5×5，和核心共邊的最遠格子中心 + 最大偏移，都在射程 + 半個核心以內
	var worst_offset := Vector2(0.22, 0.22).length()
	for s in range(1, 6):
		var half := s * 0.5
		var far := Vector2(half + 0.5, half - 0.5).length() + worst_offset
		check(far <= World.ENEMY_MIN_RANGE + half, "%d×%d 核心：最遠的相鄰格也打得到 (%.2f <= %.2f)" % [s, s, far, World.ENEMY_MIN_RANGE + half])
	var d := defs.duplicate(true)
	d.enemies.crawler["range"] = 0.1
	for case in [[Vector2(12.5, 6.5), Vector2(-0.22, 0.0)], [Vector2(14.5, 4.5), Vector2(-0.22, -0.22)], [Vector2(13.5, 8.5), Vector2(-0.22, 0.22)]]:
		var wd := World.new(d, 20, 12, 1, false)
		wd.place_core(Vector2i(15, 5))
		wd.recompute_flow()
		wd.wave_timer = 1.0e6
		var e := wd.spawn_enemy("crawler", case[0])
		check(e.attack_range == World.ENEMY_MIN_RANGE, "資料射程 0.1 → 實際 %.2f" % e.attack_range)
		e.offset = case[1]
		run(wd, 4.0)
		var hp_mid := wd.core.hp
		var spot := e.pos
		var drift := 0.0
		for i in 60:
			wd.step()
			drift = maxf(drift, e.pos.distance_to(spot))
		check(hp_mid < wd.core.max_hp and wd.core.hp < hp_mid, "從 %s 接近：持續打到核心 (%.0f → %.0f)" % [case[0], hp_mid, wd.core.hp])
		check(drift < 0.01, "從 %s 接近：開火時位置穩定 (%.3f)" % [case[0], drift])
		check(wd.building_at(Vector2i(floori(e.pos.x), floori(e.pos.y))) == null, "沒有走進建築格 (%.2f, %.2f)" % [e.pos.x, e.pos.y])


## 完全封死的混合防線：整排牆中間有一格輸送帶。敵人正對著牆出發，選便宜的輸送帶當突破口，牆一面都沒被打穿。
func test_sealed_mixed_line_breaks_cheapest() -> void:
	var wd := blank_world()
	wd.resources.copper = 10000
	for y in 12:
		if y == 2:
			check(wd.place("conveyor", Vector2i(10, y), 0), "放輸送帶 (10, 2)")
		else:
			check(wd.place("wall", Vector2i(10, y)), "放牆 (10, %d)" % y)
	wd.recompute_flow()
	var e := wd.spawn_enemy("crawler", Vector2(7.5, 6.5))
	e.radius = 0.28
	var crossed_at := -1.0
	for i in 600:
		wd.step()
		if crossed_at < 0.0 and e.pos.x > 11.0:
			crossed_at = e.pos.y
	var walls_lost := 0
	for y in 12:
		if y != 2 and wd.building_at(Vector2i(10, y)) == null:
			walls_lost += 1
	check(wd.building_at(Vector2i(10, 2)) == null, "輸送帶被打掉了")
	check(walls_lost == 0, "牆一面都沒被打穿 (%d)" % walls_lost)
	check(crossed_at >= 0.0 and absf(crossed_at - 2.5) < 1.0, "從輸送帶那格穿過去 (y = %.1f)" % crossed_at)


## #20：拆除只退一部分（rules.refund_ratio，每種資源各自無條件捨去）；沒寫是全額；改方向仍然免費。
func test_refund_ratio() -> void:
	check(defs.rules.refund_ratio == 0.5, "正式資料：拆除退一半")
	var wd := blank_world()
	wd.resources.copper = 1000
	wd.resources.ingot = 100
	check(wd.place("cannon", Vector2i(5, 5)), "放加農砲")
	var cost: Dictionary = defs.buildings.cannon.cost
	var cu: int = wd.resources.copper
	var ing: int = wd.resources.ingot
	check(wd.demolish(Vector2i(5, 5)), "拆加農砲")
	check(wd.resources.copper == cu + floori(cost.copper * 0.5) and wd.resources.ingot == ing + floori(cost.ingot * 0.5), "銅和合金各退一半 (%d, %d)" % [wd.resources.copper, wd.resources.ingot])
	check(wd.place("conveyor", Vector2i(6, 6), 0), "放輸送帶")
	cu = wd.resources.copper
	check(wd.demolish(Vector2i(6, 6)) and wd.resources.copper == cu, "1 銅的輸送帶退 0（捨去）")
	check(wd.place("conveyor", Vector2i(6, 6), 0), "再放輸送帶")
	cu = wd.resources.copper
	check(wd.place("conveyor", Vector2i(6, 6), 2) and wd.resources.copper == cu, "改方向仍然免費")
	var full := defs.duplicate(true)
	full.rules.erase("refund_ratio")
	var old := World.new(full, 20, 12, 1, false)
	old.place_core(Vector2i(15, 5))
	old.resources.copper = 100
	old.place("wall", Vector2i(3, 3))
	old.demolish(Vector2i(3, 3))
	check(old.refund_ratio == 1.0 and old.resources.copper == 100, "沒寫 refund_ratio：全額退費（舊資料）")
	for bad in [-0.1, 1.5]:
		var d := defs.duplicate(true)
		d.rules.refund_ratio = bad
		check(Defs.validate(d) == "rules.refund_ratio must be a number from 0 to 1", "refund_ratio %.1f 被拒絕：%s" % [bad, Defs.validate(d)])
	var odd := defs.duplicate(true)
	odd.rules.refund_ratio = 0.3333333333
	check(Defs.validate(odd).contains("whole percent"), "refund_ratio 必須是整數百分比：%s" % Defs.validate(odd))
	var third := defs.duplicate(true)
	third.rules.refund_ratio = 0.33
	var w33 := World.new(third, 20, 12, 1, false)
	check(w33.refund_amount(3) == 0 and w33.refund_amount(100) == 33 and w33.refund_amount(1) == 0, "33%%：3 銅退 0、100 退 33（整數計算、捨去）")
	var almost := defs.duplicate(true)
	almost.rules.refund_ratio = 0.99
	var w99 := World.new(almost, 20, 12, 1, false)
	check(w99.refund_amount(1) == 0 and w99.refund_amount(100) == 99, "99%%：1 銅退 0")


## 出生間隔不是步長的整數倍（0.35 秒 = 10.5 步）：連續出怪時保留跨步的剩餘時間，20 隻總共花 19 × 0.35 秒（誤差一步內）。
func test_spawn_interval_not_rounded() -> void:
	check(float(defs.rules.spawn_interval) == 0.35, "正式資料的出生間隔是 0.35 秒 (%.2f)" % float(defs.rules.spawn_interval))
	var wd := blank_world()
	wd.spawns = [Vector2i(1, 6)]
	for i in 20:
		wd.spawn_queue.append({"type": "crawler", "hp": 1.0})
	var times: Array = []
	var seen := 0
	for t in 300:
		wd.step()
		if wd.enemies.size() > seen:
			seen = wd.enemies.size()
			times.append(wd.time)
		for e in wd.enemies:
			e.speed = 0.0
	check(times.size() == 20, "20 隻都出生了 (%d)" % times.size())
	var span: float = times[-1] - times[0]
	var interval := float(defs.rules.spawn_interval)
	check(absf(span - 19 * interval) <= World.TICK + 1e-6, "總時間 %.3f 秒，接近 19 × %.2f" % [span, interval])
	# 佇列空了之後不累積：下一隻立刻出生，之後又照間隔
	for t in 60:
		wd.step()
	wd.spawn_queue.append({"type": "crawler", "hp": 1.0})
	wd.spawn_queue.append({"type": "crawler", "hp": 1.0})
	var n := wd.enemies.size()
	wd.step()
	check(wd.enemies.size() == n + 1, "佇列閒置後第一隻立刻出生")
	wd.step()
	check(wd.enemies.size() == n + 1, "第二隻要等出生間隔")


## #21 交叉器的測試場景：橫線（銅）從 (2, 3) 的鑽頭往東，直線（煤）從 (8, 0) 的鑽頭往南，在 (8, 3) 交叉。
## east_end / south_end：出口那一側鋪到哪一格（-1 代表那一側不鋪）。reverse = 反過來的順序建造。
func _junction_world(east_end: int = 12, south_end: int = 9, reverse: bool = false) -> World:
	var wd := blank_world()
	wd.resources.copper = 10000
	wd.set_terrain(Vector2i(2, 3), World.T_COPPER)
	wd.set_terrain(Vector2i(8, 0), World.T_COAL)
	var parts: Array = [["drill", Vector2i(2, 3), 0], ["drill", Vector2i(8, 0), 0], ["junction", Vector2i(8, 3), 0]]
	for x in range(3, 8):
		parts.append(["conveyor", Vector2i(x, 3), 0])
	for x in range(9, east_end + 1):
		parts.append(["conveyor", Vector2i(x, 3), 0])
	for y in range(1, 3):
		parts.append(["conveyor", Vector2i(8, y), 1])
	for y in range(4, south_end + 1):
		parts.append(["conveyor", Vector2i(8, y), 1])
	if reverse:
		parts.reverse()
	for part in parts:
		check(wd.place(part[0], part[1], part[2]), "放 %s %s" % [part[0], part[1]])
	return wd


## 一段輸送帶上的物品種類（給斷言用）。
func _items_on(wd: World, cells: Array) -> Dictionary:
	var count := {}
	for c in cells:
		var b := wd.building_at(c)
		if b != null:
			for it in b.items:
				count[it.item] = count.get(it.item, 0) + 1
	return count


func test_junction_crossing() -> void:
	var wd := _junction_world()
	run(wd, 40.0)
	var east := _items_on(wd, [Vector2i(9, 3), Vector2i(10, 3), Vector2i(11, 3), Vector2i(12, 3)])
	var south := _items_on(wd, [Vector2i(8, 4), Vector2i(8, 5), Vector2i(8, 6), Vector2i(8, 7), Vector2i(8, 8), Vector2i(8, 9)])
	check(east.get("copper", 0) > 0 and not east.has("coal"), "東邊只有銅 %s" % [east])
	check(south.get("coal", 0) > 0 and not south.has("copper"), "南邊只有煤 %s" % [south])


## 東邊的出口不鋪：銅的通道塞滿後停住，煤照樣往南走。
func test_junction_blocked_lane() -> void:
	var wd := _junction_world(-1)
	run(wd, 40.0)
	var j := wd.building_at(Vector2i(8, 3))
	var cap := int(defs.buildings.junction.capacity)
	check(j.lanes[0].size() == cap, "往東的通道塞滿 %d 個 (%d)" % [cap, j.lanes[0].size()])
	var south := _items_on(wd, [Vector2i(8, 4), Vector2i(8, 5), Vector2i(8, 6), Vector2i(8, 7), Vector2i(8, 8), Vector2i(8, 9)])
	check(south.get("coal", 0) >= 4 and not south.has("copper"), "往南的煤沒被擋住，也沒有銅轉彎過來 %s" % [south])


## 只有西邊進貨、東邊沒有出口：物品不會轉向南北，也不會倒退回西邊的輸送帶。
func test_junction_never_turns() -> void:
	var wd := blank_world()
	wd.resources.copper = 1000
	wd.place("junction", Vector2i(8, 3))
	wd.place("conveyor", Vector2i(7, 3), 0)   # 往東送進交叉器
	wd.place("conveyor", Vector2i(8, 2), 3)   # 北邊：往北離開
	wd.place("conveyor", Vector2i(8, 4), 1)   # 南邊：往南離開
	wd.place("router", Vector2i(6, 3))        # 分流器也接在西邊後面
	var belt := wd.building_at(Vector2i(7, 3))
	for i in 20:
		if belt.items.size() < World.CONVEYOR_CAP:
			belt.items.append({"item": "copper", "p": 1.0})
		wd.step()
	var j := wd.building_at(Vector2i(8, 3))
	check(wd.building_at(Vector2i(8, 2)).items.is_empty() and wd.building_at(Vector2i(8, 4)).items.is_empty(), "南北的輸送帶都沒收到東西（不轉向）")
	check(j.lanes[1].is_empty() and j.lanes[2].is_empty() and j.lanes[3].is_empty(), "只有往東的通道有東西")
	# 直接緊貼著測：西邊放一個空的分流器，東邊不鋪，貨從西邊送進去，等超過延遲也不會退回西邊
	var wd2 := blank_world()
	wd2.place("junction", Vector2i(8, 3))
	wd2.place("router", Vector2i(7, 3))
	var j2 := wd2.building_at(Vector2i(8, 3))
	check(wd2.offer(j2, "copper", Vector2i(7, 3)), "從西邊送進交叉器")
	for i in wd2.junction_ticks() * 3:
		wd2.step()
	check(j2.lanes[0].size() == 1 and wd2.building_at(Vector2i(7, 3)).out.is_empty(), "東邊堵住：貨留在往東的通道，沒有退回西邊緊貼的分流器")
	check(not wd.offer(j, "copper", Vector2i(7, 3)) and j.lanes[0].size() == int(defs.buildings.junction.capacity), "往東的通道滿了就拒收")
	check(wd.offer(j, "coal", Vector2i(8, 2)) and j.lanes[1].size() == 1, "其他方向的通道照樣收（北邊進來往南）")
	check(not wd.offer(j, "coal", Vector2i(10, 3)), "不相鄰的來源不收")


## 物品在交叉器裡待 junction_ticks() 步才出去（時間由資料決定），進來的同一步不會出去。
func test_junction_delay_and_capacity() -> void:
	var wd := blank_world()
	wd.place("junction", Vector2i(8, 3))
	wd.place("conveyor", Vector2i(9, 3), 0)
	var j := wd.building_at(Vector2i(8, 3))
	var wait := wd.junction_ticks()
	check(wait == maxi(1, ceili(float(defs.buildings.junction.time) / World.TICK - 1.0e-6)), "延遲 %d 步" % wait)
	check(wd.offer(j, "copper", Vector2i(7, 3)), "從西邊收進來")
	for i in wait - 1:
		wd.step()
	check(j.lanes[0].size() == 1, "第 %d 步還在交叉器裡" % (wait - 1))
	wd.step()
	check(j.lanes[0].is_empty() and wd.building_at(Vector2i(9, 3)).items.size() == 1, "第 %d 步送到東邊的輸送帶" % wait)


## 兩個交叉器排在一起：物品直直穿過兩個。
func test_junction_chain() -> void:
	var wd := blank_world()
	wd.resources.copper = 1000
	wd.place("conveyor", Vector2i(6, 3), 0)
	wd.place("junction", Vector2i(7, 3))
	wd.place("junction", Vector2i(8, 3))
	wd.place("conveyor", Vector2i(9, 3), 0)
	wd.place("conveyor", Vector2i(10, 3), 0)
	var src := wd.building_at(Vector2i(6, 3))
	for i in 3 * 2 * wd.junction_ticks() + 90:   # 夠送 3 個以上穿過兩個交叉器（依資料的延遲計算）
		if src.items.is_empty():
			src.items.append({"item": "coal", "p": 1.0})
		wd.step()
	var got := _items_on(wd, [Vector2i(9, 3), Vector2i(10, 3)])
	check(got.get("coal", 0) >= 3, "穿過兩個交叉器送到東邊 %s" % [got])


## 同樣的配置，不論建造順序，結果都一樣。
func test_junction_build_order() -> void:
	var a := _junction_world(12, 9, false)
	var b := _junction_world(12, 9, true)
	run(a, 30.0)
	run(b, 30.0)
	var same := true
	for y in 12:
		for x in 20:
			var ba := a.building_at(Vector2i(x, y))
			var bb := b.building_at(Vector2i(x, y))
			if ba == null or bb == null:
				same = same and ba == null and bb == null   # 兩邊都空才算相同
				continue
			same = same and ba.type == bb.type and str(ba.items) == str(bb.items) and str(ba.lanes) == str(bb.lanes) and str(ba.out) == str(bb.out)
	check(same, "反向建造的物品位置完全相同")


func test_junction_validation() -> void:
	for pair in [[0.0, "capacity"], [1.5, "capacity"], [11.0, "capacity"]]:
		var d := defs.duplicate(true)
		d.buildings.junction.capacity = pair[0]
		check(Defs.validate(d).contains("buildings.junction.capacity"), "capacity %.1f 被拒絕：%s" % [pair[0], Defs.validate(d)])
	var t := defs.duplicate(true)
	t.buildings.junction.time = 0.0
	check(Defs.validate(t) == "buildings.junction.time must be greater than 0", "time 0 被拒絕：%s" % Defs.validate(t))
	var old := defs.duplicate(true)
	old.buildings.erase("junction")
	for level in old.levels:
		if level.has("buildable"):
			level.buildable.erase("junction")
	check(Defs.validate(old) == "", "沒有交叉器的舊資料照樣通過：%s" % Defs.validate(old))


## 兩個塞滿的交叉器串在一起，出口一打開：往東和往西（鏡像）每一步的存量都一樣（不依更新順序）。
func _full_chain(east: bool) -> World:
	var wd := blank_world()
	wd.resources.copper = 1000
	var a := Vector2i(7, 3) if east else Vector2i(9, 3)   # 上游
	var b := Vector2i(8, 3)                                 # 下游
	wd.place("junction", a)
	wd.place("junction", b)
	var lane := 0 if east else 2
	var cap := int(defs.buildings.junction.capacity)
	for j in [wd.building_at(a), wd.building_at(b)]:
		for i in cap:
			j.lanes[lane].append({"item": "copper", "tick": wd.tick_no - wd.junction_ticks()})   # 已經到期
	return wd


func test_junction_chain_mirror() -> void:
	var east := _full_chain(true)
	var west := _full_chain(false)
	east.place("conveyor", Vector2i(9, 3), 0)    # 打開出口
	west.place("conveyor", Vector2i(7, 3), 2)
	var same := true
	var log: Array = []
	for i in 20:
		east.step()
		west.step()
		var e := [east.building_at(Vector2i(7, 3)).lanes[0].size(), east.building_at(Vector2i(8, 3)).lanes[0].size()]
		var w := [west.building_at(Vector2i(9, 3)).lanes[2].size(), west.building_at(Vector2i(8, 3)).lanes[2].size()]
		if e != w and same:
			same = false
			log = [i + 1, e, w]
	check(same, "往東、往西每一步的上下游存量都一樣 %s" % [log])
	# 空位要下一步才能用：開通後第 1 步下游送出一件、上游仍滿；第 2 步上游才補進那個空位
	var cap := int(defs.buildings.junction.capacity)
	var c := _full_chain(true)
	c.place("conveyor", Vector2i(9, 3), 0)
	c.step()
	var up: Array = c.building_at(Vector2i(7, 3)).lanes[0]
	var down: Array = c.building_at(Vector2i(8, 3)).lanes[0]
	check(down.size() == cap - 1 and up.size() == cap, "第 1 步：下游送出一件 (%d)、上游仍滿 (%d)" % [down.size(), up.size()])
	c.step()
	check(up.size() == cap - 1 and down.size() >= cap - 1, "第 2 步：上游才補進下游的空位 (上 %d、下 %d)" % [up.size(), down.size()])


## 鑽頭和分流器直接貼著交叉器交貨：都直直穿過去。
func test_junction_direct_feeds() -> void:
	var wd := blank_world()
	wd.resources.copper = 1000
	wd.set_terrain(Vector2i(7, 3), World.T_COPPER)
	wd.place("drill", Vector2i(7, 3))          # 鑽頭在交叉器西邊
	wd.place("junction", Vector2i(8, 3))
	wd.place("conveyor", Vector2i(9, 3), 0)    # 東邊出口
	wd.place("router", Vector2i(8, 4))         # 分流器在交叉器南邊
	wd.place("conveyor", Vector2i(8, 2), 3)    # 北邊出口
	var router := wd.building_at(Vector2i(8, 4))
	for i in 300:
		if router.out.is_empty():
			wd.offer(router, "coal", Vector2i(8, 5))   # 從南邊餵煤給分流器
		wd.step()
	var east := wd.building_at(Vector2i(9, 3)).items
	var north := wd.building_at(Vector2i(8, 2)).items
	check(not east.is_empty() and east.all(func(it): return it.item == "copper"), "鑽頭的銅穿過交叉器到東邊 (%d)" % east.size())
	check(not north.is_empty() and north.all(func(it): return it.item == "coal"), "分流器的煤穿過交叉器到北邊 (%d)" % north.size())


## 交叉器直接送進分流器（再進核心）：往東和往西（鏡像）每一步的核心收貨量都一樣。
func _junction_router(east: bool) -> World:
	var wd := World.new(defs, 20, 12, 1, false)
	wd.place_core(Vector2i(7, 8))   # 核心 (7..9, 8..10) 在兩邊分流器的正下方，分流器只會往下送進核心
	wd.wave_timer = 1.0e6
	var j := Vector2i(6, 7) if east else Vector2i(10, 7)
	var r := Vector2i(7, 7) if east else Vector2i(9, 7)
	wd.place("junction", j)
	wd.place("router", r)
	var lane := 0 if east else 2
	for i in int(defs.buildings.junction.capacity):
		wd.building_at(j).lanes[lane].append({"item": "copper", "tick": wd.tick_no - wd.junction_ticks()})
	return wd


func test_junction_to_router_mirror() -> void:
	var e := _junction_router(true)
	var w := _junction_router(false)
	var e0: int = e.resources.copper   # 蓋完之後的銅，之後只比核心收到的增量
	var w0: int = w.resources.copper
	var same := true
	var log: Array = []
	for i in 20:
		e.step()
		w.step()
		if e.resources.copper - e0 != w.resources.copper - w0 and same:
			same = false
			log = [i + 1, e.resources.copper - e0, w.resources.copper - w0]
	check(same, "交叉器 → 分流器 → 核心：往東和往西每一步收到一樣多 %s" % [log])
	var cap := int(defs.buildings.junction.capacity)
	check(e.resources.copper - e0 == cap and w.resources.copper - w0 == cap, "核心收到全部 %d 個銅 (%d, %d)" % [cap, e.resources.copper - e0, w.resources.copper - w0])


## #16 建造無人機：正式地圖（generate）且 rules.drone 有寫時才有，從核心出發；空白測試地圖沒有，到處都能蓋。
func _drone_world() -> World:
	var wd := World.new(defs)   # 正式的第 1 關地圖
	wd.resources.copper = 10000
	wd.wave_timer = 1.0e6
	return wd


## 從 (x0, y) 往左找第一格空地（給範圍測試找可以蓋的地方）。
func _ground_left_of(wd: World, x0: int, y: int) -> Vector2i:
	for x in range(x0, -1, -1):
		var c := Vector2i(x, y)
		if wd.get_terrain(c) == World.T_GROUND and wd.building_at(c) == null:
			return c
	return Vector2i(-1, -1)


func test_drone_build_range() -> void:
	var wd := _drone_world()
	check(wd.has_drone and wd.drone_pos == wd.core.center(), "正式地圖有無人機，從核心出發 %s" % wd.drone_pos)
	check(wd.drone_range == float(defs.rules.drone.range) and wd.drone_speed == float(defs.rules.drone.speed), "範圍和速度來自資料")
	var blank := blank_world()
	check(not blank.has_drone and blank.in_build_range(Vector2i(0, 0)), "空白測試地圖沒有無人機，到處都在範圍內")
	var cy := int(wd.core.center().y)
	var near := _ground_left_of(wd, int(wd.core.center().x) - 4, cy)
	var far := _ground_left_of(wd, int(wd.core.center().x - wd.drone_range) - 3, cy)
	check(near.x >= 0 and far.x >= 0, "找到範圍內外的空地 %s %s" % [near, far])
	check(wd.in_build_range(near) and wd.can_place("wall", near) == "", "範圍內可以蓋")
	check(not wd.in_build_range(far) and wd.can_place("wall", far) == World.MSG_RANGE, "範圍外不能蓋：%s" % wd.can_place("wall", far))
	check(not wd.place("wall", far) and wd.building_at(far) == null, "place() 也拒絕")
	# 範圍外但有別的原因：照舊回報那個原因（範圍只在是唯一阻礙時才回報）
	var rock := Vector2i(-1, -1)
	for y in wd.h:
		for x in wd.w:
			var c := Vector2i(x, y)
			if rock.x < 0 and wd.get_terrain(c) == World.T_ROCK and not wd.in_build_range(c):
				rock = c
	check(rock.x >= 0 and wd.can_place("wall", rock) == "Cannot build on rock", "範圍外的岩石：回報岩石")
	wd.drone_pos = Vector2(far) + Vector2(0.5, 0.5)
	check(wd.can_place("wall", far) == "" and wd.place("wall", far), "無人機飛過去之後就能蓋")
	# 剛好在範圍邊上也算
	wd.drone_pos = Vector2(far) + Vector2(0.5, 0.5) + Vector2(wd.drone_range, 0)
	check(wd.in_build_range(far), "距離剛好等於範圍也算在內")


func test_drone_blocks_rotate_swap_demolish() -> void:
	var wd := _drone_world()
	var cy := int(wd.core.center().y)
	var c := _ground_left_of(wd, int(wd.core.center().x) - 4, cy)
	check(wd.place("conveyor", c, 0), "範圍內放輸送帶")
	var cu: int = wd.resources.copper
	wd.drone_pos = Vector2(c) + Vector2(0.5, 0.5) + Vector2(wd.drone_range + 2.0, 0)   # 飛遠
	wd.drone_pos = wd.drone_pos.clamp(Vector2.ZERO, Vector2(wd.w, wd.h))
	if wd.in_build_range(c):   # 地圖右邊太窄就往左飛
		wd.drone_pos = Vector2(c) + Vector2(0.5, 0.5) - Vector2(wd.drone_range + 2.0, 0)
	check(not wd.in_build_range(c), "輸送帶在範圍外了")
	check(not wd.place("conveyor", c, 1) and wd.building_at(c).rot == 0, "範圍外不能改方向")
	check(wd.can_place("router", c) == World.MSG_RANGE, "範圍外互換：can_place 回報範圍 (%s)" % wd.can_place("router", c))
	check(not wd.place("router", c) and wd.building_at(c).type == "conveyor", "範圍外不能互換")
	check(not wd.demolish(c) and wd.building_at(c) != null, "範圍外不能拆")
	check(wd.resources.copper == cu, "資源沒變")
	wd.drone_pos = Vector2(c) + Vector2(0.5, 0.5)
	check(wd.place("conveyor", c, 1) and wd.building_at(c).rot == 1, "飛回來就能改方向")
	check(wd.demolish(c), "飛回來就能拆")


func test_drone_movement() -> void:
	var wd := _drone_world()
	var start := wd.drone_pos
	wd.move_drone(Vector2.LEFT, 0.5)
	check(wd.drone_pos.is_equal_approx(start + Vector2.LEFT * wd.drone_speed * 0.5), "往左飛 速度 × 時間 %s" % wd.drone_pos)
	var p := wd.drone_pos
	wd.move_drone(Vector2(1, 1), 0.25)
	check(is_equal_approx(wd.drone_pos.distance_to(p), wd.drone_speed * 0.25), "斜飛也是同樣的速度（方向正規化）")
	wd.spawn_radius = 0.0   # 這裡只測地圖邊界（地圖左邊是出生區，另外在 test_spawn_zone 測）
	wd.move_drone(Vector2.LEFT, 100.0)
	check(wd.drone_pos.x == 0.0, "不會飛出地圖左邊 %s" % wd.drone_pos)
	wd.move_drone(Vector2(1, 1), 100.0)
	check(wd.drone_pos == Vector2(wd.w, wd.h), "不會飛出地圖右下 %s" % wd.drone_pos)
	var blank := blank_world()
	blank.move_drone(Vector2.LEFT, 1.0)
	check(blank.drone_pos == Vector2.ZERO and not blank.has_drone, "沒有無人機時移動沒有作用")


func test_drone_validation() -> void:
	var none := defs.duplicate(true)
	none.rules.erase("drone")
	check(Defs.validate(none) == "", "沒寫 drone 的舊資料照樣通過")
	check(not World.new(none).has_drone, "沒寫 drone：沒有無人機")
	for bad in [["speed", 0.0], ["range", -1.0]]:
		var d := defs.duplicate(true)
		d.rules.drone[bad[0]] = bad[1]
		check(Defs.validate(d) == "rules.drone.speed and range must be greater than 0", "%s = %.1f 被拒絕：%s" % [bad[0], bad[1], Defs.validate(d)])
	var missing := defs.duplicate(true)
	missing.rules.drone.erase("range")
	check(Defs.validate(missing).contains("rules.drone.range"), "缺少 range 會回報：%s" % Defs.validate(missing))
	var wrong := defs.duplicate(true)
	wrong.rules.drone = 5.0
	check(Defs.validate(wrong) == "rules.drone must be an object", "drone 不是物件被拒絕")


## #16 第 2 部分：建造時間。在核心附近找幾格連續的空地（給工地測試用）。
func _ground_row_near_core(wd: World, n: int) -> Array:
	var cc := wd.core.center()
	for dy in range(-6, 7):
		for dx in range(-9, -2):
			var start := Vector2i(int(cc.x) + dx, int(cc.y) + dy)
			var ok := true
			for i in n:
				var c := start + Vector2i(i, 0)
				ok = ok and wd.in_bounds(c) and wd.get_terrain(c) == World.T_GROUND and wd.building_at(c) == null and wd.in_build_range(c)
			if ok:
				var cells: Array = []
				for i in n:
					cells.append(start + Vector2i(i, 0))
				return cells
	return []


## 放下後先是工地；依資料的時間完工（整數步），耐久從 10% 長到滿。
func test_site_builds_in_time() -> void:
	var wd := _drone_world()
	var c: Vector2i = _ground_row_near_core(wd, 1)[0]
	check(wd.place("wall", c), "放牆")
	var b := wd.building_at(c)
	check(b.site and wd.sites == [b], "先是工地，排進施工佇列")
	check(is_equal_approx(b.hp, b.max_hp * World.SITE_START_HP), "工地耐久從 10%% 開始 (%.1f)" % b.hp)
	check(not wd.buildings_of("wall").has(b), "工地不在運作中的建築清單")
	check(wd.can_place("wall", c) == "This tile is already occupied", "工地佔住格子")
	var ticks := ceili(float(defs.buildings.wall.build_time) / World.TICK - 1.0e-6)
	for i in ticks - 1:
		wd.step()
	check(b.site, "第 %d 步還沒蓋好" % (ticks - 1))
	wd.step()
	check(not b.site and wd.sites.is_empty() and b.hp == b.max_hp, "第 %d 步蓋好，耐久滿 (%.1f)" % [ticks, b.hp])
	check(wd.buildings_of("wall").has(b), "蓋好後加進運作清單")


## 一次蓋一個，照放下的順序；範圍外的工地先等，無人機飛過去才蓋。
func test_site_queue_and_range() -> void:
	var wd := _drone_world()
	var cells := _ground_row_near_core(wd, 3)
	for c in cells:
		check(wd.place("conveyor", c, 0), "放輸送帶 %s" % c)
	var a := wd.building_at(cells[0])
	var b := wd.building_at(cells[1])
	var c3 := wd.building_at(cells[2])
	wd.step()
	check(wd.building_site == a and b.build_left == b.build_total, "先蓋第一個放的，其他等著")
	while a.site:
		wd.step()
	check(b.site and c3.site, "第一個蓋好時，後面兩個還沒蓋")
	# 無人機飛走：第二個在範圍外就先跳過，蓋範圍內的
	wd.drone_pos = Vector2(cells[2]) + Vector2(0.5, 0.5) + Vector2(wd.drone_range - 0.6, 0)
	if wd.in_build_range(cells[1]):
		wd.drone_pos = Vector2(cells[2]) + Vector2(0.5, 0.5) + Vector2(0, wd.drone_range - 0.6)
	var second_in: bool = wd.in_build_range(cells[1])
	var third_in: bool = wd.in_build_range(cells[2])
	check(not second_in and third_in, "前提：第二個在範圍外、第三個在範圍內")
	wd.step()
	check(wd.building_site == c3 and b.build_left == b.build_total, "第二個在範圍外：先蓋第三個")
	wd.drone_pos = wd.core.center()
	wd.drone_pos = Vector2(cells[1]) + Vector2(0.5, 0.5)
	for i in 200:
		wd.step()
	check(not b.site and not c3.site, "飛回來之後全部蓋好")
	# 範圍外完全沒有工地可蓋：什麼都不做
	var far := _drone_world()
	var fc: Vector2i = _ground_row_near_core(far, 1)[0]
	far.place("wall", fc)
	far.drone_pos = Vector2(fc) + Vector2(0.5, 0.5) + Vector2(far.drone_range + 2.0, 0)
	far.drone_pos = far.drone_pos.clamp(Vector2.ZERO, Vector2(far.w, far.h))
	if far.in_build_range(fc):
		far.drone_pos = Vector2(fc) + Vector2(0.5, 0.5) - Vector2(far.drone_range + 2.0, 0)
	var left := far.building_at(fc).build_left
	for i in 60:
		far.step()
	check(far.building_site == null and far.building_at(fc).build_left == left, "範圍外的工地不會進展")


## 完工前完全不運作：不收貨、不收水、不開火、不挖礦。
func test_site_does_nothing() -> void:
	var wd := _drone_world()
	var cells := _ground_row_near_core(wd, 2)
	wd.place("conveyor", cells[0], 0)
	var belt := wd.building_at(cells[0])
	check(not wd.offer(belt, "copper", cells[0] - Vector2i(1, 0)), "輸送帶工地不收貨")
	wd.place("turret", cells[1])
	var t := wd.building_at(cells[1])
	t.ammo = 30
	var e := wd.spawn_enemy("crawler", Vector2(cells[1]) + Vector2(2.5, 0.5))
	e.speed = 0.0
	wd.step()
	check(t.shots == 0 and e.hp == e.max_hp, "砲塔工地不開火")
	# 鑽頭工地：放在礦上、不挖
	var ore := Vector2i(-1, -1)
	for y in wd.h:
		for x in wd.w:
			if ore.x < 0 and wd.get_terrain(Vector2i(x, y)) == World.T_COPPER:
				ore = Vector2i(x, y)
	wd.drone_pos = Vector2(ore) + Vector2(0.5, 0.5)
	wd.place("drill", ore)
	var d := wd.building_at(ore)
	d.build_left = 1.0e9   # 一直是工地
	d.build_total = 1.0e9
	for i in 200:
		wd.step()
	check(d.site and d.out.is_empty() and d.progress == 0.0, "鑽頭工地不挖礦")
	# 第 2 關：水管工地不收水
	var l2 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[1])
	l2.resources.copper = 1000
	var pc: Vector2i = _ground_row_near_core(l2, 1)[0]
	check(l2.place("pipe", pc, 0), "第 2 關放水管")
	check(l2.water_room(l2.building_at(pc), pc - Vector2i(1, 0)) == 0.0, "水管工地不收水")


## 取消工地全額退費；換掉工地也全額退；被敵人打爆就從佇列拿掉。
func test_site_cancel_swap_destroy() -> void:
	var wd := _drone_world()
	var cells := _ground_row_near_core(wd, 3)
	var cu: int = wd.resources.copper
	wd.place("wall", cells[0])
	check(wd.demolish(cells[0]) and wd.resources.copper == cu and wd.sites.is_empty(), "取消牆的工地：全額退費 (%d → %d)" % [cu, wd.resources.copper])
	wd.place("wall", cells[0])
	wd.finish_all_sites()
	cu = wd.resources.copper
	wd.demolish(cells[0])
	check(wd.resources.copper == cu + wd.refund_amount(int(defs.buildings.wall.cost.copper)), "蓋好的牆照舊退一半")
	wd.place("conveyor", cells[1], 0)
	cu = wd.resources.copper
	check(wd.place("router", cells[1]), "把輸送帶工地換成分流器")
	var r := wd.building_at(cells[1])
	check(r.type == "router" and r.site and wd.sites == [r], "換上去的分流器也是工地")
	check(wd.resources.copper == cu - int(defs.buildings.router.cost.copper) + int(defs.buildings.conveyor.cost.copper), "被換掉的輸送帶工地全額退費")
	wd.place("wall", cells[2])
	var w2 := wd.building_at(cells[2])
	wd.damage_building(w2, w2.hp + 1.0)
	check(wd.building_at(cells[2]) == null and not wd.sites.has(w2), "工地被打爆：消失、從佇列拿掉")


## 沒有無人機（測試地圖）或資料沒寫 build_time：立刻蓋好；build_time 不能是負的。
func test_site_instant_without_drone() -> void:
	var wd := blank_world()
	wd.place("wall", Vector2i(3, 3))
	check(not wd.building_at(Vector2i(3, 3)).site and wd.sites.is_empty(), "沒有無人機：立刻蓋好")
	var old := defs.duplicate(true)
	for type in old.buildings:
		old.buildings[type].erase("build_time")
	check(Defs.validate(old) == "", "沒寫 build_time 的舊資料照樣通過")
	var ow := World.new(old)
	ow.resources.copper = 1000
	var c: Vector2i = _ground_row_near_core(ow, 1)[0]
	ow.place("wall", c)
	check(ow.has_drone and not ow.building_at(c).site, "有無人機但沒寫 build_time：立刻蓋好")
	var bad := defs.duplicate(true)
	bad.buildings.wall.build_time = -1.0
	check(Defs.validate(bad) == "buildings.wall.build_time must be a number of seconds (0 or more)", "負的 build_time 被拒絕：%s" % Defs.validate(bad))


## 「正在蓋的工地」在完工、被拆、被換掉、被打爆、無人機飛離範圍、遊戲結束時都不會留著舊的（光束和提示不會指錯）。
func test_building_site_cleared() -> void:
	for how in ["finish", "demolish", "swap", "destroy", "fly", "lost", "won"]:
		var wd := _drone_world()
		var c: Vector2i = _ground_row_near_core(wd, 1)[0]
		wd.place("conveyor", c, 0)
		wd.step()
		var b := wd.building_at(c)
		check(wd.building_site == b, "%s：先在蓋" % how)
		match how:
			"finish":
				while b.site:
					wd.step()
			"demolish":
				wd.demolish(c)
			"swap":
				wd.place("router", c)
			"destroy":
				wd.damage_building(b, b.hp + 1.0)
			"fly":
				wd.move_drone(Vector2.LEFT, 100.0)
			"lost":
				wd.damage_building(wd.core, wd.core.hp + 1.0)
			"won":
				wd.state = "won"
		if how == "swap":   # 換成的新工地接著蓋，不是舊的那個
			check(wd.building_site != b and wd.building_site == wd.building_at(c) and wd.building_at(c).type == "router", "swap 之後：正在蓋的是新的 router 工地")
		else:
			check(wd.building_site == null, "%s 之後：沒有正在蓋的工地" % how)
	# 飛走再飛回來：又是它（不用等下一步）
	var w2 := _drone_world()
	var c2: Vector2i = _ground_row_near_core(w2, 1)[0]
	w2.place("wall", c2)
	var start := w2.drone_pos
	w2.move_drone(Vector2.LEFT, 100.0)
	check(w2.building_site == null, "飛走：沒有正在蓋的")
	w2.drone_pos = start
	check(w2.building_site == w2.building_at(c2), "飛回來（還沒走下一步）：馬上又是它")
	# 連續兩個工地：第一個完工的那一步，第二個馬上接上（光束不會斷一下）
	var w3 := _drone_world()
	var row: Array = _ground_row_near_core(w3, 2)
	w3.place("conveyor", row[0], 0)
	w3.place("conveyor", row[1], 0)
	var first := w3.building_at(row[0])
	while first.site:
		w3.step()
	check(w3.building_site == w3.building_at(row[1]), "第一個完工的同一步：正在蓋的就是第二個")


## 施工中途受的傷會留著：完工時耐久 = 滿血 − 受的傷（不管 build_time 是不是步長的整數倍）。
func test_site_keeps_damage() -> void:
	for t in [float(defs.buildings.wall.build_time), 0.25]:
		var d := defs.duplicate(true)
		d.buildings.wall.build_time = t
		var wd := World.new(d)
		wd.resources.copper = 1000
		wd.wave_timer = 1.0e6
		var c: Vector2i = _ground_row_near_core(wd, 1)[0]
		wd.place("wall", c)
		var b := wd.building_at(c)
		wd.step()
		wd.damage_building(b, 10.0)
		while b.site:
			wd.step()
		check(is_equal_approx(b.hp, b.max_hp - 10.0), "build_time %.2f：完工耐久 %.3f = 滿血 − 10" % [t, b.hp])
	# 沒受傷的就剛好滿血（1.1 秒、250 耐久每步的增量會往下捨入，以前差一點點，血條就一直顯示）
	for t in [1.1, 2.2, float(defs.buildings.wall.build_time)]:
		var d := defs.duplicate(true)
		d.buildings.wall.build_time = t
		d.buildings.wall.hp = 250
		var wd := World.new(d)
		wd.resources.copper = 1000
		wd.wave_timer = 1.0e6
		var c: Vector2i = _ground_row_near_core(wd, 1)[0]
		wd.place("wall", c)
		var b := wd.building_at(c)
		while b.site:
			wd.step()
		check(b.hp == b.max_hp, "build_time %.1f：沒受傷完工就是滿血（差 %s）" % [t, str(b.max_hp - b.hp)])


## 敵人出生區（像 Mindustry 的 drop zone）：離出生點中心不到 rules.spawn_radius 格的格子都不能蓋。
func test_spawn_zone() -> void:
	var wd := _drone_world()
	check(wd.spawn_radius == float(defs.rules.spawn_radius) and wd.spawn_radius > 0.0, "正式資料有出生區半徑 (%.1f)" % wd.spawn_radius)
	var inside := 0
	var outside := 0
	for s in wd.spawns:
		var sc := Vector2(s) + Vector2(0.5, 0.5)
		for y in range(s.y - 9, s.y + 10):
			for x in range(s.x - 9, s.x + 10):
				var c := Vector2i(x, y)
				if not wd.in_bounds(c) or wd.get_terrain(c) != World.T_GROUND or wd.building_at(c) != null:
					continue
				var d := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(sc)
				var other := false   # 這一格在另一個出生區裡（第 1 關的出生區連在一起）
				for s2 in wd.spawns:
					other = other or (s2 != s and (Vector2(c) + Vector2(0.5, 0.5)).distance_to(Vector2(s2) + Vector2(0.5, 0.5)) < wd.spawn_radius)
				wd.drone_pos = Vector2(c) + Vector2(0.5, 0.5) + Vector2(wd.spawn_radius + 2.0, 0)   # 無人機在旁邊（範圍內）
				if d < wd.spawn_radius:
					inside += 1
					if wd.can_place("wall", c) != World.MSG_SPAWN or wd.place("wall", c):
						check(false, "出生區裡的 %s（離出生點 %.2f 格）不能蓋" % [c, d])
				elif d < wd.spawn_radius + 1.5 and not other and wd.in_build_range(c):
					outside += 1
					check(wd.can_place("wall", c) == "", "出生區外的 %s（%.2f 格）可以蓋：%s" % [c, d, wd.can_place("wall", c)])
	check(inside > 50 and outside > 5, "前提：出生區裡外都有空地可以試（裡面 %d、外面 %d）" % [inside, outside])
	check(wd.can_place("drill", Vector2i(-1, -1)) == "Outside the map", "地圖外照舊回報 Outside the map")
	# 每一關的出生區裡都沒有銅、煤或水（玩家需要的資源不會被擋住）
	for li in defs.levels.size():
		var lw := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[li])
		var blocked := 0
		for y in lw.h:
			for x in lw.w:
				var t := lw.get_terrain(Vector2i(x, y))
				if (World.ORE_ITEM.has(t) or t == World.T_WATER) and lw.in_spawn_zone(Vector2(x, y) + Vector2(0.5, 0.5)):
					blocked += 1
		check(lw.error == "" and blocked == 0, "第 %d 關：出生區裡沒有礦或水（%d 格）" % [li + 1, blocked])
	# 沒寫 spawn_radius（舊資料）：沒有出生區
	var old := defs.duplicate(true)
	old.rules.erase("spawn_radius")
	check(Defs.validate(old) == "", "沒寫 spawn_radius 的舊資料照樣通過")
	var ow := World.new(old)
	ow.resources.copper = 1000
	var near: Vector2i = ow.spawns[0] + Vector2i(2, 0)   # 出生點周圍 2.5 格一定是空地
	ow.drone_pos = Vector2(near) + Vector2(0.5, 0.5)
	check(ow.spawn_radius == 0.0 and not ow.in_spawn_zone(Vector2(ow.spawns[0]) + Vector2(0.5, 0.5)), "沒寫 spawn_radius：沒有出生區")
	check(ow.get_terrain(near) == World.T_GROUND and ow.can_place("wall", near) == "", "沒寫 spawn_radius：出生點旁邊可以蓋")
	# 資料檢查
	for bad in [-1.0, "7"]:
		var bd := defs.duplicate(true)
		bd.rules.spawn_radius = bad
		check(Defs.validate(bd) == "rules.spawn_radius must be a number of tiles (0 or more)", "spawn_radius = %s 被拒絕：%s" % [bad, Defs.validate(bd)])
	# 核心在出生區裡：地圖建不出來，錯誤訊息說清楚
	var tiny := World.new(defs, 16, 8)
	check(tiny.error.contains("inside an enemy spawn zone"), "小地圖的核心在出生區裡：%s" % tiny.error)


## 無人機飛不進出生區：直直撞過去會停在邊上，斜著碰到會沿著邊滑；已經在裡面的可以飛出來。
func test_spawn_zone_drone() -> void:
	var wd := _drone_world()
	var R := wd.spawn_radius
	var s: Vector2 = Vector2(wd.spawns[0]) + Vector2(0.5, 0.5)   # 第 1 關中間的出生點（左邊）
	var nearest := func() -> float:
		var d := INF
		for sp in wd.spawns:
			d = minf(d, wd.drone_pos.distance_to(Vector2(sp) + Vector2(0.5, 0.5)))
		return d
	wd.drone_pos = s + Vector2(R + 5.0, 0.0)
	for i in 200:
		wd.move_drone(Vector2.LEFT, 1.0 / 60.0)
	check(not wd.in_spawn_zone(wd.drone_pos) and nearest.call() < R + 0.05, "直直往出生點飛：停在出生區邊上（離出生點 %.3f 格）" % nearest.call())
	# 斜斜碰到邊：沿著邊滑（還在動，但一直在外面）
	wd.drone_pos = s + Vector2(R + 0.02, 0.0).rotated(-0.6)
	var before := wd.drone_pos
	var moved := 0.0
	for i in 60:
		var p := wd.drone_pos
		wd.move_drone(Vector2(-1.0, -0.2), 1.0 / 60.0)
		moved += p.distance_to(wd.drone_pos)
		if wd.in_spawn_zone(wd.drone_pos):
			check(false, "滑的時候跑進出生區了 %s" % wd.drone_pos)
			break
	check(moved > 1.0, "斜著碰到出生區：沿著邊滑（移動了 %.2f 格，從 %s 到 %s）" % [moved, before, wd.drone_pos])
	# 用鍵盤（四個方向、四個斜向）從出生區四周撞上去：一直在外面；不是正對圓心的會沿著邊滑
	var keys: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	var lone := World.new(defs.duplicate(true), 48, 32, World.DEFAULT_SEED, false)   # 空地圖、一個出生點在正中間：四周都能測
	lone.spawns = [Vector2i(24, 16)] as Array[Vector2i]
	lone.spawn_radius = R
	lone.has_drone = true
	lone.drone_speed = 8.0
	var cz := Vector2(24.5, 16.5)
	var stuck := 0
	var tries := 0
	for key in keys:
		for k in 16:
			var ang := TAU * k / 16.0
			var start := cz + Vector2.from_angle(ang) * (R + 0.5)
			if key.normalized().dot(cz - start) <= 0.0:   # 往外飛的不算撞
				continue
			lone.drone_pos = start
			var slid := 0.0
			var stayed := true
			for f in 30:
				var before_p := lone.drone_pos
				lone.move_drone(key, 1.0 / 60.0)
				slid += before_p.distance_to(lone.drone_pos)
				stayed = stayed and not lone.in_spawn_zone(lone.drone_pos)
			check(stayed, "按 %s 從 %d° 撞上去：一直在出生區外" % [key, roundi(rad_to_deg(ang))])
			var head_on := absf(key.normalized().dot((cz - start).normalized())) > 0.999
			tries += 1
			if not head_on and slid < 1.5:
				stuck += 1
				check(false, "按 %s 從 %d° 撞上去：沿著邊滑（只移動了 %.2f 格）" % [key, roundi(rad_to_deg(ang)), slid])
	check(tries > 40 and stuck == 0, "鍵盤撞出生區：%d 種撞法都沒卡住" % tries)
	# 一大步（dt 很大）也穿不過去：停在靠近的那一邊
	lone.drone_pos = cz + Vector2(R + 3.0, 0.0)
	lone.move_drone(Vector2.LEFT, 10.0)
	check(not lone.in_spawn_zone(lone.drone_pos) and lone.drone_pos.x > cz.x, "一步飛 80 格也穿不過出生區（停在 %s）" % lone.drone_pos)
	# 出生區跨過地圖邊（第 2 關上面的出生點）：沿著地圖上緣往左飛，大步不會穿過去，一般的步長會停在圓邊上
	var l2 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[1])
	var top: Vector2 = Vector2(l2.spawns[0]) + Vector2(0.5, 0.5)
	check(top.y < l2.spawn_radius, "前提：第 2 關的出生區跨過地圖上緣（出生點 y = %.1f）" % top.y)
	var meet := top.x + sqrt(l2.spawn_radius * l2.spawn_radius - top.y * top.y)   # 圓和地圖上緣的交點
	for big in [7.0, 10.0]:
		l2.drone_pos = Vector2(meet + 2.0, 0.0)
		l2.move_drone(Vector2.LEFT, big)
		check(not l2.in_spawn_zone(l2.drone_pos) and l2.drone_pos.x > top.x, "地圖上緣一步飛 %.0f 秒：沒穿過出生區（停在 %s）" % [big, l2.drone_pos])
	l2.drone_pos = Vector2(meet + 1.0, 0.0)
	for f in 60:
		l2.move_drone(Vector2.LEFT, 1.0 / 60.0)
	check(not l2.in_spawn_zone(l2.drone_pos) and l2.drone_pos.distance_to(Vector2(meet, 0.0)) < 0.05, "沿地圖上緣飛：停在圓和上緣的交點（%s，交點 x = %.3f）" % [l2.drone_pos, meet])
	for key: Vector2 in [Vector2.DOWN, Vector2(-1, 1)]:   # 停在交點後按下、左下：沿圓邊滑開
		l2.drone_pos = Vector2(meet + 1.0, 0.0)
		for f in 60:
			l2.move_drone(Vector2.LEFT, 1.0 / 60.0)
		var at := l2.drone_pos
		var stayed := true
		for f in 30:
			l2.move_drone(key, 1.0 / 60.0)
			stayed = stayed and not l2.in_spawn_zone(l2.drone_pos)
		check(stayed and l2.drone_pos.distance_to(at) > 0.5, "在圓和上緣的交點按 %s：沿圓邊滑開（%.2f 格）" % [key, l2.drone_pos.distance_to(at)])
	# 第 1 關兩個出生區的尖角：往尖角飛會一直前進到尖角，不會整步被丟掉；到了尖角按上或下能沿邊滑出來
	var a1: Vector2 = Vector2(wd.spawns[0]) + Vector2(0.5, 0.5)
	var b1: Vector2 = Vector2(wd.spawns[1]) + Vector2(0.5, 0.5)
	var dist := a1.distance_to(b1)
	check(dist < 2.0 * R, "前提：第 1 關前兩個出生區連在一起（%.1f 格）" % dist)
	var mid := (a1 + b1) * 0.5
	var across := (b1 - a1).normalized().orthogonal()
	if across.x < 0.0:
		across = -across
	var cusp := mid + across * sqrt(R * R - dist * dist * 0.25)   # 兩圓右邊的交點
	for big in [1.0 / 60.0, 0.25, 3.0]:
		wd.drone_pos = cusp + across * 3.0
		for f in (180 if big < 0.1 else 4):
			wd.move_drone(-across, big)
		check(not wd.in_spawn_zone(wd.drone_pos) and wd.drone_pos.distance_to(cusp) < 0.05, "往尖角飛（dt %.3f）：到了尖角（%s，尖角 %s）" % [big, wd.drone_pos, cusp])
	for key: Vector2 in [Vector2.UP, Vector2.DOWN]:
		wd.drone_pos = cusp + across * 3.0
		for f in 180:   # 從實際撞到尖角停下的地方出發
			wd.move_drone(-across, 1.0 / 60.0)
		var start_p := wd.drone_pos
		for f in 30:
			wd.move_drone(key, 1.0 / 60.0)
		check(not wd.in_spawn_zone(wd.drone_pos) and wd.drone_pos.distance_to(start_p) > 0.5, "在尖角按 %s：沿邊滑出來（移動 %.2f 格）" % [key, wd.drone_pos.distance_to(start_p)])
	# 亂飛很久也不會進去（含暫停時：move_drone 不看暫停）
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	wd.drone_pos = wd.core.center()
	var ever_inside := false
	var ever_out := false
	for i in 4000:
		wd.move_drone(Vector2.from_angle(rng.randf() * TAU), rng.randf_range(0.0, 0.2) if i % 10 != 0 else rng.randf_range(0.5, 8.0))
		ever_inside = ever_inside or wd.in_spawn_zone(wd.drone_pos)
		ever_out = ever_out or wd.drone_pos != wd.drone_pos.clamp(Vector2.ZERO, Vector2(wd.w, wd.h))
	check(not ever_inside and not ever_out, "亂飛 4000 次（夾雜大步）都沒有進出生區、沒有出地圖")
	# 32 位元浮點的擦邊大步（審查找到的例子）：不會差一點點滑進出生區
	wd.drone_pos = Vector2(40.5, 23.5 - pow(2.0, -19))
	wd.move_drone(Vector2.LEFT, 4.875)
	check(not wd.in_spawn_zone(wd.drone_pos), "擦著出生區邊的大步：還在外面（%s）" % wd.drone_pos)
	wd.move_drone(Vector2.RIGHT, 0.1)
	wd.move_drone(Vector2(-1, 0.05), 3.0)
	check(not wd.in_spawn_zone(wd.drone_pos), "接著再撞一次：還在外面")
	# 已經在出生區裡（例如資料改了）：可以飛出來
	wd.drone_pos = s + Vector2(1.0, 0.0)
	var d0: float = wd.drone_pos.distance_to(s)
	wd.move_drone(Vector2.RIGHT, 0.5)
	check(wd.drone_pos.distance_to(s) > d0, "在出生區裡：可以往外飛")


# ---------------------------------------------------------------- 電力（#17）

## 空白地圖上放一排電力建築（沒有無人機：立刻蓋好）；回傳 World。
func _power_world() -> World:
	var wd := blank_world()
	wd.resources.copper = 100000
	wd.resources.ingot = 1000
	return wd


func _feed_coal(wd: World, g, n: int) -> void:
	for i in n:
		wd.offer(g, "coal", g.pos + Vector2i(-1, 0))


## E1：發電機只收煤（最多 10 個），每 2 秒燒 1 個，燒的時候發電；沒煤就停。
func test_generator_fuel() -> void:
	var wd := _power_world()
	wd.place("generator", Vector2i(4, 4))
	var g = wd.building_at(Vector2i(4, 4))
	check(not wd.offer(g, "copper", Vector2i(3, 4)) and wd.offer(g, "coal", Vector2i(3, 4)), "發電機只收煤")
	_feed_coal(wd, g, 20)
	check(g.inv.coal == World.BUFFER_CAP, "最多存 %d 個煤 (%d)" % [World.BUFFER_CAP, g.inv.coal])
	g.inv.coal = 1
	var t := float(defs.buildings.generator.time)
	var burned_steps := 0
	for i in int(round(t / World.TICK)) + 10:
		wd.step()
		if g.burning:
			burned_steps += 1
	check(burned_steps == int(round(t / World.TICK)), "1 個煤燒 %.1f 秒（%d 步）" % [t, burned_steps])
	check(not g.burning and g.inv.coal == 0, "沒煤就不發電")
	# 輸送帶送煤進來
	wd.place("conveyor", Vector2i(3, 4), 0)
	var belt = wd.building_at(Vector2i(3, 4))
	wd.offer(belt, "coal", Vector2i(2, 4))
	run(wd, 1.0)
	check(g.burning or g.inv.get("coal", 0) > 0, "輸送帶送來的煤會被燒")


## E2：節點自動接線（範圍、上限、近的先、只接還沒接電的建築）；之後放的建築接到最近的節點。
func test_power_auto_links() -> void:
	var wd := _power_world()
	wd.place("generator", Vector2i(2, 5))
	wd.place("mender", Vector2i(13, 5))   # 離節點 8 格：範圍外
	wd.place("power_node", Vector2i(5, 5))
	var node = wd.building_at(Vector2i(5, 5))
	var gen = wd.building_at(Vector2i(2, 5))
	var far = wd.building_at(Vector2i(13, 5))
	check(node.links == [gen.id] and gen.links == [node.id], "節點接到範圍內的發電機（兩邊都記）")
	check(far.links.is_empty(), "範圍外的不接")
	wd.place("spark_tower", Vector2i(8, 5))
	var tower = wd.building_at(Vector2i(8, 5))
	check(tower.links == [node.id] and node.links.has(tower.id), "後來放的電力建築接到節點")
	wd.place("power_node", Vector2i(10, 5))
	var node2 = wd.building_at(Vector2i(10, 5))
	check(node2.links.has(node.id) and node2.links.has(far.id) and not node2.links.has(tower.id), "第二個節點：接到另一個節點和還沒接電的建築，不重複接已經有電的 (%s)" % [node2.links])
	# 上限：一圈 10 個修理信標，節點只接最近的 8 個
	var wb := _power_world()
	var spots: Array = []
	for y in range(2, 9):
		for x in range(2, 9):
			if Vector2i(x, y) != Vector2i(5, 5) and spots.size() < 10:
				spots.append(Vector2i(x, y))
	for c in spots:
		wb.place("mender", c)
	wb.place("power_node", Vector2i(5, 5))
	var n = wb.building_at(Vector2i(5, 5))
	check(n.links.size() == int(defs.buildings.power_node.max_links), "節點最多 %d 條線 (%d)" % [int(defs.buildings.power_node.max_links), n.links.size()])
	var linked_far := 0.0
	var unlinked_near := INF
	for c in spots:
		var m = wb.building_at(c)
		var dist: float = m.center().distance_to(n.center())
		if m.links.is_empty():
			unlinked_near = minf(unlinked_near, dist)
		else:
			linked_far = maxf(linked_far, dist)
	check(linked_far <= unlinked_near, "先接近的（接到的最遠 %.2f ≤ 沒接到的最近 %.2f）" % [linked_far, unlinked_near])


## E3：電網加總發電和用電；滿足率 = min(1, 發電 ÷ 用電)；不同電網不共用；拆節點會拆開電網；工地不算。
func test_power_grids_and_satisfaction() -> void:
	var wd := _power_world()
	wd.place("generator", Vector2i(2, 3))
	wd.place("power_node", Vector2i(4, 3))
	wd.place("spark_tower", Vector2i(6, 3))
	wd.place("spark_tower", Vector2i(6, 4))
	var gen = wd.building_at(Vector2i(2, 3))
	var t1 = wd.building_at(Vector2i(6, 3))
	_feed_coal(wd, gen, 10)
	wd.step()
	check(is_equal_approx(wd.power_satisfaction(t1), 1.0), "發電 6、用電 6：滿足率 1 (%.3f)" % wd.power_satisfaction(t1))
	wd.place("mender", Vector2i(4, 5))
	wd.step()
	check(is_equal_approx(wd.power_satisfaction(t1), 6.0 / 7.0), "再加一個修理信標（用電 7）：滿足率 6/7 (%.3f)" % wd.power_satisfaction(t1))
	var g: Dictionary = wd.grids[t1.grid]
	check(is_equal_approx(g.prod, 6.0) and is_equal_approx(g.use, 7.0), "電網記下發電 %.1f、用電 %.1f" % [g.prod, g.use])
	# 另一個電網：沒有發電機，不會分到電
	wd.place("power_node", Vector2i(14, 8))
	wd.place("spark_tower", Vector2i(16, 8))
	var t3 = wd.building_at(Vector2i(16, 8))
	wd.step()
	check(t3.grid != t1.grid and wd.power_satisfaction(t3) == 0.0, "另一個沒有發電機的電網：沒電")
	# 拆掉節點：塔和發電機分開，塔沒電
	wd.demolish(Vector2i(4, 3))
	wd.step()
	check(wd.power_satisfaction(t1) == 0.0 and gen.grid != t1.grid, "拆掉節點：電網拆開，塔沒電")
	# 煤燒完：發電 0
	var w2 := _power_world()
	w2.place("generator", Vector2i(2, 3))
	w2.place("power_node", Vector2i(4, 3))
	w2.place("mender", Vector2i(6, 3))
	var m = w2.building_at(Vector2i(6, 3))
	w2.step()
	check(w2.power_satisfaction(m) == 0.0, "發電機沒煤：滿足率 0")
	# 工地不算在電網裡，也不導電：發電機和信標都蓋好了，中間的節點還是工地 → 信標沒電
	var w3 := _power_world()
	w3.has_drone = true
	w3.drone_pos = Vector2(5, 3)
	w3.drone_range = 100.0
	w3.place("generator", Vector2i(2, 3))
	w3.place("mender", Vector2i(6, 3))
	w3.finish_all_sites()
	w3.place("power_node", Vector2i(4, 3))
	var node3 = w3.building_at(Vector2i(4, 3))
	var gen3 = w3.building_at(Vector2i(2, 3))
	var men3 = w3.building_at(Vector2i(6, 3))
	check(node3.site and node3.links.size() == 2, "前提：節點是工地、線先接好了")
	w3.drone_range = 0.5   # 無人機蓋不到：節點一直是工地
	_feed_coal(w3, gen3, 5)
	w3.step()
	check(node3.grid == -1 and gen3.grid != men3.grid and w3.power_satisfaction(men3) == 0.0, "節點還是工地：不導電，信標沒電")
	w3.place("spark_tower", Vector2i(7, 4))   # 範圍外：工地蓋不下去
	w3.drone_range = 100.0
	w3.place("spark_tower", Vector2i(7, 4))
	var site_t = w3.building_at(Vector2i(7, 4))
	w3.drone_range = 0.5
	w3.step()
	check(site_t.site and site_t.grid == -1, "還是工地的電弧塔不在電網裡")
	w3.finish_all_sites()
	check(w3.power_satisfaction(men3) == 1.0 and men3.grid == site_t.grid, "完工後不用等下一步：馬上接上電網、有電")
	w3.step()
	check(node3.grid >= 0 and gen3.grid == men3.grid and men3.grid == site_t.grid, "完工後：發電機、節點、信標、電弧塔同一個電網")
	check(is_equal_approx(w3.grids[men3.grid].use, 4.0) and is_equal_approx(w3.power_satisfaction(men3), 1.0), "完工的電弧塔算進用電（4），發電 6 夠用")
	# 拆掉節點：兩邊的線都清掉
	var t1_links: Array = t1.links
	check(gen.links.is_empty() and t1_links.is_empty(), "拆掉節點後，原本連到它的建築沒有線了")
	# 拆掉（或打爆）節點：只接著它的建築自動改接到範圍內另一個還有空位的節點
	var w5 := _power_world()
	w5.place("power_node", Vector2i(4, 5))
	w5.place("spark_tower", Vector2i(6, 5))
	w5.place("power_node", Vector2i(7, 5))
	var t5 = w5.building_at(Vector2i(6, 5))
	var n5 = w5.building_at(Vector2i(7, 5))
	check(t5.links.size() == 1 and not n5.links.has(t5.id), "前提：塔只接第一個節點")
	w5.demolish(Vector2i(4, 5))
	check(t5.links == [n5.id] and n5.links.has(t5.id), "拆掉第一個節點：塔改接到旁邊的節點 (%s)" % [t5.links])
	w5.damage_building(n5, n5.hp + 1.0)
	check(t5.links.is_empty(), "附近沒有節點了：塔就沒有線")
	# 暫停時拆蓋（不走模擬步）：電網馬上更新
	var w4 := _power_world()
	w4.place("generator", Vector2i(2, 3))
	w4.place("power_node", Vector2i(4, 3))
	w4.place("spark_tower", Vector2i(6, 3))
	var t4 = w4.building_at(Vector2i(6, 3))
	_feed_coal(w4, w4.building_at(Vector2i(2, 3)), 5)
	w4.step()
	check(w4.power_satisfaction(t4) == 1.0, "前提：有電")
	w4.demolish(Vector2i(4, 3))
	check(w4.power_satisfaction(t4) == 0.0 and t4.links.is_empty(), "沒走模擬步就拆掉節點：馬上沒電")
	w4.place("power_node", Vector2i(4, 3))
	check(w4.power_satisfaction(t4) == 1.0 and t4.grid >= 0, "沒走模擬步就再蓋回來：馬上有電")
	for pg in w4.grids:
		for member in pg.members:
			check(w4.buildings.has(member.id), "電網裡沒有已經拆掉的建築")


## E7：同一組建築用不同順序蓋，電網成員和滿足率都一樣。
func test_power_order_independent() -> void:
	var layout := [["generator", Vector2i(2, 4)], ["spark_tower", Vector2i(7, 4)], ["mender", Vector2i(5, 7)], ["power_node", Vector2i(5, 4)]]
	var results: Array = []
	for order in [[0, 1, 2, 3], [3, 0, 1, 2], [3, 2, 1, 0], [1, 3, 0, 2]]:
		var wd := _power_world()
		for i in order:
			wd.place(layout[i][0], layout[i][1])
		_feed_coal(wd, wd.building_at(Vector2i(2, 4)), 3)
		wd.step()
		var members: Array = []
		for item in layout:
			var b = wd.building_at(item[1])
			members.append(b.grid == wd.building_at(Vector2i(5, 4)).grid)
		results.append([members, snappedf(wd.power_satisfaction(wd.building_at(Vector2i(7, 4))), 0.0001)])
	check(results.all(func(r): return r == results[0]), "不同建造順序：電網和滿足率一樣 %s" % [results])


## E4：電弧塔只用電：打最近的敵人，再跳到附近 2 個（傷害遞減）；電不夠時變慢，沒電不開火。
func test_spark_tower() -> void:
	var d: Dictionary = defs.buildings.spark_tower
	var wd := _power_world()
	wd.place("generator", Vector2i(2, 5))
	wd.place("power_node", Vector2i(4, 5))
	wd.place("spark_tower", Vector2i(6, 5))
	wd.place("spark_tower", Vector2i(2, 9))   # 第二座塔（打不到那些敵人）：發電 6 = 用電 6
	var tower = wd.building_at(Vector2i(6, 5))
	_feed_coal(wd, wd.building_at(Vector2i(2, 5)), 10)
	var tc: Vector2 = tower.center()
	var es: Array = []
	for off in [Vector2(2.0, 0), Vector2(3.5, 0), Vector2(5.0, 0), Vector2(9.0, 0)]:   # 第 4 隻離第 3 隻 4 格：跳不過去
		var e = wd.spawn_enemy("brute", tc + off)
		e.speed = 0.0
		e.hp = 10000.0
		e.shot_damage = 0.0   # 不打建築（每發傷害在出生時就算好了）
		es.append(e)
	wd.step()
	var dmg: Array = es.map(func(e): return 10000.0 - e.hp)
	var d0 := float(d.damage)
	check(is_equal_approx(dmg[0], d0) and is_equal_approx(dmg[1], d0 * d.chain_falloff) and is_equal_approx(dmg[2], d0 * d.chain_falloff * d.chain_falloff) and dmg[3] == 0.0,
		"打最近的，再跳兩隻（傷害遞減），太遠的不跳：%s" % [dmg])
	check(tower.ammo == 0, "不用彈藥")
	# 射速：滿電每 reload 秒一發；用電加倍（滿足率 0.5）時慢一倍
	var shots_at := func(world: World, b, seconds: float) -> int:
		var s0: int = b.shots
		for i in int(round(seconds / World.TICK)):
			world.step()
		return b.shots - s0
	var full: int = shots_at.call(wd, tower, 6.0)
	check(full == int(round(6.0 / float(d.reload))), "滿電：6 秒 %d 發" % full)
	wd.place("spark_tower", Vector2i(3, 1))
	wd.place("spark_tower", Vector2i(1, 9))   # 用電 12、發電 6：滿足率 0.5（都打不到那些敵人）
	_feed_coal(wd, wd.building_at(Vector2i(2, 5)), 10)
	wd.step()
	check(is_equal_approx(wd.power_satisfaction(tower), 0.5), "前提：滿足率 0.5")
	var half: int = shots_at.call(wd, tower, 6.0)
	check(absi(half - full / 2) <= 1, "滿足率 0.5：射速減半（%d 發，滿電 %d）" % [half, full])
	# 沒電：不開火
	var wn := _power_world()
	wn.place("spark_tower", Vector2i(6, 5))
	var lone = wn.building_at(Vector2i(6, 5))
	var e2 = wn.spawn_enemy("crawler", lone.center() + Vector2(1.5, 0))
	e2.speed = 0.0
	e2.shot_damage = 0.0
	var hp0: float = e2.hp
	run(wn, 2.0)
	check(lone.shots == 0 and e2.hp == hp0, "沒接電：不開火")


## E5：修理信標每 2 秒修 4 格內的建築 12%；電不夠時按比例變慢；沒電不修；工地不修。
func test_mender() -> void:
	var d: Dictionary = defs.buildings.mender
	var wd := _power_world()
	wd.place("generator", Vector2i(2, 5))
	wd.place("power_node", Vector2i(4, 5))
	wd.place("mender", Vector2i(6, 5))
	wd.place("wall", Vector2i(8, 5))
	wd.place("wall", Vector2i(11, 5))   # 5 格外
	_feed_coal(wd, wd.building_at(Vector2i(2, 5)), 10)
	var nearw = wd.building_at(Vector2i(8, 5))
	var farw = wd.building_at(Vector2i(11, 5))
	nearw.hp = 10.0
	farw.hp = 10.0
	run(wd, float(d.reload) - 0.1)
	check(nearw.hp == 10.0, "還沒到 %.0f 秒不修" % d.reload)
	run(wd, 0.2)
	check(is_equal_approx(nearw.hp, 10.0 + nearw.max_hp * float(d.heal)) and farw.hp == 10.0, "到了：範圍內修 %d%%，範圍外不修（%.1f / %.1f）" % [int(d.heal * 100), nearw.hp, farw.hp])
	# 滿足率 0.75：發電 6、用電 8（2 座電弧塔 + 2 個信標），要 2 ÷ 0.75 秒才修一次
	var wh := _power_world()
	wh.place("generator", Vector2i(2, 5))
	wh.place("power_node", Vector2i(5, 5))
	wh.place("spark_tower", Vector2i(3, 3))
	wh.place("spark_tower", Vector2i(3, 7))
	var ms: Array = []
	for c in [Vector2i(5, 3), Vector2i(5, 7)]:
		wh.place("mender", c)
		ms.append(wh.building_at(c))
	_feed_coal(wh, wh.building_at(Vector2i(2, 5)), 10)
	wh.place("wall", Vector2i(6, 5))
	var wall = wh.building_at(Vector2i(6, 5))
	wh.step()
	var sat: float = wh.power_satisfaction(ms[0])
	check(is_equal_approx(sat, 6.0 / 8.0), "前提：用電 8、滿足率 0.75 (%.3f)" % sat)
	wall.hp = 1.0
	run(wh, float(d.reload) + 0.2)
	check(wall.hp == 1.0, "滿足率 0.75：%.0f 秒還沒修" % d.reload)
	run(wh, float(d.reload) / sat - float(d.reload))
	check(wall.hp > 1.0, "滿足率 0.75：大約 %.1f 秒修好" % (float(d.reload) / sat))
	# 工地不修（無人機蓋不到，耐久不會因為施工增加）
	var ws := _power_world()
	ws.place("generator", Vector2i(2, 5))
	ws.place("power_node", Vector2i(4, 5))
	ws.place("mender", Vector2i(6, 5))
	_feed_coal(ws, ws.building_at(Vector2i(2, 5)), 10)
	ws.has_drone = true
	ws.drone_pos = Vector2(8.5, 5.5)
	ws.drone_range = 100.0
	ws.place("wall", Vector2i(8, 5))
	var sw = ws.building_at(Vector2i(8, 5))
	ws.drone_range = 0.4
	ws.drone_pos = Vector2(0.5, 0.5)
	var hp_site: float = sw.hp
	run(ws, float(d.reload) * 2.0 + 0.2)
	check(sw.site and sw.hp == hp_site, "工地不修（耐久 %.1f）" % sw.hp)
	# 沒電不修
	var wn := _power_world()
	wn.place("mender", Vector2i(6, 5))
	wn.place("wall", Vector2i(7, 5))
	var w0 = wn.building_at(Vector2i(7, 5))
	w0.hp = 5.0
	run(wn, 5.0)
	check(w0.hp == 5.0, "沒接電：不修")


## E7：第 1 關不能蓋電力建築；第 2 關可以；Defs.validate() 檢查電力數值。
func test_power_level_and_validation() -> void:
	var l1 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[0])
	var l2 := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[1])
	for type in ["generator", "power_node", "spark_tower", "mender"]:
		check(not Defs.allowed_in_level(defs, type, defs.levels[0]), "第 1 關不能蓋 %s" % type)
		check(Defs.allowed_in_level(defs, type, defs.levels[1]) and Defs.allowed_in_level(defs, type, defs.levels[2]), "第 2、3 關可以蓋 %s" % type)
		check(l1.can_place(type, Vector2i(20, 20)) == "This cannot be built", "第 1 關放 %s 被拒絕" % type)
	check(l2.error == "", "第 2 關照常建立")
	var cases := [
		["generator", "power", 0.0, "buildings.generator.power must be greater than 0"],
		["generator", "time", -1.0, "buildings.generator.time must be greater than 0"],
		["power_node", "max_links", 2.5, "buildings.power_node.max_links must be a whole number of at least 1"],
		["power_node", "laser_range", 0.0, "buildings.power_node.laser_range must be greater than 0"],
		["spark_tower", "chain", -1.0, "buildings.spark_tower.chain must be a whole number (0 or more)"],
		["spark_tower", "chain_falloff", 1.5, "buildings.spark_tower.chain_falloff must be greater than 0 and at most 1"],
		["spark_tower", "power_use", 0.0, "buildings.spark_tower.power_use must be greater than 0"],
		["mender", "heal", 0.0, "buildings.mender.heal must be greater than 0 and at most 1"],
	]
	for cs in cases:
		var bad := defs.duplicate(true)
		bad.buildings[cs[0]][cs[1]] = cs[2]
		check(Defs.validate(bad) == cs[3], "%s.%s = %s 被拒絕：%s" % [cs[0], cs[1], cs[2], Defs.validate(bad)])
	var old := defs.duplicate(true)
	for type in ["generator", "power_node", "spark_tower", "mender"]:
		old.buildings.erase(type)
		for lv in old.levels:
			lv.buildable.erase(type)
	check(Defs.validate(old) == "", "沒有電力建築的舊資料照樣通過：%s" % Defs.validate(old))
	# 任何建築寫了電力欄位都要合法（遊戲照欄位判斷是不是電力建築）
	var gen_cases := [
		["power_use", 0.0, "buildings.wall.power_use must be greater than 0"],
		["laser_range", 3.0, "buildings.wall needs both laser_range and max_links (a power node)"],
		["power", 2.0, "buildings.wall needs time (seconds per coal, greater than 0) to make power"],
	]
	for cs in gen_cases:
		var bw := defs.duplicate(true)
		bw.buildings.wall[cs[0]] = cs[1]
		check(Defs.validate(bw) == cs[2], "wall.%s = %s 被拒絕：%s" % [cs[0], cs[1], Defs.validate(bw)])
	var bt := defs.duplicate(true)
	bt.buildings.wall.power = 2.0
	bt.buildings.wall.time = 0.0
	check(Defs.validate(bt) == "buildings.wall needs time (seconds per coal, greater than 0) to make power", "time = 0 的發電建築被拒絕：%s" % Defs.validate(bt))

