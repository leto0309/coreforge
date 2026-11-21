extends SceneTree
## 輸入手勢測試：載入主場景，以格子座標呼叫 press_left / press_right / pointer_moved。
## 用法：godot --headless --path . -s res://tests/test_input.gd

const World = preload("res://scripts/world.gd")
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
	check(game.world.resources.copper == copper + 5, "每格都退費")
