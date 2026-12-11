extends SceneTree
## 輸入手勢測試：載入主場景，以格子座標呼叫 press_left / press_right / pointer_moved。
## 用法：godot --headless --path . -s res://tests/test_input.gd

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")
const L := MOUSE_BUTTON_MASK_LEFT
const R := MOUSE_BUTTON_MASK_RIGHT

var game: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)


func _process(_delta: float) -> bool:
	# 第一幀時主場景的 _ready() 已執行完畢
	if game.defs.is_empty():
		printerr("FAILED: main scene did not load definitions")
		quit(1)
		return true
	_run_all()
	return true


func _run_all() -> void:
	var tests := [
		"test_turret_is_not_drag_placed",
		"test_conveyor_drag_turns_and_connects_to_core",
		"test_drag_into_rock_keeps_direction_and_stops",
		"test_wall_drag",
		"test_cancel_ends_demolish_gesture",
		"test_switch_tool_ends_demolish_gesture",
		"test_released_button_ends_gesture",
		"test_drag_demolish_does_not_skip_cells",
		"test_conveyor_turns_into_core_at_end",
		"test_conveyor_does_not_turn_into_wall",
		"test_press_on_rock_does_not_start_drag",
		"test_other_button_does_not_continue_gesture",
		"test_diagonal_demolish_is_split_invariant",
		"test_pan_stops_when_middle_released",
		"test_line_cells",
		"test_sub_cell_drag_is_split_invariant",
		"test_belt_point_geometry",
		"test_item_point_follows_entry",
		"test_turret_muzzles",
		"test_rotated_belt_and_centered_shot",
		"test_click_router_onto_conveyor",
		"test_wheel_rotates_selected_conveyor",
		"test_wheel_zooms_otherwise",
		"test_camera_height",
		"test_spawn_zone_hover_and_drag",
		"test_power_hover_text",
		"test_storage_click_and_hover",
		"test_effect_culling",
		"test_i_hides_menu",
		"test_offscreen_markers",
		"test_wheel_rotation_debounce",
		"test_r_key_still_rotates",
		"test_level_loading_and_rules_fallback",
		"test_level_1_is_unchanged",
		"test_per_level_waves",
		"test_level_buildable_lists",
		"test_level_validation",
		"test_choose_each_level_from_title",
		"test_restart_and_level_select",
		"test_pipe_rotation",
		"test_pipe_keys_per_level",
		"test_pipe_drag",
		"test_build_menu",
		"test_hover_shows_empty_water_tank",
		"test_resource_counter_icons",
		"test_drag_skips_enemies",
		"test_art_layouts",
		"test_demolish_label_shows_refund",
		"test_drag_into_junction",
		"test_junction_on_every_level",
		"test_drone_keys_and_camera",
		"test_drag_across_build_range",
		"test_drone_more_cases",
		"test_site_hover_text",
	]
	for t in tests:
		_fresh_world()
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


func _fresh_world() -> void:
	var wd := World.new(game.defs, 20, 12, 1, false)
	wd.place_core(Vector2i(15, 5))
	wd.recompute_flow()
	wd.wave_timer = 1.0e6
	wd.resources.copper = 1000
	game.world = wd
	game.started = true
	game.cancel()
	game.rot = 0


func _count(type: String) -> int:
	var n := 0
	for b in game.world.buildings.values():
		n += int(b.type == type)
	return n


func test_turret_is_not_drag_placed() -> void:
	game.select("turret")
	game.press_left(Vector2i(3, 3))
	for x in range(4, 8):
		game.pointer_moved(Vector2i(x, 3), L)
	check(_count("turret") == 1, "按住拖曳只放一座砲塔 (%d)" % _count("turret"))
	check(game.world.resources.copper == 1000 - 25, "只扣一次費用")


func test_conveyor_drag_turns_and_connects_to_core() -> void:
	var w = game.world
	game.select("conveyor")
	game.press_left(Vector2i(10, 2))
	game.pointer_moved(Vector2i(12, 2), L)   # 一次跨兩格也要逐格放
	game.pointer_moved(Vector2i(12, 6), L)
	game.pointer_moved(Vector2i(15, 6), L)   # 拖進核心
	check(w.building_at(Vector2i(11, 2)).rot == 0, "向右段朝右")
	check(w.building_at(Vector2i(12, 2)).rot == 1, "轉角改為朝下")
	check(w.building_at(Vector2i(12, 4)).rot == 1, "向下段朝下")
	check(w.building_at(Vector2i(12, 6)).rot == 0, "第二個轉角朝右")
	check(w.building_at(Vector2i(14, 6)).rot == 0, "最後一格朝向核心")
	check(not game.placing, "接上核心後結束拖曳")
	check(_count("conveyor") == 9, "共 9 格輸送帶 (%d)" % _count("conveyor"))


func test_drag_into_rock_keeps_direction_and_stops() -> void:
	var w = game.world
	w.set_terrain(Vector2i(4, 9), World.T_ROCK)
	game.select("conveyor")
	game.press_left(Vector2i(3, 8))
	game.pointer_moved(Vector2i(4, 8), L)
	game.pointer_moved(Vector2i(4, 9), L)    # 往下撞岩石
	check(w.building_at(Vector2i(4, 8)).rot == 0, "撞岩石時上一格保持原方向")
	check(not game.placing, "撞岩石後停止拖曳")
	game.pointer_moved(Vector2i(4, 10), L)
	check(w.building_at(Vector2i(4, 10)) == null, "岩石另一側不會鋪出斷開的路段")


func test_wall_drag() -> void:
	game.select("wall")
	game.press_left(Vector2i(2, 1))
	game.pointer_moved(Vector2i(6, 1), L)
	check(_count("wall") == 5, "牆可以拖曳連續放置 (%d)" % _count("wall"))


func _row_of_conveyors(y: int) -> void:
	for x in range(3, 8):
		game.world.place("conveyor", Vector2i(x, y), 0)


func test_cancel_ends_demolish_gesture() -> void:
	_row_of_conveyors(5)
	game.select("demolish")
	game.press_left(Vector2i(3, 5))
	game._on_key(KEY_Q, false)
	game.pointer_moved(Vector2i(5, 5), L)
	check(game.world.building_at(Vector2i(4, 5)) != null and game.world.building_at(Vector2i(5, 5)) != null, "按 Q 取消後移動滑鼠不再拆除")


func test_switch_tool_ends_demolish_gesture() -> void:
	_row_of_conveyors(5)
	game.select("demolish")
	game.press_left(Vector2i(3, 5))
	game.select("wall")
	game.pointer_moved(Vector2i(5, 5), L)
	check(game.world.building_at(Vector2i(5, 5)) != null, "切換工具後不再拆除")


func test_released_button_ends_gesture() -> void:
	_row_of_conveyors(5)
	game.press_right(Vector2i(3, 5))
	game.pointer_moved(Vector2i(5, 5), 0)
	check(game.world.building_at(Vector2i(5, 5)) != null, "右鍵已放開就不再拆除")
	check(not game.removing, "手勢已結束")


func test_drag_demolish_does_not_skip_cells() -> void:
	_row_of_conveyors(5)
	var copper: int = game.world.resources.copper
	game.press_right(Vector2i(3, 5))
	game.pointer_moved(Vector2i(7, 5), R)   # 一次跨四格
	check(_count("conveyor") == 0, "拖曳拆除不漏格 (剩 %d)" % _count("conveyor"))
	check(game.world.resources.copper == copper + 5 * game.world.refund_amount(1), "每格都依比例退費")


func test_conveyor_turns_into_core_at_end() -> void:
	var w = game.world
	game.select("conveyor")
	game.press_left(Vector2i(14, 2))
	game.pointer_moved(Vector2i(14, 6), L)   # 往下鋪到核心左側
	check(w.building_at(Vector2i(14, 6)).rot == 1, "往下鋪時最後一格朝下")
	game.pointer_moved(Vector2i(15, 6), L)   # 再往右拖進核心
	check(w.building_at(Vector2i(14, 6)).rot == 0, "拖進核心時最後一格轉向核心")
	check(not game.placing, "接上核心後手勢結束")


func test_conveyor_does_not_turn_into_wall() -> void:
	var w = game.world
	w.place("wall", Vector2i(6, 6))
	game.select("conveyor")
	game.press_left(Vector2i(4, 5))
	game.pointer_moved(Vector2i(6, 5), L)
	game.pointer_moved(Vector2i(6, 6), L)   # 往下拖到牆
	check(w.building_at(Vector2i(6, 5)).rot == 0, "碰到牆時保留原方向（不會朝牆堵住）")
	check(not game.placing, "碰到牆後手勢結束")


func test_press_on_rock_does_not_start_drag() -> void:
	var w = game.world
	w.set_terrain(Vector2i(3, 3), World.T_ROCK)
	var copper: int = w.resources.copper
	game.select("conveyor")
	game.press_left(Vector2i(3, 3))
	game.pointer_moved(Vector2i(4, 3), L)
	check(w.building_at(Vector2i(4, 3)) == null and w.resources.copper == copper, "在岩石上按下後拖曳不會建造或扣款")


func test_other_button_does_not_continue_gesture() -> void:
	_row_of_conveyors(5)
	game.press_right(Vector2i(3, 5))
	game.pointer_moved(Vector2i(5, 5), L)   # 右鍵已放開、只剩左鍵
	check(game.world.building_at(Vector2i(5, 5)) != null and not game.removing, "右鍵拆除不會被左鍵延續")
	_row_of_conveyors(5)
	game.select("demolish")
	game.press_left(Vector2i(3, 5))
	game.pointer_moved(Vector2i(5, 5), R)   # 左鍵已放開、只剩右鍵
	check(game.world.building_at(Vector2i(5, 5)) != null and not game.removing, "左鍵拆除不會被右鍵延續")


func _turret_flags(targets: Array) -> Array:
	return targets.map(func(c): return game.world.building_at(c) != null)


func test_diagonal_demolish_is_split_invariant() -> void:
	var targets := [Vector2i(7, 3), Vector2i(5, 3), Vector2i(8, 5)]
	for c in targets:
		game.world.place("turret", c)
	game.press_right(Vector2i(3, 3))
	game.pointer_moved(Vector2i(9, 5), R)   # 一次斜拖
	var one_shot := _turret_flags(targets)
	_fresh_world()
	for c in targets:
		game.world.place("turret", c)
	game.press_right(Vector2i(3, 3))
	game.pointer_moved(Vector2i(6, 4), R)   # 同一直線分兩段
	game.pointer_moved(Vector2i(9, 5), R)
	var split := _turret_flags(targets)
	check(one_shot == split, "一次拖與分段拖拆掉相同的格子 %s vs %s" % [one_shot, split])
	check(one_shot[0], "游標沒經過的 (7,3) 不會被拆")


func test_pan_stops_when_middle_released() -> void:
	game.panning = true
	var before: Vector2 = game.cam.position
	game.pan_moved(Vector2(50, 0), 0)   # 中鍵在視窗外放開，回來時遮罩為 0
	check(game.cam.position == before and not game.panning, "中鍵已放開時鏡頭不跟著移動")


func test_line_cells() -> void:
	var cells: Array = game.line_cells(Vector2i(3, 3), Vector2i(9, 5))
	check(cells[0] == Vector2i(3, 3) and cells[-1] == Vector2i(9, 5), "包含起點與終點")
	check(cells.size() == 6 + 2 + 1, "四方向相連的格數 = |dx|+|dy|+1")
	check(not cells.has(Vector2i(7, 3)), "不經過游標沒走過的格子 %s" % [cells])
	check(game.line_cells(Vector2i(2, 2), Vector2i(2, 2)).size() == 1, "同一格只回傳自己")



## 同一直線上、但事件落在格子內不同位置時，經過的格子也要一樣。
func test_sub_cell_drag_is_split_invariant() -> void:
	var results: Array = []
	for split in [false, true]:
		_fresh_world()
		var w = game.world
		w.place("wall", Vector2i(5, 3))
		w.place("wall", Vector2i(4, 4))
		game.press_right(Vector2i(3, 3), Vector2(3.5, 3.5))
		if split:
			game.pointer_moved(Vector2i(4, 3), R, Vector2(4.25, 3.875))
		game.pointer_moved(Vector2i(5, 4), R, Vector2(5.5, 4.5))
		results.append([w.building_at(Vector2i(5, 3)) != null, w.building_at(Vector2i(4, 4)) != null])
	check(results[0] == results[1], "一次移動與分段移動結果相同 %s" % [results])
	check(results[0] == [true, false], "(5,3) 保留、(4,4) 被拆")


## 輸送帶物品位置（issue #3）：轉角從側邊中點沿四分之一圓走到前方邊中點，和相鄰輸送帶接得起來。
func test_belt_point_geometry() -> void:
	var G = load("res://scripts/game.gd")
	var ts: float = G.TS
	var c := Vector2(100, 100)
	for d in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		var left_side := Vector2(d.y, -d.x)
		check(G.belt_point("straight", c, d, 0.0).is_equal_approx(c - d * ts * 0.5), "直的：從後方邊中點進入 %s" % d)
		check(G.belt_point("straight", c, d, 1.0).is_equal_approx(c + d * ts * 0.5), "直的：從前方邊中點離開 %s" % d)
		for shape in ["left", "right"]:
			var side := left_side if shape == "left" else -left_side
			var corner: Vector2 = c + (side + d) * ts * 0.5
			check(G.belt_point(shape, c, d, 0.0).is_equal_approx(c + side * ts * 0.5), "%s 轉角：從側邊中點進入 %s" % [shape, d])
			check(G.belt_point(shape, c, d, 1.0).is_equal_approx(c + d * ts * 0.5), "%s 轉角：從前方邊中點離開 %s" % [shape, d])
			var mid: Vector2 = G.belt_point(shape, c, d, 0.5)
			check(absf(mid.distance_to(corner) - ts * 0.5) < 0.01, "%s 轉角：中途在四分之一圓上 %s" % [shape, d])
			check(mid.distance_to(c) < ts * 0.5, "%s 轉角：中途在格子內 %s" % [shape, d])
			# 和上游（側邊那格、朝向這格）的直輸送帶接得起來
			var upstream_exit: Vector2 = G.belt_point("straight", c + side * ts, -side, 1.0)
			check(upstream_exit.is_equal_approx(G.belt_point(shape, c, d, 0.0)), "%s 轉角和上游輸送帶接得起來 %s" % [shape, d])


