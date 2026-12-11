extends Node2D
## 畫面與輸入層：把 World 的狀態畫出來，並把滑鼠、鍵盤轉成建造指令。
## 遊戲規則都在 world.gd，這裡只負責「看」與「操作」。

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")
const Hud = preload("res://scripts/hud.gd")
const WeaponHeads = preload("res://scripts/weapon_heads.gd")

const CRAWLER_SLIME := Color("82ef39")
const BRUTE_ACID := Color("bc50fa")
const CRAWLER_WALK := preload("res://assets/enemies/crawler-walk.png")
const BRUTE_FLOWER := preload("res://assets/enemies/brute-flower.png")
const ORE_VEIN_ATLAS := preload("res://assets/resources/ore-veins.png")
const TERRAIN_ATLAS := preload("res://assets/terrain/terrain.png")
const RESOURCE_ATLAS := preload("res://assets/resources/ore-icons.png")
const RESOURCE_ICON_CELLS := {"copper": Vector2i(0, 0), "coal": Vector2i(1, 0), "ingot": Vector2i(0, 1)}
const CORE_FORTRESS := preload("res://assets/buildings/core-fortress.png")
const WALL_ARMOR := preload("res://assets/buildings/wall-armor.png")
const TURRET_BASE := preload("res://assets/buildings/turret-base.png")
const TURRET_HEAD := preload("res://assets/buildings/turret-head.png")
const CANNON_BASE := preload("res://assets/buildings/cannon-base.png")
const CANNON_HEAD := preload("res://assets/buildings/cannon-head.png")
const MINER_BASE := preload("res://assets/buildings/miner-base.png")
const MINER_DRILL := preload("res://assets/buildings/miner-drill.png")
const CONVEYOR := preload("res://assets/buildings/conveyor.png")
const CONVEYOR_CORNER := preload("res://assets/buildings/conveyor-corner.png")
const ROUTER := preload("res://assets/buildings/router.png")
const JUNCTION := preload("res://assets/buildings/junction.png")
const SMELTER := preload("res://assets/buildings/smelter.png")
const PUMP_BASE := preload("res://assets/buildings/pump-base.png")
const PUMP_ROTOR := preload("res://assets/buildings/pump-rotor.png")
const TANK := preload("res://assets/buildings/tank.png")
const PIPE_ARM := preload("res://assets/buildings/pipe-arm.png")
const PIPE_HUB := preload("res://assets/buildings/pipe-hub.png")
const DRONE := preload("res://assets/drone/drone.png")
const GENERATOR := preload("res://assets/buildings/generator.png")
const POWER_NODE := preload("res://assets/buildings/power-node.png")
const SPARK_TOWER := preload("res://assets/buildings/spark-tower.png")
const MENDER := preload("res://assets/buildings/mender.png")
const FACTORY := preload("res://assets/buildings/factory.png")
const HEAVY_FACTORY := preload("res://assets/buildings/heavy-factory.png")
const UNIT_LIGHT := preload("res://assets/units/unit-light.png")
const CONTAINER := preload("res://assets/buildings/container.png")
const UNLOADER := preload("res://assets/buildings/unloader.png")
const UNIT_HEAVY := preload("res://assets/units/unit-heavy.png")
const C_POWER := Color("f2c14e")   ## 電力：連線、閃電標記
const Layout = preload("res://scripts/sprite_layout.gd")   ## 火光、水位、水道、旋翼在貼圖上的位置（tools/art_gen.gd 也用）
const TS := 32.0                 ## 每格像素
const MAX_STEPS_PER_FRAME := 8   ## 掉幀時最多補幾個模擬步
const PAN_SPEED := 700.0
## 鏡頭高度（Mindustry 式）：預設只看得到無人機附近約 27×15 格，最遠也只到 40×22 格，
## 看不到整張地圖：要飛無人機去看，畫面外的敵人和出生點用邊緣箭頭提示。
const ZOOM_DEFAULT := 1.5
const ZOOM_MIN := 1.0
const ZOOM_MAX := 3.0
const SEE_MAX := 0.85                   ## 拉到最遠時最多看到地圖寬、高的這個比例（直立的視窗也一樣）
const MARKER_INSET := Vector2(30, 30)   ## 邊緣箭頭離畫面邊緣的距離（螢幕像素）
const MARKER_TOP := 72.0                ## 上方留給資源列
const MARKER_CLEARANCE := 24.0          ## 箭頭中心離建造選單至少這麼遠（箭頭尖端最長約 21 像素，含描邊）
const MARKER_BUCKET := 28.0             ## 同一段邊緣上的敵人合成一個箭頭（螢幕像素）
const DRAG_TYPES := ["conveyor", "pipe", "wall"]   ## 可以按住拖曳連續放置的建築
const ROTATABLE_TYPES := ["conveyor", "pipe"]       ## 有方向的建築：選擇時滾輪改成旋轉
const WHEEL_ROTATE_COOLDOWN_MS := 80       ## 裝置沒回報捲動量（factor = 0）時，滾輪旋轉的最短間隔
const WHEEL_ACCUM_RESET_MS := 500          ## 停止捲動這麼久之後，不足一格的捲動量歸零

const C_GROUND_A := Color("262a31")   ## 地形貼圖底下的底色（貼圖載入前、地圖外框）
const C_ROCK_EDGE := Color("7d8490")   ## 岩石上緣的受光線
const C_ROCK_FACE := Color("2a2d33")   ## 岩石下緣的側面
const C_GRID := Color(1, 1, 1, 0.035)
const C_WATER := Color("24577a")
const C_WATER_LIGHT := Color("6cc6f2")


var defs: Dictionary
var world: World
var level_index := 0        ## 目前關卡（defs.levels 的索引）
var font: Font
var cam: Camera2D
var hud: Hud
var selected := ""          ## 建築類型、"demolish" 或空字串
var rot := 0
var accum := 0.0
var started := false
var paused := false
var speed_mult := 1
var show_flow := false
var hover := Vector2i(-1, -1)
var placing := false
var removing := false
var gesture_mask := 0       ## 啟動目前拖曳手勢的滑鼠鍵
var last_wheel_rotate_ms := -100000   ## 上一次用滾輪旋轉的時間（毫秒）
var last_wheel_ms := -100000          ## 上一個滾輪事件的時間（毫秒）
var wheel_accum := 0.0                ## 累計的捲動量：正 = 往下（順時針），每滿 1 格旋轉 90°
var panning := false
var following := true   ## 鏡頭跟著無人機；中鍵拖曳平移時暫停跟隨，再移動無人機就恢復
const FOLLOW_RATE := 10.0                ## 鏡頭追上無人機的速度（越大越快）
var last_cell := Vector2i.ZERO
var last_pos := Vector2.ZERO   ## 拖曳手勢上一個滑鼠位置（單位是格，帶小數）
var message := ""
var message_t := 0.0
var item_colors: Dictionary = {}
var item_icons: Dictionary = {}
var enemy_colors: Dictionary = {}   ## 敵人類型 -> Color（避免每幀解析色碼）
var terrain_layer: Node2D
var wave_layer: Node2D
var wave_t := 0.0
var hud_frame := 0
var _active_site: World.Building = null   ## 這一幀正在蓋的工地（_draw 開頭算一次，不要每個工地都掃一次佇列）


## 地形不會變，畫一次就留著（Godot 會保留繪圖指令，不用每幀重畫）。
class TerrainLayer extends Node2D:
	var game

	func _draw() -> void:
		var w = game.world
		if w == null:
			return
		var ts: float = game.TS
		var atlas: Texture2D = game.ORE_VEIN_ATLAS
		var ore_tile := atlas.get_size() * 0.5
		var tiles: Texture2D = game.TERRAIN_ATLAS
		var tile := tiles.get_size() / Vector2(4, 3)
		draw_rect(Rect2(Vector2.ZERO, Vector2(w.w, w.h) * ts), game.C_GROUND_A)
		for y in w.h:
			for x in w.w:
				var c := Vector2i(x, y)
				var r := Rect2(Vector2(c) * ts, Vector2(ts, ts))
				var t: int = w.get_terrain(c)
				var hsh := absi(x * 73856093 ^ y * 19349663)
				var row := 1 if t == w.T_ROCK else (2 if t == w.T_WATER else 0)   # 地形圖集：列 0 地面、1 岩石、2 水
				# 往內縮半個紋素：線性取樣不會混到圖集裡隔壁那格（例如岩石的亮灰滲進水的上緣）
				draw_texture_rect_region(tiles, r, Rect2(Vector2((hsh >> 6) % 4, row) * tile, tile).grow(-0.5))
				if w.ORE_ITEM.has(t):   # 礦脈貼圖：兩種變化，顏色稍微深淺不同
					var variant := (hsh >> 4) % 2
					var ore_row := 0 if t == w.T_COPPER else 1
					var tint := Color.WHITE.lerp(Color("9c9eab"), float(hsh % 5) * 0.055)
					draw_texture_rect_region(atlas, r, Rect2(Vector2(variant, ore_row) * ore_tile, ore_tile).grow(-0.5), tint)
		# 第二輪：跨格的邊緣效果（畫在所有地形格之後，才不會被下一格蓋掉）
		for y in w.h:
			for x in w.w:
				var c := Vector2i(x, y)
				var t: int = w.get_terrain(c)
				var p := Vector2(c) * ts
				if t == w.T_ROCK:
					if not _same(w, c + Vector2i.UP, t):   # 上緣受光
						draw_rect(Rect2(p, Vector2(ts, 2)), game.C_ROCK_EDGE)
					if not _same(w, c + Vector2i.DOWN, t):   # 下緣：岩壁側面 + 投在下面一格的影子
						draw_rect(Rect2(p + Vector2(0, ts - 6), Vector2(ts, 6)), game.C_ROCK_FACE)
						draw_rect(Rect2(p + Vector2(0, ts - 6), Vector2(ts, 1)), Color(game.C_ROCK_EDGE, 0.5))
						if w.in_bounds(c + Vector2i.DOWN):
							draw_rect(Rect2(p + Vector2(0, ts), Vector2(ts, 5)), Color(0, 0, 0, 0.28))
					if not _same(w, c + Vector2i.LEFT, t):
						draw_rect(Rect2(p, Vector2(2, ts)), Color(0, 0, 0, 0.22))
					if not _same(w, c + Vector2i.RIGHT, t):
						draw_rect(Rect2(p + Vector2(ts - 2, 0), Vector2(2, ts)), Color(0, 0, 0, 0.3))
				elif t == w.T_WATER:   # 岸邊：水這一側一道淺色浪花
					for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
						if w.in_bounds(c + d) and not _same(w, c + d, t):
							var edge := Rect2(p, Vector2(ts, ts))
							if d.x == 0:
								edge = Rect2(p + Vector2(0, 0 if d.y < 0 else ts - 2), Vector2(ts, 2))
							else:
								edge = Rect2(p + Vector2(0 if d.x < 0 else ts - 2, 0), Vector2(2, ts))
							draw_rect(edge, Color(game.C_WATER_LIGHT, 0.22))
		var lines := PackedVector2Array()
		for x in range(w.w + 1):
			lines.append(Vector2(x, 0) * ts)
			lines.append(Vector2(x, w.h) * ts)
		for y in range(w.h + 1):
			lines.append(Vector2(0, y) * ts)
			lines.append(Vector2(w.w, y) * ts)
		draw_multiline(lines, game.C_GRID, 1.0)

	## 鄰格是同一種地形（地圖外面算不同，邊緣照樣畫）。
	func _same(w, c: Vector2i, t: int) -> bool:
		return w.in_bounds(c) and w.get_terrain(c) == t


