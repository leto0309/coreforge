extends SceneTree
## 煙霧測試：載入主場景、開始遊戲、透過輸入手勢建造產線，再驗證有進貨、有出怪。
## 用法：godot --headless --path . -s res://tests/smoke.gd
## 加上 -- --screenshot=路徑.png（且不要 --headless）可輸出畫面截圖。

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")
const MAX_FRAMES := 300

var game: Node
var frame := 0
var shot_path := ""
var copper_after_build := 0
var failed := false
var assertion_errors: Array = []   ## UI state checks, kept apart from player-visible text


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
	if frame == 2 and not _layout_ok("title screen"):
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
		if not _cjk_detector_works():
			_fail("CJK detector self-test failed")
			return true
		if not _layout_ok("game HUD"):
			return true
		var bad := _non_english_ui_texts()
		if not bad.is_empty():
			_fail("UI text is not English: %s" % [bad])
			return true
		if not assertion_errors.is_empty():
			_fail("UI state checks failed: %s" % [assertion_errors])
			return true
		_show_end_screen("lost")
	if frame == 22:   # one frame later, the end screen has been laid out
		if not _layout_ok("defeat screen"):
			return true
		_show_end_screen("won")
	if frame == 24:
		if not _layout_ok("victory screen"):
			return true
		print("smoke: UI fits the window on every screen and passes the CJK check")
		quit(0)
		return true
	return false


func _layout_ok(screen: String) -> bool:
	var outside := _controls_outside_view()
	if outside.is_empty():
		return true
	_fail("%s: UI controls outside the window (%s): %s" % [screen, root.get_visible_rect().size, outside])
	return false


func _show_end_screen(end_state: String) -> void:
	game.hud.end_layer.visible = false
	game.world.state = end_state
	game.hud.update_view()


## Every visible HUD control must lie fully inside the window. A headless window is tiny (64x64), so this
## also proves the canvas_items stretch mode keeps the UI on screen at any window size.
func _controls_outside_view() -> Array:
	var view := root.get_visible_rect().grow(0.5)
	var out: Array = []
	_find_outside(game.hud, view, out)
	return out


func _find_outside(n: Node, view: Rect2, out: Array) -> void:
	if n is Control and (n as Control).is_visible_in_tree() and (n is Label or n is Button or n is PanelContainer):
		var r := (n as Control).get_global_rect()
		if r.size != Vector2.ZERO and not view.encloses(r):
			out.append("%s %s" % [n.get_class(), (n as Label).text if n is Label else ((n as Button).text if n is Button else "")])
	for c in n.get_children():
		_find_outside(c, view, out)


## The course requires an English demo (issue #1): collect every text a player can see and
## return the ones that contain CJK characters.
func _non_english_ui_texts() -> Array:
	var w = game.world
	var defs: Dictionary = game.defs
	var texts: Array = [game.get_window().title, ProjectSettings.get_setting("application/config/name")]
	# every name and description in the definitions file
	for group in ["items", "buildings", "enemies"]:
		for k in defs[group]:
			texts.append(str(defs[group][k].get("name", "")))
			texts.append(str(defs[group][k].get("desc", "")))
	# startup and validation errors
	# startup and validation errors, using the real messages each failure produces
	texts.append(game.startup_error_text(Defs.validate({})))
	var broken: Dictionary = defs.duplicate(true)
	broken.buildings.wall.cost = {"gold": -1}
	texts.append(game.startup_error_text(Defs.validate(broken)))
	var no_color: Dictionary = defs.duplicate(true)
	no_color.items.copper.erase("color")
	texts.append(game.startup_error_text(Defs.validate(no_color)))
	var big_core: Dictionary = defs.duplicate(true)
	big_core.buildings.core.size = 12
	var bad_world := World.new(big_core, 16, 8)
	if bad_world.error == "":
		assertion_errors.append("oversized core did not produce a map error")
	texts.append(game.map_error_text(bad_world.error))
	# one building of every type, so type-specific hover info is covered
	w.resources.copper = 100000
	w.resources.ingot = 100000
	for type in Defs.buildable_types(defs):
		var placed := false
		for y in w.h:
			for x in w.w:
				if not placed and w.can_place(type, Vector2i(x, y)) == "":
					placed = w.place(type, Vector2i(x, y))
		if not placed:
			assertion_errors.append("could not place " + type)
	for b in w.buildings.values():
		game.hover = b.pos
		texts.append(game.hover_text())
	for t in [World.T_ROCK, World.T_COPPER, World.T_COAL]:
		for y in w.h:
			for x in w.w:
				if w.get_terrain(Vector2i(x, y)) == t and w.building_at(Vector2i(x, y)) == null:
					game.hover = Vector2i(x, y)
		texts.append(game.hover_text())
	# every placement refusal
	var rock := Vector2i(-1, -1)
	for y in w.h:
		for x in w.w:
			if w.get_terrain(Vector2i(x, y)) == World.T_ROCK:
				rock = Vector2i(x, y)
	texts.append(w.can_place("wall", rock))
	texts.append(w.can_place("wall", Vector2i(-1, -1)))
	texts.append(w.can_place("wall", w.core.pos))
	texts.append(w.can_place("core", Vector2i(0, 0)))
	texts.append(w.can_place("drill", Vector2i(1, 1)))
	w.resources.copper = 0
	texts.append(w.can_place("wall", Vector2i(1, 1)))
	# HUD in each state: refusal flash, selected-building hint, paused, final wave, both end screens
	game.flash(texts[-1])
	game.hud.update_view()
	_collect_texts(game.hud, texts)
	game.message_t = 0.0
	game.hover = Vector2i(-1, -1)
	game.selected = "cannon"
	game.paused = true
	game.hud.update_view()
	_collect_texts(game.hud, texts)
	if not game.hud.btn_pause.text.begins_with("Resume"):
		assertion_errors.append("pause button did not switch: " + game.hud.btn_pause.text)
	game.paused = false
	w.wave = w.max_wave
	game.hud.update_view()
	_collect_texts(game.hud, texts)
	if not game.hud.wave_label.text.contains("Final wave"):
		assertion_errors.append("final wave label missing: " + game.hud.wave_label.text)
	for end_state in ["won", "lost"]:
		game.hud.end_layer.visible = false
		w.state = end_state
		texts.append(w.can_place("wall", Vector2i(1, 1)))
		game.hud.update_view()
		_collect_texts(game.hud, texts)
	print("smoke: checked %d UI texts" % texts.size())
	return texts.filter(func(s): return _has_cjk(s))


func _collect_texts(n: Node, out: Array) -> void:
	if n is Label or n is Button:
		out.append(n.text)
	for c in n.get_children():
		_collect_texts(c, out)


## True if s contains Chinese/Japanese/Korean characters or full-width punctuation.
static func _has_cjk(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if (c >= 0x2E80 and c <= 0x9FFF) or (c >= 0xAC00 and c <= 0xD7AF) or (c >= 0xF900 and c <= 0xFAFF) \
				or (c >= 0xFE30 and c <= 0xFE4F) or (c >= 0xFF00 and c <= 0xFFEF) or (c >= 0x20000 and c <= 0x323AF):
			return true
	return false


func _cjk_detector_works() -> bool:
	return _has_cjk("銅") and _has_cjk(char(0xF90A)) and _has_cjk(char(0x20000)) and _has_cjk(char(0x31350)) and _has_cjk("，") \
			and not _has_cjk("Copper 10 → core – 1–7 ×")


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
