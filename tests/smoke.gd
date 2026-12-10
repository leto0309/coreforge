extends SceneTree
## 煙霧測試：載入主場景、開始遊戲、透過輸入手勢建造產線，再驗證有進貨、有出怪。
## 用法：godot --headless --path . -s res://tests/smoke.gd
## 加上 -- --screenshot=路徑.png（且不要 --headless）可輸出畫面截圖。

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")
const MAX_FRAMES := 300
const LEVEL_CHECK_START := 26   ## 第 24 幀檢查完結束畫面之後，逐關檢查每一關

var game: Node
var frame := 0
var shot_path := ""
var copper_after_build := 0
var demo_path_len := 0     ## length of the dragged demo conveyor line, for the expected copper
var failed := false
var lvl_i := 0                ## 目前檢查到第幾關
var lvl_phase := 0            ## 0 開始這一關；奇數 = 檢查目前的建造選單頁；偶數 = 換到下一個分類
var lvl_cats: Array = []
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
	if frame == 2 and not (_screen_is("title") and _layout_ok("title screen")):
		return true
	if frame == 3:
		game.start_game()
		if not _build_demo():
			return true
		w.finish_all_sites()   # the demo line is built at once here; construction itself is covered by tests/test_world.gd
		copper_after_build = w.resources.copper
	if frame == 5:
		# 快轉至少 20 秒；鑽頭很慢時拉長到「輸送帶路程 + 1 秒 + 2 個鑽取週期」，所以至少要送到 2 個
		# 每個物品的週期取鑽取和輸送帶入口間距較慢的一方（整數 tick）
		var speed := float(game.defs.buildings.conveyor.speed)
		var drill_ticks := ceili(float(game.defs.buildings.drill.time) / World.TICK - 1.0e-6)
		var gap_ticks := ceili(World.CONVEYOR_SPACING / speed / World.TICK - 1.0e-6) + 1
		var cycle := maxi(drill_ticks, gap_ticks) * World.TICK
		var travel := demo_path_len / speed
		var secs := maxf(20.0, travel + 1.0 + 2.0 * cycle)
		for t in int(ceil(secs / World.TICK)):
			w.step()
		var mined: int = w.resources.copper - copper_after_build
		print("smoke: mined copper = %d in %.1f s" % [mined, secs])
		var need := maxi(2, int(floorf((secs - travel - 1.0) / cycle + 1.0e-6)))
		if mined < need:
			_fail("conveyor line delivered only %d copper (expected at least %d)" % [mined, need])
			return true
		var wave_before: int = w.wave
		w.start_next_wave()
		for t in 150:
			w.step()
		if w.wave != wave_before + 1 or w.enemies.is_empty():
			_fail("next wave did not spawn enemies (wave %d, enemies %d)" % [w.wave, w.enemies.size()])
			return true
		game.cam.zoom = Vector2(game.zoom_min(), game.zoom_min())   # 拉到最遠
		game.following = false   # 截圖用固定構圖，不讓鏡頭被拉回無人機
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
		if not (_screen_is("game") and _layout_ok("game HUD")):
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
		if not (_screen_is("lost") and _layout_ok("defeat screen")):
			return true
		_show_end_screen("won")
	if frame == 24:
		if not (_screen_is("won") and _layout_ok("victory screen")):
			return true
		print("smoke: UI fits the window on every screen and passes the CJK check")
	if frame >= LEVEL_CHECK_START:
		if lvl_i >= game.defs.levels.size():
			print("smoke: all %d levels start, fit the window and pass the CJK check" % game.defs.levels.size())
			quit(0)
			return true
		if not _level_step():
			return true
	return false