## 水面的小波紋：一次畫完，每 0.2 秒更新一次就夠。
class WaveLayer extends Node2D:
	var game

	func _draw() -> void:
		var w = game.world
		if w == null or not w.terrain.has(w.T_WATER):
			return
		var ts: float = game.TS
		var pts := PackedVector2Array()
		for y in w.h:
			for x in w.w:
				if w.get_terrain(Vector2i(x, y)) == w.T_WATER:
					var wave_y := 10.0 + float((x * 7 + y * 13) % 12) + sin(w.time * 2.0 + x) * 1.5
					var p := Vector2(x, y) * ts + Vector2(7, wave_y)
					pts.append(p)
					pts.append(p + Vector2(12, 0))
		draw_multiline(pts, Color(game.C_WATER_LIGHT, 0.35), 1.5)


func _ready() -> void:
	defs = Defs.load_defs()
	var problem := Defs.validate(defs)
	if problem != "":
		_show_fatal(startup_error_text(problem))
		return
	for item in defs.items:
		item_colors[item] = Color(defs.items[item].color)
	for type in defs.enemies:
		enemy_colors[type] = Color(defs.enemies[type].color)
	font = Defs.make_font()
	terrain_layer = TerrainLayer.new()
	terrain_layer.game = self
	terrain_layer.show_behind_parent = true
	add_child(terrain_layer)
	wave_layer = WaveLayer.new()
	wave_layer.game = self
	wave_layer.show_behind_parent = true
	add_child(wave_layer)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	get_viewport().size_changed.connect(_on_viewport_resized)
	hud = Hud.new()
	add_child(hud)
	new_game()
	if world.error != "":
		_show_fatal(map_error_text(world.error))
		return
	_load_item_icons()
	hud.setup(self)
	if _self_check_requested():
		_run_self_check()


## 發行版自檢：CoreForge.exe --headless -- --self-check
## 經正式流程載入並驗證定義檔、建立地圖、跑 10 秒模擬；成功印出 SELF-CHECK OK 並以 0 結束。
func _self_check_requested() -> bool:
	return OS.get_cmdline_user_args().has("--self-check")


func _run_self_check() -> void:
	var steps := 300
	var t0 := world.time
	for i in steps:
		world.step(World.TICK)
	var advanced := absf(world.time - t0 - steps * World.TICK) < 1.0e-6
	if not advanced:
		printerr("SELF-CHECK FAILED: simulation did not advance (%.3f s)" % (world.time - t0))
	var ok := advanced and world.error == "" and world.core != null and world.state == "playing" and not world.spawns.is_empty()
	if ok:
		print("SELF-CHECK OK buildings=%d items=%d spawns=%d" % [defs.buildings.size(), defs.items.size(), world.spawns.size()])
	else:
		printerr("SELF-CHECK FAILED: world state is invalid")
	get_tree().quit(0 if ok else 1)


## Startup error texts (English; the smoke test checks them).
static func startup_error_text(problem: String) -> String:
	return "Cannot start: %s\nPlease check %s" % [problem, Defs.DEFS_PATH]


static func map_error_text(error: String) -> String:
	return "Cannot create the map: %s\nPlease check %s" % [error, Defs.DEFS_PATH]


## 定義檔有問題：停止所有更新與輸入，只顯示錯誤訊息（自檢模式下以非零碼結束）。
func _show_fatal(text: String) -> void:
	push_error(text)
	if _self_check_requested():
		printerr("SELF-CHECK FAILED: " + text)
		get_tree().quit(1)
		return
	set_process(false)
	set_process_unhandled_input(false)
	var layer := CanvasLayer.new()
	add_child(layer)
	var l := Label.new()
	l.text = text
	l.position = Vector2(40, 40)
	l.add_theme_font_override("font", Defs.make_font())
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color("ff7b7b"))
	layer.add_child(l)


func new_game() -> void:
	world = World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, defs.levels[level_index])
	selected = ""
	rot = 0
	accum = 0.0
	paused = false
	speed_mult = 1
	placing = false
	removing = false
	var z0 := maxf(ZOOM_DEFAULT, zoom_min())
	cam.zoom = Vector2(z0, z0)
	if terrain_layer != null:   # 新地圖：地形重畫一次
		terrain_layer.queue_redraw()
		wave_layer.queue_redraw()
	following = true
	if world.core != null:
		cam.position = world.core.center() * TS   # 無人機從核心出發，就在畫面正中央
		_clamp_camera()


func start_game() -> void:
	started = true
	paused = false


## 重玩目前這一關。
func restart() -> void:
	new_game()
	started = true


## 從標題畫面選關：建立該關的地圖、換上該關的建造列並開始。
func start_level(i: int) -> void:
	level_index = i
	new_game()
	if world.error != "":
		hud.visible = false
		_show_fatal(map_error_text(world.error))
		return
	message_t = 0.0
	hud.refresh_level()
	start_game()
	hud.update_view()


## 回到選關畫面。
func level_select() -> void:
	started = false
	panning = false
	end_gesture()
	new_game()
	message_t = 0.0
	hud.update_view()


# ---------------------------------------------------------------- 迴圈

func _process(delta: float) -> void:
	if started:
		move_view(delta, key_direction())
		hover = mouse_cell()
		if not paused and world.state == "playing":
			accum += delta * speed_mult
			var steps := 0
			while accum >= World.TICK and steps < MAX_STEPS_PER_FRAME:
				world.step(World.TICK)
				accum -= World.TICK
				steps += 1
			if steps >= MAX_STEPS_PER_FRAME:
				# 電腦跟不上時放棄多出的完整步（遊戲變慢而不是卡死），但保留不足一步的餘數
				accum = fmod(accum, World.TICK)
	message_t = maxf(message_t - delta, 0.0)
	wave_t += delta
	if wave_t >= 0.2:   # 水波紋每 0.2 秒更新一次
		wave_t = 0.0
		wave_layer.queue_redraw()
	queue_redraw()
	hud_frame += 1
	if hud_frame % 3 == 0:   # 介面文字不用每幀更新；有輸入時會立刻更新
		hud.update_view()


## 方向鍵：有無人機時移動無人機（鏡頭跟隨），沒有時直接平移鏡頭。dir 是 key_direction() 的結果。
func move_view(delta: float, dir: Vector2) -> void:
	if world.has_drone:
		# 有無人機：方向鍵移動無人機，鏡頭跟著它（玩家操作，暫停時也能飛）
		if dir != Vector2.ZERO and world.state == "playing":   # 遊戲結束後方向鍵不再有作用
			world.move_drone(dir, delta)
			following = true
		if following:
			cam.position = cam.position.lerp(_follow_target(), 1.0 - exp(-FOLLOW_RATE * delta))
		_clamp_camera()
		return
	if dir != Vector2.ZERO:
		cam.position += dir.normalized() * PAN_SPEED * delta / cam.zoom.x
	_clamp_camera()


## 跟隨無人機時鏡頭要去的位置：無人機在畫面正中央（像 Mindustry）；和 _clamp_camera() 一樣限制在地圖內。
func _follow_target() -> Vector2:
	return (world.drone_pos * TS).clamp(Vector2.ZERO, Vector2(world.w, world.h) * TS)


## 目前按住的方向鍵（WASD 或方向鍵），沒按是零向量。
func key_direction() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	return dir


func _clamp_camera() -> void:
	var map_size := Vector2(world.w, world.h) * TS
	cam.position = cam.position.clamp(Vector2.ZERO, map_size)


## 滑鼠位置（單位是格，帶小數）。
func mouse_pos() -> Vector2:
	return get_global_mouse_position() / TS


func mouse_cell() -> Vector2i:
	var p := get_global_mouse_position() / TS
	return Vector2i(floori(p.x), floori(p.y))


# ---------------------------------------------------------------- 操作

func select(type: String) -> void:
	end_gesture()
	selected = "" if selected == type else type


func cancel() -> void:
	end_gesture()
	selected = ""


func end_gesture() -> void:
	placing = false
	removing = false
	gesture_mask = 0


func flash(text: String) -> void:
	message = text
	message_t = 2.0


func try_place(c: Vector2i) -> bool:
	var existing := world.building_at(c)
	if ROTATABLE_TYPES.has(selected) and existing != null and existing.type == selected:
		if world.state == "playing" and not world.in_build_range(c):   # 原地改方向也要在範圍內
			flash(World.MSG_RANGE)
			return false
		return world.place(selected, c, rot)
	# 其他原因（岩石、水、已占用、資源不足……）由 can_place() 依序回報，範圍只在是唯一阻礙時才回報
	var reason := world.can_place(selected, c)
	if reason != "":
		flash(reason)
		return false
	return world.place(selected, c, rot)


## 線段 p0→p1（座標單位是格，可以帶小數）依序穿過的格子，四方向相連、含兩端。
## 依線段實際穿越格線的順序前進；剛好穿過格角時一律先走水平方向。
## 因此同一條直線不論收到幾個滑鼠事件，經過的格子都相同。
static func line_cells_f(p0: Vector2, p1: Vector2) -> Array[Vector2i]:
	var a := Vector2i(floori(p0.x), floori(p0.y))
	var b := Vector2i(floori(p1.x), floori(p1.y))
	var cells: Array[Vector2i] = [a]
	var d := p1 - p0
	var sx := signi(b.x - a.x)
	var sy := signi(b.y - a.y)
	var tdx := INF if d.x == 0.0 else 1.0 / absf(d.x)
	var tdy := INF if d.y == 0.0 else 1.0 / absf(d.y)
	var tx := INF if d.x == 0.0 else ((a.x + 1 - p0.x) if d.x > 0.0 else (p0.x - a.x)) * tdx
	var ty := INF if d.y == 0.0 else ((a.y + 1 - p0.y) if d.y > 0.0 else (p0.y - a.y)) * tdy
	var c := a
	for i in absi(b.x - a.x) + absi(b.y - a.y):
		if sx != 0 and (sy == 0 or tx <= ty + 1.0e-9):
			c.x += sx
			tx += tdx
		else:
			c.y += sy
			ty += tdy
		cells.append(c)
	return cells


## 格子 a 中心到格子 b 中心經過的格子。
static func line_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	return line_cells_f(Vector2(a) + Vector2(0.5, 0.5), Vector2(b) + Vector2(0.5, 0.5))