## 物品依自己的入口移動：後方進來走直線、側邊進來走弧線（同一格混合供貨時也正確）。
func test_item_point_follows_entry() -> void:
	var G = load("res://scripts/game.gd")
	var ts: float = G.TS
	var c := Vector2(100, 100)
	var from_back := {"item": "copper", "p": 0.0, "from": World.DIRS.find(Vector2i(-1, 0))}
	var from_top := {"item": "copper", "p": 0.0, "from": World.DIRS.find(Vector2i(0, -1))}
	var from_bottom := {"item": "copper", "p": 0.0, "from": World.DIRS.find(Vector2i(0, 1))}
	var unknown := {"item": "copper", "p": 0.0}
	check(G.item_point(0, from_back, c).is_equal_approx(c + Vector2(-ts * 0.5, 0)), "後方物品從西邊中點出現")
	check(G.item_point(0, from_top, c).is_equal_approx(c + Vector2(0, -ts * 0.5)), "上方物品從北邊中點出現")
	check(G.item_point(0, from_bottom, c).is_equal_approx(c + Vector2(0, ts * 0.5)), "下方物品從南邊中點出現")
	check(G.item_point(0, unknown, c).is_equal_approx(c + Vector2(-ts * 0.5, 0)), "沒記錄入口的物品當作從後方進來")
	for it in [from_back, from_top, from_bottom]:
		it.p = 1.0
		check(G.item_point(0, it, c).is_equal_approx(c + Vector2(ts * 0.5, 0)), "不論入口，都從前方邊中點離開")


func test_turret_muzzles() -> void:
	var G = load("res://scripts/game.gd")
	check([G.turret_barrel(0), G.turret_barrel(1), G.turret_barrel(2), G.turret_barrel(3)] == [-1, 0, 1, 0], "砲管輪替 -1/0/1/0")
	var c := Vector2(50, 50)
	var m0: Vector2 = G.turret_muzzle(c, Vector2.RIGHT * 7.0, 0)
	var m1: Vector2 = G.turret_muzzle(c, Vector2.RIGHT * 7.0, 1)
	check(m0.is_equal_approx(c + Vector2(15, 1.4)) and m1.is_equal_approx(c + Vector2(15, -1.4)), "兩個砲口在瞄準方向兩側 %s %s" % [m0, m1])


func test_rotated_belt_and_centered_shot() -> void:
	var G = load("res://scripts/game.gd")
	var ts: float = G.TS
	var w = game.world
	# 朝東的輸送帶從北邊收貨，接著被轉成朝北：物品不能跳格
	w.place("conveyor", Vector2i(5, 5), 0)
	var b = w.building_at(Vector2i(5, 5))
	check(w.offer(b, "copper", Vector2i(5, 4)), "從北邊收貨")
	var c := (Vector2(b.pos) + Vector2(0.5, 0.5)) * ts
	var before: Vector2 = G.item_point(b.rot, b.items[0], c)
	w.place("conveyor", Vector2i(5, 5), 3)
	var after: Vector2 = G.item_point(b.rot, b.items[0], c)
	check(before.is_equal_approx(after), "轉向後物品位置不變 %s -> %s" % [before, after])
	var it_end: Dictionary = b.items[0].duplicate()
	it_end.p = 1.0
	check(G.item_point(b.rot, it_end, c).is_equal_approx(c + Vector2(0, -ts * 0.5)), "最後從北邊（新出口）離開")
	# 物品已經走到 p = 0.9 才把輸送帶反轉：轉向瞬間位置連續，之後走到新出口
	w.place("conveyor", Vector2i(7, 5), 0)
	var b2 = w.building_at(Vector2i(7, 5))
	check(w.offer(b2, "copper", Vector2i(6, 5)), "從西邊收貨")
	b2.items[0].p = 0.9
	var c2 := (Vector2(b2.pos) + Vector2(0.5, 0.5)) * ts
	var pos_before: Vector2 = G.item_point(b2.rot, b2.items[0], c2)
	w.place("conveyor", Vector2i(7, 5), 2)   # 反轉成朝西
	check(G.item_point(b2.rot, b2.items[0], c2).is_equal_approx(pos_before), "p = 0.9 時反轉，位置不跳")
	b2.items[0].p = 1.0
	check(G.item_point(b2.rot, b2.items[0], c2).is_equal_approx(c2 + Vector2(-ts * 0.5, 0)), "之後走到新出口（西邊）")
	# 物品堵在舊出口（p = 1）時反轉：留在原地，不會瞬移一整格
	w.place("conveyor", Vector2i(9, 5), 0)
	var b3 = w.building_at(Vector2i(9, 5))
	b3.items.append({"item": "coal", "p": 1.0, "from": World.DIRS.find(Vector2i(-1, 0))})
	var c3 := (Vector2(b3.pos) + Vector2(0.5, 0.5)) * ts
	var stuck: Vector2 = G.item_point(b3.rot, b3.items[0], c3)
	w.place("conveyor", Vector2i(9, 5), 2)
	check(G.item_point(b3.rot, b3.items[0], c3).is_equal_approx(stuck), "堵在出口的物品反轉後留在原地")
	# 目標在塔心：曳光線仍從開火砲管的砲口畫出
	var fx := {"type": "shot", "kind": "turret", "a": Vector2(3.5, 3.5), "b": Vector2(3.5, 3.5), "barrel": 1, "aim": PI / 2.0}
	var expected: Vector2 = G.turret_muzzle(fx.a * ts, Vector2.DOWN, 1)
	check(G.shot_start(fx).is_equal_approx(expected), "目標在塔心時曳光線起點是砲口 %s" % [G.shot_start(fx)])


## 在遊戲裡點擊：選分流器點在輸送帶上就取代；資源不足時輸送帶保留並顯示原因。
func test_click_router_onto_conveyor() -> void:
	var w = game.world
	w.place("conveyor", Vector2i(5, 5), 0)
	w.place("conveyor", Vector2i(6, 5), 0)
	game.select("router")
	game.press_left(Vector2i(5, 5))
	check(w.building_at(Vector2i(5, 5)).type == "router", "點擊後輸送帶被分流器取代")
	w.resources.copper = 1
	game.press_left(Vector2i(6, 5))
	check(w.building_at(Vector2i(6, 5)).type == "conveyor", "資源不足時輸送帶保留")
	check(game.message == "Not enough resources", "顯示資源不足 (%s)" % game.message)


## Issue #8：選擇輸送帶時，滾輪往下順時針、往上逆時針，鏡頭不縮放。
func test_wheel_rotates_selected_conveyor() -> void:
	_reset_wheel()
	var zoom: Vector2 = game.cam.zoom
	check(game.wheel_action(false) == "rotate", "選擇輸送帶時滾輪是旋轉")
	game.handle_wheel(false, false, Vector2(640, 360), 1000)
	check(game.rot == 1, "往下一格：順時針 (rot %d)" % game.rot)
	game.handle_wheel(true, false, Vector2(640, 360), 1200)
	game.handle_wheel(true, false, Vector2(640, 360), 1400)
	check(game.rot == 3, "往上兩格：逆時針繞回 (rot %d)" % game.rot)
	check(game.cam.zoom == zoom, "旋轉時鏡頭沒有縮放")
	game.press_left(Vector2i(4, 4))
	check(game.world.building_at(Vector2i(4, 4)).rot == 3, "放下的輸送帶用滾輪選的方向")


## 沒選建築、選其他建築、或按住 Ctrl 時，滾輪照舊縮放。
func test_wheel_zooms_otherwise() -> void:
	game.start_level(0)   # 正式地圖：預設高度和最遠之間還有空間可以拉遠
	for sel in ["", "turret", "wall", "demolish"]:
		game.cancel()
		if sel != "":
			game.select(sel)
		game.cam.zoom = Vector2(game.ZOOM_DEFAULT, game.ZOOM_DEFAULT)
		game.rot = 0
		game.handle_wheel(true, false, Vector2(640, 360), 5000)
		check(game.cam.zoom.x > game.ZOOM_DEFAULT and game.rot == 0, "選擇「%s」時滾輪縮放" % sel)
	game.select("conveyor")
	game.cam.zoom = Vector2(game.ZOOM_DEFAULT, game.ZOOM_DEFAULT)
	game.rot = 0
	check(game.wheel_action(true) == "zoom", "按住 Ctrl 時是縮放")
	game.handle_wheel(false, true, Vector2(640, 360), 6000)
	check(game.cam.zoom.x < game.ZOOM_DEFAULT and game.rot == 0, "選擇輸送帶時 Ctrl + 滾輪仍然縮放、不旋轉")


func _reset_wheel() -> void:
	game.last_wheel_rotate_ms = -100000
	game.last_wheel_ms = -100000
	game.wheel_accum = 0.0
	game.cancel()   # select() 會切換選取，先取消再選
	game.select("conveyor")
	game.rot = 0


## 快速滾動：每一格都要轉；一個 factor = 2 的事件轉兩格；觸控板的小事件累計滿一格才轉。
func test_wheel_rotation_debounce() -> void:
	_reset_wheel()
	game.handle_wheel(false, false, Vector2.ZERO, 2000, 1.0)
	game.handle_wheel(false, false, Vector2.ZERO, 2050, 1.0)
	check(game.rot == 2, "50 毫秒內滾兩格完整刻度：轉 180° (rot %d)" % game.rot)
	_reset_wheel()
	game.handle_wheel(false, false, Vector2.ZERO, 3000, 2.0)
	check(game.rot == 2, "單一 factor = 2 的事件：轉 180° (rot %d)" % game.rot)
	_reset_wheel()
	for i in 4:
		game.handle_wheel(false, false, Vector2.ZERO, 4000 + i * 5, 0.25)
	check(game.rot == 1, "四個 0.25 的觸控板事件：只轉 90° (rot %d)" % game.rot)
	game.handle_wheel(false, false, Vector2.ZERO, 4030, 0.25)
	check(game.rot == 1, "不足一格的捲動量不會轉 (rot %d)" % game.rot)
	_reset_wheel()
	game.handle_wheel(false, false, Vector2.ZERO, 5000, 0.6)
	game.handle_wheel(true, false, Vector2.ZERO, 5010, 0.6)
	check(game.rot == 0, "換方向時不足一格的部分歸零，不會轉 (rot %d)" % game.rot)
	game.handle_wheel(true, false, Vector2.ZERO, 5020, 0.5)
	check(game.rot == 3, "換方向後從新方向重新累計：0.6 + 0.5 滿一格，逆時針轉 (rot %d)" % game.rot)
	_reset_wheel()
	game.handle_wheel(false, false, Vector2.ZERO, 5500, 1.25)
	check(game.rot == 1, "1.25 格：轉一次，留下 0.25 (rot %d)" % game.rot)
	game.handle_wheel(false, false, Vector2.ZERO, 5510, 0.75)
	check(game.rot == 2, "再 0.75 格：用上剩下的 0.25，剛好再轉一次 (rot %d)" % game.rot)
	# 中間插入「沒有捲動量」的反向事件或 Ctrl 縮放，之前的餘量都要清掉
	_reset_wheel()
	game.handle_wheel(false, false, Vector2.ZERO, 5600, 0.75)
	game.handle_wheel(true, false, Vector2.ZERO, 5610, 0.0)
	game.handle_wheel(false, false, Vector2.ZERO, 5620, 0.25)
	check(game.rot == 3, "冷卻模式的反向事件會清掉餘量 (rot %d)" % game.rot)
	_reset_wheel()
	game.handle_wheel(false, false, Vector2.ZERO, 5700, 0.75)
	game.handle_wheel(true, true, Vector2(640, 360), 5710, 1.0)
	game.handle_wheel(false, false, Vector2.ZERO, 5720, 0.25)
	check(game.rot == 0, "中間用 Ctrl 縮放會清掉餘量 (rot %d)" % game.rot)
	_reset_wheel()
	game.handle_wheel(false, false, Vector2.ZERO, 6000, 0.6)
	game.handle_wheel(false, false, Vector2.ZERO, 7000, 0.6)
	check(game.rot == 0, "停一陣子後不足一格的部分歸零 (rot %d)" % game.rot)
	_reset_wheel()
	for ms in [8000, 8010, 8020, 8050]:
		game.handle_wheel(false, false, Vector2.ZERO, ms, 0.0)
	check(game.rot == 1, "裝置沒回報捲動量時改用 80 毫秒冷卻 (rot %d)" % game.rot)
	game.handle_wheel(false, false, Vector2.ZERO, 8100, 0.0)
	check(game.rot == 2, "超過冷卻時間後可以再轉 (rot %d)" % game.rot)


func test_r_key_still_rotates() -> void:
	game.select("conveyor")
	game._on_key(KEY_R, false)
	check(game.rot == 1, "R 順時針")
	game._on_key(KEY_R, true)
	game._on_key(KEY_R, true)
	check(game.rot == 3, "Shift+R 逆時針")


# ---------------------------------------------------------------- 關卡

func _level_world(level: Dictionary) -> World:
	return World.new(game.defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, level)


## 依序開出每一波，回傳各波的出生佇列。
func _all_waves(wd: World) -> Array:
	var result: Array = []
	while wd.wave < wd.max_wave:
		wd.spawn_queue.clear()
		wd.start_next_wave()
		result.append(wd.spawn_queue.duplicate(true))
	return result


func _wave_hp(queue: Array) -> float:
	var total := 0.0
	for s in queue:
		total += float(game.defs.enemies[s.type].hp) * float(s.hp)
	return total


func test_level_loading_and_rules_fallback() -> void:
	var rules: Dictionary = game.defs.rules
	check(game.defs.levels.size() == 3, "載入三個關卡 (%d)" % game.defs.levels.size())
	check(Defs.level_rules(game.defs, {}) == rules, "沒有關卡資料時使用 rules")
	var delay: float = rules.first_wave_delay
	var r: Dictionary = Defs.level_rules(game.defs, {"name": "T", "first_wave_delay": delay + 5.0})
	check(r.first_wave_delay == delay + 5.0, "關卡覆寫的欄位生效")
	check(r.wave_interval == rules.wave_interval and r.max_wave == rules.max_wave, "沒覆寫的欄位沿用 rules")
	check(rules.first_wave_delay == delay, "覆寫不會改到 rules 本身")


