extends SceneTree
## 煙霧測試：載入主場景、開始遊戲、透過輸入手勢建造產線，再驗證有進貨、有出怪。
## 用法：godot --headless --path . -s res://tests/smoke.gd
## 加上 -- --screenshot=路徑.png（且不要 --headless）可輸出畫面截圖。

const World = preload("res://scripts/world.gd")
const MAX_FRAMES := 300

var game: Node
var frame := 0
var shot_path := ""
var copper_after_build := 0
var failed := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.trim_prefix("--screenshot=")
	var scene: PackedScene = load("res://scenes/main.tscn")
	if scene == null:
		_fail("cannot load res://scenes/main.tscn")
		return
	game = scene.instantiate()
	root.add_child(game)


func _fail(msg: String) -> void:
	printerr("SMOKE FAILED: " + msg)
	failed = true
	quit(1)


func _process(_delta: float) -> bool:
	if failed:
		return true
	frame += 1
	if frame > MAX_FRAMES:
		_fail("did not finish within %d frames" % MAX_FRAMES)
		return true
	var w = game.get("world")
	if w == null:   # 第一幀時 _ready() 應該已經建立世界
		_fail("game did not create a world")
		return true
	if frame == 3:
		game.start_game()
		if not _build_demo():
			return true
		copper_after_build = w.resources.copper
	if frame == 5:
		for t in 600:   # 快轉 20 秒模擬時間
			w.step()
		var mined: int = w.resources.copper - copper_after_build
		print("smoke: mined copper = %d" % mined)
		if mined < 5:
			_fail("conveyor line delivered only %d copper" % mined)
			return true
		var wave_before: int = w.wave
		w.start_next_wave()
		for t in 150:
			w.step()
		if w.wave != wave_before + 1 or w.enemies.is_empty():
			_fail("next wave did not spawn enemies (wave %d, enemies %d)" % [w.wave, w.enemies.size()])
			return true
		game.cam.zoom = Vector2(0.8, 0.8)
		game.cam.position = Vector2(w.w * 0.62, w.h * 0.5) * 32.0
	if frame == 20:
		if shot_path != "":
			var err := root.get_texture().get_image().save_png(shot_path)
			if err != OK:
				_fail("cannot save screenshot to %s (error %d)" % [shot_path, err])
				return true
			print("screenshot saved: ", shot_path)
		print("smoke: state=%s wave=%d buildings=%d enemies=%d copper=%d" % [w.state, w.wave, w.buildings.size(), w.enemies.size(), w.resources.copper])
		quit(0)
		return true
	return false


## 用輸入手勢（按下、拖曳）在離核心最近的銅礦搭一條產線和砲塔。
func _build_demo() -> bool:
	var w = game.world
	var core_pos: Vector2i = w.core.pos
	var best := Vector2i(-1, -1)
	var best_d := 1.0e9
	for y in w.h:
		for x in w.w:
			var c := Vector2i(x, y)
			if w.get_terrain(c) == World.T_COPPER:
				var d := Vector2(c - core_pos).length()
				if d < best_d:
					best_d = d
					best = c
	game.select("drill")
	game.press_left(best)
	var path := _bfs_path(w, best)
	if path.is_empty():
		_fail("no path from ore to core")
		return false
	game.select("conveyor")
	game.press_left(path[0])
	for i in range(1, path.size()):
		game.pointer_moved(path[i], MOUSE_BUTTON_MASK_LEFT)
	var last = w.building_at(path[path.size() - 2])
	if last == null or last.type != "conveyor" or w.building_at(last.pos + World.DIRS[last.rot]) != w.core:
		_fail("dragged conveyor line does not end at the core")
		return false
	game.select("turret")
	for c in [core_pos + Vector2i(-2, -2), core_pos + Vector2i(-2, 4)]:
		if w.can_place("turret", c) == "":
			game.press_left(c)
	game.cancel()
	return true


func _bfs_path(w, from: Vector2i) -> Array:
	var prev := {}
	var queue: Array = []
	for d in World.DIRS:
		var s: Vector2i = from + d
		if w.can_place("conveyor", s) == "":
			queue.append(s)
			prev[s] = s
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in World.DIRS:
			var n: Vector2i = c + d
			if w.building_at(n) == w.core:
				var path: Array = [c]
				while prev[path[0]] != path[0]:
					path.push_front(prev[path[0]])
				path.append(n)   # 最後一步拖向核心，讓最後一格接上核心
				return path
			if not prev.has(n) and w.can_place("conveyor", n) == "":
				prev[n] = c
				queue.append(n)
	return []