## 拖曳放置（輸送帶、水管與牆）：沿游標經過的格子逐格放置，輸送帶和水管會轉向拖曳方向。
## 碰到能收貨（輸送帶）或收水（水管）的建築，例如核心、熔爐、砲塔、儲水槽時，接上它並結束；
## 碰到牆、鑽頭、岩石或資源不足就保留原方向，停在最後成功的那一格。
## 空格上有敵人時跳過那一格繼續拖（不能蓋在敵人身上，#19），留下的缺口之後可以補上。
func _drag_to(pos: Vector2) -> void:
	var from := last_pos
	last_pos = pos
	for nxt in line_cells_f(from, pos).slice(1):
		if not placing:
			return
		var step: Vector2i = nxt - last_cell
		var step_rot := World.DIRS.find(step)
		var existing := world.building_at(nxt)
		var directional := ROTATABLE_TYPES.has(selected)
		if directional and existing != null and existing.type != selected:
			if _accepts_from_line(existing):
				_rotate_placed(last_cell, step_rot)
			end_gesture()
			return
		var skip := ""   # 只有被敵人擋住，或在無人機範圍外，才跳格；岩石、水照舊停下
		if existing == null and world.can_place(selected, nxt) in [World.MSG_ENEMIES, World.MSG_RANGE]:
			skip = world.can_place(selected, nxt)
		elif directional and world.state == "playing" and existing != null and existing.type == selected and not world.in_build_range(nxt):
			skip = World.MSG_RANGE   # 範圍外的同種輸送帶／水管：不改方向，跳過（牆照舊停在已占用的格子）
		if skip != "":
			flash(skip)
			if directional:
				_rotate_placed(last_cell, step_rot)   # 前一段轉向缺口，敵人走後補上就接得起來
				rot = step_rot
			last_cell = nxt
			continue
		var old_rot := rot
		if directional:
			rot = step_rot
		if not try_place(nxt):
			rot = old_rot
			end_gesture()
			return
		if directional:
			_rotate_placed(last_cell, step_rot)
		last_cell = nxt


## 拖曳中的輸送帶（水管）能不能接上 b：輸送帶接收貨的建築，水管接收水的建築。
func _accepts_from_line(b: World.Building) -> bool:
	if b.team != World.TEAM_PLAYER:   # 敵方建築收不到貨：不要把輸送帶接上去
		return false
	if selected == "pipe":
		return world.accepts_water(b)
	return World.ACCEPTORS.has(b.type) or defs.buildings[b.type].has("unit")   # 兵工廠也收貨


func _rotate_placed(c: Vector2i, r: int) -> void:
	var b := world.building_at(c)
	if b != null and b.type == selected:
		world.place(selected, c, r)


## 拆除一格；建築在無人機範圍外時拆不了，顯示原因。
func _demolish_cell(c: Vector2i) -> void:
	var b := world.building_at(c)
	if b != null and b.team != World.TEAM_PLAYER:
		flash(World.MSG_ENEMY_BUILDING)
		return
	if b != null and b != world.core and world.state == "playing" and not world.in_build_range(c):
		flash(World.MSG_RANGE)
		return
	world.demolish(c)


## 拖曳拆除：逐格拆除上一格到目前格之間的建築，不會漏格。
func _demolish_to(pos: Vector2) -> void:
	for cell in line_cells_f(last_pos, pos).slice(1):
		_demolish_cell(cell)
	last_pos = pos
	last_cell = Vector2i(floori(pos.x), floori(pos.y))


# ---- 輸入手勢（以格子座標呼叫，方便自動測試）

## pos：滑鼠的連續位置（單位是格）；省略時用格子中心。
func press_left(c: Vector2i, pos: Vector2 = Vector2(c) + Vector2(0.5, 0.5)) -> void:
	end_gesture()
	last_cell = c
	last_pos = pos
	if selected == "":   # 沒選建築：點卸貨器換它要卸的物品（像 Mindustry 點開設定）
		var here := world.building_at(c)
		if world.state == "playing" and here != null and here.type == "unloader" and here.team == World.TEAM_PLAYER and not here.site:
			world.cycle_unloader(here)
			flash("Unloader: %s" % unloader_item_name(here.unload_item))
		return
	if selected == "demolish":
		removing = true
		gesture_mask = MOUSE_BUTTON_MASK_LEFT
		_demolish_cell(c)
	elif selected != "":
		var here := world.building_at(c)
		# 按在敵人身上或範圍外（含範圍外的同種輸送帶／水管）：這格不蓋，但可以開始拖
		var blocked := (here == null and world.can_place(selected, c) in [World.MSG_ENEMIES, World.MSG_RANGE]) \
				or (ROTATABLE_TYPES.has(selected) and world.state == "playing" and here != null and here.type == selected and not world.in_build_range(c))
		if (try_place(c) or blocked) and DRAG_TYPES.has(selected):
			placing = true
			gesture_mask = MOUSE_BUTTON_MASK_LEFT


func press_right(c: Vector2i, pos: Vector2 = Vector2(c) + Vector2(0.5, 0.5)) -> void:
	end_gesture()
	if selected != "":
		cancel()
		return
	last_cell = c
	last_pos = pos
	removing = true
	gesture_mask = MOUSE_BUTTON_MASK_RIGHT
	_demolish_cell(c)


## buttons：目前按住的滑鼠鍵（MouseButtonMask）。啟動手勢的鍵放開了就結束手勢。
func pointer_moved(c: Vector2i, buttons: int, pos: Vector2 = Vector2(c) + Vector2(0.5, 0.5)) -> void:
	if (placing or removing) and (buttons & gesture_mask) == 0:
		end_gesture()
		return
	if placing:
		_drag_to(pos)
	elif removing:
		_demolish_to(pos)


## 中鍵拖曳平移；中鍵其實已經放開（例如在視窗外放開）就停止平移。
func pan_moved(relative: Vector2, buttons: int) -> void:
	if panning and (buttons & MOUSE_BUTTON_MASK_MIDDLE) == 0:
		panning = false
	if panning:
		following = false   # 自由看地圖；再移動無人機時鏡頭會跟回去
		cam.position -= relative / cam.zoom
		_clamp_camera()


## 視窗失焦時收不到放開事件：清除所有拖曳狀態。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		panning = false
		end_gesture()


## 滾輪要做什麼：選擇有方向的建築（輸送帶、水管）時旋轉，否則縮放；按住 Ctrl 一律縮放。
func wheel_action(ctrl: bool) -> String:
	return "rotate" if ROTATABLE_TYPES.has(selected) and not ctrl else "zoom"


## 旋轉目前選擇的建築方向：step = 1 順時針（同 R），-1 逆時針（同 Shift+R）。
func rotate_selection(step: int) -> void:
	rot = posmod(rot + step, 4)


## 滾輪旋轉：往下順時針、往上逆時針。factor 是這個事件的捲動量（一般滑鼠一格 = 1，
## 觸控板會送出很多小於 1 的事件）。累計滿一格就轉 90°，不足一格的部分保留到下一個事件，
## 所以快速滾兩格會轉兩次，觸控板一次小滑動也不會轉好幾圈。
## 裝置沒回報捲動量（factor <= 0）時，改用時間冷卻：WHEEL_ROTATE_COOLDOWN_MS 內只轉一次。
## now_ms 由呼叫端傳入，方便測試。
func handle_wheel(up: bool, ctrl: bool, screen_pos: Vector2, now_ms: int, factor: float = 1.0) -> void:
	var dir := -1 if up else 1
	if wheel_action(ctrl) == "zoom":
		wheel_accum = 0.0   # 這次滾輪拿去縮放：之前不足一格的旋轉量不延續
		_zoom_at(1.12 if up else 1.0 / 1.12, screen_pos)
		return
	if factor <= 0.0:
		wheel_accum = 0.0   # 改用冷卻模式：同樣不延續之前的餘量
		if now_ms - last_wheel_rotate_ms >= WHEEL_ROTATE_COOLDOWN_MS:
			last_wheel_rotate_ms = now_ms
			rotate_selection(dir)
		return
	if now_ms - last_wheel_ms > WHEEL_ACCUM_RESET_MS or signf(wheel_accum) == -dir:
		wheel_accum = 0.0   # 停了一陣子、或換了方向：不足一格的部分不延續
	last_wheel_ms = now_ms
	wheel_accum += dir * factor
	while absf(wheel_accum) >= 1.0 - 1.0e-6:
		var step := int(signf(wheel_accum))
		rotate_selection(step)
		wheel_accum -= step


## 最遠能拉到多遠：ZOOM_MIN，但視窗很大或很直時再拉近一點，不讓整張地圖塞進畫面。
func zoom_min() -> float:
	var vp := get_viewport_rect().size
	var fit := maxf(vp.x / (TS * world.w * SEE_MAX), vp.y / (TS * world.h * SEE_MAX))
	return clampf(maxf(ZOOM_MIN, fit), ZOOM_MIN, ZOOM_MAX)


## 視窗改變大小或比例：最遠的縮放可能變近了，鏡頭拉回限制內（以畫面中心縮放，跟隨中的落後量不變）。
func _on_viewport_resized() -> void:
	if world == null or cam == null:
		return
	var z := zoom_min()
	if cam.zoom.x >= z:
		return
	cam.zoom = Vector2(z, z)
	_clamp_camera()


func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	var z := clampf(cam.zoom.x * factor, zoom_min(), ZOOM_MAX)
	if world.has_drone and following:
		# 跟著無人機：以畫面中心（無人機）縮放，不往游標偏（否則下一幀又被拉回，畫面會回彈）；平滑落後量不變
		cam.zoom = Vector2(z, z)
	else:   # 自由鏡頭：游標底下的那一點縮放後還在游標底下
		var off := screen_pos - get_viewport_rect().size * 0.5
		var world_pt := cam.position + off / cam.zoom
		cam.zoom = Vector2(z, z)
		cam.position = world_pt - off / cam.zoom
	_clamp_camera()


func _unhandled_input(event: InputEvent) -> void:
	hud_frame = 2   # 下一幀就更新介面
	if not started:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					handle_wheel(true, mb.ctrl_pressed, mb.position, Time.get_ticks_msec(), mb.factor)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					handle_wheel(false, mb.ctrl_pressed, mb.position, Time.get_ticks_msec(), mb.factor)
			MOUSE_BUTTON_MIDDLE:
				panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					press_left(mouse_cell(), mouse_pos())
				elif gesture_mask == MOUSE_BUTTON_MASK_LEFT:
					end_gesture()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					press_right(mouse_cell(), mouse_pos())
				elif gesture_mask == MOUSE_BUTTON_MASK_RIGHT:
					end_gesture()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		pan_moved(mm.relative, mm.button_mask)
		pointer_moved(mouse_cell(), mm.button_mask, mouse_pos())
	elif event is InputEventKey and event.pressed and not event.echo:
		_on_key((event as InputEventKey).keycode, (event as InputEventKey).shift_pressed)


func _on_key(k: Key, shift: bool) -> void:
	if k >= KEY_1 and k <= KEY_9:
		hud.select_by_number(int(k - KEY_0))   # 目前打開的分類裡的第 N 個建築
		return
	match k:
		KEY_R:
			rotate_selection(-1 if shift else 1)
		KEY_TAB:
			hud.cycle_category(-1 if shift else 1)
		KEY_Q, KEY_ESCAPE:
			cancel()
		KEY_X:
			select("demolish")
		KEY_SPACE, KEY_P:
			toggle_pause()
		KEY_F:
			toggle_speed()
		KEY_N:
			world.start_next_wave()
		KEY_G:
			show_flow = not show_flow
		KEY_H, KEY_F1:
			hud.toggle_help()
		KEY_I:
			hud.toggle_menu()