func test_level_1_is_unchanged() -> void:
	var old := World.new(game.defs)
	var one := _level_world(game.defs.levels[0])
	check(one.terrain == old.terrain and one.spawns == old.spawns, "地圖相同")
	check(one.resources == old.resources, "起始資源相同")
	check(one.wave_timer == old.wave_timer and one.max_wave == old.max_wave, "波次時間與總波數相同")
	check(_all_waves(one) == _all_waves(old), "每一波的敵人相同")
	# 和記錄的固定值比對（地圖是 v0.5.0，波次是 #20 的第二輪平衡），共用的程式改了也抓得到
	check(one.terrain.hex_encode().sha256_text() == "260d180de894478df1d2b77cbd7ee5ba7a5729fff6fb50f7cd830926cebe8467", "地形和 v0.5.0 相同")
	check(one.w == 48 and one.h == 32 and one.core.pos == Vector2i(39, 15), "地圖大小與核心位置和 v0.5.0 相同 (%dx%d %s)" % [one.w, one.h, one.core.pos])
	check(one.spawns == [Vector2i(1, 16), Vector2i(1, 5), Vector2i(1, 26)], "出生點和 v0.5.0 相同 %s" % [one.spawns])
	check(one.resources == {"copper": 220, "coal": 0, "ingot": 0}, "起始資源和 v0.5.0 相同 %s" % [one.resources])
	var fresh := _level_world(game.defs.levels[0])   # one 已經開過所有波次
	check(fresh.wave_timer == 75.0 and fresh.max_wave == 10, "首波倒數與總波數和 v0.5.0 相同 (%.1f, %d)" % [fresh.wave_timer, fresh.max_wave])
	# #20 每一波：先出 n 隻爬蟲（2 + 5 × 波數），再出 m 隻甲蟲（第 3 波起每波 +2，最後一波再 +2），血量不再成長
	var v050 := [[7, 0, 1.0], [12, 0, 1.0], [17, 2, 1.0], [22, 4, 1.0], [27, 6, 1.0], [32, 8, 1.0], [37, 10, 1.0], [42, 12, 1.0], [47, 14, 1.0], [52, 18, 1.0]]
	var actual := _all_waves(_level_world(game.defs.levels[0]))
	check(actual.size() == v050.size(), "10 波 (%d)" % actual.size())
	for wi in mini(actual.size(), v050.size()):
		var expected_queue: Array = []
		for n in v050[wi][0]:
			expected_queue.append(["crawler", "%.4f" % v050[wi][2]])
		for n in v050[wi][1]:
			expected_queue.append(["brute", "%.4f" % v050[wi][2]])
		var got: Array = actual[wi].map(func(q): return [q.type, "%.4f" % float(q.hp)])
		check(got == expected_queue, "第 %d 波的出生佇列（類型、順序、血量倍率）和記錄的相同：%s" % [wi + 1, got])


func test_per_level_waves() -> void:
	var custom := _level_world({"name": "T", "wave_list": [
		{"enemies": {"crawler": 2.0}},
		{"enemies": {"brute": 1.0, "crawler": 1.0}, "hp": 3.0},
	]})
	check(custom.max_wave == 2, "總波數 = wave_list 長度")
	var waves := _all_waves(custom)
	check(waves[0].size() == 2 and waves[0][0].type == "crawler" and waves[0][0].hp == 1.0, "第一波照清單 %s" % [waves[0]])
	check(waves[1].size() == 2 and waves[1][0].type == "brute" and waves[1][0].hp == 3.0, "第二波照清單與血量倍率 %s" % [waves[1]])
	var level2: Dictionary = game.defs.levels[1]
	check(level2.has("wave_list") and level2.get("mode", "defense") == "defense", "第 2 關有自己的波次表、防守規則")
	var one := _all_waves(_level_world(game.defs.levels[0]))
	var two := _all_waves(_level_world(level2))
	check(two.size() == 15 and two.size() > one.size(), "第 2 關 15 波 (%d vs %d)" % [two.size(), one.size()])
	for i in mini(one.size(), two.size()):
		check(_wave_hp(two[i]) > _wave_hp(one[i]), "第 2 關第 %d 波較強 (%.0f vs %.0f)" % [i + 1, _wave_hp(two[i]), _wave_hp(one[i])])
	# #20：第 2 關靠數量變難：每一波的敵人數都比前一波多，血量倍率不超過 1.6
	for i in two.size():
		var hp := 0.0
		for q in two[i]:
			hp = maxf(hp, float(q.hp))
		check(hp <= 1.56 + 1e-9, "第 2 關第 %d 波血量倍率 %.2f <= 1.56" % [i + 1, hp])
		if i > 0:
			check(two[i].size() > two[i - 1].size(), "第 2 關第 %d 波敵人比前一波多 (%d vs %d)" % [i + 1, two[i].size(), two[i - 1].size()])
	var win := _level_world(level2)
	win.wave = win.max_wave
	win.step()
	check(win.state == "won", "撐過所有波次獲勝")
	var lose := _level_world(level2)
	lose.damage_building(lose.core, 1.0e9)
	check(lose.state == "lost", "核心被毀落敗")


func test_level_buildable_lists() -> void:
	var only := _level_world({"name": "T", "buildable": ["wall"]})
	check(only.can_place("conveyor", only.core.pos - Vector2i(1, 0)) == "This cannot be built", "清單外的建築不能蓋")
	check(only.can_place("wall", only.core.pos - Vector2i(1, 0)) != "This cannot be built", "清單內的建築可以蓋")
	for i in game.defs.levels.size():
		game.start_level(i)
		var allowed: Array = Defs.buildable_types(game.defs, game.defs.levels[i])
		var expected: Array = allowed.duplicate()
		expected.append("demolish")
		check(game.hud.tool_buttons.keys() == expected, "第 %d 關建造列 %s" % [i + 1, game.hud.tool_buttons.keys()])
		# 數字鍵：每個分類都從 1 開始，選到該分類裡的第 N 個
		for category in game.hud.block_grids:
			var members: Array = allowed.filter(func(t): return game.defs.buildings[t].category == category)
			game.hud.open_category = category
			for n in range(1, 10):
				game.cancel()
				game._on_key(KEY_0 + n, false)
				var want: String = members[n - 1] if n <= members.size() else ""
				check(game.selected == want, "第 %d 關 %s 分類按 %d：%s" % [i + 1, category, n, game.selected])
	# 清單較少的關卡：建造列和說明只列清單裡的建築
	var original: Array = game.defs.levels[2].buildable
	game.defs.levels[2].buildable = ["wall", "conveyor"]
	game.start_level(2)
	check(game.hud.tool_buttons.keys() == ["conveyor", "wall", "demolish"], "只顯示清單內建築 %s" % [game.hud.tool_buttons.keys()])
	check(game.hud.block_grids.keys() == ["transport", "defense"], "只有用得到的分類 %s" % [game.hud.block_grids.keys()])
	check(game.hud.tool_buttons["wall"].text.begins_with("[1]"), "每個分類的編號從 1 開始 (%s)" % game.hud.tool_buttons["wall"].text)
	game.defs.levels[2].buildable = original


func _bad_level(fields) -> String:
	var level = fields
	if typeof(fields) == TYPE_DICTIONARY:
		level = {"id": "t", "name": "T", "description": "D", "mode": "defense"}
		level.merge(fields, true)
	var bad: Dictionary = game.defs.duplicate(true)
	bad.levels = [level]
	return Defs.validate(bad)


func test_level_validation() -> void:
	check(Defs.validate(game.defs) == "", "正式資料通過檢查：%s" % Defs.validate(game.defs))
	var missing: Dictionary = game.defs.duplicate(true)
	missing.erase("levels")
	check(Defs.validate(missing) == "Missing the \"levels\" section", "缺少 levels")
	missing.levels = []
	check(Defs.validate(missing) == "levels must be a non-empty list", "levels 是空的")
	var cases := [
		[5.0, "levels[0] must be an object"],
		[{"id": ""}, "levels[0].id must not be empty"],
		[{"mode": "attack"}, "levels[0].mode must be one of"],
		[{"name": "T", "wavelist": []}, "Unknown field levels[0].wavelist"],
		[{"name": "T", "mode": 1.0}, "levels[0].mode"],
		[{"name": "T", "buildable": []}, "levels[0].buildable"],
		[{"name": "T", "buildable": ["laser"]}, "unknown building"],
		[{"name": "T", "buildable": ["core"]}, "cannot be built"],
		[{"name": "T", "first_wave_delay": "soon"}, "levels[0].first_wave_delay"],
		[{"name": "T", "wave_list": []}, "levels[0].wave_list"],
		[{"name": "T", "wave_list": [{}]}, "levels[0].wave_list[0].enemies"],
		[{"name": "T", "wave_list": [{"enemies": {"dragon": 1.0}}]}, "unknown enemy"],
		[{"name": "T", "wave_list": [{"enemies": {"crawler": 0.0}}]}, "integer >= 1"],
		[{"name": "T", "wave_list": [{"enemies": {"crawler": 1.0}, "hp": 0.0}]}, "wave_list[0].hp"],
		[{"name": "T", "max_wave": 2.0, "wave_list": [{"enemies": {"crawler": 1.0}}]}, "cannot be combined"],
	]
	for c in cases:
		var message := _bad_level(c[0])
		check(message.contains(c[1]), "預期「%s」，得到「%s」" % [c[1], message])
	# assault 是合法的 mode，但突擊關一定要有 enemy_base（打爆敵方核心才會贏）
	var assault_msg := _bad_level({"mode": "assault"})
	check(assault_msg.contains("enemy_base is required") and not assault_msg.contains("mode must be one of"), "assault 是合法的 mode，沒有 enemy_base 會被擋：%s" % assault_msg)
	var with_base := _bad_level({"mode": "assault", "enemy_base": {"core": [30.0, 10.0]}})
	check(with_base == "", "assault 加上 enemy_base 後通過檢查：%s" % with_base)
	for key in ["id", "name", "description", "mode"]:
		var broken: Dictionary = game.defs.duplicate(true)
		broken.levels[0].erase(key)
		check(Defs.validate(broken) == "Missing field levels[0].%s" % key, "缺少 %s" % key)
	var twice: Dictionary = game.defs.duplicate(true)
	twice.levels[1].id = twice.levels[0].id
	check(Defs.validate(twice).contains("already used"), "id 不可重複")
	var global_list: Dictionary = game.defs.duplicate(true)
	global_list.rules["wave_list"] = [{"enemies": {"crawler": 1.0}}]
	check(Defs.validate(global_list).begins_with("rules.wave_list is not allowed"), "全域 rules 不能有 wave_list：%s" % Defs.validate(global_list))


func test_choose_each_level_from_title() -> void:
	game.level_select()
	check(game.hud.title_layer.visible and game.hud.level_buttons.size() == 3, "標題畫面列出三關")
	for i in 3:
		game.level_select()
		var info: Dictionary = game.defs.levels[i]
		check(game.hud.level_buttons[i].text == "%s\n%s" % [info.name, info.description], "按鈕顯示名稱與描述 %s" % game.hud.level_buttons[i].text)
		game.hud.level_buttons[i].pressed.emit()
		check(game.started and game.level_index == i, "選第 %d 關後開始" % (i + 1))
		check(not game.hud.title_layer.visible, "標題畫面關閉")
		check(game.world.level == game.defs.levels[i], "世界使用該關資料")


func test_restart_and_level_select() -> void:
	game.start_level(1)
	game.world.damage_building(game.world.core, 1.0e9)
	game.hud.update_view()
	check(game.hud.end_layer.visible, "落敗後顯示結束畫面")
	game.hud.btn_restart.pressed.emit()
	check(game.level_index == 1 and game.world.level == game.defs.levels[1], "重玩同一關")
	check(game.started and game.world.state == "playing" and not game.hud.end_layer.visible, "重新開始")
	game.world.damage_building(game.world.core, 1.0e9)
	game.hud.update_view()
	game.hud.btn_levels.pressed.emit()
	check(not game.started and game.hud.title_layer.visible and not game.hud.end_layer.visible, "回到選關畫面")


# ---------------------------------------------------------------- 水管

func test_pipe_rotation() -> void:
	_reset_wheel()
	game.cancel()
	game.select("pipe")
	check(game.wheel_action(false) == "rotate", "選擇水管時滾輪是旋轉")
	game.handle_wheel(false, false, Vector2.ZERO, 9000)
	check(game.rot == 1, "滾輪往下：順時針 (rot %d)" % game.rot)
	game._on_key(KEY_R, false)
	check(game.rot == 2, "R 順時針")
	game._on_key(KEY_R, true)
	check(game.rot == 1, "Shift+R 逆時針")
	game.press_left(Vector2i(4, 4))
	var pipe = game.world.building_at(Vector2i(4, 4))
	check(pipe != null and pipe.type == "pipe" and pipe.rot == 1, "放下的水管用選好的方向")
	var copper: int = game.world.resources.copper
	game._on_key(KEY_R, false)
	game.press_left(Vector2i(4, 4))
	check(game.world.building_at(Vector2i(4, 4)) == pipe and pipe.rot == 2, "原地改方向")
	check(game.world.resources.copper == copper, "改方向不扣款")


func test_pipe_keys_per_level() -> void:
	game.start_level(0)
	check(not game.hud.block_grids.has("liquid"), "第 1 關沒有 Liquid 分類")
	check(not game.hud.tool_buttons.has("pump") and not game.hud.tool_buttons.has("pipe") and not game.hud.tool_buttons.has("tank"), "第 1 關建造列沒有水的建築")
	game.start_level(1)
	game.hud.category_buttons["liquid"].pressed.emit()
	for pair in [[KEY_1, "pump"], [KEY_2, "pipe"], [KEY_3, "tank"]]:
		game._on_key(pair[0], false)
		check(game.selected == pair[1], "Liquid 分類按 %d 選 %s (%s)" % [pair[0] - KEY_0, pair[1], game.selected])
	game.cancel()
	game._on_key(KEY_4, false)
	check(game.selected == "", "Liquid 分類只有 3 個建築")
	var help2: String = game.hud.help_label.text
	# 每個操作都要在說明裡（以按鍵和動作為單位比對，文字可以自由換行）
	var hints := ["WASD", "middle drag", "Zoom: wheel", "Ctrl + wheel", "Tab / Shift+Tab", "1–9", "R / Shift+R",
		"Left click: place", "Right click: cancel", "with nothing selected, demolish", "drag for more",
		"X: demolish tool (click or drag)", "Q / Esc: cancel", "Space / P: pause", "F: 2x speed", "N: next wave",
		"G: enemy paths", "H / F1", "Survive"]
	for key in hints + ["wheel with a conveyor or pipe selected", "drag for conveyors, pipes and walls", "Water boosts drills and turrets", "coal generators + nodes power"]:
		check(help2.contains(key), "第 2 關說明提到「%s」" % key)
	game.start_level(0)
	var help1: String = game.hud.help_label.text
	for key in hints + ["wheel with a conveyor selected", "drag for conveyors and walls"]:
		check(help1.contains(key), "第 1 關說明提到「%s」" % key)
	check(not help1.contains("Water") and not help1.contains("pipe") and not help1.contains("power"), "第 1 關說明沒有水和電")