## 逐關檢查：開始這一關，再逐一打開每個建造分類，每一頁都要在視窗內；第一頁順便檢查這一關的文字。
func _level_step() -> bool:
	var hud = game.hud
	if lvl_phase == 0:
		hud.end_layer.visible = false
		game.start_level(lvl_i)
		lvl_cats = hud.block_grids.keys()
		lvl_phase = 1
		return true
	var label := "level %d" % (lvl_i + 1)
	if lvl_phase % 2 == 0:
		hud.open_category = lvl_cats[(lvl_phase - 2) / 2]
		hud.update_view()
		lvl_phase += 1
		return true
	var page := (lvl_phase - 1) / 2   # 0 = 預設那一頁，k = 第 k 個分類
	if page == 0:
		var w = game.world
		if w.error != "" or w.spawns.is_empty() or game.level_index != lvl_i or w.state != "playing":
			_fail("%s did not start (%s)" % [label, w.error])
			return false
	if not (_screen_is("game") and _layout_ok("%s HUD (page %d)" % [label, page])):
		return false
	if page == 0:
		var bad := _level_texts()
		if not bad.is_empty():
			_fail("%s: UI text is not English: %s" % [label, bad])
			return false
		if not assertion_errors.is_empty():
			_fail("%s: UI state checks failed: %s" % [label, assertion_errors])
			return false
	if page >= lvl_cats.size():
		lvl_i += 1
		lvl_phase = 0
	else:
		lvl_phase += 1
	return true


## 這一關玩家看得到的文字：關卡名稱與說明、這一關每種建築的提示、地形提示、拒絕原因、HUD 各個標籤。
func _level_texts() -> Array:
	var w = game.world
	var defs: Dictionary = game.defs
	var level: Dictionary = defs.levels[lvl_i]
	var texts: Array = [level.name, level.description]
	var had_drone: bool = w.has_drone   # placing one of each anywhere: lift the drone's build range meanwhile
	w.has_drone = false
	for type in Defs.buildable_types(defs, level):
		for item in defs.buildings[type].cost:
			w.resources[item] = maxi(w.resources.get(item, 0), int(defs.buildings[type].cost[item]) * 100)
		var placed := false
		for y in w.h:
			for x in w.w:
				if not placed and w.can_place(type, Vector2i(x, y)) == "":
					placed = w.place(type, Vector2i(x, y))
		if not placed:
			assertion_errors.append("level %d: could not place %s" % [lvl_i + 1, type])
	w.has_drone = had_drone
	for b in w.buildings.values():
		if defs.buildings[b.type].has("water_use"):
			b.water = 1.0   # 讓「Boosted (water)」的提示也出現
			b.boost = 1.0
		game.hover = b.pos
		texts.append(game.hover_text())
	var terrains: Array = [World.T_ROCK, World.T_COPPER, World.T_COAL, World.T_WATER]
	var first := {}
	for t in terrains:
		for y in w.h:
			for x in w.w:
				if w.get_terrain(Vector2i(x, y)) == t and w.building_at(Vector2i(x, y)) == null:
					first[t] = Vector2i(x, y)
		game.hover = first.get(t, Vector2i(-1, -1))
		texts.append(game.hover_text())
	for type in Defs.buildable_types(defs, level):   # 每種建築放在每種地形上的拒絕原因
		for t in first:
			texts.append(w.can_place(type, first[t]))
		texts.append(w.can_place(type, w.core.pos))
		texts.append(w.can_place(type, Vector2i(-1, -1)))
	w.resources.copper = 0
	game.hover = Vector2i(-1, -1)
	for type in Defs.buildable_types(defs, level):
		game.selected = type
		game.hud.update_view()
		_collect_texts(game.hud, texts)
	game.selected = "demolish"
	game.hud.update_view()
	_collect_texts(game.hud, texts)
	game.selected = ""
	return texts.filter(func(s): return _has_cjk(s))


## Checks that the expected screen is the one on display: title, game, lost or won.
func _screen_is(screen: String) -> bool:
	var hud = game.hud
	var ok := false
	match screen:
		"title": ok = hud.title_layer.visible and not hud.end_layer.visible
		"game": ok = not hud.title_layer.visible and not hud.end_layer.visible
		"lost": ok = hud.end_layer.visible and hud.end_title.visible and hud.end_title.text == "The core was destroyed"
		"won": ok = hud.end_layer.visible and hud.end_title.visible and hud.end_title.text.begins_with("Victory")
	if not ok:
		_fail("expected the %s screen (title %s, end %s, end title '%s')" % [screen, hud.title_layer.visible,
				hud.end_layer.visible, hud.end_title.text])
	return ok