func toggle_pause() -> void:
	paused = not paused


func toggle_speed() -> void:
	speed_mult = 2 if speed_mult == 1 else 1


## 滑鼠所指位置的說明文字（給 HUD）。
func hover_text() -> String:
	if not world.in_bounds(hover):
		return ""
	var b := world.building_at(hover)
	if b != null:
		var d: Dictionary = defs.buildings[b.type]
		if b.team != World.TEAM_PLAYER:
			return "Enemy %s  HP %d/%d  — Enemy building: you cannot build on, demolish, replace or feed it" % [d.name, ceili(b.hp), int(b.max_hp)]
		if b.site:   # 施工中：只顯示進度和耐久
			var pct := roundi(100.0 * (1.0 - b.build_left / b.build_total))
			var wait := "  (fly the drone closer)" if not world.in_build_range(b.pos) else ("" if b == world.building_site else "  (queued)")
			return "%s  Under construction %d%%%s  HP %d/%d" % [d.name, pct, wait, ceili(b.hp), int(b.max_hp)]
		var s := "%s  HP %d/%d" % [d.name, ceili(b.hp), int(b.max_hp)]
		match b.type:
			"turret", "cannon":
				s += "  Ammo %d" % b.ammo
			"smelter":
				s += "  Copper %d  Coal %d  Output %d" % [b.inv.get("copper", 0), b.inv.get("coal", 0), b.out.size()]
			"drill":
				var item: String = World.ORE_ITEM.get(world.get_terrain(b.pos), "")
				s += "  Mining %s" % (defs.items[item].name if item != "" else "nothing")
			"conveyor":
				s += "  Items %d" % b.items.size()
			"junction":
				var n := 0
				for lane in b.lanes:
					n += lane.size()
				s += "  Items %d" % n
			"pump":
				s += "  Output %d water/s" % int(d.rate)
			"pipe":
				s += "  Water %.1f/%d" % [b.water, int(d.capacity)]
			"tank":
				s += "  Water %d/%d" % [int(b.water), int(d.capacity)]
			"generator":
				s += "  Coal %d%s" % [b.inv.get("coal", 0), "  Burning" if b.burning else ""]
			"container":
				var stored: Array = []
				for item in defs.items:
					stored.append("%s %d/%d" % [defs.items[item].name, b.inv.get(item, 0), int(d.capacity)])
				s += "  " + ", ".join(stored)
			"unloader":
				s += "  Unloads %s (click to change)" % unloader_item_name(b.unload_item)
			"power_node":
				s += "  Links %d/%d" % [b.links.size(), int(d.max_links)]
			_ when d.has("unit"):   # 兵工廠（任何寫了 unit 的建築）
				var unit_def: Dictionary = defs.units[d.unit]
				var stock: Array = []
				for item in unit_def.cost:
					stock.append("%s %d/%d" % [defs.items[item].name, b.inv.get(item, 0), int(unit_def.cost[item])])
				s += "  Builds %s  Stock %s  %s  Units %d/%d" % [unit_def.name, ", ".join(stock), world.factory_status(b), world.units.size(), world.unit_cap]
		world.sync_power()
		if world.is_power(b) and b.grid >= 0 and b.grid < world.grids.size():   # 電網：發電 / 用電（滿足率）
			var g: Dictionary = world.grids[b.grid]
			s += "  Power %.1f / %.1f" % [g.prod, g.use] + (" (%d%%)" % roundi(g.sat * 100.0) if g.use > 0.0 else "")
		if d.has("water_use"):
			# 有幫浦的關卡一律顯示（沒水時 0.0 最需要看到）；沒有水的關卡不顯示
			if b.water > 0.0 or b.boost > 0.0 or Defs.buildable_types(defs, world.level).has("pump"):
				s += "  Water %.1f/%d" % [b.water, int(d.water_tank)]
			if b.boost > 0.0:
				s += "  Boosted (water)"
		return s + "  — " + d.desc
	for u in world.units:   # 我方兵種（站在這一格的）
		if Vector2i(floori(u.pos.x), floori(u.pos.y)) == hover:
			if u.waiting:   # 集結中：湊滿一隊（或等太久）才出發
				return "%s  HP %d/%d  — Gathering (%d/%d): the group leaves together for the enemy base" % [defs.units[u.type].name, ceili(u.hp), int(u.max_hp), world.waiting_units(), world.unit_group]
			return "%s  HP %d/%d  — Your unit: it walks to the enemy base and attacks on its own" % [defs.units[u.type].name, ceili(u.hp), int(u.max_hp)]
	var t := world.get_terrain(hover)
	if world.in_spawn_zone(Vector2(hover) + Vector2(0.5, 0.5)):   # 出生區優先說明（礦脈、水在這裡也不能蓋）
		var what: String = {World.T_ROCK: "Rock", World.T_COPPER: "Copper ore", World.T_COAL: "Coal ore", World.T_WATER: "Water"}.get(t, "")
		return ("%s in an enemy spawn zone" % what if what != "" else "Enemy spawn zone") + ": nothing can be built here, and the drone cannot enter"
	if t == World.T_ROCK:
		return "Rock: you cannot build here, and enemies cannot pass"
	if t == World.T_COPPER:
		return "Copper ore: place a drill to mine it"
	if t == World.T_COAL:
		return "Coal ore: place a drill to mine it"
	if t == World.T_WATER:
		return "Water: only a pump can be built here, and enemies cannot cross"
	return ""


# ---------------------------------------------------------------- 繪圖

func _draw() -> void:
	if world == null:
		return
	_active_site = world.building_site
	var view := _visible_cells()
	if show_flow:
		_draw_flow(view)
	var px := Rect2(Vector2(view.position) * TS, Vector2(view.size) * TS).grow(TS)   # 畫面範圍（像素）
	for s in world.spawns:
		var pulse := 0.5 + 0.5 * sin(world.time * 4.0)
		var sc := (Vector2(s) + Vector2(0.5, 0.5)) * TS
		if world.spawn_radius > 0.0 and px.grow(world.spawn_radius * TS).has_point(sc):
			_draw_spawn_zone(sc, world.spawn_radius * TS)
		if not px.has_point(sc):
			continue
		draw_circle(sc, TS * (0.9 + pulse * 0.15), Color(1, 0.25, 0.25, 0.12))
		draw_arc(sc, TS * 0.9, 0, TAU, 32, Color(1, 0.3, 0.3, 0.7), 2.0)
	var visible: Array = []
	for b in world.buildings.values():
		if px.intersects(Rect2(Vector2(b.pos) * TS, Vector2(b.size, b.size) * TS)):
			_draw_building(b)
			visible.append(b)
	_draw_power_links(px)
	# 貨物最後畫：停在格線上的物品不會被後蓋的鄰格建築蓋住（和建造順序無關）
	for b in visible:
		_draw_cargo(b)
	for e in world.enemies:
		if px.has_point(e.pos * TS):
			_draw_enemy(e)
	for u in world.units:
		if px.has_point(u.pos * TS):
			_draw_unit(u)
	_draw_projectile(px)
	_draw_effects(px)
	_draw_ghost()
	_draw_drone()
	draw_rect(Rect2(Vector2.ZERO, Vector2(world.w, world.h) * TS), Color(1, 1, 1, 0.25), false, 2.0)
	_draw_offscreen_markers()


## 畫面外的敵人和出生點：在畫面邊緣畫指向它們的箭頭（避開上方資源列和右下角建造選單）。
## 回傳 [{pos: 螢幕座標, dir: 指向, kind: "enemy" / "spawn", count: 合併的敵人數}]。
func offscreen_markers() -> Array:
	var vp := get_viewport_rect().size
	var z := cam.zoom.x
	var screen := Rect2(Vector2.ZERO, vp)
	var edge := Rect2(Vector2(MARKER_INSET.x, MARKER_TOP), vp - Vector2(MARKER_INSET.x * 2.0, MARKER_TOP + MARKER_INSET.y))
	var center := vp * 0.5
	if not edge.has_point(center):   # 視窗小到放不下箭頭
		return []
	var menu := Rect2()
	if hud != null and hud.menu_panel != null and hud.menu_panel.is_visible_in_tree():
		menu = hud.menu_panel.get_global_rect().grow(MARKER_CLEARANCE)
	var out: Array = []
	var buckets := {}
	var points: Array = []
	for s in world.spawns:
		points.append(["spawn", (Vector2(s) + Vector2(0.5, 0.5)) * TS])
	for e in world.enemies:
		points.append(["enemy", e.pos * TS])
	for p in points:
		var sp: Vector2 = (p[1] - cam.position) * z + vp * 0.5
		if screen.has_point(sp):
			continue
		var m := _edge_point(edge, center, sp)
		if menu.has_area() and menu.has_point(m):   # 會被建造選單蓋住：改沿著選單的上緣和左緣排
			m = menu_detour(edge, menu, m)
		var dir := (sp - m).normalized()   # 從箭頭的位置指過去（被選單推開的箭頭也指得準）
		if p[0] == "spawn":
			out.append({"pos": m, "dir": dir, "kind": "spawn", "count": 0})
			continue
		var key := Vector3i(roundi(m.x / MARKER_BUCKET), roundi(m.y / MARKER_BUCKET), posmod(roundi(dir.angle() / (PI / 12.0)), 24))   # 位置和方向都接近才合併（±180° 同一格）
		if buckets.has(key):
			buckets[key].count += 1
		else:
			buckets[key] = {"pos": m, "dir": dir, "kind": "enemy", "count": 1}
			out.append(buckets[key])
	return out


## 從 center 往 target 的射線打到 rect 邊上的那一點（center 在 rect 裡面）。
func _edge_point(rect: Rect2, center: Vector2, target: Vector2) -> Vector2:
	var d := target - center
	var t := INF
	if d.x > 0.0:
		t = minf(t, (rect.end.x - center.x) / d.x)
	elif d.x < 0.0:
		t = minf(t, (rect.position.x - center.x) / d.x)
	if d.y > 0.0:
		t = minf(t, (rect.end.y - center.y) / d.y)
	elif d.y < 0.0:
		t = minf(t, (rect.position.y - center.y) / d.y)
	return center + d * t


## 箭頭邊框 edge 上被右下角選單 menu 蓋住的那一段（右邊緣下段 + 下邊緣右段），照同樣的長度
## 搬到選單的上緣（右 → 左）和左緣（上 → 下）外面 1 像素：兩段一樣長，所以箭頭連續移動、不擠在一起、不跳。
## 選單不在右下角（不會發生的版面）時退回：放在選單上面。
func menu_detour(edge: Rect2, menu: Rect2, m: Vector2) -> Vector2:
	var corner_ok := menu.has_point(edge.end) and menu.position.x > edge.position.x and menu.position.y > edge.position.y
	if not corner_ok:
		return Vector2(m.x, menu.position.y - 1.0).clamp(edge.position, edge.end)
	var top := menu.position.y - 1.0
	var left := menu.position.x - 1.0
	# m 在 edge 上、選單裡：從右邊緣碰到選單的地方開始量
	var s := 0.0
	if absf(m.x - edge.end.x) <= absf(m.y - edge.end.y):   # 在右邊緣上
		s = m.y - top
	else:
		s = (edge.end.y - top) + (edge.end.x - m.x)
	var along_top := edge.end.x - left
	if s <= along_top:
		return Vector2(edge.end.x - s, top)
	return Vector2(left, minf(top + (s - along_top), edge.end.y))