## 水管和輸送帶一樣可以拖曳連續放置，並自動轉向。
func test_pipe_drag() -> void:
	var w = game.world
	game.select("pipe")
	game.press_left(Vector2i(3, 3))
	game.pointer_moved(Vector2i(5, 3), L)
	game.pointer_moved(Vector2i(5, 5), L)
	var rots := []
	for c in [Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(5, 4), Vector2i(5, 5)]:
		var b = w.building_at(c)
		rots.append(b.rot if b != null and b.type == "pipe" else -1)
	check(rots == [0, 0, 1, 1, 1], "水管逐格放置並轉向 %s" % [rots])
	check(w.resources.copper == 1000 - 5 * 2, "每段水管 2 銅 (%d)" % w.resources.copper)
	game.pointer_moved(Vector2i(5, 3), 0)
	game.cancel()
	# 拖進儲水槽：最後一段轉向它，然後結束
	w.place("tank", Vector2i(9, 3))
	game.select("pipe")
	game.press_left(Vector2i(6, 3))
	game.pointer_moved(Vector2i(6, 4), L)
	game.pointer_moved(Vector2i(8, 4), L)
	game.pointer_moved(Vector2i(8, 3), L)
	game.pointer_moved(Vector2i(9, 3), L)
	check(w.building_at(Vector2i(8, 3)).rot == 0 and not game.placing, "拖進儲水槽時接上並結束")
	# 拖到輸送帶：水管不會接上、也不會鋪過去
	game.cancel()
	w.place("conveyor", Vector2i(12, 8), 0)
	game.select("pipe")
	game.press_left(Vector2i(10, 8))
	game.pointer_moved(Vector2i(12, 8), L)
	check(w.building_at(Vector2i(12, 8)).type == "conveyor" and not game.placing and w.building_at(Vector2i(11, 8)).rot == 0, "水管不會接到輸送帶")
	# 在水管上再拖：改方向、不扣款
	game.cancel()
	var copper: int = w.resources.copper
	game.select("pipe")
	game.rot = 3
	game.press_left(Vector2i(3, 3))
	check(w.building_at(Vector2i(3, 3)).rot == 3 and w.resources.copper == copper, "原地改方向不扣款")


## Mindustry 風格的建造選單：分類按鈕、每個分類的建築、數字鍵自動切到該分類。
func test_build_menu() -> void:
	var hud = game.hud
	game.start_level(1)
	check(hud.block_grids.keys() == ["transport", "mining", "liquid", "power", "crafting", "turret", "defense"], "第 2 關的分類 %s" % [hud.block_grids.keys()])
	var expected := {"conveyor": "transport", "router": "transport", "drill": "mining", "pump": "liquid", "pipe": "liquid", "tank": "liquid",
			"generator": "power", "power_node": "power", "smelter": "crafting", "turret": "turret", "cannon": "turret", "spark_tower": "turret",
			"wall": "defense", "mender": "defense"}
	for type in expected:
		check(hud.tool_buttons[type].get_parent() == hud.block_grids[expected[type]], "%s 在 %s" % [type, expected[type]])
	check(hud.tool_buttons["demolish"].get_parent() == hud.category_col, "拆除按鈕在分類欄")
	check(hud.category_buttons.size() == 7, "7 個分類按鈕（第 2 關多了 Power）")
	hud.category_buttons["mining"].pressed.emit()
	hud.update_view()
	check(hud.open_category == "mining" and hud.block_grids["mining"].visible and not hud.block_grids["transport"].visible, "點分類只顯示該分類")
	game._on_key(KEY_1, false)
	check(game.selected == "drill", "Mining 分類按 1 選鑽頭")
	game.select("cannon")
	hud.update_view()
	check(hud.open_category == "turret" and hud.block_grids["turret"].visible, "選了加農砲會打開 Turrets 分類")
	hud.open_category = "transport"
	game._on_key(KEY_TAB, false)
	game._on_key(KEY_TAB, false)
	hud.update_view()
	check(hud.open_category == "liquid" and hud.block_grids["liquid"].visible and not hud.block_grids["turret"].visible, "Tab 兩次從 Transport 到 Liquid（%s）" % hud.open_category)
	game._on_key(KEY_2, false)
	check(game.selected == "pipe", "Liquid 分類按 2 選水管")
	hud.open_category = "transport"
	game._on_key(KEY_TAB, true)
	check(hud.open_category == "defense", "Shift+Tab 從第一個分類繞到最後一個（%s）" % hud.open_category)
	game._on_key(KEY_TAB, false)
	check(hud.open_category == "transport", "Tab 從最後一個分類繞回第一個")
	game.cancel()
	hud.open_category = "transport"
	hud.update_view()
	game._on_key(KEY_1, false)   # 同一幀內：按 1 選輸送帶，再按 Tab
	game._on_key(KEY_TAB, false)
	hud.update_view()
	check(hud.open_category == "mining", "選了建築後馬上按 Tab，分類不會被切回去（%s）" % hud.open_category)
	game._on_key(KEY_1, false)
	check(game.selected == "drill", "接著按 1 選到鑽頭（%s）" % game.selected)
	check(hud.tool_buttons["pump"].text.begins_with("[1]") and hud.tool_buttons["pipe"].text.begins_with("[2]") and hud.tool_buttons["wall"].text.begins_with("[1]"), "每個分類的編號都從 1 開始")
	game.start_level(0)
	check(not hud.tool_buttons.has("pump") and not hud.tool_buttons.has("tank") and hud.block_grids["mining"].get_child_count() == 1, "第 1 關採礦分類只有鑽頭")
	check(hud.block_grids.keys() == ["transport", "mining", "crafting", "turret", "defense"], "第 1 關分類 %s" % [hud.block_grids.keys()])
	check(hud.tool_buttons["conveyor"].text.begins_with("[1]") and hud.tool_buttons["router"].text.begins_with("[2]"), "第 1 關 Transport 編號 1、2")
	hud.open_category = "crafting"
	game._on_key(KEY_TAB, false)
	game._on_key(KEY_1, false)
	check(game.selected == "turret", "第 1 關只用鍵盤也能選機槍塔（Tab、1）")
	game._on_key(KEY_TAB, false)
	game._on_key(KEY_1, false)
	check(game.selected == "wall", "第 1 關只用鍵盤也能選牆（Tab、1）")


## 有水的關卡：沒供水的鑽頭、砲塔也要顯示 Water 0.0/5；第 1 關沒有水，不顯示。
func test_hover_shows_empty_water_tank() -> void:
	var w = game.world
	var cap := int(game.defs.buildings.turret.water_tank)
	w.place("turret", Vector2i(4, 4))
	game.hover = Vector2i(4, 4)
	w.level = game.defs.levels[1]
	var text: String = game.hover_text()
	check(text.contains("Water 0.0/%d" % cap) and not text.contains("Boosted"), "第 2 關沒水的砲塔顯示 Water 0.0/%d：%s" % [cap, text])
	w.building_at(Vector2i(4, 4)).water = 2.5
	text = game.hover_text()
	check(text.contains("Water 2.5/%d" % cap), "有水時顯示水量：%s" % text)
	w.building_at(Vector2i(4, 4)).water = 0.0
	w.level = game.defs.levels[0]
	text = game.hover_text()
	check(not text.contains("Water"), "第 1 關不顯示水：%s" % text)
	game.hover = Vector2i(-1, -1)


## 頂欄資源：有圖示的顯示圖示和數量；沒有圖示的資源顯示名稱和數量。
func test_resource_counter_icons() -> void:
	var hud = game.hud
	var kept: Dictionary = hud.resource_counts.duplicate()
	var copper: HBoxContainer = hud._resource_counter("copper")
	check(copper.get_child_count() == 2 and copper.get_child(0) is TextureRect and copper.get_child(1) is Label, "銅：圖示 + 數量")
	game.defs.items["crystal"] = {"name": "Crystal", "color": "#88ffee"}
	var crystal: HBoxContainer = hud._resource_counter("crystal")
	check(crystal.get_child_count() == 2 and crystal.get_child(0) is Label and crystal.get_child(0).text == "Crystal", "沒有圖示的資源顯示名稱")
	check(hud.resource_counts["crystal"] == crystal.get_child(1), "數量標籤有登記")
	game.defs.items.erase("crystal")
	copper.free()
	crystal.free()
	hud.resource_counts = kept   # 還原成畫面上的標籤
	for amount in [37, 512]:   # 畫面上的銅數量會跟著更新
		game.world.resources.copper = amount
		hud.update_view()
		check(hud.resource_counts["copper"].text == str(amount), "頂欄銅數量顯示 %d（%s）" % [amount, hud.resource_counts["copper"].text])


## #19：拖曳放置遇到有敵人的空格就跳過，繼續往後放；從敵人身上開始拖也可以。
func test_drag_skips_enemies() -> void:
	var w = game.world
	var e = w.spawn_enemy("crawler", Vector2(5.5, 3.5))
	e.radius = 0.28   # 固定的測試幾何，不跟著正式數值變
	game.select("conveyor")
	game.press_left(Vector2i(3, 3))
	game.pointer_moved(Vector2i(8, 3), L)
	var kinds := []
	for x in range(3, 9):
		var b = w.building_at(Vector2i(x, 3))
		kinds.append(b.rot if b != null else -1)
	check(kinds == [0, 0, -1, 0, 0, 0], "敵人那格留空，其餘照方向放好 %s" % [kinds])
	check(game.message == "Enemies are in the way", "顯示原因：%s" % game.message)
	game.pointer_moved(Vector2i(8, 3), 0)
	# 牆：同樣跳過
	game.select("wall")
	e.pos = Vector2(4.5, 6.5)
	game.press_left(Vector2i(2, 6))
	game.pointer_moved(Vector2i(7, 6), L)
	var walls := []
	for x in range(2, 8):
		walls.append(w.building_at(Vector2i(x, 6)) != null)
	check(walls == [true, true, false, true, true, true], "牆跳過敵人那格 %s" % [walls])
	game.pointer_moved(Vector2i(7, 6), 0)
	# 從敵人身上開始拖
	e.pos = Vector2(2.5, 9.5)
	game.press_left(Vector2i(2, 9))
	check(w.building_at(Vector2i(2, 9)) == null and game.placing, "按在敵人身上：不蓋，但開始拖曳")
	game.pointer_moved(Vector2i(4, 9), L)
	check(w.building_at(Vector2i(3, 9)) != null and w.building_at(Vector2i(4, 9)) != null, "拖出去之後照常放")
	game.pointer_moved(Vector2i(4, 9), 0)
	# 轉彎後第一格有敵人：前一段轉向缺口，缺口後繼續往下鋪（輸送帶、水管都一樣）
	for tool in ["conveyor", "pipe"]:
		var x0 := 10 if tool == "conveyor" else 12
		e.pos = Vector2(x0 + 1.5, 2.5)
		game.select(tool)
		game.press_left(Vector2i(x0, 1))
		game.pointer_moved(Vector2i(x0 + 1, 1), L)
		game.pointer_moved(Vector2i(x0 + 1, 4), L)
		var corner = w.building_at(Vector2i(x0 + 1, 1))
		var after = w.building_at(Vector2i(x0 + 1, 3))
		check(corner != null and corner.rot == 1, "%s：轉角那段朝向缺口（往下）%s" % [tool, corner.rot if corner != null else -1])
		check(w.building_at(Vector2i(x0 + 1, 2)) == null, "%s：敵人那格留空" % tool)
		check(after != null and after.rot == 1 and w.building_at(Vector2i(x0 + 1, 4)) != null, "%s：缺口後繼續往下鋪" % tool)
		game.pointer_moved(Vector2i(x0 + 1, 4), 0)
	# 敵人身體蓋到岩石：拖到岩石照舊停下，不會越過去；按在岩石上也不會開始拖
	w.set_terrain(Vector2i(3, 11), World.T_ROCK)
	e.pos = Vector2(3.5, 10.9)   # 站在 (3, 10)，身體蓋到下面的岩石 (3, 11)
	check(w.enemy_blocks(Vector2i(3, 11)), "前提：敵人身體蓋到岩石")
	game.select("wall")
	var copper: int = w.resources.copper
	game.press_left(Vector2i(1, 11))
	game.pointer_moved(Vector2i(6, 11), L)
	check(w.building_at(Vector2i(2, 11)) != null and w.building_at(Vector2i(4, 11)) == null and w.building_at(Vector2i(5, 11)) == null, "牆拖到岩石就停，不越過去")
	check(w.resources.copper == copper - 2 * int(game.defs.buildings.wall.cost.copper), "只扣兩面牆的錢")
	game.pointer_moved(Vector2i(6, 11), 0)
	game.press_left(Vector2i(3, 11))
	check(not game.placing, "按在岩石上不會開始拖（即使敵人身體蓋到）")
	# 錢不夠：往右鋪兩段用完銅，再往下拖到敵人格 → 不跳格、上一段不轉向，顯示錢不夠
	game.select("conveyor")
	game.rot = 0
	var belt_cost := int(game.defs.buildings.conveyor.cost.copper)
	w.resources.copper = 2 * belt_cost
	e.pos = Vector2(7.5, 8.5)
	game.press_left(Vector2i(6, 7))
	game.pointer_moved(Vector2i(7, 7), L)
	game.pointer_moved(Vector2i(7, 8), L)   # 一步一步：先到敵人格就要停
	var last_belt = w.building_at(Vector2i(7, 7))
	check(last_belt != null and last_belt.rot == 0, "錢用完後上一段保留原方向（%s）" % [last_belt.rot if last_belt != null else -1])
	check(not game.placing, "到敵人格就結束拖曳，不跳格")
	check(game.message == "Not enough resources", "顯示錢不夠：%s" % game.message)
	w.resources.copper = belt_cost   # 補錢後繼續移動也不會再放
	game.pointer_moved(Vector2i(7, 9), L)
	check(w.building_at(Vector2i(7, 9)) == null, "拖曳已結束，下一格不放")
	w.resources.copper = 0
	game.pointer_moved(Vector2i(7, 9), 0)
	game.press_left(Vector2i(7, 8))
	check(not game.placing and w.building_at(Vector2i(7, 8)) == null, "零銅按在敵人格不會開始拖")
	game.cancel()


