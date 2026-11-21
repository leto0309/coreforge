extends SceneTree
## 煙霧測試：載入主場景、開始遊戲、透過遊戲層 API 建造並跑一段時間。
## 用法：godot --headless --path . -s res://tests/smoke.gd
## 加上 -- --screenshot=路徑.png（且不要 --headless）可輸出畫面截圖。

var game: Node
var frame := 0
var shot_path := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.trim_prefix("--screenshot=")
	var scene: PackedScene = load("res://scenes/main.tscn")
	game = scene.instantiate()
	root.add_child(game)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 3:
		game.start_game()
		_build_demo()
	if frame == 5:
		for t in 600:   # 快轉 20 秒模擬時間
			game.world.step()
		game.world.start_next_wave()
		for t in 150:
			game.world.step()
		game.show_flow = false
		game.hover = game.world.core.pos + Vector2i(-6, 0)
		game.selected = "turret"
		game.cam.zoom = Vector2(0.8, 0.8)
		game.cam.position = Vector2(game.world.w * 0.62, game.world.h * 0.5) * 32.0
	if frame == 20:
		if shot_path != "":
			var img := root.get_texture().get_image()
			img.save_png(shot_path)
			print("screenshot saved: ", shot_path)
		var w = game.world
		print("smoke: state=%s wave=%d buildings=%d enemies=%d copper=%d" % [w.state, w.wave, w.buildings.size(), w.enemies.size(), w.resources.copper])
		if w.buildings.size() < 10:
			printerr("SMOKE FAILED: demo buildings were not placed")
			quit(1)
			return true
		quit(0)
		return true
	return false


## 用遊戲層的 try_place/_drag_to 在第一塊銅礦旁搭一條產線和砲塔。
func _build_demo() -> void:
	var w = game.world
	var World = load("res://scripts/world.gd")
	var core_pos: Vector2i = w.core.pos
	# 找離核心最近的銅礦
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
	game.try_place(best)
	# BFS 找一條從鑽頭旁到核心的空地路徑，再逐格模擬滑鼠拖曳
	var path := _bfs_path(w, best, World)
	if path.is_empty():
		printerr("SMOKE FAILED: no path from ore to core")
		return
	game.select("conveyor")
	game.last_cell = path[0]
	game.try_place(path[0])
	for i in range(1, path.size()):
		game._drag_to(path[i])
	game.select("turret")
	for c in [core_pos + Vector2i(-2, -2), core_pos + Vector2i(-2, 4), core_pos + Vector2i(-2, 1)]:
		if w.can_place("turret", c) == "":
			game.try_place(c)
	game.selected = ""


func _bfs_path(w, from: Vector2i, World) -> Array:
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
			var b = w.building_at(n)
			if b != null and b == w.core:
				var path: Array = [c]
				while prev[path[0]] != path[0]:
					path.push_front(prev[path[0]])
				path.append(n)   # 最後一步拖向核心，讓最後一格轉向核心
				return path
			if not prev.has(n) and w.can_place("conveyor", n) == "":
				prev[n] = c
				queue.append(n)
	return []