func _draw_offscreen_markers() -> void:
	if not started:   # 標題畫面不畫
		return
	var vp := get_viewport_rect().size
	var z := cam.zoom.x
	var pulse := 0.5 + 0.5 * sin(world.time * 4.0)
	for mk in offscreen_markers():
		var c: Vector2 = cam.position + (mk.pos - vp * 0.5) / z   # 螢幕座標換回世界座標
		var d: Vector2 = mk.dir
		var n := Vector2(-d.y, d.x)
		var r := 11.0 / z
		if mk.kind == "spawn":   # 出生點：空心圈 + 小箭頭
			draw_arc(c, r, 0, TAU, 20, Color(1, 0.3, 0.3, 0.55 + 0.35 * pulse), 2.0 / z)
			draw_colored_polygon(PackedVector2Array([c + d * r * 1.9, c + d * r * 1.15 + n * r * 0.5, c + d * r * 1.15 - n * r * 0.5]), Color(1, 0.3, 0.3, 0.8))
		else:   # 敵人：實心箭頭，越多越大
			var s := r * (1.0 + 0.12 * minf(float(mk.count) - 1.0, 5.0))
			# 有凹口的箭頭（一眼看得出方向；正三角形看起來像指向別的方向）
			var arrow := PackedVector2Array([c + d * s * 1.3, c - d * s * 0.8 + n * s * 0.75, c - d * s * 0.25, c - d * s * 0.8 - n * s * 0.75])
			draw_colored_polygon(arrow, Color(1, 0.32, 0.25, 0.95))
			draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0.15, 0.02, 0.02, 0.9), 1.5 / z)


## 敵人出生區（像 Mindustry 的 drop zone）：淡紅色的圓，外圈是慢慢轉的紅色虛線。
## 幾個出生區連在一起時（第 1 關），落在別的出生區裡的那段虛線不畫，只留整片的外框。
func _draw_spawn_zone(center: Vector2, radius: float) -> void:
	draw_circle(center, radius, Color(1, 0.2, 0.2, 0.07))
	var dashes := 48
	var turn := world.time * 0.15
	for i in dashes:
		var a0 := turn + TAU * i / dashes
		var mid := center + Vector2.from_angle(a0 + TAU / dashes * 0.275) * radius
		var covered := false
		for s in world.spawns:
			var other := (Vector2(s) + Vector2(0.5, 0.5)) * TS
			covered = covered or (other.distance_to(center) > 1.0 and other.distance_to(mid) < radius - 1.0)
		if not covered:
			draw_arc(center, radius, a0, a0 + TAU / dashes * 0.55, 4, Color(1, 0.3, 0.3, 0.7), 2.0, true)


func _visible_cells() -> Rect2i:
	var half := get_viewport_rect().size * 0.5 / cam.zoom
	var tl := (cam.position - half) / TS
	var br := (cam.position + half) / TS
	var x0 := clampi(floori(tl.x) - 1, 0, world.w)
	var y0 := clampi(floori(tl.y) - 1, 0, world.h)
	var x1 := clampi(ceili(br.x) + 1, 0, world.w)
	var y1 := clampi(ceili(br.y) + 1, 0, world.h)
	return Rect2i(x0, y0, x1 - x0, y1 - y0)


func _draw_flow(view: Rect2i) -> void:
	for y in range(view.position.y, view.end.y):
		for x in range(view.position.x, view.end.x):
			var c := Vector2i(x, y)
			var v := world.flow_at(c)
			if v >= World.INF or v == 0.0:
				continue
			var best := c
			for dir in World.DIRS:
				if world.flow_at(c + dir) < world.flow_at(best):
					best = c + dir
			var p := (Vector2(c) + Vector2(0.5, 0.5)) * TS
			var q := p + Vector2(best - c) * TS * 0.32
			draw_line(p, q, Color(0.4, 0.9, 1.0, 0.45), 1.5)
			draw_circle(q, 2.0, Color(0.4, 0.9, 1.0, 0.6))


func _draw_arrow(center: Vector2, dir: Vector2, size: float, color: Color, width: float = 2.0) -> void:
	var perp := Vector2(-dir.y, dir.x)
	draw_polyline(PackedVector2Array([
		center - dir * size * 0.5 + perp * size * 0.6,
		center + dir * size * 0.5,
		center - dir * size * 0.5 - perp * size * 0.6,
	]), color, width)


const FIRE_FLASH_TIME := 0.12   ## 開火閃光／後座力持續秒數


## 輸送帶：直的或轉角（轉角畫成四分之一圓，物品沿弧線移動）。只影響畫面。
## 貼圖朝上畫；轉角貼圖是「從左邊進、往上出」，右轉時左右翻過來。紋路照 Layout.BELT_FPS 動。
func _draw_conveyor(b: World.Building, _r: Rect2, c: Vector2) -> void:
	var dir := Vector2(World.DIRS[b.rot])
	var shape := world.conveyor_shape(b)
	var frame := int(world.time * Layout.BELT_FPS) % Layout.BELT_FRAMES
	var tex: Texture2D = CONVEYOR if shape == "straight" else CONVEYOR_CORNER
	var cell := tex.get_height()
	draw_set_transform_matrix(belt_transform(shape, dir, c))
	draw_texture_rect_region(tex, Rect2(-TS * 0.5, -TS * 0.5, TS, TS), Rect2(frame * cell, 0, cell, cell).grow(-0.5))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## 輸送帶貼圖（朝上；轉角是「從左邊進、往上出」）畫到格子上的轉換：先在貼圖裡左右翻（右轉），再轉向 dir，再移到 c。
## （draw_set_transform 的縮放是在旋轉之後套用，朝東、朝西的右轉會翻錯邊，所以自己組矩陣。）
static func belt_transform(shape: String, dir: Vector2, c: Vector2) -> Transform2D:
	return Transform2D(Vector2.UP.angle_to(dir), Vector2(-1.0 if shape == "right" else 1.0, 1.0), 0.0, c)


## 輸送帶和交叉器上的貨物（在所有建築之後畫）。
func _draw_cargo(b: World.Building) -> void:
	var c := (Vector2(b.pos) + Vector2(0.5, 0.5)) * TS
	if b.type == "conveyor":
		for it in b.items:
			_draw_belt_item(item_point(b.rot, it, c), it.item)
	elif b.type == "junction":
		var wait := float(world.junction_ticks())
		var spacing := 1.0 / maxf(float(defs.buildings.junction.capacity), 1.0)
		for lane in 4:
			var d := Vector2(World.DIRS[lane])
			var queue: Array = b.lanes[lane]
			# 從隊尾畫到隊首（隊首蓋在最上面）；排隊的物品依容量平均往後錯開，都畫在入口到出口之間
			for i in range(queue.size() - 1, -1, -1):
				var it: Dictionary = queue[i]
				var p := minf(clampf((world.tick_no - int(it.tick)) / wait, 0.0, 1.0), 1.0 - spacing * i)
				_draw_item(c + d * TS * (p - 0.5), it.item, 12.0)


## 物品的位置（像素）：依物品自己的入口走直線或弧線；輸送帶轉向過的物品從轉向時的位置平滑接到新出口。
## 幾何在 World.item_offset()（單位：格）。
static func item_point(belt_rot: int, it: Dictionary, c: Vector2) -> Vector2:
	return c + World.item_offset(belt_rot, it) * TS


## 輸送帶上進度 p（0 = 進入，1 = 離開）的物品位置。直的從後方邊中點走到前方邊中點；
## 轉角從側邊中點沿四分之一圓走到前方邊中點，所以和相鄰輸送帶的物品位置會接得起來。
static func belt_point(shape: String, c: Vector2, dir: Vector2, p: float) -> Vector2:
	return c + World.belt_offset(shape, dir, p) * TS


func _load_item_icons() -> void:
	var atlas := RESOURCE_ATLAS.get_image()
	var cell := atlas.get_size() / 2
	for item in RESOURCE_ICON_CELLS:
		var tile := atlas.get_region(Rect2i(RESOURCE_ICON_CELLS[item] * cell, cell))
		var bounds := tile.get_used_rect()
		if not bounds.has_area():
			continue
		var sprite := tile.get_region(bounds)
		var scale := 24.0 / float(maxi(bounds.size.x, bounds.size.y))
		sprite.resize(maxi(1, roundi(bounds.size.x * scale)),
			maxi(1, roundi(bounds.size.y * scale)), Image.INTERPOLATE_LANCZOS)
		item_icons[item] = ImageTexture.create_from_image(sprite)


## Keep belt cargo legible against the rails and terrain.
func _draw_belt_item(pos: Vector2, item: String) -> void:
	if item == "ingot":
		draw_circle(pos, 13.0, Color(0.23, 0.62, 1.0, 0.08), true, -1.0, true)
		draw_circle(pos, 11.0, Color(0.27, 0.68, 1.0, 0.14), true, -1.0, true)
	var tint := Color(1.16, 1.02, 0.72) if item == "copper" else Color.WHITE
	_draw_item(pos, item, 20.0, tint)


func _draw_item(pos: Vector2, item: String, pixels: float = 16.0, tint: Color = Color.WHITE) -> void:
	var icon: Texture2D = item_icons.get(item)
	if icon == null:
		var color: Color = item_colors[item]
		draw_circle(pos, pixels * 0.375, color)
		return
	var dimensions := icon.get_size()
	var size := dimensions * (pixels / maxf(dimensions.x, dimensions.y))
	draw_texture_rect(icon, Rect2(pos - size * 0.5, size), false, tint)


## 剛開火時為 1，FIRE_FLASH_TIME 秒內降到 0（用於閃光與後座力）。
func _fire_amount(b: World.Building) -> float:
	if b.cooldown <= 0.0:
		return 0.0
	var since := float(defs.buildings[b.type].reload) - b.cooldown
	return clampf(1.0 - since / FIRE_FLASH_TIME, 0.0, 1.0)


## 彈藥條用該砲塔彈藥的顏色；沒彈藥時紅框閃爍。
func _draw_ammo(b: World.Building, r: Rect2) -> void:
	if b.site or b.team != World.TEAM_PLAYER:   # 敵方砲塔的彈藥永遠是滿的，不畫彈藥槽   # 工地還不能裝彈：不畫彈藥槽和沒彈的紅框
		return
	var ammo_def: Dictionary = defs.buildings[b.type].ammo
	var full := Rect2(r.position + Vector2(3, TS - 5), Vector2(TS - 6, 3))
	draw_rect(full, Color(0, 0, 0, 0.45))
	var frac := float(b.ammo) / float(defs.rules.max_ammo)
	if not ammo_def.is_empty():
		draw_rect(Rect2(full.position, Vector2(full.size.x * frac, full.size.y)), item_colors[ammo_def.keys()[0]])
	if b.ammo <= 0 and fmod(world.time, 1.0) < 0.5:
		draw_rect(r.grow(-1), Color("ff5555"), false, 2.0)