## 貼圖的尺寸和 game.gd 的圖集排版一致（tools/art_gen.gd 開頭有說明）。
func test_art_layouts() -> void:
	var G = game.get_script()
	check(G.CRAWLER_WALK.get_size() == Vector2(512, 64), "爬蟲：8 格 × 64×64 (%s)" % G.CRAWLER_WALK.get_size())
	var flower: Vector2 = G.BRUTE_FLOWER.get_size()
	check(flower.x == flower.y and int(flower.x) % 4 == 0, "甲蟲：正方形 4×4 格 (%s)" % flower)
	var drill: Vector2 = G.MINER_DRILL.get_size()
	check(drill.x == drill.y * 8.0, "鑽頭：8 格橫排 (%s)" % drill)
	for tex in [G.ORE_VEIN_ATLAS, G.RESOURCE_ATLAS]:
		var s: Vector2 = tex.get_size()
		check(s.x == s.y and int(s.x) % 2 == 0, "礦物圖集：2×2 正方形 (%s)" % s)
	for item in ["copper", "coal", "ingot"]:
		check(game.item_icons.has(item), "%s 有圖示" % item)
	# 建築貼圖：輸送帶 4 格動畫（每格都不一樣；直的上下接得起來），其他是正方形
	var L = G.Layout
	for tex in [G.CONVEYOR, G.CONVEYOR_CORNER]:
		var cs: Vector2 = tex.get_size()
		check(cs.x == cs.y * L.BELT_FRAMES, "輸送帶：%d 格橫排 (%s)" % [L.BELT_FRAMES, cs])
		var strip: Image = tex.get_image()
		strip.decompress()
		var ch := int(cs.y)
		var frames: Array = []
		for f in L.BELT_FRAMES:
			frames.append(strip.get_region(Rect2i(f * ch, 0, ch, ch)).get_data())
		var distinct := true
		for f in L.BELT_FRAMES:
			distinct = distinct and frames[f] != frames[(f + 1) % L.BELT_FRAMES]
		check(distinct, "輸送帶動畫：相鄰兩格不一樣")
	# 轉角貼圖的入口（左邊中點）和出口（上邊中點）轉到格子上，剛好是輸入邊和輸出邊（4 個方向 × 左轉右轉）
	var c0 := Vector2(100, 100)
	for rot in 4:
		var dir := Vector2(World.DIRS[rot])
		for shape in ["left", "right"]:
			var xf: Transform2D = G.belt_transform(shape, dir, c0)
			var side := Vector2(dir.y, -dir.x) if shape == "left" else Vector2(-dir.y, dir.x)   # 輸入那一側（同 World.conveyor_shape）
			var entry: Vector2 = xf * Vector2(-0.5 * G.TS, 0)
			var exit: Vector2 = xf * Vector2(0, -0.5 * G.TS)
			check(entry.is_equal_approx(c0 + side * G.TS * 0.5) and exit.is_equal_approx(c0 + dir * G.TS * 0.5),
				"轉角 rot %d %s：從 %s 進、往 %s 出（畫成 %s → %s）" % [rot, shape, side, dir, entry - c0, exit - c0])
		var straight: Transform2D = G.belt_transform("straight", dir, c0)
		check((straight * Vector2(0, -0.5 * G.TS)).is_equal_approx(c0 + dir * G.TS * 0.5), "直的 rot %d：貼圖上方朝出口" % rot)
	# 轉角貼圖本身：左邊中點、上邊中點是帶面（暗），右下角是底板（亮）
	var corner: Image = G.CONVEYOR_CORNER.get_image()
	corner.decompress()
	var cc := corner.get_height()
	var belt_l := 0.0
	var belt_t := 0.0
	var plate := 0.0
	for k in range(2, 14):   # 邊緣附近一小段取平均（避開單一條紋）
		belt_l += corner.get_pixel(k, cc / 2 + k - 8).get_luminance() / 12.0
		belt_t += corner.get_pixel(cc / 2 + k - 8, k).get_luminance() / 12.0
		plate += corner.get_pixel(int(cc * 0.78) + k, int(cc * 0.9)).get_luminance() / 12.0
	check(belt_l < plate and belt_t < plate, "轉角貼圖：左、上是帶子，右下是底板（%.2f %.2f / %.2f）" % [belt_l, belt_t, plate])
	var belt: Image = G.CONVEYOR.get_image()
	belt.decompress()
	var bh := belt.get_height()
	var bseam := 0.0
	var binner := 0.0
	for x in bh:
		bseam += _cdiff(belt.get_pixel(x, 0), belt.get_pixel(x, bh - 1))
		binner += _cdiff(belt.get_pixel(x, bh / 2 - 1), belt.get_pixel(x, bh / 2))
	check(bseam <= binner * 1.5 + 0.01 * bh, "直的輸送帶上下接得起來（接縫 %.3f，中間 %.3f）" % [bseam / bh, binner / bh])
	for tex in [G.ROUTER, G.JUNCTION, G.SMELTER, G.PUMP_BASE, G.PUMP_ROTOR, G.TANK, G.PIPE_ARM, G.PIPE_HUB, G.DRONE, G.GENERATOR, G.POWER_NODE, G.SPARK_TOWER, G.MENDER,
			G.FACTORY, G.HEAVY_FACTORY, G.UNIT_LIGHT, G.UNIT_HEAVY, G.CONTAINER, G.UNLOADER]:
		check(tex.get_width() == tex.get_height(), "建築貼圖是正方形 (%s %s)" % [tex.resource_path.get_file(), tex.get_size()])
	# 遊戲畫上去的東西和貼圖對齊：熔爐爐口、水箱觀察窗、水道中間都是暗色（貼圖照 sprite_layout.gd 畫）
	for probe in [[G.SMELTER, L.SMELTER_WINDOW.get_center(), "熔爐爐口"], [G.TANK, L.TANK_GLASS.get_center(), "水箱觀察窗"],
			[G.GENERATOR, L.GENERATOR_WINDOW.get_center() + Vector2(0.02, 0.0), "發電機爐口"],
			[G.PIPE_ARM, Vector2(0.5, 0.25), "水管水道"], [G.PIPE_HUB, Vector2(0.5, 0.5), "水管接頭水道"],
			[G.FACTORY, L.FACTORY_BAY.get_center() + Vector2(0.03, 0.03), "兵工廠組裝坑"],
			[G.HEAVY_FACTORY, L.FACTORY_BAY.get_center() + Vector2(0.03, 0.03), "重型兵工廠組裝坑"],
			[G.CONTAINER, L.CONTAINER_GAUGE.get_center(), "倉庫存量表"], [G.UNLOADER, L.UNLOADER_SLOT, "卸貨器物品槽"]]:
		var im: Image = probe[0].get_image()
		im.decompress()
		var px: Color = im.get_pixelv(Vector2i(probe[1] * Vector2(im.get_size())))
		check(px.a == 1.0 and px.get_luminance() < 0.2, "%s在 sprite_layout.gd 說的位置（%s）" % [probe[2], px])
	# 兵種貼圖朝上：砲管在上方中間，四個角是透明的（轉著畫才不會露出方框）
	for tex in [G.UNIT_LIGHT, G.UNIT_HEAVY]:
		var ui: Image = tex.get_image()
		ui.decompress()
		var us := Vector2(ui.get_size())
		check(ui.get_pixelv(Vector2i(us * Vector2(0.5, 0.1))).a > 0.9 and ui.get_pixelv(Vector2i(us * Vector2(0.5, 0.5))).a > 0.9, "%s：砲管朝上、中心不透明" % tex.resource_path.get_file())
		var w1 := int(us.x) - 1
		var h1 := int(us.y) - 1
		check(ui.get_pixel(0, 0).a == 0.0 and ui.get_pixel(w1, 0).a == 0.0 and ui.get_pixel(0, h1).a == 0.0 and ui.get_pixel(w1, h1).a == 0.0,
				"%s：四角透明" % tex.resource_path.get_file())
		check(ui.get_pixelv(Vector2i(us * Vector2(0.5, 0.92))).a == 0.0, "%s：下方中間透明（砲管在上，不是在下）" % tex.resource_path.get_file())
	check(G.unit_texture("light") == G.UNIT_LIGHT and G.unit_texture("heavy") == G.UNIT_HEAVY and G.unit_texture("custom") == G.UNIT_LIGHT,
			"兵種貼圖：重型一張，其他（含自訂兵種）用輕型")
	var tk: Image = G.TANK.get_image()
	tk.decompress()
	var glass: Rect2 = L.TANK_GLASS
	var just_out := Vector2i((glass.position + Vector2(-0.015, glass.size.y * 0.5)) * Vector2(tk.get_size()))
	check(tk.get_pixelv(just_out).get_luminance() > tk.get_pixelv(Vector2i(glass.get_center() * Vector2(tk.get_size()))).get_luminance() + 0.1, "水箱觀察窗外面是亮的窗框（窗的位置剛好）")
	# 地形 4×3 格。遊戲裡相鄰兩格一定是不同變化：任兩種變化（含自己）左右、上下接起來，
	# 接縫都不比格子裡面相鄰像素的差明顯（左右、上下分開算）
	var ts: Vector2 = G.TERRAIN_ATLAS.get_size()
	check(ts.x / 4.0 == ts.y / 3.0, "地形圖集：4×3 個正方形格 (%s)" % ts)
	var timg: Image = G.TERRAIN_ATLAS.get_image()
	timg.decompress()
	var tc := int(ts.x / 4.0)
	for row in 3:
		var inner := 0.0
		var pairs := 0
		for col in 4:
			var o := Vector2i(col * tc, row * tc)
			check(timg.get_pixelv(o + Vector2i(tc / 2, tc / 2)).a == 1.0, "地形 (%d,%d)：不透明" % [col, row])
			for k in tc:
				for j in range(4, tc, 4):   # 原圖每 4 像素一格：只比較跨格的相鄰像素
					inner += _cdiff(timg.get_pixelv(o + Vector2i(j - 1, k)), timg.get_pixelv(o + Vector2i(j, k)))
					inner += _cdiff(timg.get_pixelv(o + Vector2i(k, j - 1)), timg.get_pixelv(o + Vector2i(k, j)))
					pairs += 2
		inner /= pairs
		var worst := 0.0
		var worst_at := ""
		for a in 4:
			for b in 4:
				var oa := Vector2i(a * tc, row * tc)
				var ob := Vector2i(b * tc, row * tc)
				var h := 0.0
				var v := 0.0
				for k in tc:
					h += _cdiff(timg.get_pixelv(oa + Vector2i(tc - 1, k)), timg.get_pixelv(ob + Vector2i(0, k)))   # a 在左、b 在右
					v += _cdiff(timg.get_pixelv(oa + Vector2i(k, tc - 1)), timg.get_pixelv(ob + Vector2i(k, 0)))   # a 在上、b 在下
				for pair in [[h / tc, "%d|%d" % [a, b]], [v / tc, "%d/%d" % [a, b]]]:
					if pair[0] > worst:
						worst = pair[0]
						worst_at = pair[1]
		check(worst <= inner * 1.5 + 0.005, "地形列 %d：任兩種變化接起來都沒有明顯接縫（最差 %s：%.3f，裡面 %.3f）" % [row, worst_at, worst, inner])
	# 甲蟲死亡列（第 2 列）：可見面積逐格縮小
	var fimg: Image = G.BRUTE_FLOWER.get_image()
	var cell := int(flower.x) / 4
	var areas: Array = []
	for f in 4:
		var n := 0
		for y in range(2 * cell, 3 * cell):
			for x in range(f * cell, (f + 1) * cell):
				if fimg.get_pixel(x, y).a > 0.5:
					n += 1
		areas.append(n)
	check(areas[0] > areas[1] and areas[1] > areas[2] and areas[2] > areas[3] and areas[3] > 0, "死亡列逐格縮小 %s" % [areas])
	# 砲口：game.gd 算出的砲口（朝上）換回貼圖座標；砲口內側要有砲管，越過尖端 2 像素要是透明
	var head: Image = G.TURRET_HEAD.get_image()
	var hs := float(head.get_width())
	for barrel in 2:
		var tip: Vector2 = G.turret_muzzle(Vector2.ZERO, Vector2.UP, barrel)
		var inside: Vector2 = G.head_uv(tip + Vector2.DOWN * 1.0, G.TURRET_HEAD_SIZE, G.TURRET_HEAD_PIVOT) * hs
		var beyond: Vector2 = G.head_uv(tip + Vector2.UP * 2.0, G.TURRET_HEAD_SIZE, G.TURRET_HEAD_PIVOT) * hs
		check(head.get_pixel(int(inside.x), int(inside.y)).a > 0.5, "機槍塔砲管 %d 在砲口內側 %s" % [barrel, inside])
		check(head.get_pixel(int(beyond.x), int(beyond.y)).a < 0.5, "機槍塔砲管 %d 越過砲口是空的 %s" % [barrel, beyond])
	var between: Vector2 = G.head_uv(Vector2.UP * (G.TURRET_BARREL_LENGTH - 3.0), G.TURRET_HEAD_SIZE, G.TURRET_HEAD_PIVOT) * hs
	check(head.get_pixel(int(between.x), int(between.y)).a < 0.5, "兩根砲管中間是空的 %s" % between)
	var cimg: Image = G.CANNON_HEAD.get_image()
	var cs := float(cimg.get_width())
	var ctip: Vector2 = G.cannon_muzzle(Vector2.ZERO, Vector2.UP)
	var cin: Vector2 = G.head_uv(ctip + Vector2.DOWN * 1.0, G.CANNON_HEAD_SIZE, G.CANNON_HEAD_PIVOT) * cs
	var cout: Vector2 = G.head_uv(ctip + Vector2.UP * 2.0, G.CANNON_HEAD_SIZE, G.CANNON_HEAD_PIVOT) * cs
	check(cimg.get_pixel(int(cin.x), int(cin.y)).a > 0.5, "加農砲砲管在砲口內側 %s" % cin)
	check(cimg.get_pixel(int(cout.x), int(cout.y)).a < 0.5, "加農砲越過砲口是空的 %s" % cout)
	# 爬蟲步態：第 2、6 格左右腳不同相（不是左右對稱），而且半個週期後左右互換（第 6 格 = 第 2 格的鏡像）
	var crawl: Image = G.CRAWLER_WALK.get_image()
	var asym := 0
	var swapped := 0
	for y in 64:
		for x in 64:
			var f2 := crawl.get_pixel(2 * 64 + x, y).a > 0.5
			var f2m := crawl.get_pixel(2 * 64 + 63 - x, y).a > 0.5
			var f6 := crawl.get_pixel(6 * 64 + x, y).a > 0.5
			asym += int(f2 != f2m)
			swapped += int(f6 != f2m)
	check(asym >= 20, "第 2 格左右腳不同相（不對稱像素 %d）" % asym)
	check(swapped <= 4, "第 6 格是第 2 格的鏡像（不同像素 %d）" % swapped)
	for tex in [G.WALL_ARMOR, G.TURRET_BASE, G.TURRET_HEAD, G.CANNON_BASE, G.CANNON_HEAD, G.MINER_BASE, G.CORE_FORTRESS]:
		var s: Vector2 = tex.get_size()
		check(s.x == s.y and s.x <= 256.0, "建築貼圖是正方形、不超過 256 (%s)" % s)