func _layout_ok(screen: String) -> bool:
	var outside := _controls_outside_view()
	if not outside.is_empty():
		_fail("%s: UI controls outside the window (%s): %s" % [screen, root.get_visible_rect().size, outside])
		return false
	# 說明面板（靠上）不能蓋到建造選單（靠下）。stretch aspect = expand：畫布最矮是 viewport_height（寬螢幕），
	# headless 視窗是正方形、畫布比較高，所以把靠下的選單往上移到最矮時的位置再比（第 2 關的說明曾經壓到按鈕）
	var hud = game.hud
	if hud.help_panel.is_visible_in_tree() and hud.menu_panel.is_visible_in_tree():
		var help_rect: Rect2 = hud.help_panel.get_global_rect()
		var menu_rect: Rect2 = hud.menu_panel.get_global_rect()
		var shortest := float(ProjectSettings.get_setting("display/window/size/viewport_height"))
		menu_rect.position.y -= maxf(root.get_visible_rect().size.y - shortest, 0.0)
		if help_rect.intersects(menu_rect):
			_fail("%s: on a %d-tall widescreen canvas the help panel %s covers the build menu %s" % [screen, int(shortest), help_rect, menu_rect])
			return false
	return true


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
	for level in defs.levels:
		texts.append(str(level.name))
		texts.append(str(level.description))
	for category in Defs.CATEGORIES:
		texts.append(str(Defs.CATEGORIES[category]))
	for group in ["items", "buildings", "enemies"]:
		for k in defs[group]:
			texts.append(str(defs[group][k].get("name", "")))
			texts.append(str(defs[group][k].get("desc", "")))
	# startup and validation errors
	# startup errors: one broken definition for every validation message, shown the way players see it
	var breakers := [
		func(d): d.clear(),
		func(d): d.erase("rules"),
		func(d): d.items.erase("coal"),
		func(d): d.items.copper.color = "oops",
		func(d): d.items.copper.erase("color"),
		func(d): d.buildings.erase("router"),
		func(d): d.buildings.wall = 5,
		func(d): d.buildings.wall.hp = 0.0,
		func(d): d.buildings.wall.hp = "x",
		func(d): d.enemies.erase("brute"),
		func(d): d.enemies.crawler.color = "oops",
		func(d): d.buildings.core.size = 9.0,
		func(d): d.rules.max_wave = 0.0,
		func(d): d.buildings.wall.cost = {"gold": 1.0},
		func(d): d.buildings.wall.cost.copper = -1.0,
		func(d): d.erase("levels"),
		func(d): d.levels.clear(),
		func(d): d.levels[0].erase("id"),
		func(d): d.levels[1].id = d.levels[0].id,
		func(d): d.levels[0].mode = "attack",
		func(d): d.levels[0].buildable = ["laser"],
		func(d): d.levels[1].wave_list[0].enemies = {"dragon": 1.0},
		func(d): d.levels[1].water = [],
		func(d): d.levels[1].spawns = [],
		func(d): d.levels[1].map_seed = 1.5,
		func(d): d.buildings.wall.category = "magic",
		func(d): d.buildings.pump.rate = 0.0,
	]
	var seen := {}
	for breaker in breakers:
		var d: Dictionary = defs.duplicate(true)
		breaker.call(d)
		var problem := Defs.validate(d)
		if problem == "":
			assertion_errors.append("a broken definition passed validation")
		seen[problem] = true
		texts.append(game.startup_error_text(problem))
	if seen.size() != breakers.size():
		assertion_errors.append("expected %d different validation messages, got %d" % [breakers.size(), seen.size()])
	var big_core: Dictionary = defs.duplicate(true)
	big_core.buildings.core.size = 12
	var bad_world := World.new(big_core, 16, 8)
	if bad_world.error == "":
		assertion_errors.append("oversized core did not produce a map error")
	texts.append(game.map_error_text(bad_world.error))
	# one building of every type, so type-specific hover info is covered (anywhere on the map: the drone's
	# build range is not what this checks, so it is lifted while placing)
	var had_drone: bool = w.has_drone
	w.has_drone = false
	for type in Defs.buildable_types(defs):
		for item in defs.buildings[type].cost:   # enough of every resource this building needs
			w.resources[item] = maxi(w.resources.get(item, 0), int(defs.buildings[type].cost[item]) * 100)
		var placed := false
		for y in w.h:
			for x in w.w:
				if not placed and w.can_place(type, Vector2i(x, y)) == "":
					placed = w.place(type, Vector2i(x, y))
		if not placed:
			assertion_errors.append("could not place " + type)
	w.has_drone = had_drone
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
		# Hangul Jamo, CJK radicals..unified ideographs, Hangul Jamo Ext-A, Hangul syllables + Jamo Ext-B,
		# compatibility ideographs, vertical/compatibility forms, full-width forms, planes 2-3 (Ext B..J and later)
		if (c >= 0x1100 and c <= 0x11FF) or (c >= 0x2E80 and c <= 0x9FFF) or (c >= 0xA960 and c <= 0xA97F) \
				or (c >= 0xAC00 and c <= 0xD7FF) or (c >= 0xF900 and c <= 0xFAFF) or (c >= 0xFE30 and c <= 0xFE4F) \
				or (c >= 0xFF00 and c <= 0xFFEF) or (c >= 0x20000 and c <= 0x3FFFF):
			return true
	return false