## 砲頭幾何在 scripts/weapon_heads.gd（tools/art_gen.gd 也用它畫砲管）。
const TURRET_BARREL_OFFSET := WeaponHeads.TURRET_BARREL_OFFSET
const TURRET_BARREL_LENGTH := WeaponHeads.TURRET_BARREL_LENGTH
const TURRET_HEAD_SIZE := WeaponHeads.TURRET_HEAD_SIZE
const TURRET_HEAD_PIVOT := WeaponHeads.TURRET_HEAD_PIVOT
const CANNON_HEAD_SIZE := WeaponHeads.CANNON_HEAD_SIZE
const CANNON_HEAD_PIVOT := WeaponHeads.CANNON_HEAD_PIVOT
const CANNON_MUZZLE := WeaponHeads.CANNON_MUZZLE


## 加農砲砲口位置（像素）。
static func cannon_muzzle(center: Vector2, aim: Vector2) -> Vector2:
	return center + aim.normalized() * CANNON_MUZZLE


## 砲頭朝上時，離轉軸 p（像素）的點在貼圖上的位置（0..1）。
static func head_uv(p: Vector2, size: float, pivot: float) -> Vector2:
	return Vector2(0.5, pivot) + p / size


## 第 shots 發（1 起算）用的砲管：0、1 輪流。還沒開火時回傳 -1。
static func turret_barrel(shots: int) -> int:
	return (shots - 1) % 2 if shots > 0 else -1


## 機槍塔 barrel 號砲管的砲口位置（像素）；aim 是瞄準方向。
static func turret_muzzle(center: Vector2, aim: Vector2, barrel: int) -> Vector2:
	var bv := aim.normalized()
	var perp := Vector2(-bv.y, bv.x)
	return center + perp * (TURRET_BARREL_OFFSET if barrel == 0 else -TURRET_BARREL_OFFSET) + bv * TURRET_BARREL_LENGTH


## 曳光線起點（像素）：機槍塔從開火那根砲管的砲口畫出，方向用開火當下的瞄準角度
## （目標剛好在塔心時也正確）；其他砲塔從塔心畫出。
static func shot_start(fx: Dictionary) -> Vector2:
	var center: Vector2 = fx.a * TS
	if fx.kind == "turret" and fx.has("barrel") and fx.has("aim"):
		return turret_muzzle(center, Vector2.from_angle(fx.aim), fx.barrel)
	return center


## Draw an upward-facing head around its bearing, independently of its base.
func _draw_weapon_head(texture: Texture2D, center: Vector2, direction: Vector2, size: float, pivot_y: float) -> void:
	draw_set_transform(center, Vector2.UP.angle_to(direction))
	draw_texture_rect(texture, Rect2(Vector2(-0.5, -pivot_y) * size, Vector2.ONE * size), false)
	draw_set_transform(Vector2.ZERO)


func _draw_turret(b: World.Building, r: Rect2, c: Vector2) -> void:
	draw_texture_rect(TURRET_BASE, r, false)
	var aim := Vector2.from_angle(b.aim)
	draw_arc(c, 12.5, 0.0, TAU, 24, Color("ed9d4d"), 1.5, true)
	_draw_weapon_head(TURRET_HEAD, c, aim, TURRET_HEAD_SIZE, TURRET_HEAD_PIVOT)
	for barrel in 2:
		var muzzle := turret_muzzle(c, aim, barrel)
		draw_line(muzzle - aim * 9.0, muzzle - aim * 2.0, Color("ffc277"), 1.0, true)
	var fire := _fire_amount(b)
	if fire > 0.0 and b.shots > 0:
		var tip := turret_muzzle(c, aim, turret_barrel(b.shots))
		draw_circle(tip + aim * 2.0, 4.0 * fire, Color(1, 0.9, 0.45, fire))
	_draw_ammo(b, r)


func _draw_cannon(b: World.Building, r: Rect2, c: Vector2) -> void:
	draw_texture_rect(CANNON_BASE, r, false)
	var aim := Vector2.from_angle(b.aim)
	var fire := _fire_amount(b)
	var center := c - aim * (3.0 * fire)
	draw_rect(r.grow(-2.5), Color("79c9ff"), false, 2.0)
	_draw_weapon_head(CANNON_HEAD, center, aim, CANNON_HEAD_SIZE, CANNON_HEAD_PIVOT)
	var muzzle := cannon_muzzle(center, aim)
	var side := aim.orthogonal() * 3.0
	draw_line(muzzle - side, muzzle + side, Color("a5e5ff"), 2.0, true)
	if fire > 0.0:
		draw_circle(center + aim * 19.0, 6.0 * fire, Color(0.65, 0.9, 1.0, fire))
	_draw_ammo(b, r)


func _draw_pump(r: Rect2, c: Vector2) -> void:
	draw_texture_rect(PUMP_BASE, r, false)
	var size := TS * Layout.PUMP_ROTOR
	draw_set_transform(c, world.time * 5.0)
	draw_texture_rect(PUMP_ROTOR, Rect2(-size * 0.5, -size * 0.5, size, size), false)
	draw_set_transform(Vector2.ZERO)


## 儲水槽：貼圖中間的觀察窗裡，水位依儲水量升降。
func _draw_tank(b: World.Building, r: Rect2) -> void:
	draw_texture_rect(TANK, r, false)
	var g: Rect2 = Layout.TANK_GLASS
	var inner := Rect2(r.position + g.position * r.size, g.size * r.size)
	var frac := clampf(b.water / float(defs.buildings.tank.capacity), 0.0, 1.0)
	if frac > 0.0:
		var water := Rect2(inner.position + Vector2(0, inner.size.y * (1.0 - frac)), Vector2(inner.size.x, inner.size.y * frac))
		draw_rect(water, Color(C_WATER_LIGHT, 0.85))
		draw_rect(Rect2(water.position, Vector2(water.size.x, minf(1.5, water.size.y))), Color(1, 1, 1, 0.6))   # 水面


## 水管：往出口的管身，加上有水管或幫浦接進來的支管；有水時管芯是藍色。
func _draw_pipe(b: World.Building, c: Vector2) -> void:
	var forward: Vector2i = World.DIRS[b.rot]
	var ends: Array[Vector2i] = [forward]
	for dir in World.DIRS:
		var nb := world.building_at(b.pos + dir)
		if dir != forward and nb != null and (nb.type == "pump" or nb.type == "tank" or (nb.type == "pipe" and nb.pos + World.DIRS[nb.rot] == b.pos)):
			ends.append(dir)
	if ends.size() == 1:
		ends.append(-forward)
	for dir in ends:   # 每個接口一段管身（貼圖朝上 = 從中心往上到邊緣）
		draw_set_transform(c, Vector2.UP.angle_to(Vector2(dir)))
		draw_texture_rect(PIPE_ARM, Rect2(-TS * 0.5, -TS * 0.5, TS, TS), false)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(PIPE_HUB, Rect2(c - Vector2(TS, TS) * 0.5, Vector2(TS, TS)), false)
	if b.water > 0.0:   # 有水：水道是藍色
		var core := TS * Layout.PIPE_CORE
		var flow := Color(C_WATER_LIGHT, 0.75)
		for dir in ends:
			draw_line(c, c + Vector2(dir) * TS * 0.5, flow, core)
		draw_circle(c, core * 0.5, flow)
	_draw_arrow(c + Vector2(forward) * 5.0, Vector2(forward), 7.0, Color.WHITE, 2.0)