## 拆除按鈕寫出退費比例：正式資料 50%，沒寫比例是全額。
func test_demolish_label_shows_refund() -> void:
	game.start_level(0)
	check(game.hud.tool_buttons["demolish"].text == "[X] Demolish
50% refund", "拆除按鈕：%s" % game.hud.tool_buttons["demolish"].text)
	var saved = game.defs.rules.refund_ratio
	game.defs.rules.erase("refund_ratio")
	game.start_level(0)
	check(game.hud.tool_buttons["demolish"].text == "[X] Demolish
Full refund", "沒寫比例：%s" % game.hud.tool_buttons["demolish"].text)
	game.defs.rules.refund_ratio = saved
	game.start_level(0)


## 拖曳輸送帶接到交叉器：最後一段朝向交叉器，手勢結束（交叉器和核心、分流器一樣會收貨）。
func test_drag_into_junction() -> void:
	var w = game.world
	w.place("junction", Vector2i(8, 2))
	game.select("conveyor")
	game.press_left(Vector2i(4, 3))
	game.pointer_moved(Vector2i(8, 3), L)   # 先往東鋪到交叉器南邊
	check(w.building_at(Vector2i(8, 3)).rot == 0, "還沒轉彎時朝東")
	game.pointer_moved(Vector2i(8, 2), L)   # 再往北拖進交叉器
	var last = w.building_at(Vector2i(8, 3))
	check(last != null and last.type == "conveyor" and last.rot == 3, "最後一段從朝東轉成朝北，接進交叉器 (%s)" % [last.rot if last != null else -1])
	check(not game.placing, "接上交叉器後手勢結束")
	check(w.building_at(Vector2i(8, 2)).type == "junction", "交叉器沒被蓋掉")
	game.cancel()


## 三關的建造選單都有交叉器（Transport 分類），而且真的蓋得下去。
func test_junction_on_every_level() -> void:
	for i in game.defs.levels.size():
		game.start_level(i)
		var hud = game.hud
		check(hud.tool_buttons.has("junction") and hud.tool_buttons["junction"].get_parent() == hud.block_grids["transport"], "第 %d 關 Transport 有 Junction" % (i + 1))
		var w = game.world
		w.resources.copper = 1000
		var placed := false
		for y in w.h:
			for x in w.w:
				if not placed and w.can_place("junction", Vector2i(x, y)) == "":
					placed = w.place("junction", Vector2i(x, y))
		check(placed, "第 %d 關可以放交叉器" % (i + 1))
	game.start_level(0)


## #16：方向鍵移動無人機，鏡頭跟著它；中鍵拖曳平移時暫停跟隨，再移動無人機又跟回去。
func test_drone_keys_and_camera() -> void:
	game.start_level(0)
	var w = game.world
	check(w.has_drone, "正式關卡有無人機")
	var start: Vector2 = w.drone_pos
	game.move_view(0.5, Vector2.LEFT)
	check(w.drone_pos.is_equal_approx(start + Vector2.LEFT * w.drone_speed * 0.5), "方向鍵移動無人機 %s" % w.drone_pos)
	for i in 120:
		game.move_view(1.0 / 60.0, Vector2.ZERO)
	var target: Vector2 = w.drone_pos * game.TS
	check(game.cam.position.distance_to(target) < 2.0, "鏡頭跟到無人機 (差 %.1f)" % game.cam.position.distance_to(target))
	game.panning = true
	game.pan_moved(Vector2(-200, 0), MOUSE_BUTTON_MASK_MIDDLE)
	game.panning = false
	var panned: Vector2 = game.cam.position
	check(not game.following, "中鍵平移後不再跟隨")
	for i in 30:
		game.move_view(1.0 / 60.0, Vector2.ZERO)
	check(game.cam.position == panned, "沒動無人機時鏡頭停在平移的位置")
	game.move_view(1.0 / 60.0, Vector2.UP)
	check(game.following, "再移動無人機就恢復跟隨")
	check(game.hud.help_label.text.contains("Drone: WASD"), "說明寫著用方向鍵移動無人機")
	game.start_level(0)


## 拖曳經過無人機範圍的邊界：範圍內照放，範圍外跳過；拖曳拆除也一樣；按在範圍外會顯示原因。
func test_drag_across_build_range() -> void:
	var w = game.world
	w.has_drone = true
	w.drone_pos = Vector2(5.5, 5.5)
	w.drone_range = 3.0   # x 從 3 到 8 在範圍內（第 5 列）
	game.select("conveyor")
	game.rot = 0
	game.press_left(Vector2i(3, 5))
	game.pointer_moved(Vector2i(12, 5), L)
	var row := []
	for x in range(3, 13):
		row.append(w.building_at(Vector2i(x, 5)) != null)
	check(row == [true, true, true, true, true, true, false, false, false, false], "範圍內放、範圍外跳過 %s" % [row])
	check(game.message == World.MSG_RANGE, "顯示原因：%s" % game.message)
	game.pointer_moved(Vector2i(12, 5), 0)
	game.press_left(Vector2i(11, 7))
	check(w.building_at(Vector2i(11, 7)) == null and game.message == World.MSG_RANGE, "按在範圍外：不蓋，顯示原因")
	game.pointer_moved(Vector2i(11, 7), 0)
	game.cancel()
	# 拖曳拆除：先在範圍外也放好（暫時放寬範圍），再從範圍內往外拖
	w.drone_range = 100.0
	for x in range(9, 13):
		w.place("conveyor", Vector2i(x, 5), 0)
	w.drone_range = 3.0
	game.press_right(Vector2i(4, 5))
	game.pointer_moved(Vector2i(12, 5), R)
	var left := []
	for x in range(3, 13):
		left.append(w.building_at(Vector2i(x, 5)) != null)
	check(left == [true, false, false, false, false, false, true, true, true, true], "拖曳拆除只拆範圍內 %s" % [left])
	check(game.message == World.MSG_RANGE, "拆不到的顯示原因")
	game.pointer_moved(Vector2i(12, 5), 0)
	# 拖出範圍後手勢還在：拖回範圍內照樣放（範圍外 → 範圍內也一樣）
	game.select("conveyor")
	game.rot = 0
	w.drone_pos = Vector2(5.5, 8.5)          # 第 8 列：x 2..8 在範圍內
	game.press_left(Vector2i(2, 8))
	check(w.building_at(Vector2i(2, 8)) != null, "起點在範圍內，放下了")
	game.pointer_moved(Vector2i(11, 8), L)   # 拖出範圍
	check(game.placing, "拖出範圍後手勢沒有結束")
	w.drone_pos = Vector2(10.5, 8.5)         # 無人機飛過去
	game.pointer_moved(Vector2i(13, 8), L)   # 再往前拖：現在範圍內
	check(w.building_at(Vector2i(12, 8)) != null and w.building_at(Vector2i(13, 8)) != null, "無人機飛過去後，拖到的格子照樣放")
	game.pointer_moved(Vector2i(13, 8), 0)
	w.drone_pos = Vector2(5.5, 10.5)
	game.press_left(Vector2i(13, 10))         # 從範圍外開始拖
	check(game.placing and w.building_at(Vector2i(13, 10)) == null, "從範圍外開始拖：那格不放，但手勢開始")
	game.pointer_moved(Vector2i(4, 10), L)
	check(w.building_at(Vector2i(5, 10)) != null, "拖進範圍後照樣放")
	game.pointer_moved(Vector2i(4, 10), 0)
	game.cancel()
	# 範圍外的其他原因照舊回報：岩石、已占用（拖牆撞到範圍外的牆會停下）
	w.set_terrain(Vector2i(14, 2), World.T_ROCK)
	w.drone_pos = Vector2(3.5, 2.5)
	game.select("wall")
	game.press_left(Vector2i(14, 2))
	check(game.message == "Cannot build on rock", "範圍外的岩石：說岩石（%s）" % game.message)
	game.cancel()
	w.drone_range = 100.0
	w.place("wall", Vector2i(9, 1))
	w.drone_range = 3.0
	w.drone_pos = Vector2(4.5, 1.5)
	game.select("wall")
	game.press_left(Vector2i(4, 1))
	game.pointer_moved(Vector2i(11, 1), L)
	check(not game.placing and game.message == "This tile is already occupied" and w.building_at(Vector2i(10, 1)) == null, "拖牆撞到範圍外的牆：停下並說已占用（%s）" % game.message)
	game.pointer_moved(Vector2i(11, 1), 0)
	game.cancel()


## #16 其他情況：跟隨時縮放、範圍外的同種輸送帶、暫停時飛行、範圍外互換的原因順序、核心。
func test_drone_more_cases() -> void:
	game.start_level(0)
	var w = game.world
	# 跟隨中縮放：不往游標跳，和目標的差距（平滑落後量）不變
	game.cancel()
	for i in 120:
		game.move_view(1.0 / 60.0, Vector2.ZERO)
	game.move_view(1.0 / 60.0, Vector2.LEFT)   # 製造一點落後量
	var lag: Vector2 = game.cam.position - w.drone_pos * game.TS
	var zb: float = game.cam.zoom.x
	game.handle_wheel(true, true, Vector2(100, 100), 9000)   # Ctrl + 滾輪，在畫面角落縮放
	var lag2: Vector2 = game.cam.position - w.drone_pos * game.TS
	check(lag.length() > 0.0, "前提：有落後量")
	check(game.cam.zoom.x > zb and lag2.is_equal_approx(lag), "跟隨時縮放：放大了、落後量不變、不往游標跳 (%s → %s)" % [lag, lag2])
	# 中鍵平移後縮放：照舊以游標為中心
	game.panning = true
	game.pan_moved(Vector2(-50, 0), MOUSE_BUTTON_MASK_MIDDLE)
	game.panning = false
	var vp: Vector2 = game.get_viewport_rect().size
	var corner := Vector2(100, 100)
	var under: Vector2 = game.cam.position + (corner - vp * 0.5) / game.cam.zoom
	game.handle_wheel(true, true, corner, 9500)
	var under2: Vector2 = game.cam.position + (corner - vp * 0.5) / game.cam.zoom
	check(under2.distance_to(under) < 0.01, "不跟隨時以游標為中心縮放")
	game.start_level(0)
	w = game.world
	# 暫停時按方向鍵：無人機照飛，模擬時間不動
	game.paused = true
	var t: float = w.time
	var p0: Vector2 = w.drone_pos
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()   # 讓 Input.is_key_pressed() 馬上看到這個按鍵
	game._process(0.25)
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	check(w.drone_pos.x < p0.x and w.time == t, "暫停時無人機照飛 (%.2f → %.2f)，時間不動" % [p0.x, w.drone_pos.x])
	game.paused = false
	# 範圍外的同種輸送帶：點擊不改方向、顯示原因；拖曳經過時跳過並繼續
	var fw = game.world
	game.world = World.new(game.defs, 20, 12, 1, false)
	var wd = game.world
	wd.place_core(Vector2i(15, 5))
	wd.wave_timer = 1.0e6
	wd.resources.copper = 1000
	wd.has_drone = true
	wd.drone_range = 100.0
	wd.place("conveyor", Vector2i(9, 3), 1)   # 朝下的既有輸送帶
	wd.drone_pos = Vector2(4.5, 3.5)
	wd.drone_range = 3.0
	game.select("conveyor")
	game.rot = 0
	game.press_left(Vector2i(9, 3))
	check(wd.building_at(Vector2i(9, 3)).rot == 1 and game.message == World.MSG_RANGE and game.placing, "點範圍外的輸送帶：不改方向、顯示原因、可以開始拖")
	game.pointer_moved(Vector2i(9, 3), 0)
	game.press_left(Vector2i(4, 3))
	game.pointer_moved(Vector2i(10, 3), L)
	check(wd.building_at(Vector2i(9, 3)).rot == 1, "拖曳經過範圍外的輸送帶：不改它的方向")
	check(game.placing, "拖曳經過時手勢繼續")
	game.pointer_moved(Vector2i(10, 3), 0)
	game.cancel()
	# 範圍外互換、資源也不夠：先說資源不夠
	wd.resources.copper = 0
	game.select("router")
	game.press_left(Vector2i(9, 3))
	check(game.message == "Not enough resources", "範圍外互換又沒錢：說資源不足（%s）" % game.message)
	game.cancel()
	# 拆範圍外的核心：不說超出範圍（核心本來就不能拆）
	game.message = ""
	game.press_right(Vector2i(16, 6))
	check(game.message != World.MSG_RANGE and wd.core != null, "拆核心不會說超出範圍（%s）" % game.message)
	game.pointer_moved(Vector2i(16, 6), 0)
	# 遊戲結束後：範圍外的輸送帶點擊、拖曳、拆除都不說超出範圍，也不開始拖；無人機不再飛
	wd.resources.copper = 1000
	wd.state = "lost"
	game.message = ""
	game.select("conveyor")
	game.press_left(Vector2i(9, 3))
	check(not game.placing and game.message != World.MSG_RANGE and wd.building_at(Vector2i(9, 3)).rot == 1, "結束後點範圍外的輸送帶：不拖、不說超出範圍（%s）" % game.message)
	game.cancel()
	game.message = ""
	game.press_right(Vector2i(9, 3))
	check(game.message != World.MSG_RANGE and wd.building_at(Vector2i(9, 3)) != null, "結束後拆範圍外的建築：不說超出範圍")
	game.pointer_moved(Vector2i(9, 3), 0)
	var pz: Vector2 = wd.drone_pos
	wd.move_drone(Vector2.LEFT, 1.0)
	check(wd.drone_pos == pz, "結束後無人機不再飛")
	game.world = fw
	game.start_level(0)
	# 無人機在畫面正中央（一開始、飛到地圖左邊、縮放之後都是）
	var lw = game.world
	var vpc: Vector2 = game.get_viewport_rect().size * 0.5
	var on_screen := func() -> Vector2: return (lw.drone_pos * game.TS - game.cam.position) * game.cam.zoom.x + vpc
	check((on_screen.call() as Vector2).distance_to(vpc) < 0.5, "一開始無人機在畫面正中央（%s / %s）" % [on_screen.call(), vpc])
	lw.drone_pos = Vector2(1.0, lw.drone_pos.y)
	game.cam.zoom = Vector2(game.zoom_min(), game.zoom_min())
	for i in 200:
		game.move_view(1.0 / 60.0, Vector2.ZERO)
	check((on_screen.call() as Vector2).distance_to(vpc) < 0.5, "地圖左邊：無人機還是在正中央（%s）" % [on_screen.call()])
	var z_before: float = game.cam.zoom.x
	game.handle_wheel(true, true, Vector2(100, 100), 12000)   # 在角落縮放：跟隨中也不往游標偏
	check(game.cam.zoom.x > z_before and (on_screen.call() as Vector2).distance_to(vpc) < 0.5, "跟隨中在角落縮放：放大了，無人機還在正中央（%s）" % [on_screen.call()])
	# 鏡頭中心限制在地圖內：中鍵拖到地圖外面會停在邊上；無人機貼著地圖角落時，跟隨的目標就是那個角落
	game.panning = true
	game.pan_moved(Vector2(1.0e5, 1.0e5), MOUSE_BUTTON_MASK_MIDDLE)
	game.panning = false
	check(game.cam.position.is_equal_approx(Vector2.ZERO), "往左上拖到地圖外：鏡頭停在左上角 (%s)" % game.cam.position)
	game.panning = true
	game.pan_moved(Vector2(-1.0e6, -1.0e6), MOUSE_BUTTON_MASK_MIDDLE)
	game.panning = false
	check(game.cam.position.is_equal_approx(Vector2(lw.w, lw.h) * game.TS), "往右下拖到地圖外：鏡頭停在右下角 (%s)" % game.cam.position)
	lw.drone_pos = Vector2(lw.w, lw.h)
	check(game._follow_target().is_equal_approx(Vector2(lw.w, lw.h) * game.TS), "無人機在右下角：跟隨目標就是右下角")
	game.start_level(0)


## 施工中的建築：滑鼠移上去顯示進度；正在蓋、排隊、範圍外各有說明。
func test_site_hover_text() -> void:
	game.start_level(0)
	var w = game.world
	w.resources.copper = 1000
	var cc: Vector2 = w.core.center()
	var cells: Array = []
	for dy in range(-6, 7):
		for dx in range(-8, -2):
			var c := Vector2i(int(cc.x) + dx, int(cc.y) + dy)
			if cells.size() < 2 and w.can_place("wall", c) == "":
				cells.append(c)
	w.place("wall", cells[0])
	w.place("wall", cells[1])
	w.step()
	game.hover = cells[0]
	check(game.hover_text().contains("Under construction") and not game.hover_text().contains("(queued)"), "正在蓋的：%s" % game.hover_text())
	game.hover = cells[1]
	check(game.hover_text().contains("(queued)"), "排隊中的：%s" % game.hover_text())
	w.drone_pos = Vector2(0, 0)
	check(not w.in_build_range(cells[1]), "前提：無人機飛到地圖角落，工地在範圍外")
	check(game.hover_text().contains("fly the drone closer"), "範圍外的：%s" % game.hover_text())
	game.hover = cells[0]
	check(game.hover_text().contains("fly the drone closer"), "飛離正在蓋的工地：也說要飛近一點（%s）" % game.hover_text())
	# 暫停中放下：還沒走過任何一步，也不能說它在排隊
	game.start_level(0)
	w = game.world
	w.resources.copper = 1000
	game.paused = true
	w.place("wall", cells[0])
	game.hover = cells[0]
	check(not game.hover_text().contains("(queued)") and game.hover_text().contains("Under construction"), "暫停中放下的第一個：不是排隊（%s）" % game.hover_text())
	var start: Vector2 = w.drone_pos
	w.move_drone(Vector2.LEFT, 100.0)
	check(game.hover_text().contains("fly the drone closer"), "暫停中飛走：%s" % game.hover_text())
	w.drone_pos = start
	check(not game.hover_text().contains("(queued)") and not game.hover_text().contains("closer"), "暫停中飛回來：不是排隊（%s）" % game.hover_text())
	game.paused = false
	game.hover = Vector2i(-1, -1)
	game.start_level(0)


## 鏡頭高度（Mindustry 式）：一開始只看得到附近；拉到最遠也看不到整張地圖。
func test_camera_height() -> void:
	var vp: Vector2 = game.get_viewport_rect().size
	for lv in [0, 1]:
		game.start_level(lv)
		var w = game.world
		check(game.cam.zoom.x == maxf(game.ZOOM_DEFAULT, game.zoom_min()), "第 %d 關：一開始是預設高度" % (lv + 1))
		var cols: float = vp.x / (game.TS * game.cam.zoom.x)
		check(cols < w.w * 0.6, "第 %d 關：一開始看到 %.1f 格寬（地圖 %d）" % [lv + 1, cols, w.w])
		check(game.cam.position.distance_to(game._follow_target()) < 0.01, "第 %d 關：一開始鏡頭就在無人機跟隨的位置" % (lv + 1))
		for i in 60:
			game.handle_wheel(false, true, Vector2(640, 360), 20000 + i * 300)
		check(is_equal_approx(game.cam.zoom.x, game.zoom_min()) and game.zoom_min() >= game.ZOOM_MIN, "第 %d 關：最多拉到 zoom_min (%.2f)" % [lv + 1, game.cam.zoom.x])
		var see: Vector2 = vp / (game.TS * game.cam.zoom.x)
		check(see.x < w.w and see.y < w.h, "第 %d 關：拉到最遠也看不到整張地圖（%.1f×%.1f / %d×%d）" % [lv + 1, see.x, see.y, w.w, w.h])
		for i in 60:
			game.handle_wheel(true, true, Vector2(640, 360), 60000 + i * 300)
		check(game.cam.zoom.x == game.ZOOM_MAX, "第 %d 關：最多拉近到 ZOOM_MAX" % (lv + 1))
	game.start_level(0)


## 畫面外的敵人和出生點：邊緣有箭頭指過去；畫面內的沒有；同一段邊緣的敵人合成一個；不會被選單蓋住。
func test_offscreen_markers() -> void:
	game.start_level(0)
	var w = game.world
	var vp: Vector2 = game.get_viewport_rect().size
	var z: float = game.cam.zoom.x
	var to_screen := func(p: Vector2) -> Vector2: return (p * game.TS - game.cam.position) * z + vp * 0.5
	var off_spawns := 0
	for s in w.spawns:
		if not Rect2(Vector2.ZERO, vp).has_point(to_screen.call(Vector2(s) + Vector2(0.5, 0.5))):
			off_spawns += 1
	check(off_spawns > 0, "前提：一開始至少有一個出生點在畫面外")
	var ms: Array = game.offscreen_markers()
	check(ms.size() == off_spawns and ms.all(func(m): return m.kind == "spawn"), "沒有敵人：只有畫面外的出生點有箭頭（%d / %d）" % [ms.size(), off_spawns])
	# 畫面內的敵人：沒有箭頭
	var center_cell: Vector2 = game.cam.position / game.TS
	w.spawn_enemy("crawler", center_cell)
	check(game.offscreen_markers().size() == off_spawns, "畫面內的敵人不畫箭頭")
	# 畫面左邊外面的一群敵人：合成一個箭頭，貼在左邊緣、指向左邊
	var left_cell := Vector2(center_cell.x - vp.x / (game.TS * z) * 0.5 - 3.0, center_cell.y)
	for i in range(-2, 3):   # 跨在正左方上下兩側（角度 ±180° 的接縫）
		w.spawn_enemy("crawler", left_cell + Vector2(0, i * 0.05))
	var enemy_ms: Array = game.offscreen_markers().filter(func(m): return m.kind == "enemy")
	check(enemy_ms.size() == 1 and enemy_ms[0].count == 5, "同一個方向的 5 個敵人合成一個箭頭（%s）" % [enemy_ms])
	if enemy_ms.size() == 1:
		check(absf(enemy_ms[0].pos.x - game.MARKER_INSET.x) < 0.5 and enemy_ms[0].dir.x < -0.9, "箭頭在左邊緣、指向左邊（%s）" % [enemy_ms[0]])
	# 右下角外面的敵人：箭頭不會落在建造選單裡
	var far: Vector2 = game.cam.position / game.TS + vp / (game.TS * z) * 0.5 + Vector2(4, 4)
	w.spawn_enemy("crawler", far)
	# 畫面正上方外面的敵人：箭頭在資源列下面、指向上面
	w.spawn_enemy("crawler", game.cam.position / game.TS - Vector2(0, vp.y / (game.TS * z) * 0.5 + 3.0))
	_relayout(game.hud)   # 之前的測試可能換過關卡：先把第 1 關的選單排好再量
	var menu: Rect2 = game.hud.menu_panel.get_global_rect()
	var reach := 22.0   # 箭頭從中心往外最遠畫到這裡（最大的敵人箭頭尖端 + 描邊）
	var up_ok := false
	for m in game.offscreen_markers():
		for tip in [m.pos, m.pos + m.dir * reach, m.pos - m.dir * reach, m.pos + Vector2(-m.dir.y, m.dir.x) * reach]:
			check(Rect2(Vector2.ZERO, vp).has_point(tip) and tip.y >= 48.0, "箭頭整個在畫面裡、不碰資源列（%s）" % [tip])
			check(not menu.has_point(tip), "箭頭整個不碰建造選單（%s 的 %s）" % [m.pos, tip])
		if m.kind == "enemy" and m.dir.y < -0.9:
			up_ok = absf(m.pos.y - game.MARKER_TOP) < 0.5
		# 箭頭指向它代表的東西
		check(m.dir.is_normalized(), "方向是單位向量")
	check(up_ok, "上方外面的敵人：箭頭貼著資源列下緣、指向上面")
	# 被選單推開的箭頭：方向從箭頭位置算（第 2 關右下的出生點；選單比第 1 關高，先把版面排好）
	game.start_level(1)
	_relayout(game.hud)
	var w2 = game.world
	var vp2: Vector2 = game.get_viewport_rect().size
	var z2: float = game.cam.zoom.x
	var menu2: Rect2 = game.hud.menu_panel.get_global_rect()
	check(menu2.size.y > menu.size.y, "前提：第 2 關的選單比較高（版面已更新）")
	for m in game.offscreen_markers():
		check(not menu2.grow(game.MARKER_CLEARANCE).has_point(m.pos), "第 2 關：箭頭中心離選單夠遠（%s）" % [m.pos])
	for s in w2.spawns:
		var sp: Vector2 = ((Vector2(s) + Vector2(0.5, 0.5)) * game.TS - game.cam.position) * z2 + vp2 * 0.5
		if Rect2(Vector2.ZERO, vp2).has_point(sp):
			continue
		var best: Dictionary = {}
		for m in game.offscreen_markers():
			if m.kind == "spawn" and (best.is_empty() or (sp - m.pos).normalized().dot(m.dir) > (sp - best.pos).normalized().dot(best.dir)):
				best = m
		check(not best.is_empty() and (sp - best.pos).normalized().dot(best.dir) > 0.999, "第 2 關出生點 %s：箭頭指向它" % [s])
	# 右下方一圈不同方向的敵人（一次一個）：箭頭指得準、不碰選單、角度慢慢變時位置也慢慢變（不會擠到同一點或跳過選單）
	w2.spawns.clear()
	var prev := Vector2(-1, -1)
	var jumps := 0
	for deg in range(-30, 121, 2):
		w2.enemies.clear()
		var a := deg_to_rad(float(deg))
		var target: Vector2 = game.cam.position / game.TS + Vector2(cos(a), sin(a)) * 80.0
		w2.spawn_enemy("crawler", target)
		var one: Array = game.offscreen_markers()
		if one.size() != 1:
			check(false, "%d°：一個敵人一個箭頭（%d）" % [deg, one.size()])
			continue
		var m: Dictionary = one[0]
		var sp: Vector2 = (target * game.TS - game.cam.position) * z2 + vp2 * 0.5
		check((sp - m.pos).normalized().dot(m.dir) > 0.999, "%d°：箭頭指向敵人" % deg)
		for tip in [m.pos + m.dir * reach, m.pos - m.dir * reach, m.pos + Vector2(-m.dir.y, m.dir.x) * reach, m.pos - Vector2(-m.dir.y, m.dir.x) * reach]:
			check(not menu2.has_point(tip) and Rect2(Vector2.ZERO, vp2).has_point(tip), "%d°：箭頭不碰選單、在畫面裡（%s）" % [deg, tip])
		if prev.x >= 0.0 and prev.distance_to(m.pos) > 120.0:   # 斜斜掃過邊緣時 2° 可以移動 60 多像素；修正前會一次跳 400 多像素
			jumps += 1
			print("    跳：%d° %s → %s" % [deg, prev, m.pos])
		prev = m.pos
	check(jumps == 0, "角度每次轉 2°，箭頭位置不會突然跳很遠（跳了 %d 次）" % jumps)
	# 1280×720 的版面（選單上緣比畫面中線還高）：沿著邊框一格一格走，被選單蓋住的那段搬到選單外面，連續、不跳
	for menu_top in [354.0, 398.0, 500.0]:
		var e16 := Rect2(Vector2(30, 72), Vector2(1220, 618))
		var mn := Rect2(Vector2(832, menu_top), Vector2(472, 760 - menu_top))
		var path: Array = []
		for y in range(72, 691):
			path.append(Vector2(1250, y))
		for x in range(1249, 29, -1):
			path.append(Vector2(x, 690))
		var last := Vector2(-1, -1)
		var bad := 0
		var used_top := false
		var used_left := false
		for p in path:
			var q: Vector2 = game.menu_detour(e16, mn, p) if mn.has_point(p) else p
			if mn.has_point(q) or not Rect2(e16.position - Vector2.ONE, e16.size + Vector2(2, 2)).has_point(q):
				bad += 1
			if last.x >= 0.0 and last.distance_to(q) > 1.5:
				bad += 1
			used_top = used_top or (mn.has_point(p) and q.y < mn.position.y and q.x > mn.position.x)
			used_left = used_left or (mn.has_point(p) and q.x < mn.position.x and q.y > mn.position.y)
			last = q
		check(bad == 0 and used_top and used_left, "選單上緣在 y = %d：繞過選單的箭頭連續、用到上緣和左緣（問題 %d 個）" % [int(menu_top), bad])
	# 兩個方向差很多、但都被推到選單旁邊的敵人：不合併
	w2.enemies.clear()
	var c0: Vector2 = game.cam.position / game.TS
	w2.spawn_enemy("crawler", c0 + Vector2(cos(deg_to_rad(20.0)), sin(deg_to_rad(20.0))) * 80.0)
	w2.spawn_enemy("crawler", c0 + Vector2(cos(deg_to_rad(70.0)), sin(deg_to_rad(70.0))) * 80.0)
	check(game.offscreen_markers().size() == 2, "方向差 50° 的兩個敵人：兩個箭頭")
	# 視窗改變大小：太遠就拉回 zoom_min（跟隨中保留落後量、不跳動），沒超過就不動
	game.start_level(0)
	var zw = game.world
	var lag := Vector2(37, -21)   # 一點落後量
	game.cam.zoom = Vector2(0.5, 0.5)
	game.cam.position = game._follow_target() + lag
	game.get_viewport().size_changed.emit()
	check(is_equal_approx(game.cam.zoom.x, game.zoom_min()), "視窗改變大小：鏡頭拉回 zoom_min（%.2f）" % game.cam.zoom.x)
	var want: Vector2 = game._follow_target() + lag
	check(want == want.clamp(Vector2.ZERO, Vector2(zw.w, zw.h) * game.TS), "前提：這個位置沒碰到地圖邊界")
	check((game.cam.position - game._follow_target()).is_equal_approx(lag), "拉回時保留跟隨落後量（%s）" % [game.cam.position - game._follow_target()])
	var keep := Vector2(game.ZOOM_MAX, game.ZOOM_MAX)
	game.cam.zoom = keep
	game.get_viewport().size_changed.emit()
	check(game.cam.zoom == keep, "沒超過最遠限制：視窗改變大小不動縮放")
	game.start_level(0)


## 立刻排好 HUD 版面（容器平常要等下一幀才排）。
func _relayout(n: Node) -> void:
	if n is Container:
		n.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_relayout(c)


func _cdiff(a: Color, b: Color) -> float:
	return (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0


## 出生區：滑鼠提示說不能蓋；拖曳牆壁碰到出生區就停（像碰到岩石）。
func test_spawn_zone_hover_and_drag() -> void:
	game.start_level(0)
	var w = game.world
	w.resources.copper = 100000
	var s: Vector2i = w.spawns[0]
	game.hover = s
	check(game.hover_text().contains("Enemy spawn zone"), "出生點上的提示：%s" % game.hover_text())
	# 出生區裡的岩石、礦脈、水：都說是出生區、不能蓋（不會說「放鑽頭」）
	var probe: Vector2i = s + Vector2i(2, 0)
	var keep: int = w.get_terrain(probe)
	for t in [World.T_ROCK, World.T_COPPER, World.T_COAL, World.T_WATER]:
		w.set_terrain(probe, t)
		game.hover = probe
		var txt: String = game.hover_text()
		check(txt.contains("enemy spawn zone") and txt.contains("nothing can be built") and not txt.contains("place a drill") and not txt.contains("only a pump"), "出生區裡的地形 %d：%s" % [t, txt])
	w.set_terrain(probe, keep)
	game.hover = Vector2i(-1, -1)
	# 從出生區外面往出生點拖一排牆：外面的蓋了，碰到出生區就停。找一列：出生區邊上裡外各幾格都是空地
	var row := -1
	var edge := -1
	for sp in w.spawns:
		for dy in range(-3, 4):
			var y: int = sp.y + dy
			var x_edge: int = sp.x + 1
			while x_edge < w.w and w.in_spawn_zone(Vector2(x_edge, y) + Vector2(0.5, 0.5)):
				x_edge += 1
			var ok: bool = row < 0 and w.in_bounds(Vector2i(x_edge + 3, y))
			for x in range(x_edge - 2, x_edge + 4):
				ok = ok and w.get_terrain(Vector2i(x, y)) == World.T_GROUND and w.building_at(Vector2i(x, y)) == null
			if ok:
				row = y
				edge = x_edge
	check(row >= 0, "前提：有一列在出生區邊上裡外都是空地")
	if row < 0:
		return
	var start := Vector2i(edge + 3, row)
	w.has_drone = false   # 只測出生區，不受建造範圍影響
	game.select("wall")
	game.press_left(start)
	game.pointer_moved(Vector2i(edge - 2, row), L)
	check(not game.placing, "拖曳碰到出生區：拖曳結束（像碰到岩石）")
	game.end_gesture()
	for x in range(edge - 2, start.x + 1):
		var c := Vector2i(x, row)
		if x < edge:
			check(w.building_at(c) == null, "出生區裡沒有蓋 %s" % c)
		else:
			check(w.building_at(c) != null and w.building_at(c).type == "wall", "出生區外的牆蓋了 %s" % c)
	check(game.message == World.MSG_SPAWN, "提示說太靠近出生點：%s" % game.message)
	game.cancel()
	game.start_level(0)


## 電力（#17）：滑鼠提示顯示電網的發電 / 用電（滿足率）、發電機的煤、節點的連線數。
## 倉儲（#23）：沒選建築時左鍵點卸貨器換物品（Copper → Coal → Alloy → Any），滑鼠提示列出存量和目前的物品。
func test_storage_click_and_hover() -> void:
	game.start_level(1)
	var w = game.world
	w.has_drone = false
	w.resources.copper = 100000
	w.resources.ingot = 1000
	var base := Vector2i(-1, -1)
	for y in range(3, w.h - 4):
		for x in range(3, w.w - 6):
			var ok := true
			for dx in 3:
				ok = ok and w.can_place("wall", Vector2i(x + dx, y)) == ""
			if ok and base.x < 0:
				base = Vector2i(x, y)
	check(w.place("container", base) and w.place("unloader", base + Vector2i(1, 0)), "第 2 關蓋得了倉庫和卸貨器")
	var box = w.building_at(base)
	var un = w.building_at(base + Vector2i(1, 0))
	for i in 12:
		w.offer(box, "copper", Vector2i(-1, -1))
	for i in 3:
		w.offer(box, "ingot", Vector2i(-1, -1))
	game.cancel()
	game.hover = base
	var t: String = game.hover_text()
	check(t.begins_with("Container") and t.contains("Copper 12/100") and t.contains("Coal 0/100") and t.contains("Alloy 3/100"), "倉庫的說明：%s" % t)
	game.hover = base + Vector2i(1, 0)
	check(game.hover_text().contains("Unloads Any (click to change)"), "卸貨器的說明：%s" % game.hover_text())
	var names: Array = []
	for i in 4:
		game.press_left(base + Vector2i(1, 0))
		game.end_gesture()
		names.append(game.message)
	check(names == ["Unloader: Copper", "Unloader: Coal", "Unloader: Alloy", "Unloader: Any"], "點一下換一種：%s" % [names])
	check(un.unload_item == "", "點了四次回到 Any")
	game.press_left(base + Vector2i(1, 0))
	game.end_gesture()
	check(game.hover_text().contains("Unloads Copper"), "說明跟著換：%s" % game.hover_text())
	# 選了建築時點卸貨器不會換（是在蓋東西）；點倉庫什麼都不換
	game.select("wall")
	game.press_left(base + Vector2i(1, 0))
	game.end_gesture()
	check(un.unload_item == "copper", "選了建築時不換")
	game.cancel()
	game.press_left(base)
	game.end_gesture()
	check(un.unload_item == "copper" and box.inv.copper == 12, "點倉庫沒有作用")
	for s in [t, game.hover_text(), "Unloader: Copper", "Unloader: Any"]:
		var ascii_only := true
		for k in s.length():
			if s.unicode_at(k) > 0x2014:
				ascii_only = false
		check(ascii_only, "英文：%s" % s.substr(0, 40))
	# 第 1 關沒有倉儲
	game.start_level(0)
	check(not Defs.buildable_types(game.defs, game.world.level).has("container"), "第 1 關沒有倉庫")


func test_power_hover_text() -> void:
	game.start_level(1)
	var w = game.world
	w.has_drone = false
	w.resources.copper = 100000
	w.resources.ingot = 1000
	var base := Vector2i(-1, -1)
	for y in range(3, w.h - 8):
		for x in range(3, w.w - 10):
			var ok := true
			for dy in 4:
				for dx in 8:
					ok = ok and w.can_place("wall", Vector2i(x + dx, y + dy)) == ""
			if ok and base.x < 0:
				base = Vector2i(x, y)
	w.place("generator", base)
	w.place("power_node", base + Vector2i(2, 0))
	w.place("spark_tower", base + Vector2i(4, 0))
	w.place("spark_tower", base + Vector2i(4, 2))
	w.place("mender", base + Vector2i(2, 2))
	var g = w.building_at(base)
	for i in 3:
		w.offer(g, "coal", base + Vector2i(-1, 0))
	w.step()
	game.hover = base + Vector2i(2, 0)
	var t: String = game.hover_text()
	check(t.contains("Power Node") and t.contains("Links 4/8") and t.contains("Power 6.0 / 7.0 (86%)"), "節點：%s" % t)
	var tip: Image = game.get_script().SPARK_TOWER.get_image()
	tip.decompress()
	check(tip.get_pixelv(Vector2i(game.Layout.SPARK_TIP * Vector2(tip.get_size()))).get_luminance() > 0.5, "電弧塔頂端的球在 SPARK_TIP（亮的）")
	# 第 2 關多了 Power 分類，選單變高：說明面板還是不能蓋到它
	_relayout(game.hud)
	check(game.hud.help_panel.visible and not game.hud.help_panel.get_global_rect().intersects(game.hud.menu_panel.get_global_rect()),
		"第 2 關：說明面板 %s 不蓋到建造選單 %s" % [game.hud.help_panel.get_global_rect(), game.hud.menu_panel.get_global_rect()])
	game.hover = base
	t = game.hover_text()
	check(t.contains("Coal 2") and t.contains("Burning") and t.contains("Power 6.0 / 7.0"), "發電機：%s" % t)
	game.hover = base + Vector2i(4, 0)
	check(game.hover_text().contains("Power 6.0 / 7.0 (86%)"), "電弧塔：%s" % game.hover_text())
	game.hover = Vector2i(-1, -1)
	game.start_level(0)


## 特效和電力連線照整個範圍判斷要不要畫：起點在畫面外、但線或圈經過畫面的照樣畫。
func test_effect_culling() -> void:
	var px := Rect2(Vector2(0, 0), Vector2(320, 320))   # 畫面（像素）
	var T: float = game.TS
	var cases := [
		[{"type": "arc", "a": Vector2(-3, 5), "points": [Vector2(-3, 5), Vector2(14, 5)]}, true, "電弧：兩端都在畫面外，但穿過畫面"],
		[{"type": "arc", "a": Vector2(-9, -9), "points": [Vector2(-9, -9), Vector2(-6, -9)]}, false, "電弧：整條在畫面外"],
		[{"type": "mend", "a": Vector2(-2, 5), "r": 4.0}, true, "修理圈：中心在畫面外，圈伸進畫面"],
		[{"type": "mend", "a": Vector2(-8, 5), "r": 4.0}, false, "修理圈：整圈在畫面外"],
		[{"type": "splash", "a": Vector2(11, 5), "r": 1.3}, true, "爆炸：中心在畫面外一點，半徑伸進來"],
		[{"type": "shot", "a": Vector2(-2, 5), "b": Vector2(12, 5)}, true, "子彈：兩端都在畫面外，但穿過畫面"],
		[{"type": "boom", "a": Vector2(5, 5)}, true, "爆炸：在畫面裡"],
		[{"type": "boom", "a": Vector2(30, 30)}, false, "爆炸：在畫面外"],
	]
	for cs in cases:
		check(game._effect_visible(cs[0], px) == cs[1], cs[2])
	check(T > 0.0, "TS")


## H / F1 只藏說明；I 只藏建造選單。選單藏起來時 Tab、數字鍵照樣選建築，換關卡也保持藏著；
## 畫面外的箭頭在選單顯示時繞開它，藏起來時可以用右下角。
func test_i_hides_menu() -> void:
	game.start_level(1)
	_relayout(game.hud)
	var hud = game.hud
	check(hud.help_panel.visible and hud.menu_panel.visible, "前提：一開始都看得到")
	game._on_key(KEY_H, false)
	check(not hud.help_panel.visible and hud.menu_panel.visible, "H：只藏說明")
	game._on_key(KEY_H, false)
	check(hud.help_panel.visible, "再按 H：說明回來")
	game._on_key(KEY_F1, false)
	check(not hud.help_panel.visible and hud.menu_panel.visible, "F1：也只藏說明")
	game._on_key(KEY_F1, false)
	check(hud.help_panel.visible, "再按 F1：說明回來")
	check(hud.help_label.text.contains("I: show/hide menu"), "說明裡有 I 鍵")
	# 右下角外面的敵人：選單顯示時箭頭繞開選單
	var w = game.world
	var vp: Vector2 = game.get_viewport_rect().size
	var z: float = game.cam.zoom.x
	w.spawns.clear()
	w.enemies.clear()
	w.spawn_enemy("crawler", game.cam.position / game.TS + vp / (game.TS * z) * 0.5 + Vector2(3, 3))
	var corner: Vector2 = vp - game.MARKER_INSET
	var shown: Array = game.offscreen_markers()
	check(shown.size() == 1 and not hud.menu_panel.get_global_rect().has_point(shown[0].pos) and shown[0].pos.distance_to(corner) > 40.0, "選單顯示：箭頭繞開選單 %s" % [shown])
	var menu_rect: Rect2 = hud.menu_panel.get_global_rect()
	game._on_key(KEY_I, false)
	check(not hud.menu_panel.visible and hud.help_panel.visible, "I：只藏建造選單")
	var hidden: Array = game.offscreen_markers()
	# 不依賴視窗比例：藏起來後箭頭落回原本被選單佔住的地方，而且比繞開時更靠近右下角
	check(hidden.size() == 1 and menu_rect.has_point(hidden[0].pos) and hidden[0].pos.distance_to(corner) < shown[0].pos.distance_to(corner),
		"選單藏起來：箭頭回到原本選單的位置 %s（選單 %s）" % [hidden, menu_rect])
	# 藏起來時 Tab 換分類、數字鍵選建築
	hud.open_category = "transport"
	game._on_key(KEY_TAB, false)
	hud.update_view()
	check(hud.open_category == "mining", "藏起來時 Tab 照樣換分類（%s）" % hud.open_category)
	game._on_key(KEY_1, false)
	check(game.selected == "drill", "藏起來時數字鍵選到這個分類的第 1 個（%s）" % game.selected)
	game.cancel()
	game._on_key(KEY_TAB, false)
	game._on_key(KEY_TAB, false)
	hud.update_view()
	check(hud.open_category == "power", "Tab 兩次到 Power（%s）" % hud.open_category)
	# 藏著換關卡：還是藏著，分類回到這一關有的，鍵盤照樣能選
	game.start_level(0)
	check(not hud.menu_panel.visible, "換關卡：選單還是藏著")
	check(hud.block_grids.has(hud.open_category), "換關卡：分類是這一關有的（%s）" % hud.open_category)
	game._on_key(KEY_1, false)
	check(game.selected != "" and Defs.allowed_in_level(game.defs, game.selected, game.world.level), "換關卡後數字鍵選到第 1 關的建築（%s）" % game.selected)
	game.cancel()
	game._on_key(KEY_I, false)
	check(hud.menu_panel.visible, "再按 I：選單回來")
	game.start_level(0)