func _cjk_detector_works() -> bool:
	return _has_cjk("銅") and _has_cjk(char(0xF90A)) and _has_cjk(char(0x20000)) and _has_cjk(char(0x31350)) \
			and _has_cjk(char(0x323B0)) and _has_cjk(char(0x1112) + char(0x1161) + char(0x11AB)) and _has_cjk("，") \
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
	# 建造無人機只能在範圍內蓋：像玩家一樣先飛過去，拖曳時跟著飛
	if w.has_drone:
		w.drone_pos = Vector2(best) + Vector2(0.5, 0.5)
	game.select("drill")
	game.press_left(best)
	var path := _bfs_path(w, best)
	if path.is_empty():
		_fail("no path from ore to core")
		return false
	demo_path_len = path.size() - 1   # 最後一格是核心，不是輸送帶
	game.select("conveyor")
	game.press_left(path[0])
	for i in range(1, path.size()):
		if not w.in_build_range(path[i]):
			w.drone_pos = Vector2(path[i]) + Vector2(0.5, 0.5)
		game.pointer_moved(path[i], MOUSE_BUTTON_MASK_LEFT)
	var last = w.building_at(path[path.size() - 2])
	if last == null or last.type != "conveyor" or w.building_at(last.pos + World.DIRS[last.rot]) != w.core:
		_fail("dragged conveyor line does not end at the core")
		return false
	if w.has_drone:
		w.drone_pos = w.core.center()
	game.select("turret")
	for c in [core_pos + Vector2i(-2, -2), core_pos + Vector2i(-2, 4)]:
		if w.can_place("turret", c) == "":
			game.press_left(c)
	game.cancel()
	return true


## 這格能鋪輸送帶嗎（無人機範圍外也算：拖曳時會飛過去）。
func _can_lay(w, c: Vector2i) -> bool:
	var reason: String = w.can_place("conveyor", c)
	return reason == "" or reason == World.MSG_RANGE


func _bfs_path(w, from: Vector2i) -> Array:
	var prev := {}
	var queue: Array = []
	for d in World.DIRS:
		var s: Vector2i = from + d
		if _can_lay(w, s):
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
			if not prev.has(n) and _can_lay(w, n):
				prev[n] = c
				queue.append(n)
	return []