func _draw_building(b: World.Building) -> void:
	var r := Rect2(Vector2(b.pos) * TS, Vector2(b.size, b.size) * TS)
	var c := r.get_center()
	match b.type:
		"conveyor":
			_draw_conveyor(b, r, c)
		"pump":
			_draw_pump(r, c)
		"pipe":
			_draw_pipe(b, c)
		"tank":
			_draw_tank(b, r)
		"drill":
			draw_texture_rect(MINER_BASE, r, false)
			var frame_size := Vector2(MINER_DRILL.get_width() / 8.0, MINER_DRILL.get_height())
			var cycle := b.progress / float(defs.buildings.drill.time)
			var frame := clampi(floori(cycle * 24.0), 0, 23) % 8
			draw_circle(c, 12.5, Color("25251b"))
			draw_arc(c, 12.7, 0.0, TAU, 24, Color("e9cc55"), 2.0, true)
			draw_texture_rect_region(MINER_DRILL, r.grow(4.0), Rect2(Vector2(frame * frame_size.x, 0), frame_size))
			if not b.out.is_empty():
				_draw_item(r.position + Vector2(TS - 7, 7), b.out[0], 12.0)
		"junction":
			_draw_junction(b, r, c)
		"router":
			_draw_router(b, r, c)
		"container":
			_draw_container(b, r)
		"unloader":
			draw_texture_rect(UNLOADER, r, false)
			var slot := r.position + Layout.UNLOADER_SLOT * r.size
			var rad := Layout.UNLOADER_SLOT_R * r.size.x
			if b.unload_item == "":   # 任何：白色，分四格
				draw_circle(slot, rad, Color(0.92, 0.94, 0.9))
				draw_line(slot - Vector2(rad, 0), slot + Vector2(rad, 0), Color(0.15, 0.16, 0.15), 1.5)
				draw_line(slot - Vector2(0, rad), slot + Vector2(0, rad), Color(0.15, 0.16, 0.15), 1.5)
			else:
				draw_circle(slot, rad, item_draw_color(b.unload_item))
		"smelter":
			draw_texture_rect(SMELTER, r, false)
			var glow := 0.35 + (0.65 * b.progress / float(defs.buildings.smelter.time))
			var wnd: Rect2 = Layout.SMELTER_WINDOW
			draw_rect(Rect2(r.position + wnd.position * r.size, wnd.size * r.size), Color(1.0, 0.45, 0.15, glow))
			if not b.out.is_empty():
				_draw_item(r.position + Vector2(TS - 7, 7), b.out[0], 12.0)
		"turret":
			_draw_turret(b, r, c)
		"cannon":
			_draw_cannon(b, r, c)
		"wall":
			draw_texture_rect(WALL_ARMOR, r, false)
		"generator":
			draw_texture_rect(GENERATOR, r, false)
			if b.burning:   # 燒煤時爐口有火光（會閃）
				var wnd: Rect2 = Layout.GENERATOR_WINDOW
				var flick := 0.55 + 0.25 * sin(world.time * 13.0 + b.pos.x)
				draw_rect(Rect2(r.position + wnd.position * r.size, wnd.size * r.size), Color(1.0, 0.5, 0.15, flick))
		"power_node":
			draw_texture_rect(POWER_NODE, r, false)
		"spark_tower":
			draw_texture_rect(SPARK_TOWER, r, false)
			if not b.site and b.cooldown <= World.TIME_EPS and world.power_satisfaction(b) > 0.0:   # 充好電：頂端的球發光
				draw_circle(r.position + Layout.SPARK_TIP * r.size, 4.5, Color(0.75, 0.95, 1.0, 0.55 + 0.3 * sin(world.time * 9.0)))
		"mender":
			draw_texture_rect(MENDER, r, false)
		"core":
			var hostile: bool = b.team != World.TEAM_PLAYER
			draw_texture_rect(CORE_FORTRESS, r, false, Color(1.0, 0.42, 0.38) if hostile else Color.WHITE)   # 敵方核心偏紅
			var bracket := Color("ff5a4d") if hostile else Color("68d6ff")
			for corner in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var anchor: Vector2 = c + corner * (r.size.x * 0.5 - 5.0)
				draw_line(anchor, anchor - Vector2(corner.x * 12.0, 0), bracket, 2.5)
				draw_line(anchor, anchor - Vector2(0, corner.y * 12.0), bracket, 2.5)
		_ when defs.buildings[b.type].has("unit"):   # 兵工廠（任何寫了 unit 的建築）
			_draw_factory(b, r, c)
	if b.team != World.TEAM_PLAYER:
		_draw_enemy_mark(b, r)
	if b.boost > 0.0:
		# 加速中的水滴標記（供水不足、水剛好被用完時也會顯示）
		var drop := r.position + Vector2(7, 8)
		draw_colored_polygon(PackedVector2Array([drop + Vector2(0, -6), drop + Vector2(3.5, 0), drop + Vector2(-3.5, 0)]), C_WATER_LIGHT)
		draw_circle(drop + Vector2(0, 1), 3.8, C_WATER_LIGHT)
	if b.site:
		# 施工中：蓋上一層暗色、虛線外框，底下一條施工進度；無人機正在蓋的那個外框比較亮
		draw_rect(r, Color(0.04, 0.07, 0.11, 0.6))
		var active := b == _active_site
		var edge := Color(0.41, 0.84, 1.0, 0.95 if active else 0.45)
		_draw_dashed_rect(r.grow(-1.5), edge, 1.5)
		var done := 1.0 - b.build_left / b.build_total
		var bar := Rect2(r.position + Vector2(3, r.size.y - 6), Vector2(r.size.x - 6, 3))
		draw_rect(bar, Color(0, 0, 0, 0.7))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * done, bar.size.y)), Color("68d6ff"))
	if not b.site and defs.buildings[b.type].has("power_use"):   # 電不夠：黃色閃電；沒電：紅色閃電
		var sat := world.power_satisfaction(b)
		if sat < 0.999:
			_draw_bolt(r.position + Vector2(r.size.x - 8, 9), Color(1, 0.3, 0.25) if sat <= 0.0 else C_POWER)
	if b.hp < b.max_hp and not b.site:
		var w := r.size.x - 4
		draw_rect(Rect2(r.position + Vector2(2, -5), Vector2(w, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position + Vector2(2, -5), Vector2(w * b.hp / b.max_hp, 3)), Color("6bff8a"))


## 畫在深色底上的物品顏色：太暗的（煤）調亮，不然在存量表和卸貨器的圓槽裡看不見。
func item_draw_color(item: String) -> Color:
	var col := Color(defs.items[item].color)
	return col.lightened(0.45) if col.get_luminance() < 0.3 else col


## 卸貨器選的物品名稱（"" = 任何）。
func unloader_item_name(item: String) -> String:
	return "Any" if item == "" else String(defs.items[item].name)


## 倉庫：貼圖加存量表（每種物品一條，長度 = 存量 / 容量，物品的顏色）。
func _draw_container(b: World.Building, r: Rect2) -> void:
	draw_texture_rect(CONTAINER, r, false)
	if b.site:
		return
	var g := Rect2(r.position + Layout.CONTAINER_GAUGE.position * r.size, Layout.CONTAINER_GAUGE.size * r.size)
	var cap := float(defs.buildings.container.capacity)
	var kinds: Array = defs.items.keys()
	var row_h := g.size.y / kinds.size()
	for i in kinds.size():
		var fill := clampf(float(b.inv.get(kinds[i], 0)) / cap, 0.0, 1.0)
		if fill > 0.0:
			draw_rect(Rect2(g.position + Vector2(0, row_h * i + 0.5), Vector2(g.size.x * fill, maxf(row_h - 1.0, 1.0))), item_draw_color(kinds[i]))


## 兵種的貼圖：重型一張，其他（輕型、自訂的兵種）用輕型那張。
static func unit_texture(unit_type: String) -> Texture2D:
	return UNIT_HEAVY if unit_type == "heavy" else UNIT_LIGHT


## 兵工廠：貼圖（生產重型的用重型兵工廠那張），組裝坑裡畫生產中兵種的全息影像（隨進度變大、變亮）和進度條；
## 材料不夠、到上限或沒有空格時右上角一個燈號（黃：等材料，紅：卡住）。
func _draw_factory(b: World.Building, r: Rect2, _c: Vector2) -> void:
	var unit_type: String = defs.buildings[b.type].unit
	var unit_def: Dictionary = defs.units[unit_type]
	var col := Color(unit_def.color)
	draw_texture_rect(HEAVY_FACTORY if unit_type == "heavy" else FACTORY, r, false)
	if b.site:   # 工地：只畫外觀
		return
	var bay := Rect2(r.position + Layout.FACTORY_BAY.position * r.size, Layout.FACTORY_BAY.size * r.size)
	var frac := clampf(b.progress / float(unit_def.build_time), 0.0, 1.0)
	var status := world.factory_status(b)
	var active := status == "Building"
	if frac > 0.0:
		var side := bay.size.x * (0.5 + 0.45 * frac)
		var tint := Color(col, 0.3 + 0.6 * frac) if active else Color(0.6, 0.6, 0.6, 0.45)
		draw_texture_rect(unit_texture(unit_type), Rect2(bay.get_center() - Vector2(side, side) * 0.5, Vector2(side, side)), false, tint)
	var bar := Rect2(bay.position + Vector2(1.5, bay.size.y - 3.5), Vector2(bay.size.x - 3.0, 2.5))
	draw_rect(bar, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), col)
	if not active:
		draw_circle(r.position + Vector2(r.size.x - 7, 7), 3.5, Color("ff5a4d") if status != "Waiting for resources" else Color("e0b040"))


## 兵種：貼圖朝 heading 轉（貼圖朝上，heading 的算法同 Enemy），底下一個影子；開火時砲口一閃，受傷時頭上一條 HP。
func _draw_unit(u: World.Unit) -> void:
	var p := u.pos * TS
	var side := u.radius * 2.0 * Layout.UNIT_SPRITE * TS
	var col := Color(defs.units[u.type].color)
	draw_circle(p + Vector2(2, 3), side * 0.32, Color(0, 0, 0, 0.25))
	draw_set_transform_matrix(Transform2D(u.heading, p))
	draw_texture_rect(unit_texture(u.type), Rect2(-side * 0.5, -side * 0.5, side, side), false)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if u.flash > 0.0:
		var dir := Vector2.UP.rotated(u.heading)
		draw_circle(p + dir * side * 0.52, side * (0.08 + 0.6 * u.flash), Color(1, 1, 0.8, u.flash / 0.12))
	if u.hp < u.max_hp:
		var bar_w := side * 0.8
		var top := p + Vector2(-bar_w * 0.5, -side * 0.5 - 5)
		draw_rect(Rect2(top, Vector2(bar_w, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(top, Vector2(bar_w * u.hp / u.max_hp, 3)), col)


## 敵方建築：壓暗加紅色外框（敵方核心的外框更粗），一眼就看得出是誰的。
func _draw_enemy_mark(b: World.Building, r: Rect2) -> void:
	if b.type != "core":
		draw_rect(r, Color(0.3, 0.0, 0.03, 0.4))
	draw_rect(r.grow(-1.0), Color(1.0, 0.25, 0.25, 0.95), false, 3.0 if b.type == "core" else 2.0)


## 虛線方框（施工中的建築）。
func _draw_dashed_rect(r: Rect2, color: Color, width: float) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n := 6
		for k in n:
			if k % 2 == 0:
				draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), color, width)


## 分流器：中間一個圓形轉盤，四個箭頭從轉盤往外指（把貨輪流分到其他方向）；轉盤中央是待送的物品。
func _draw_router(b: World.Building, r: Rect2, c: Vector2) -> void:
	draw_texture_rect(ROUTER, r, false)
	if not b.out.is_empty():
		_draw_item(c, b.out[0], 11.0)


## 交叉器：直的輸送帶像天橋一樣架在橫的上面，四角是琥珀色的角框（貼圖）。通道裡的物品在 _draw_cargo() 畫。
func _draw_junction(_b: World.Building, r: Rect2, _c: Vector2) -> void:
	draw_texture_rect(JUNCTION, r, false)


## 建造無人機：機身、四個旋翼；選了建築或拆除工具時畫出建造範圍。
func _draw_drone() -> void:
	if not world.has_drone or not started:
		return
	var p := world.drone_pos * TS
	if _active_site != null:   # 施工光束：無人機 → 正在蓋的工地
		var target := _active_site.center() * TS
		var flicker := 0.55 + 0.25 * sin(world.time * 20.0)
		draw_line(p, target, Color(0.41, 0.84, 1.0, flicker), 2.0, true)
		draw_circle(target, 3.0, Color(0.85, 0.97, 1.0, flicker))
	if selected != "":
		draw_arc(p, world.drone_range * TS, 0.0, TAU, 96, Color(0.41, 0.84, 1.0, 0.55), 2.0, true)
		draw_circle(p, world.drone_range * TS, Color(0.41, 0.84, 1.0, 0.05))
	var bob := sin(world.time * 3.0) * 1.5
	p += Vector2(0, bob)
	var size := Layout.DRONE_SIZE
	draw_circle(p + Vector2(3, 6 - bob), size * 0.32, Color(0, 0, 0, 0.25))   # 影子
	draw_texture_rect(DRONE, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), false)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:   # 旋翼（在貼圖的護圈裡轉）
		var hub: Vector2 = p + corner * size * Layout.DRONE_ROTOR
		var spin := world.time * 30.0 + corner.x * 1.3 + corner.y * 0.7
		var blade := Vector2.from_angle(spin) * size * 0.15
		draw_line(hub - blade, hub + blade, Color(0.85, 0.9, 1.0, 0.75), 1.5)


func _draw_enemy(e: World.Enemy) -> void:
	var p := e.pos * TS
	var rad := e.radius * TS
	var since_shot := World.since_shot(e)
	var spitting := since_shot < World.SHOT_POSE_TIME
	var facing := World.facing(e)   # 攻擊時面向目標，即使同一步還在往前走
	if e.type == "crawler":
		var frame := floori(e.distance_walked * 8.0) % 8
		var sprite_size := Vector2.ONE * rad * 2.5
		var stretch := Vector2.ONE
		if spitting:
			var recoil := sin(PI * since_shot / World.SHOT_POSE_TIME)
			stretch = Vector2(1.0 + 0.12 * recoil, 1.0 - 0.18 * recoil)
		draw_set_transform(p, facing, stretch)
		draw_texture_rect_region(CRAWLER_WALK, Rect2(-sprite_size * 0.5, sprite_size),
			Rect2(frame * 64, 0, 64, 64))
		draw_set_transform(Vector2.ZERO)
	elif e.type == "brute":
		var row := 3
		var frame := floori(e.animation_time * 4.0) % 4
		if spitting:
			row = 1
			frame = 0 if since_shot < 0.12 else 3
		elif e.is_moving:
			row = 0
			frame = floori(e.distance_walked * 8.0) % 4
		_draw_flower(p, rad, facing, row, frame)
	else:
		var col: Color = enemy_colors[e.type]
		draw_circle(p, rad, col)
		draw_arc(p, rad, 0, TAU, 20, col.darkened(0.5), 2.0)
		draw_circle(p + Vector2(rad * 0.35, -rad * 0.2), rad * 0.18, Color(1, 1, 0.8))
	if spitting:
		var big := e.type == "brute"
		var direction := Vector2.UP.rotated(facing)
		var fade := 1.0 - since_shot / World.SHOT_POSE_TIME
		var mouth := p + direction * rad * (0.35 if big else 0.85)
		var color := BRUTE_ACID if big else CRAWLER_SLIME
		draw_circle(mouth, rad * (0.18 + 0.22 * fade), Color(color, fade))
		draw_circle(mouth + direction * rad * 0.4, maxf(1.0, rad * 0.16), Color(color.lightened(0.55), fade))
	if e.hp < e.max_hp:
		draw_rect(Rect2(p + Vector2(-rad, -rad - 6), Vector2(rad * 2, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(p + Vector2(-rad, -rad - 6), Vector2(rad * 2 * e.hp / e.max_hp, 3)), Color("ff6b6b"))


func _draw_flower(p: Vector2, rad: float, heading: float, row: int, frame: int) -> void:
	var cell := Vector2(BRUTE_FLOWER.get_size()) / 4.0
	var size := Vector2.ONE * rad * 3.4
	draw_set_transform(p, heading)
	draw_texture_rect_region(BRUTE_FLOWER, Rect2(-size * 0.5, size),
		Rect2(Vector2(frame, row) * cell, cell), Color.WHITE, false, true)
	draw_set_transform(Vector2.ZERO)


## 特效有沒有一部分在畫面上（電弧看經過的每一點，修理圈和爆炸看半徑）。
func _effect_visible(fx: Dictionary, px: Rect2) -> bool:
	match fx.type:
		"shot":
			return px.intersects(Rect2((fx.a * TS).min(fx.b * TS), (fx.a * TS - fx.b * TS).abs()).grow(4.0))
		"arc":
			var box := Rect2(fx.points[0] * TS, Vector2.ZERO)
			for p in fx.points:
				box = box.expand(p * TS)
			return px.intersects(box.grow(8.0))
		"mend", "splash":
			return px.grow(float(fx.r) * TS).has_point(fx.a * TS)
	return px.has_point(fx.a * TS)


## 電力連線：兩棟建築中心之間一條發光的線（每條線只畫一次；線段經過畫面就畫，兩端都在畫面外也一樣）。工地的線比較暗。
func _draw_power_links(px: Rect2) -> void:
	for b in world.buildings.values():
		for id in b.links:
			var o = world.buildings.get(id)
			if o == null or id <= b.id:
				continue
			var a: Vector2 = b.center() * TS
			var z: Vector2 = o.center() * TS
			if not px.intersects(Rect2(a.min(z), (a - z).abs()).grow(4.0)):
				continue
			var dim := 0.4 if b.site or o.site else 1.0
			draw_line(a, z, Color(C_POWER, 0.28 * dim), 4.0)
			draw_line(a, z, Color(1.0, 0.93, 0.7, 0.75 * dim), 1.5)
			for p: Vector2 in [a, z]:
				draw_circle(p, 3.0, Color(C_POWER, 0.8 * dim))


## 小閃電（電力不足標記）。
func _draw_bolt(p: Vector2, col: Color) -> void:
	var pts := PackedVector2Array([p + Vector2(1, -6), p + Vector2(-4, 1), p + Vector2(0, 1), p + Vector2(-2, 7), p + Vector2(4, -1), p + Vector2(0, -1)])
	draw_colored_polygon(pts, Color(0, 0, 0, 0.6))
	draw_colored_polygon(PackedVector2Array(Array(pts).map(func(q): return p + (q - p) * 0.8)), col)


## 電弧：在每兩個點之間畫一條抖動的折線（每幀換一個形狀），外面一層淡藍的光。
func _draw_arc_fx(points: Array, alpha: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + int(world.time * 30.0)
	for i in points.size() - 1:
		var a: Vector2 = points[i] * TS
		var z: Vector2 = points[i + 1] * TS
		var n := (z - a).orthogonal().normalized()
		var line := PackedVector2Array([a])
		for k in range(1, 6):
			line.append(a.lerp(z, k / 6.0) + n * rng.randf_range(-5.0, 5.0))
		line.append(z)
		draw_polyline(line, Color(0.5, 0.85, 1.0, 0.35 * alpha), 5.0)
		draw_polyline(line, Color(0.9, 0.98, 1.0, alpha), 1.8)


func _draw_effects(px: Rect2) -> void:
	for fx in world.effects:
		if not _effect_visible(fx, px):
			continue
		var a: float = clampf(fx.t / fx.max, 0.0, 1.0)
		match fx.type:
			"shot":
				var col := Color(1, 0.9, 0.4, a) if fx.kind == "turret" else Color(0.6, 0.9, 1, a)
				draw_line(shot_start(fx), fx.b * TS, col, 2.0 if fx.kind == "turret" else 4.0)
			"splash":
				draw_circle(fx.a * TS, fx.r * TS * (1.2 - a * 0.2), Color(0.6, 0.9, 1, a * 0.35))
			"boom":
				draw_arc(fx.a * TS, TS * (0.2 + (1.0 - a) * 0.6), 0, TAU, 20, Color(1, 0.6, 0.3, a), 3.0)
			"flower_death":
				_draw_flower(fx.a * TS, fx.radius * TS, fx.heading, 2, mini(3, floori((1.0 - a) * 4.0)))
			"unit_hit":   # 我方兵種或敵方砲塔的子彈命中：一小圈亮光
				draw_circle(fx.a * TS, TS * (0.08 + (1.0 - a) * 0.2), Color(1.0, 1.0, 0.8, a * 0.7))
			"slime_hit", "acid_hit":
				_draw_slime_impact(fx.a * TS, 1.0 - a, fx.type == "acid_hit")
			"arc":
				_draw_arc_fx(fx.points, a, fx.seed)
			"mend":   # 修理：綠色的圈往外擴散
				draw_arc(fx.a * TS, fx.r * TS * (1.0 - a * 0.85), 0, TAU, 40, Color(0.5, 1.0, 0.65, a * (0.8 if fx.healed else 0.35)), 2.0, true)


func _draw_slime_impact(center: Vector2, progress: float, acid: bool) -> void:
	var color := BRUTE_ACID if acid else CRAWLER_SLIME
	var spread := minf(progress * 4.0, 1.0)
	var puddle_alpha := 1.0 - smoothstep(0.25, 0.85, progress)
	var radius := (8.0 if acid else 4.0) * lerpf(0.4, 1.0, spread)
	draw_circle(center, radius, Color(color.darkened(0.45), 0.68 * puddle_alpha))
	draw_arc(center, radius, 0.0, TAU, 20, Color(color, puddle_alpha), 1.5)
	for i in range(6):
		var direction := Vector2.from_angle(TAU * float(i) / 6.0)
		var drop := center + direction * radius * (1.0 + spread * (0.45 + 0.22 * (i % 3)))
		draw_circle(drop, 2.0 * (1.0 - spread) + 0.5, Color(color.lightened(0.35), puddle_alpha))
	if acid:
		var vapor := smoothstep(0.18, 0.42, progress) * (1.0 - smoothstep(0.52, 1.0, progress))
		for i in range(4):
			var drift := Vector2(float(i) * 4.0 - 6.0, -3.0 - 13.0 * progress + 2.0 * (i % 2))
			draw_circle(center + drift, 2.0 + 5.0 * progress, Color(color.lightened(0.5), vapor * 0.6))


func _draw_ghost() -> void:
	if not started or selected == "" or not world.in_bounds(hover):
		return
	var r := Rect2(Vector2(hover) * TS, Vector2(TS, TS))
	var c := r.get_center()
	if selected == "demolish":
		var cross := Color(1, 0.3, 0.3, 0.8)
		draw_rect(r, Color(1, 0.2, 0.2, 0.2))
		draw_line(r.position + Vector2(6, 6), r.end - Vector2(6, 6), cross, 3.0)
		draw_line(Vector2(r.end.x - 6, r.position.y + 6), Vector2(r.position.x + 6, r.end.y - 6), cross, 3.0)
		return
	var existing := world.building_at(hover)
	var ok := world.can_place(selected, hover) == "" or (ROTATABLE_TYPES.has(selected) and existing != null and existing.type == selected \
			and world.state == "playing" and world.in_build_range(hover))
	var col := Color(0.3, 1, 0.5, 0.35) if ok else Color(1, 0.3, 0.3, 0.35)
	draw_rect(r, col)
	draw_rect(r, Color(col, 0.9), false, 2.0)
	if ROTATABLE_TYPES.has(selected):
		_draw_arrow(c, Vector2(World.DIRS[rot]), 12.0, Color(1, 1, 1, 0.9), 3.0)
	var d: Dictionary = defs.buildings[selected]
	if d.has("range"):
		draw_arc(c, float(d.range) * TS, 0, TAU, 64, Color(1, 1, 1, 0.35), 1.5)
	elif d.has("laser_range"):   # 電力節點：放下時會自動接線的範圍
		draw_arc(c, float(d.laser_range) * TS, 0, TAU, 64, Color(C_POWER, 0.5), 1.5)
func _draw_projectile(px: Rect2) -> void:
	for projectile in world.projectiles:
		if not px.has_point(projectile.pos * TS):   # 畫面外的子彈不畫
			continue
		var head: Vector2 = projectile.pos * TS
		var team: String = projectile.get("team", "")
		if team != "":   # 我方兵種（青）和敵方砲塔（紅橘）的子彈：細長的亮點，朝目標飛
			var aim = projectile.get("target")
			var goal: Vector2 = aim.pos if aim != null else (world.buildings[projectile.tid].center() if world.buildings.has(projectile.tid) else projectile.pos)
			var way := head.direction_to(goal * TS)
			var heavy: bool = projectile.kind == "cannon" or projectile.kind == "unit_heavy"
			var bullet := Color("7ff5ff") if team == World.TEAM_PLAYER else Color("ff7a4a")
			draw_line(head - way * (10.0 if heavy else 6.0), head, Color(bullet, 0.6), 3.0 if heavy else 2.0)
			draw_circle(head, 3.5 if heavy else 2.4, bullet.lightened(0.3))
			continue
		var target: World.Building = world.buildings.get(projectile.tid)
		var direction := Vector2.UP
		if target != null:
			direction = head.direction_to(target.center() * TS)
		var acid: bool = projectile.kind == "brute"
		var color := BRUTE_ACID if acid else CRAWLER_SLIME
		var radius := 4.6 if acid else 2.8
		var tail := head - direction * radius * 2.7
		draw_line(tail, head, Color(color, 0.5), radius)
		draw_circle(tail, radius * 0.38, Color(color, 0.76))
		draw_circle(head, radius, color.darkened(0.35))
		draw_circle(head + direction * radius * 0.26, radius * 0.68, color)
		draw_circle(head + direction * radius * 0.5, radius * 0.25, color.lightened(0.55))
