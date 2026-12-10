extends RefCounted
## 純模擬層：格子地圖、建築、物流、敵人、波次。
## 不依賴任何節點或畫面，可以在 headless 自動測試中直接呼叫 step()。
## 座標單位是「格」：格子 (x, y) 的中心點是 Vector2(x + 0.5, y + 0.5)。

const Defs = preload("res://scripts/defs.gd")
const DEFAULT_W := 48
const DEFAULT_H := 32
const DEFAULT_SEED := 20261121

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const T_GROUND := 0
const T_ROCK := 1
const T_COPPER := 2
const T_COAL := 3
const T_WATER := 4               ## 只有幫浦能蓋在上面；敵人無法通過
const WAYPOINT_RADIUS := 2.0     ## 敵人離路線點這麼近就算走到了
const BOOST_GLOW := 0.25         ## 用過水之後，加速標記多留幾秒（供水不足時也看得到）
const WALL_CLEARANCE := 2.0      ## 關卡畫的牆周圍不放隨機岩石的距離（格）
const WATER_EPS := 1.0e-6
const LOGISTICS_TYPES := ["conveyor", "drill", "smelter", "router"]
const ORE_ITEM := {T_COPPER: "copper", T_COAL: "coal"}

const TICK := 1.0 / 30.0          ## 固定模擬步長（秒）
const CONVEYOR_SPACING := 0.34    ## 同一條輸送帶上物品的最小間距（格）
const CONVEYOR_CAP := 3           ## 每格輸送帶最多物品數
const BUFFER_CAP := 10            ## 建築內部緩衝上限
## 尋路成本（像 Mindustry：建築不是牆壁，而是「可以打穿、但很貴」的格子）。
## 走一格空地成本 1；建築格另外加上 BUILDING_BASE_COST + 最大耐久 × BUILDING_HP_COST，
## 所以越硬的建築，敵人越願意繞遠路（牆 400 耐久 ≈ 多走 25 格），薄的輸送帶就直接咬穿。
const BUILDING_BASE_COST := 5.0   ## 停下來打掉一棟建築的基本成本
const BUILDING_HP_COST := 0.05    ## 每點最大耐久增加的成本
const NEAR_SOLID_COST := 1.0      ## 緊貼岩石或水的格子多加的成本，敵人不貼著地形走
const INF := 1.0e9
const TIME_EPS := 1.0e-6          ## 計時器歸零的容許誤差（0.7 秒 = 21 個 tick，浮點相減會留下極小餘數）
const ENEMY_BULLET_SPEED := 9.0   ## 敵人子彈飛行速度（格/秒）
const ENEMY_DEFAULT_RANGE := 2.0  ## 敵人攻擊射程（格），defs 可用 range 覆寫
## 射程下限：站在擋路建築旁邊那一格（含出生偏移 ±0.22）就一定打得到它，核心最大 5×5 也一樣，
## 所以敵人不必另外找射擊位置，也不會卡在打不到的地方。
const ENEMY_MIN_RANGE := 1.5
const ENEMY_DEFAULT_RELOAD := 0.8 ## 敵人射擊間隔（秒），defs 可用 reload 覆寫
const MIN_W := 16                 ## 地圖最小尺寸（小於此值會自動放大）
const MIN_H := 8
## 能從輸送帶收貨的建築（拖曳輸送帶碰到它們會自動接上）
## 礦區中心（地圖寬高的比例）。defs 的 rules.ore_layout 沒寫時沿用 v0.4.1 的位置。
const ORE_LAYOUT_V041 := {
	"copper": [[0.69, 0.28], [0.67, 0.72], [0.52, 0.53]],
	"coal": [[0.54, 0.12], [0.56, 0.85]],
}
const ACCEPTORS :=["conveyor", "core", "router", "junction", "smelter", "turret", "cannon", "generator"]


class Building:
	var id: int
	var type: String
	var pos: Vector2i      ## 左上角格子
	var size: int = 1
	var rot: int = 0       ## 0 右、1 下、2 左、3 上
	var hp: float
	var max_hp: float
	var inv: Dictionary = {}   ## 熔爐的輸入庫存 item -> 數量
	var out: Array = []        ## 等待送出的物品
	var items: Array = []      ## 輸送帶上的物品 [{item, p, from}]，p = 0..1，索引 0 在最前面；
	                           ## from = 從這格指向來源格的 DIRS 索引（只給畫面用；省略時當作從後方進來）
	var progress: float = 0.0
	var ammo: int = 0
	var cooldown: float = 0.0
	var aim: float = 0.0
	var next_out: int = 0
	var from_cell := Vector2i(-1, -1)  ## 分流器：目前物品的來源格
	var recv_tick := -1                ## 分流器：收到物品的 tick（同一 tick 不再轉送）
	var last_in_dir := 3               ## 輸送帶：上一次收貨的方向索引（匯流時輪流收貨）
	var shots := 0                     ## 砲塔：已開火次數（畫面用來讓機槍塔兩根砲管輪流）
	var denied: Dictionary = {}        ## 輸送帶：來源格 -> 最近一次被拒絕的 tick
	var boost := 0.0                   ## 耗水建築：加速標記剩餘秒數
	var water := 0.0                   ## 水管內的水量，或耗水建築水槽裡的水量
	var lanes: Array = [[], [], [], []] ## 交叉器：每個出口方向（DIRS 索引）一條通道，元素 {item, tick}（進入的 tick）
	var lane_sent := [-1, -1, -1, -1]   ## 交叉器：每條通道上一次送出物品的 tick（那個空位下一步才能用）
	var site := false                  ## 施工中（#16）：佔住格子、會被打，但完工前完全不運作
	var build_total := 0.0             ## 施工中：總共要幾秒
	var build_left := 0.0              ## 施工中：還要幾秒
	var links: Array[int] = []         ## 電力（#17）：連到的電力建築 id（兩邊都記）
	var grid := -1                     ## 電力：所在電網的索引（grids）；不是電力建築或還沒算是 -1
	var fuel := 0.0                    ## 發電機：目前這塊煤還能燒幾秒
	var burning := false               ## 發電機：這一步有沒有在發電

	func center() -> Vector2:
		return Vector2(pos) + Vector2(size, size) * 0.5


class Enemy:
	var heading := 0.0
	var shot_heading := 0.0   ## 最近一次開火的方向（攻擊動畫用；移動不會改它）
	var shot_at := -1.0e9     ## 最近一次開火時的 animation_time
	var animation_time := 0.0
	var is_moving := false
	var distance_walked := 0.0
	var id: int
	var type: String
	var pos: Vector2
	var hp: float
	var max_hp: float
	var speed: float
	var dps: float
	var radius: float
	var reward: int
	var offset: Vector2   ## 讓同一路徑上的敵人稍微錯開
	var attack_range: float = 2.0
	var reload: float = 0.8
	var shot_damage: float = 0.0   ## 每發子彈傷害 = dps * reload，總輸出與舊版持續傷害相同
	var cooldown: float = 0.0
	var route: Array[Vector2i] = []   ## 還沒走到的路線點；走完後照 Flow Field 攻向核心


var defs: Dictionary
var rules: Dictionary             ## 這一關實際使用的規則
var level: Dictionary             ## levels 裡的一項；空字典代表只用 rules
var w: int
var h: int
var terrain: PackedByteArray
var cell_bld: PackedInt32Array
var buildings: Dictionary = {}   ## id -> Building
var _ordered: Array = []         ## 依位置（列、行）排序的建築，更新順序與建造順序無關
var _order_dirty := true
var _by_type: Dictionary = {}     ## 類型 -> 建築陣列（位置順序），隨 _ordered 一起重建
var _logistics: Array = []        ## 輸送帶、鑽頭、熔爐、分流器（位置順序）
var _turrets: Array = []          ## 機槍塔與加農砲（位置順序）
var _boosted: Array = []          ## boost 標記還在倒數的建築
var next_id := 1
var core: Building
var resources: Dictionary = {}
var enemies: Array = []
var projectiles: Array = []      ## 敵人子彈 [{pos, from, tid, dmg, kind}]，給畫面繪製
var effects: Array = []          ## 給畫面用的短暫特效
var flow: PackedFloat64Array     ## Flow Field：每格到核心的路徑成本（建築可打穿，成本依耐久）。雙精度，和 Dijkstra 堆積的比較一致
var flow_dirty := true
var spawns: Array[Vector2i] = []
var spawn_routes: Array = []     ## 每個出生點的路線清單（關卡沒指定時是空的）
var route_fields: Dictionary = {} ## 路線點 -> 只看地形的距離場
var route_cost: Dictionary = {}   ## 路線點 -> 和 flow 同樣成本的成本場（建築變動時清掉重算）
var wave := 0
var max_wave := 10
var refund_ratio := 1.0   ## 拆除（和輸送帶／分流器互換）退回成本的比例，無條件捨去；rules.refund_ratio，沒寫是 1
var grids: Array = []      ## 電網（#17）：每個 {members, producers, consumers, prod, use, sat}，位置順序
var power_dirty := true    ## 電力建築或連線變了：下一步重算電網
var sites: Array = []      ## 施工中的建築，依放下的順序（無人機照這個順序一次蓋一個）
## 無人機正在蓋（或下一步要蓋）的工地：放下順序中第一個在範圍內的；遊戲結束就沒有。
## 每次現算，所以完工、拆掉、飛走、暫停中放下都不會留下過時的值。
var building_site: Building:
	get:
		if state != "playing":
			return null
		for s in sites:
			if in_build_range(s.pos):
				return s
		return null
var has_drone := false      ## 有沒有建造無人機（正式地圖且 rules.drone 有寫才有；測試用的空白地圖沒有）
var drone_pos := Vector2.ZERO   ## 無人機位置（格，連續座標）
var drone_speed := 0.0      ## 格／秒
var drone_range := INF      ## 建造範圍（格）；沒有無人機時是無限大
var spawn_radius := 0.0     ## 敵人出生區半徑（格，像 Mindustry 的 drop zone）：區內不能建造，無人機飛不進去；0 = 沒有出生區
var refund_percent := 100 ## 同一個比例的整數百分比（驗證保證 refund_ratio 是 0.01 的倍數），退費用整數計算
var wave_timer := 0.0
var spawn_queue: Array = []
var spawn_timer := 0.0
var spawn_rr := 0
var state := "playing"           ## playing / won / lost
var time := 0.0
var tick_no := 0
var kills := 0
var rng := RandomNumberGenerator.new()
var error := ""                  ## 產生地圖失敗的原因（空字串代表正常）


func _init(p_defs: Dictionary, width: int = DEFAULT_W, height: int = DEFAULT_H, map_seed: int = DEFAULT_SEED, generate: bool = true, p_level: Dictionary = {}) -> void:
	defs = p_defs
	level = p_level
	if level.has("map_seed"):   # 關卡可以指定自己的地圖種子
		map_seed = int(level.map_seed)
	rules = Defs.level_rules(defs, level)
	if level.has("map_size"):   # 關卡指定的地圖大小優先
		width = int(level.map_size[0])
		height = int(level.map_size[1])
	w = maxi(width, MIN_W)
	h = maxi(height, MIN_H)
	terrain.resize(w * h)
	terrain.fill(T_GROUND)
	cell_bld.resize(w * h)
	cell_bld.fill(0)
	flow.resize(w * h)
	flow.fill(INF)
	for item in defs.items:
		resources[item] = 0
	for item in rules.start_resources:
		resources[item] = int(rules.start_resources[item])
	max_wave = int(rules.max_wave)
	refund_ratio = float(rules.get("refund_ratio", 1.0))
	refund_percent = roundi(refund_ratio * 100.0)
	spawn_radius = float(rules.get("spawn_radius", 0.0))
	wave_timer = float(rules.first_wave_delay)
	rng.seed = map_seed
	if generate:
		error = generate_map()
		if error == "" and rules.has("drone") and core != null:
			# 建造無人機（像 Mindustry 的核心單位）：從核心出發，只能在它周圍 range 格內建造或拆除
			has_drone = true
			drone_pos = core.center()
			drone_speed = float(rules.drone.speed)
			drone_range = float(rules.drone.range)


# ---------------------------------------------------------------- 地圖

func idx(c: Vector2i) -> int:
	return c.y * w + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


func get_terrain(c: Vector2i) -> int:
	return terrain[idx(c)] if in_bounds(c) else T_ROCK


func set_terrain(c: Vector2i, t: int) -> void:
	if in_bounds(c):
		terrain[idx(c)] = t
		flow_dirty = true


func building_at(c: Vector2i) -> Building:
	if not in_bounds(c):
		return null
	var id := cell_bld[idx(c)]
	return buildings.get(id) if id != 0 else null


## 產生地圖。礦區位置依地圖寬高的比例計算，小地圖也一定有銅礦與煤礦。
## 回傳空字串代表成功，否則回傳錯誤原因（例如核心放不下）。
func generate_map() -> String:
	var cs := int(defs.buildings.core.size)
	var core_pos := Vector2i(w - cs - 6, h / 2 - cs / 2)
	if level.has("core_pos"):
		core_pos = ore_cell(level.core_pos) - Vector2i(cs / 2, cs / 2)
	if core_pos.x < 3 or core_pos.y < 0 or core_pos.x + cs > w or core_pos.y + cs > h:
		return "Core size %d does not fit in a %dx%d map" % [cs, w, h]
	var rock_min_x := 2 if level.has("spawns") else 5   # 預設地圖的出生點在左邊，左側少放岩石
	for i in int(level.get("rock_count", 30)):
		var c := Vector2i(rng.randi_range(rock_min_x, w - 3), rng.randi_range(0, h - 1))
		_fill_circle(c, rng.randf_range(1.0, 2.6), T_ROCK)
	var keep_clear := Rect2i(core_pos - Vector2i(2, 2), Vector2i(cs + 4, cs + 4))
	for y in range(keep_clear.position.y, keep_clear.end.y):
		for x in range(keep_clear.position.x, keep_clear.end.x):
			set_terrain(Vector2i(x, y), T_GROUND)
	_make_spawns()
	for s in spawns:
		_fill_circle(s, 2.5, T_GROUND)
	_clear_routes(core_pos + Vector2i(cs / 2, cs / 2))
	_fill_walls(keep_clear)   # 設計好的牆放在清空之後，不會被清掉
	# 礦區最後才放（不會被清空），但避開核心周圍
	var r := clampf(minf(w, h) * 0.075, 1.2, 2.4)
	var layout: Dictionary = rules.get("ore_layout", ORE_LAYOUT_V041)
	for f in layout.copper:
		_fill_patch(f, r, T_COPPER, keep_clear)
	for f in layout.coal:
		_fill_patch(f, r * 0.9, T_COAL, keep_clear)
	# 小地圖的礦區可能全落在核心區被清掉：在核心區左側補一塊（不蓋掉另一種礦）
	var fallback_x := maxi(keep_clear.position.x - 3, 2)
	if not terrain.has(T_COPPER):
		_fallback_ore(Vector2i(fallback_x, h / 4), r, T_COPPER, keep_clear, T_COAL)
	if not terrain.has(T_COAL):
		_fallback_ore(Vector2i(fallback_x, h * 3 / 4), r * 0.9, T_COAL, keep_clear, T_COPPER)
	if not terrain.has(T_COPPER) or not terrain.has(T_COAL):
		return "No room for both copper and coal ore on a %dx%d map; check rules.ore_layout" % [w, h]
	_fill_water(keep_clear)
	if level.has("water") and not terrain.has(T_WATER):
		return "No room for water on a %dx%d map; check the level's water list" % [w, h]
	if place_core(core_pos) == null:
		return "Cannot place the core"
	for y in range(core_pos.y, core_pos.y + cs):   # 核心（也是無人機的起點）不能在敵人出生區裡
		for x in range(core_pos.x, core_pos.x + cs):
			if in_spawn_zone(Vector2(x, y) + Vector2(0.5, 0.5)):
				return "The core is inside an enemy spawn zone; move it or the spawns, or lower rules.spawn_radius"
	recompute_flow()
	# 保證每個出生點都走得到核心：走不到就挖一條通道
	for s in spawns:
		if flow[idx(s)] >= INF:
			if terrain.has(T_WATER):
				_carve_around_water(s)
			else:
				_carve(s, core_pos + Vector2i(cs / 2, cs / 2))
	recompute_flow()
	for s in spawns:
		if flow[idx(s)] >= INF:
			return "A spawn point cannot reach the core; check the level's water and walls"
	return _build_route_fields()


## 出生點與路線：關卡有 spawns 就照它放，否則是左側三個出生點、沒有指定路線。
func _make_spawns() -> void:
	spawns = []
	spawn_routes = []
	if not level.has("spawns"):
		for y in [h / 2, mini(5, h - 1), maxi(h - 6, 0)]:
			if not spawns.has(Vector2i(1, y)):
				spawns.append(Vector2i(1, y))
		return
	for s in level.spawns:
		spawns.append(ore_cell(s.pos))
		var routes: Array = []
		for route in s.get("routes", []):
			var points: Array[Vector2i] = []
			for p in route:
				points.append(ore_cell(p))
			routes.append(points)
		spawn_routes.append(routes)


## 沿著每條路線清掉隨機岩石，讓設計的路線保持暢通。
func _clear_routes(goal: Vector2i) -> void:
	for i in spawn_routes.size():
		for route in spawn_routes[i]:
			var from: Vector2i = spawns[i]
			var points: Array = route.duplicate()
			points.append(goal)
			for to in points:
				var steps := maxi(ceili(Vector2(from).distance_to(Vector2(to))), 1)
				for k in steps + 1:
					_fill_circle(Vector2i(Vector2(from).lerp(Vector2(to), float(k) / steps).round()), 2.5, T_GROUND)
				from = to


## 關卡的 walls：每一項是一個多邊形（地圖比例的頂點），格子中心在裡面就是岩石。
func _fill_walls(avoid: Rect2i) -> void:
	# 先清掉每道牆周圍的隨機岩石，畫上的牆形狀才看得出來（全部清完才放牆，牆之間不會互清）
	for wall in level.get("walls", []):
		var box := Rect2(Vector2(float(wall[0][0]) * w, float(wall[0][1]) * h), Vector2.ZERO)
		for p in wall:
			box = box.expand(Vector2(float(p[0]) * w, float(p[1]) * h))
		box = box.grow(WALL_CLEARANCE)
		for y in range(floori(box.position.y), ceili(box.end.y)):
			for x in range(floori(box.position.x), ceili(box.end.x)):
				set_terrain(Vector2i(x, y), T_GROUND)
	for wall in level.get("walls", []):
		var polygon := PackedVector2Array()
		for p in wall:
			polygon.append(Vector2(float(p[0]) * w, float(p[1]) * h))
		for y in h:
			for x in w:
				var c := Vector2i(x, y)
				if not avoid.has_point(c) and Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), polygon):
					set_terrain(c, T_ROCK)


## 橢圓範圍內的格子；rx、ry 是半徑（格），angle 是順時針旋轉的弧度。
func _ellipse_cells(center: Vector2i, rx: float, ry: float, angle: float = 0.0) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in h:
		for x in w:
			var p := Vector2(x - center.x, y - center.y).rotated(-angle)
			if pow(p.x / rx, 2.0) + pow(p.y / ry, 2.0) <= 1.0:
				cells.append(Vector2i(x, y))
	return cells


## 一塊礦區：[x, y] 用預設的圓形大小；[x, y, rx, ry] 是指定半徑（格）的橢圓。
func _fill_patch(f: Array, r: float, t: int, avoid: Rect2i) -> void:
	if f.size() == 2:
		_fill_ore(ore_cell(f), r, t, avoid)
		return
	for c in _ellipse_cells(ore_cell(f), float(f[2]), float(f[3])):
		if not avoid.has_point(c):
			set_terrain(c, t)


## 水域擋住直線時用：找一條不經過水的路到核心，清掉路上的岩石。
func _carve_around_water(from: Vector2i) -> void:
	var prev := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		if core != null and building_at(c) == core:
			while c != from:
				if get_terrain(c) == T_ROCK:
					set_terrain(c, T_GROUND)
				c = prev[c]
			return
		for dir in DIRS:
			var n := c + dir
			if in_bounds(n) and not prev.has(n) and get_terrain(n) != T_WATER:
				prev[n] = c
				queue.append(n)


## 從 target 往外擴散的步數距離場。岩石和水擋路；avoid_buildings 時建築也當牆壁。
func _bfs_field(target: Vector2i, avoid_buildings: bool = false) -> PackedFloat32Array:
	var targets: Array[Vector2i] = [target]
	return _bfs_from(targets, avoid_buildings)


## 同上，但從好幾個格子（距離 0）同時擴散。
func _bfs_from(targets: Array[Vector2i], avoid_buildings: bool) -> PackedFloat32Array:
	var field := PackedFloat32Array()
	field.resize(w * h)
	field.fill(INF)
	var queue: Array[Vector2i] = []
	for t in targets:
		if _walkable(t) and field[idx(t)] >= INF and not (avoid_buildings and building_at(t) != null):
			field[idx(t)] = 0.0
			queue.append(t)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for dir in DIRS:
			var n := c + dir
			if _walkable(n) and field[idx(n)] >= INF and not (avoid_buildings and building_at(n) != null):
				field[idx(n)] = field[idx(c)] + 1.0
				queue.append(n)
	return field


func _walkable(c: Vector2i) -> bool:
	var t := get_terrain(c)   # 地圖外視為岩石
	return t != T_ROCK and t != T_WATER


func _build_route_fields() -> String:
	route_fields = {}
	for i in spawn_routes.size():
		for route in spawn_routes[i]:
			var from: Vector2i = spawns[i]
			for p in route:
				if not route_fields.has(p):
					route_fields[p] = _bfs_field(p)
				if route_fields[p][idx(from)] >= INF:
					return "An enemy route is blocked at %s; check the level's spawns, walls and water" % p
				from = p
	return ""


## 依關卡資料的 water 清單放橢圓形水域：pos 是地圖比例，radius 是 [x, y] 半徑（格），
## angle（選填）是順時針角度。不蓋掉礦區，也避開核心周圍。
func _fill_water(avoid: Rect2i) -> void:
	for lake in level.get("water", []):
		var angle := deg_to_rad(float(lake.get("angle", 0.0)))
		for c in _ellipse_cells(ore_cell(lake.pos), float(lake.radius[0]), float(lake.radius[1]), angle):
			if not avoid.has_point(c) and (get_terrain(c) == T_GROUND or get_terrain(c) == T_ROCK):
				set_terrain(c, T_WATER)


## 礦區比例 [x, y] 換成格子。先轉成 Vector2（和 v0.4.1 一樣是 float32），換算結果才和舊版完全相同；
## 比例 1.0 會落在地圖外，所以限制在最後一格以內。
func ore_cell(f: Array) -> Vector2i:
	var v := Vector2(float(f[0]), float(f[1]))
	return Vector2i(clampi(int(w * v.x), 0, w - 1), clampi(int(h * v.y), 0, h - 1))


## 補礦：先放在 pref；那裡整塊都是另一種礦時，改放在離 pref 最近、核心區外的空地。
func _fallback_ore(pref: Vector2i, r: float, t: int, avoid: Rect2i, protect: int) -> void:
	_fill_ore(pref, r, t, avoid, protect)
	if terrain.has(t):
		return
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			var d := Vector2(c - pref).length()
			if d < best_d and get_terrain(c) == T_GROUND and not avoid.has_point(c):
				best_d = d
				best = c
	if best.x >= 0:
		_fill_ore(best, r, t, avoid, protect)


## protect：這種地形不會被蓋掉（補礦時用，避免把另一種礦唯一的一塊蓋掉）。
func _fill_ore(center: Vector2i, r: float, t: int, avoid: Rect2i, protect: int = -1) -> void:
	var ri := int(ceil(r))
	for y in range(center.y - ri, center.y + ri + 1):
		for x in range(center.x - ri, center.x + ri + 1):
			var c := Vector2i(x, y)
			if Vector2(x - center.x, y - center.y).length() <= r and get_terrain(c) != protect:
				set_terrain(c, t)
	# 確保中心那格一定是礦（半徑很小時也一樣），並把落在核心區的礦清掉
	if get_terrain(center) != protect:
		set_terrain(center, t)
	for y in range(avoid.position.y, avoid.end.y):
		for x in range(avoid.position.x, avoid.end.x):
			if get_terrain(Vector2i(x, y)) == t:
				set_terrain(Vector2i(x, y), T_GROUND)


func _fill_circle(center: Vector2i, r: float, t: int) -> void:
	var ri := int(ceil(r))
	for y in range(center.y - ri, center.y + ri + 1):
		for x in range(center.x - ri, center.x + ri + 1):
			if Vector2(x - center.x, y - center.y).length() <= r:
				set_terrain(Vector2i(x, y), t)


func _carve(from: Vector2i, to: Vector2i) -> void:
	var c := from
	while c != to:
		var d := to - c
		c += Vector2i(signi(d.x), 0) if abs(d.x) >= abs(d.y) else Vector2i(0, signi(d.y))
		if get_terrain(c) == T_ROCK:
			set_terrain(c, T_GROUND)


## 放置核心；占地超出地圖或與其他建築重疊時回傳 null，且不改變任何狀態。
func place_core(pos: Vector2i) -> Building:
	var size := int(defs.buildings.core.size)
	for y in size:
		for x in size:
			var c := pos + Vector2i(x, y)
			if not in_bounds(c) or building_at(c) != null:
				return null
	core = _add_building("core", pos, size, 0)
	return core


# ---------------------------------------------------------------- 建造

func can_afford(cost: Dictionary) -> bool:
	for item in cost:
		if resources.get(item, 0) < int(cost[item]):
			return false
	return true


## 回傳空字串代表可以放置，否則回傳原因。
func can_place(type: String, c: Vector2i) -> String:
	if state != "playing":
		return "The game is over"
	if not defs.buildings.has(type) or not defs.buildings[type].get("buildable", true) or not Defs.allowed_in_level(defs, type, level):
		return "This cannot be built"
	if not in_bounds(c):
		return "Outside the map"
	if get_terrain(c) == T_ROCK:
		return "Cannot build on rock"
	if get_terrain(c) == T_WATER and type != "pump":
		return "Cannot build on water"
	if in_spawn_zone(Vector2(c) + Vector2(0.5, 0.5)):   # 敵人出生區（Mindustry 的 drop zone）：完全不能蓋
		return MSG_SPAWN
	if type == "pump" and get_terrain(c) != T_WATER:
		return "Pumps must be placed on water"
	var existing := building_at(c)
	if is_swap(existing, type):
		# 輸送帶與分流器可以互相取代：手上資源要夠付新建築的成本，否則不能換
		if not can_afford(defs.buildings[type].cost):
			return "Not enough resources"
		if not in_build_range(c):
			return MSG_RANGE
		return ""
	if existing != null:
		return "This tile is already occupied"
	if type == "drill" and not ORE_ITEM.has(get_terrain(c)):
		return "Drills must be placed on ore"
	if not can_afford(defs.buildings[type].cost):
		return "Not enough resources"
	# 最後才檢查範圍和敵人：回傳 MSG_RANGE / MSG_ENEMIES 代表那是唯一的阻礙（拖曳靠這點決定要不要跳格）。
	if not in_build_range(c):
		return MSG_RANGE
	# 蓋在敵人身上會讓牠停下來打腳下的建築，等於把牠定住（#19）
	if enemy_blocks(c):
		return MSG_ENEMIES
	return ""


const MSG_ENEMIES := "Enemies are in the way"
const MSG_RANGE := "Out of build range"
const MSG_SPAWN := "Too close to an enemy spawn"
const SITE_START_HP := 0.1   ## 工地剛放下時的耐久比例，蓋好時長到 100%（中途受的傷會留著）
const HP_SNAP := 1.0e-6   ## 完工時離滿血不到這麼多就算滿血（遠小於任何傷害）
const TOUCH_EPS := 1.0e-4   ## 身體剛好碰到格線（含座標的浮點誤差）不算蓋到


## 有沒有活著的敵人站在格子 c 上，或身體（半徑 radius 的圓）蓋到這一格。只碰到格線不算。
func enemy_blocks(c: Vector2i) -> bool:
	var cell := Rect2(Vector2(c), Vector2.ONE)
	for e in enemies:
		if e.hp <= 0.0:
			continue
		if cell.has_point(e.pos):   # 站在這一格（半徑再小都算）
			return true
		var nearest: Vector2 = e.pos.clamp(cell.position, cell.end)
		if nearest.distance_to(e.pos) < e.radius - minf(TOUCH_EPS, e.radius * 0.001):   # 容差隨半徑縮小
			return true
	return false


## 格子 c 的中心在無人機的建造範圍內嗎（沒有無人機時一律是）。
func in_build_range(c: Vector2i) -> bool:
	return not has_drone or (Vector2(c) + Vector2(0.5, 0.5)).distance_to(drone_pos) <= drone_range + 1.0e-6


## 點 p（格，連續座標）是否在任何一個敵人出生區裡（離出生點中心不到 spawn_radius 格）。格子用它的中心點判斷。
func in_spawn_zone(p: Vector2) -> bool:
	if spawn_radius <= 0.0:
		return false
	for s in spawns:
		if p.distance_to(Vector2(s) + Vector2(0.5, 0.5)) < spawn_radius:
			return true
	return false


## 依方向 dir 移動無人機 dt 秒（玩家操作，不屬於模擬步，所以暫停時也能飛）；不會飛出地圖，也飛不進敵人出生區。
## 地圖四邊和每個出生區圓都是障礙：每一段取最先撞到的那個（精確求交，多大的 dt 都不會穿過去），停在它前面，
## 剩下的位移順著它滑（圓：切線方向；地圖邊：沿著邊）。p 每次更新都確定在地圖內、所有出生區外，所以合法的移動不會被丟掉。
## 已經在出生區裡（例如規則改了）可以自由飛出來。
func move_drone(dir: Vector2, dt: float) -> void:
	if not has_drone or state != "playing" or dir == Vector2.ZERO:   # 遊戲結束後不再飛
		return
	var bounds := Vector2(w, h)
	var step := dir.normalized() * drone_speed * dt
	if in_spawn_zone(drone_pos):
		drone_pos = (drone_pos + step).clamp(Vector2.ZERO, bounds)
		return
	var p := drone_pos.clamp(Vector2.ZERO, bounds)
	var rest := step
	for bounce in 4:
		if rest.length_squared() < 1.0e-12:
			break
		var hit_t := INF
		var hit_n := Vector2.ZERO   # 撞到的東西朝外（朝無人機這邊）的法線
		var hit_circle := Vector2.INF
		for s in spawns:
			var c := Vector2(s) + Vector2(0.5, 0.5)
			var t := _segment_enters_circle(p, rest, c, spawn_radius)
			if t < hit_t:
				hit_t = t
				hit_circle = c
		for wall: Array in [[0, 0.0, Vector2.RIGHT], [0, bounds.x, Vector2.LEFT], [1, 0.0, Vector2.DOWN], [1, bounds.y, Vector2.UP]]:
			var axis: int = wall[0]
			var at: float = wall[1]
			var inward: Vector2 = wall[2]
			if rest.dot(inward) >= 0.0:   # 沒往這面牆走
				continue
			var t := clampf((at - p[axis]) / rest[axis], 0.0, 1.0) if absf(at - p[axis]) <= absf(rest[axis]) else INF
			if t < hit_t:
				hit_t = t
				hit_n = inward
				hit_circle = Vector2.INF
		if hit_t > 1.0:   # 這段沒撞到東西（Vector2 是 32 位元浮點：擦邊的大步加完可能差一點點進去，就往回退一點點）
			p = _safe_point(p, rest, 1.0, bounds)
			break
		var q := p + rest * hit_t
		var next := q.clamp(Vector2.ZERO, bounds)   # 地圖邊：停在邊上
		if hit_circle != Vector2.INF:
			hit_n = (q - hit_circle).normalized()
			next = hit_circle + hit_n * (spawn_radius + SPAWN_EDGE)   # 沿法線推到圓外一點點
		if in_spawn_zone(next) or next != next.clamp(Vector2.ZERO, bounds):
			# 兩個出生區的尖角、圓和地圖邊的交點、浮點誤差：改成沿原路走到撞上之前一點點（那一段在所有障礙外面）
			next = _safe_point(p, rest, hit_t, bounds)
		p = next
		var left := rest * (1.0 - hit_t)
		rest = left - hit_n * left.dot(hit_n)   # 剩下的順著撞到的東西滑
	if not in_spawn_zone(p):   # 最後一道防線：從出生區外出發，絕不會停在出生區裡
		drone_pos = p


## 從 p 沿 d 走到 t（0..1）之前、確定在地圖內也在所有出生區外的點：先試 t，不行就往回退 SPAWN_EDGE，再不行就留在 p。
func _safe_point(p: Vector2, d: Vector2, t: float, bounds: Vector2) -> Vector2:
	var len := d.length()
	for back in [0.0, SPAWN_EDGE, SPAWN_EDGE * 10.0]:
		var u := maxf(t - back / len, 0.0) if len > 0.0 else 0.0
		var q := (p + d * u).clamp(Vector2.ZERO, bounds)
		if not in_spawn_zone(q):
			return q
	return p


const SPAWN_EDGE := 1.0e-4   ## 無人機停在出生區邊外這麼遠（格），浮點誤差不會讓它算成在裡面


## 從 p 沿 d 走（t = 0..1）第一次進入圓（圓心 c、半徑 r）的 t；不會進入（含已經在圓上往外走、只擦過）就回傳 INF。
static func _segment_enters_circle(p: Vector2, d: Vector2, c: Vector2, r: float) -> float:
	if r <= 0.0:
		return INF
	# Vector2 是 32 位元浮點：拆成 64 位元的 float 再算，離出生點很遠、步子很大時也不會把擦到的那一點點捨掉
	var fx := float(p.x) - float(c.x)
	var fy := float(p.y) - float(c.y)
	var dx := float(d.x)
	var dy := float(d.y)
	var a := dx * dx + dy * dy
	var b := 2.0 * (fx * dx + fy * dy)
	var k := fx * fx + fy * fy - r * r
	if a <= 0.0 or b >= 0.0:   # 沒動，或往外／沿切線走
		return INF
	var disc := b * b - 4.0 * a * k
	if disc <= 0.0:
		return INF
	var t := (-b - sqrt(disc)) / (2.0 * a)
	return maxf(t, 0.0) if t <= 1.0 else INF


## existing 是否可以被新建築 type 直接取代（輸送帶 <-> 分流器）。
func is_swap(existing: Building, type: String) -> bool:
	if existing == null:
		return false
	return (existing.type == "conveyor" and type == "router") or (existing.type == "router" and type == "conveyor")


## 放置建築。對既有輸送帶再放輸送帶 = 免費改方向（水管也一樣）。
## 輸送帶與分流器互相取代時：先付新建築的成本，再依 refund_ratio 退回舊建築的成本；
## 舊建築上的物品會消失。
func place(type: String, c: Vector2i, rot: int = 0) -> bool:
	if state != "playing" or not in_build_range(c):   # 改方向、互換、新建都要在無人機範圍內
		return false
	var existing := building_at(c)
	if (type == "conveyor" or type == "pipe") and existing != null and existing.type == type:
		var new_rot := posmod(rot, 4)
		if new_rot != existing.rot:
			# 轉向時記下每個物品目前畫在哪（anchor），之後從那裡平滑走到新的出口，畫面不會跳格
			for it in existing.items:
				it["anchor"] = item_offset(existing.rot, it)
				it["p0"] = float(it.p)
		existing.rot = new_rot
		return true
	if can_place(type, c) != "":
		return false
	var cost: Dictionary = defs.buildings[type].cost
	for item in cost:
		resources[item] -= int(cost[item])
	if existing != null:
		if existing.site:   # 還沒蓋好的工地被換掉：全額退費
			_refund_full(defs.buildings[existing.type].cost)
		else:
			_refund(defs.buildings[existing.type].cost)
		_remove_building(existing)
	var b := _add_building(type, c, 1, posmod(rot, 4))
	if is_power(b):   # 電力建築放下就自動接線（工地也先接好，完工才算進電網）
		_auto_link(b)
	var t := build_time(type)
	if t > 0.0:   # 有無人機時要施工：先放工地，無人機依序蓋好才開始運作
		b.site = true
		b.build_total = t
		b.build_left = t
		b.hp = b.max_hp * SITE_START_HP
		sites.append(b)
	return true


## 蓋 type 要幾秒：沒有無人機（測試地圖、舊資料）或沒寫 build_time 就是 0（立刻蓋好）。
func build_time(type: String) -> float:
	if not has_drone:
		return 0.0
	return maxf(float(defs.buildings[type].get("build_time", 0.0)), 0.0)


## 無人機蓋工地：照放下的順序，蓋第一個在範圍內的（範圍外的先等著）；一次只蓋一個。
func _update_construction(dt: float) -> void:
	var b := building_site
	if b == null:
		return
	var new_left := 0.0 if b.build_left - dt <= TIME_EPS else b.build_left - dt
	var work := b.build_left - new_left   # 最後一步只算剩下的工作量，耐久剛好長到「滿血 − 中途受的傷」
	b.build_left = new_left
	b.hp = minf(b.max_hp, b.hp + b.max_hp * (1.0 - SITE_START_HP) * work / b.build_total)
	if new_left == 0.0:
		b.site = false
		if b.max_hp - b.hp <= HP_SNAP:   # 浮點累加的誤差：沒受傷的建築完工就是滿血
			b.hp = b.max_hp
		sites.erase(b)
		_order_dirty = true   # 開始運作：加進更新清單


## 所有工地立刻完工（平衡模擬與煙霧測試用，不是遊戲操作）。
func finish_all_sites() -> void:
	for s in sites:
		s.site = false
		s.build_left = 0.0
		s.hp = s.max_hp
	sites.clear()
	_order_dirty = true


## 拆除並依 refund_ratio 退費（像 Mindustry，只退一部分）。核心不可拆。
func demolish(c: Vector2i) -> bool:
	var b := building_at(c)
	if b == null or b == core or state != "playing" or not in_build_range(c):
		return false
	if b.site:   # 取消還沒蓋好的工地：什麼都還沒蓋，全額退費
		_refund_full(defs.buildings[b.type].cost)
	else:
		_refund(defs.buildings[b.type].cost)
	_remove_building(b)
	return true


func _refund_full(cost: Dictionary) -> void:
	for item in cost:
		resources[item] = resources.get(item, 0) + int(cost[item])


## 退回 cost × refund_ratio（每種資源各自無條件捨去）。
func _refund(cost: Dictionary) -> void:
	for item in cost:
		resources[item] = resources.get(item, 0) + refund_amount(int(cost[item]))


func refund_amount(n: int) -> int:
	return n * refund_percent / 100   # 整數除法 = 無條件捨去，沒有浮點誤差


func _add_building(type: String, pos: Vector2i, size: int, rot: int) -> Building:
	var b := Building.new()
	b.id = next_id
	next_id += 1
	b.type = type
	b.pos = pos
	b.size = size
	b.rot = rot
	b.max_hp = float(defs.buildings[type].hp)
	b.hp = b.max_hp
	buildings[b.id] = b
	_order_dirty = true
	for y in size:
		for x in size:
			cell_bld[idx(pos + Vector2i(x, y))] = b.id
	flow_dirty = true
	return b


func _remove_building(b: Building) -> void:
	var orphans: Array = []   # 拆掉節點後一條線都不剩的電力建築：等一下自動改接到範圍內其他節點
	for id in b.links:   # 拆掉電力建築：對面也把這條線拿掉
		var other: Building = buildings.get(id)
		if other != null:
			other.links.erase(b.id)
			if other.links.is_empty() and not is_node(other):
				orphans.append(other)
	b.links.clear()
	b.grid = -1
	if is_power(b):
		power_dirty = true
	buildings.erase(b.id)
	orphans.sort_custom(func(p, q): return p.pos.y < q.pos.y or (p.pos.y == q.pos.y and p.pos.x < q.pos.x))
	for o in orphans:
		_auto_link(o)
	sites.erase(b)   # 工地被拆或被打爆：從施工佇列拿掉
	_order_dirty = true
	for y in b.size:
		for x in b.size:
			cell_bld[idx(b.pos + Vector2i(x, y))] = 0
	flow_dirty = true


func damage_building(b: Building, amount: float) -> void:
	b.hp -= amount
	if b.hp <= 0.0:
		if b == core:
			b.hp = 0.0
			state = "lost"
		else:
			effects.append({"type": "boom", "a": b.center(), "t": 0.35, "max": 0.35})
			_remove_building(b)


# ---------------------------------------------------------------- 物流

## 嘗試把物品交給建築 b；from_cell 是物品來源格。成功回傳 true。
func offer(b: Building, item: String, from_cell: Vector2i) -> bool:
	if b.site:   # 還在施工：不收任何東西
		return false
	match b.type:
		"conveyor":
			if from_cell == b.pos + DIRS[b.rot]:
				return false   # 不從前方倒灌
			var full: bool = b.items.size() >= CONVEYOR_CAP
			var crowded: bool = not b.items.is_empty() and b.items[-1].p < CONVEYOR_SPACING
			if full or crowded or _someone_ahead_in_turn(b, from_cell):
				b.denied[from_cell] = tick_no   # 記下這個來源正在等待
				return false
			# from：物品從哪個方向進入這格（DIRS 索引），只給畫面決定物品的移動路徑
			b.items.append({"item": item, "p": 0.0, "from": DIRS.find(from_cell - b.pos)})
			b.last_in_dir = DIRS.find(from_cell - b.pos)
			b.denied.erase(from_cell)
			return true
		"core":
			resources[item] = resources.get(item, 0) + 1
			return true
		"router":
			if not b.out.is_empty():
				return false
			b.out.append(item)
			b.from_cell = from_cell
			b.recv_tick = tick_no
			return true
		"junction":
			# 從哪邊進來就往對面直走：通道 = 物品前進的方向；每條通道有自己的容量
			var lane := DIRS.find(b.pos - from_cell)
			if lane < 0:
				return false
			# 這一步才送出去的空位不算（下一步才能用），所以串接的交叉器不管誰先更新，結果都一樣
			var used: int = b.lanes[lane].size() + (1 if b.lane_sent[lane] == tick_no else 0)
			if used >= int(defs.buildings.junction.capacity):
				return false
			b.lanes[lane].append({"item": item, "tick": tick_no})
			return true
		"smelter":
			var need: Dictionary = defs.buildings.smelter.input
			if not need.has(item) or b.inv.get(item, 0) >= BUFFER_CAP:
				return false
			b.inv[item] = b.inv.get(item, 0) + 1
			return true
		"generator":   # 只燒煤
			if item != "coal" or b.inv.get("coal", 0) >= BUFFER_CAP:
				return false
			b.inv["coal"] = b.inv.get("coal", 0) + 1
			return true
		"turret", "cannon":
			var ammo_def: Dictionary = defs.buildings[b.type].ammo
			if not ammo_def.has(item):
				return false
			var shots := int(ammo_def[item])
			if b.ammo + shots > int(rules.max_ammo):
				return false
			b.ammo += shots
			return true
	return false


## 匯流輪流規則：從「上次收貨方向的下一個方向」開始輪詢，
## 若輪到 from_cell 之前有其他正在等待的來源（上一步或這一步被拒絕過），就讓它先。
## 任何種類的來源（輸送帶、分流器、鑽頭、熔爐）都一視同仁，結果與更新順序無關。
func _someone_ahead_in_turn(b: Building, from_cell: Vector2i) -> bool:
	var from_dir := DIRS.find(from_cell - b.pos)
	if from_dir < 0:
		return false
	for k in range(1, 5):
		var dir := (b.last_in_dir + k) % 4
		if dir == from_dir:
			return false
		var c := b.pos + DIRS[dir]
		if b.denied.get(c, -10) >= tick_no - 1 and building_at(c) != null:
			return true
	return false


## 交叉器要花幾個 tick 才能把物品送過去（至少 1，進來的同一步不會出去）。
func junction_ticks() -> int:
	return maxi(1, ceili(float(defs.buildings.junction.time) / TICK - 1.0e-6))


## 交叉器：每條通道最前面的物品待滿 junction_ticks() 後，交給那個方向的鄰居（不轉向、不倒退）。
## 每條通道每步最多送一個；出口堵住只擋那一條通道。用進入的 tick 計時，結果與更新順序無關。
func _update_junction(b: Building) -> void:
	var wait := junction_ticks()
	for lane in 4:
		var queue: Array = b.lanes[lane]
		if queue.is_empty() or tick_no - int(queue[0].tick) < wait:
			continue
		var nb := building_at(b.pos + DIRS[lane])
		if nb != null and nb != b and offer(nb, queue[0].item, b.pos):
			queue.pop_front()
			b.lane_sent[lane] = tick_no


## 把 b.out 最前面的物品輪流送給相鄰建築（每個 tick 最多送一個）。
func _push_out(b: Building) -> void:
	if b.out.is_empty() or b.recv_tick == tick_no:
		return
	for i in 4:
		var dir := (b.next_out + i) % 4
		var nc := b.pos + DIRS[dir]
		if b.type == "router" and nc == b.from_cell:
			continue
		var nb := building_at(nc)
		if nb == null or nb == b:
			continue
		if offer(nb, b.out[0], b.pos):
			b.out.pop_front()
			b.next_out = (dir + 1) % 4
			return


## 輸送帶的外觀形狀（只影響畫面，不影響模擬）：
##   "left" / "right"：只有一條輸送帶從左側／右側（相對於輸送方向）送進來，後方沒有 → 畫成轉角
##   "straight"：其他情況（沒有輸入、從後方輸入、後方加側邊、兩側同時輸入）
## 只把「指向這一格的輸送帶」當成輸入。
func conveyor_shape(b: Building) -> String:
	if b.type != "conveyor":
		return "straight"
	var d: Vector2i = DIRS[b.rot]
	var left := Vector2i(d.y, -d.x)    # 畫面座標 y 朝下：面向右時，左側是上方
	var right := -left
	var fed_back := _feeds_into(b.pos - d, b.pos)
	var fed_left := _feeds_into(b.pos + left, b.pos)
	var fed_right := _feeds_into(b.pos + right, b.pos)
	if fed_back or fed_left == fed_right:
		return "straight"
	return "left" if fed_left else "right"


## ---- 輸送帶物品的畫面位置（單位：格，相對於格子中心）。只給畫面用，不影響模擬。

## 物品從哪一邊進入：後方 "straight"、左側 "left"、右側 "right"、出口那一側 "front"（收貨後輸送帶被轉向）。
static func item_entry(rot: int, it: Dictionary) -> String:
	var from: int = it.get("from", -1)
	if from < 0:
		return "straight"
	var d: Vector2i = DIRS[rot]
	var f: Vector2i = DIRS[from]
	if f == Vector2i(d.y, -d.x):
		return "left"
	if f == Vector2i(-d.y, d.x):
		return "right"
	if f == d:
		return "front"
	return "straight"


## 依入口在格內的路徑：直線從後方邊中點到前方邊中點；轉角沿四分之一圓從側邊中點到前方邊中點；
## "front" 從出口中點走到格子中心再折回。p = 0 是入口，p = 1 是出口。
static func belt_offset(entry: String, d: Vector2, p: float) -> Vector2:
	if entry == "straight":
		return d * (p - 0.5)
	if entry == "front":
		var edge := d * 0.5
		return edge.lerp(Vector2.ZERO, p * 2.0) if p < 0.5 else Vector2.ZERO.lerp(edge, (p - 0.5) * 2.0)
	var side := Vector2(d.y, -d.x) if entry == "left" else Vector2(-d.y, d.x)
	var a0 := (-d).angle()
	var sweep := wrapf((-side).angle() - a0, -PI, PI)
	return (side + d) * 0.5 + Vector2.from_angle(a0 + sweep * p) * 0.5


## 物品目前的畫面位置。輸送帶轉向過的物品，從轉向當下的位置（anchor）直線走到新出口；
## 轉向時已經停在出口（p0 = 1）的物品留在原地，直到被送走。
static func item_offset(rot: int, it: Dictionary) -> Vector2:
	var d := Vector2(DIRS[rot])
	if it.has("anchor"):
		var p0: float = it.p0
		var t := 0.0 if p0 >= 1.0 else clampf((float(it.p) - p0) / (1.0 - p0), 0.0, 1.0)
		return (it.anchor as Vector2).lerp(d * 0.5, t)
	return belt_offset(item_entry(rot, it), d, float(it.p))


## from 格上的輸送帶是否指向 to 格。
func _feeds_into(from: Vector2i, to: Vector2i) -> bool:
	var f := building_at(from)
	return f != null and f.type == "conveyor" and f.pos + DIRS[f.rot] == to


## 第一階段：只在格內推進物品，不跨格。
func _move_conveyor(b: Building, dt: float) -> void:
	var move: float = float(defs.buildings.conveyor.speed) * dt
	for i in b.items.size():
		var it: Dictionary = b.items[i]
		var limit: float = 1.0 if i == 0 else b.items[i - 1].p - CONVEYOR_SPACING
		var np := minf(it.p + move, limit)
		if np > it.p:
			it.p = np


## 第二階段：最前面的物品到達終點後交給前方建築。
## 分成兩階段，讓結果不受建築建造順序影響。
func _transfer_conveyor(b: Building) -> void:
	if not b.items.is_empty() and b.items[0].p >= 1.0:
		var nb := building_at(b.pos + DIRS[b.rot])
		if nb != null and nb != b and offer(nb, b.items[0].item, b.pos):
			b.items.pop_front()


func _update_drill(b: Building, dt: float) -> void:
	var item: String = ORE_ITEM.get(get_terrain(b.pos), "")
	if item != "" and b.out.size() < BUFFER_CAP:
		b.progress += dt * _use_water(b, dt)
		var t := float(defs.buildings.drill.time)
		if b.progress >= t:
			b.progress -= t
			b.out.append(item)
	_push_out(b)


func _update_smelter(b: Building, dt: float) -> void:
	var d: Dictionary = defs.buildings.smelter
	var batch := 0
	for item in d.output:
		batch += int(d.output[item])
	var ready := b.out.size() + batch <= BUFFER_CAP   # 整批產出放得下才開工
	for item in d.input:
		if b.inv.get(item, 0) < int(d.input[item]):
			ready = false
	if ready:
		b.progress += dt
		if b.progress >= float(d.time):
			b.progress = 0.0
			for item in d.input:
				b.inv[item] -= int(d.input[item])
			for item in d.output:
				for n in int(d.output[item]):
					b.out.append(item)
	_push_out(b)


# ---------------------------------------------------------------- 水

## b 還能從 from_cell 收多少水。只有水管和有水槽的建築收水；水管不從出口倒灌。
func water_room(b: Building, from_cell: Vector2i) -> float:
	if b.site:   # 還在施工：不收水
		return 0.0
	var d: Dictionary = defs.buildings[b.type]
	if b.type == "pipe" and from_cell == b.pos + DIRS[b.rot]:
		return 0.0
	var cap := float(d.get("water_tank", d.get("capacity", 0.0)))   # 耗水建築的水槽、水管或儲水槽的容量
	return maxf(cap - b.water, 0.0)


## b 能不能收水（給拖曳水管時判斷要不要接上去）。
func accepts_water(b: Building) -> bool:
	var d: Dictionary = defs.buildings[b.type]
	return d.has("water_tank") or b.type == "tank"


## 水管把 amount（本步開始時的水量，所以水每步最多前進一格）送給指向的建築。
func _transfer_pipe(b: Building, amount: float) -> void:
	var nb := building_at(b.pos + DIRS[b.rot])
	if nb == null:
		return
	var moved := minf(amount, water_room(nb, b.pos))
	b.water -= moved
	nb.water += moved
	if b.water < WATER_EPS:
		b.water = 0.0


## 幫浦把本步的產量平均分給相鄰、還有空間的水管和耗水建築；收不下的部分不保留。
func _update_pump(b: Building, dt: float) -> void:
	var targets: Array = []
	for dir in DIRS:
		var nb := building_at(b.pos + dir)
		if nb != null and water_room(nb, b.pos) > 0.0:
			targets.append(nb)
	# 空間小的先分，分不完的量會留給後面的目標
	targets.sort_custom(func(a, c): return water_room(a, b.pos) < water_room(c, b.pos))
	var left := float(defs.buildings.pump.rate) * dt
	for i in targets.size():
		var amount := minf(left / (targets.size() - i), water_room(targets[i], b.pos))
		targets[i].water += amount
		left -= amount


## 儲水槽把存水分給相鄰的水管和耗水建築（不給另一個儲水槽，避免來回倒）。
## start_water 是本步開始時的存水：本步才流進來的水要到下一步才送出，所以水每步最多前進一格。
func _update_tank(b: Building, dt: float, start_water: float) -> void:
	if b.water <= 0.0 or start_water <= 0.0:
		return
	var targets: Array = []
	for dir in DIRS:
		var nb := building_at(b.pos + dir)
		if nb != null and nb.type != "tank" and water_room(nb, b.pos) > 0.0:
			targets.append(nb)
	targets.sort_custom(func(a, c): return water_room(a, b.pos) < water_room(c, b.pos))
	var left := minf(float(defs.buildings.tank.rate) * dt, minf(b.water, start_water))
	for i in targets.size():
		var amount := minf(left / (targets.size() - i), water_room(targets[i], b.pos))
		targets[i].water += amount
		b.water -= amount
		left -= amount
	if b.water < WATER_EPS:
		b.water = 0.0


## 耗掉本步的水，回傳工作速度倍率：沒水是 1，水夠整步是 1 / water_boost，不足一步按比例。
func _use_water(b: Building, dt: float) -> float:
	var d: Dictionary = defs.buildings[b.type]
	if b.water <= 0.0 or not d.has("water_use"):
		return 1.0
	var need := float(d.water_use) * dt
	var used := minf(b.water, need)
	b.water -= used
	if b.water < WATER_EPS:
		b.water = 0.0
	if used > 0.0:
		if b.boost <= 0.0:
			_boosted.append(b)
		b.boost = BOOST_GLOW
	return lerpf(1.0, 1.0 / float(d.water_boost), used / need)


# ---------------------------------------------------------------- 砲塔

func _update_turret(b: Building, dt: float) -> void:
	# 只在裝填中耗水（閒置的砲塔不耗水）
	var was_cooling := b.cooldown > TIME_EPS
	var speed := _use_water(b, dt) if was_cooling else 1.0
	var left := b.cooldown - dt * speed
	b.cooldown = maxf(left, 0.0)
	if b.ammo <= 0 or b.cooldown > TIME_EPS:
		return
	var d: Dictionary = defs.buildings[b.type]
	var c := b.center()
	var target: Enemy = nearest_enemy(c, float(d.range))
	if target == null:
		return
	b.aim = (target.pos - c).angle()
	b.cooldown = float(d.reload)
	if was_cooling and speed > 1.0:
		b.cooldown -= maxf(-left, 0.0)   # 加速時超過的時間算進下一發，射速才不會被 tick 長度吃掉
	b.ammo -= 1
	b.shots += 1
	if d.has("splash"):
		var r := float(d.splash)
		for e in enemies:
			if e.pos.distance_to(target.pos) <= r + e.radius:
				e.hp -= float(d.damage)
		effects.append({"type": "splash", "a": target.pos, "r": r, "t": 0.25, "max": 0.25})
	else:
		target.hp -= float(d.damage)
	effects.append({"type": "shot", "a": c, "b": target.pos, "kind": b.type, "barrel": (b.shots - 1) % 2, "aim": b.aim,
			"t": 0.08, "max": 0.08})


# ---------------------------------------------------------------- 電力（#17）

## 是不是電力建築：發電（power）、用電（power_use）或電力節點（laser_range）。
func is_power(b: Building) -> bool:
	var d: Dictionary = defs.buildings.get(b.type, {})
	return d.has("power") or d.has("power_use") or d.has("laser_range")


func is_node(b: Building) -> bool:
	return defs.buildings.get(b.type, {}).has("laser_range")


func max_links(b: Building) -> int:
	return int(defs.buildings[b.type].max_links)


func _link(a: Building, b: Building) -> void:
	if a == b or a.links.has(b.id):
		return
	a.links.append(b.id)
	b.links.append(a.id)
	power_dirty = true


## 放下電力建築時自動接線（像 Mindustry）。節點：連到 laser_range 內還沒接上電的電力建築，
## 以及還有空位的其他節點，近的先、最多 max_links 條。其他電力建築：連到範圍內最近、還有空位的節點。
## 同樣距離用位置（列、行）決定，結果和字典順序無關。
func _auto_link(b: Building) -> void:
	var c := b.center()
	var near := func(list: Array) -> Array:
		list.sort_custom(func(p, q):
			var dp: float = p.center().distance_to(c)
			var dq: float = q.center().distance_to(c)
			if absf(dp - dq) > 1.0e-6:
				return dp < dq
			return p.pos.y < q.pos.y or (p.pos.y == q.pos.y and p.pos.x < q.pos.x))
		return list
	if is_node(b):
		var reach := float(defs.buildings[b.type].laser_range)
		var found: Array = []
		for o in buildings.values():
			if o != b and is_power(o) and o.center().distance_to(c) <= reach + 1.0e-6:
				found.append(o)
		for o in near.call(found):
			if b.links.size() >= max_links(b):
				break
			if is_node(o):
				if o.links.size() < max_links(o):
					_link(b, o)
			elif o.links.is_empty():
				_link(b, o)
		return
	var nodes: Array = []
	for o in buildings.values():
		if is_node(o) and o.links.size() < max_links(o) and o.center().distance_to(c) <= float(defs.buildings[o.type].laser_range) + 1.0e-6:
			nodes.append(o)
	var sorted: Array = near.call(nodes)
	if not sorted.is_empty():
		_link(sorted[0], b)


## 重算電網：從位置順序的第一棟電力建築開始，沿著連線找出連在一起的建築（工地不算、不導電）。
func _rebuild_grids() -> void:
	grids = []
	for b in buildings.values():
		b.grid = -1
	for b in ordered_buildings():
		if b.grid >= 0 or not is_power(b):
			continue
		var g := {"members": [], "producers": [], "consumers": [], "prod": 0.0, "use": 0.0, "sat": 0.0}
		var index := grids.size()
		var queue: Array = [b]
		b.grid = index
		while not queue.is_empty():
			var cur: Building = queue.pop_front()
			g.members.append(cur)
			for id in cur.links:
				var o: Building = buildings.get(id)
				if o != null and not o.site and o.grid < 0:
					o.grid = index
					queue.append(o)
		var by_pos := func(p, q): return p.pos.y < q.pos.y or (p.pos.y == q.pos.y and p.pos.x < q.pos.x)
		g.members.sort_custom(by_pos)
		for m in g.members:
			var d: Dictionary = defs.buildings[m.type]
			if d.has("power"):
				g.producers.append(m)
			if d.has("power_use"):
				g.consumers.append(m)
		grids.append(g)
	power_dirty = false


## 發電機燒煤；每個電網加總發電和用電，滿足率 = min(1, 發電 ÷ 用電)（沒有用電建築時是 1）。
func _update_power(dt: float) -> void:
	if power_dirty:
		_rebuild_grids()
	for b in buildings_of("generator"):
		_update_generator(b, dt)
	_grid_stats()


## 不推進時間、只照目前狀態重算電網（暫停時拆蓋電力建築，畫面和提示馬上更新）。
func sync_power() -> void:
	ordered_buildings()   # 建築有變的話，這裡會把 power_dirty 設起來
	if power_dirty:
		_rebuild_grids()
		_grid_stats()


## 每個電網的發電、用電、滿足率（照發電機目前有沒有在燒）。
func _grid_stats() -> void:
	for g in grids:
		var prod := 0.0
		for p in g.producers:
			if p.burning:
				prod += float(defs.buildings[p.type].power)
		var use := 0.0
		for q in g.consumers:
			use += float(defs.buildings[q.type].power_use)
		g.prod = prod
		g.use = use
		g.sat = 1.0 if use <= 0.0 else clampf(prod / use, 0.0, 1.0)


## 發電機：這塊煤燒完了就再丟一個（有的話）；有在燒的這一步就發電。
func _update_generator(b: Building, dt: float) -> void:
	if b.fuel <= TIME_EPS and b.inv.get("coal", 0) > 0:
		b.inv["coal"] -= 1
		b.fuel += float(defs.buildings[b.type].time)
	b.burning = b.fuel > TIME_EPS
	if b.burning:
		b.fuel = maxf(b.fuel - dt, 0.0)


## 用電建築這一步的電力滿足率（0..1）；不在電網裡（工地、資料錯）是 0。
func power_satisfaction(b: Building) -> float:
	sync_power()   # 建築變了（工地完工、暫停中拆蓋）就先重算；沒變的話只是檢查兩個旗標
	if b.grid < 0 or b.grid >= grids.size():
		return 0.0
	return float(grids[b.grid].sat)


## 電弧塔：裝填照滿足率前進；打範圍內最近的敵人，電弧再跳到附近 chain 個沒被打到的敵人（每跳傷害乘 chain_falloff）。
func _update_spark_tower(b: Building, dt: float) -> void:
	var d: Dictionary = defs.buildings[b.type]
	var sat := power_satisfaction(b)
	b.cooldown = maxf(b.cooldown - dt * sat, 0.0)
	if sat <= 0.0 or b.cooldown > TIME_EPS:
		return
	var c := b.center()
	var target: Enemy = nearest_enemy(c, float(d.range))
	if target == null:
		return
	b.cooldown = float(d.reload)
	b.aim = (target.pos - c).angle()
	b.shots += 1
	var hit: Array = [target]
	var points: Array = [c, target.pos]
	var damage := float(d.damage)
	target.hp -= damage
	var from := target
	for i in int(d.chain):
		damage *= float(d.chain_falloff)
		var best: Enemy = null
		var best_d := float(d.chain_range)
		for e in enemies:
			if e.hp <= 0.0 or hit.has(e):
				continue
			var dist: float = e.pos.distance_to(from.pos)
			if dist <= best_d:
				best_d = dist
				best = e
		if best == null:
			break
		best.hp -= damage
		hit.append(best)
		points.append(best.pos)
		from = best
	effects.append({"type": "arc", "a": c, "points": points, "t": 0.15, "max": 0.15, "seed": tick_no})


## 修理信標：計時照滿足率前進，每 reload 秒把 range 格內的建築（不含工地）各修 heal 比例的耐久。
func _update_mender(b: Building, dt: float) -> void:
	var d: Dictionary = defs.buildings[b.type]
	var sat := power_satisfaction(b)
	if sat <= 0.0:   # 沒電：不修（reload 比一步還短時也不會因為之前累積的進度修一次）
		return
	b.progress += dt * sat
	if b.progress + TIME_EPS < float(d.reload):
		return
	b.progress = maxf(b.progress - float(d.reload), 0.0)
	var c := b.center()
	var r := float(d.range)
	var healed := false
	for o in ordered_buildings():
		if o.hp < o.max_hp and o.center().distance_to(c) <= r + 1.0e-6:
			o.hp = minf(o.max_hp, o.hp + o.max_hp * float(d.heal))
			healed = true
	effects.append({"type": "mend", "a": c, "r": r, "t": 0.5, "max": 0.5, "healed": healed})


func nearest_enemy(from: Vector2, max_range: float) -> Enemy:
	var best: Enemy = null
	var best_d := max_range
	for e in enemies:
		if e.hp <= 0.0:
			continue
		var dist: float = e.pos.distance_to(from)
		if dist <= best_d:
			best_d = dist
			best = e
	return best


# ---------------------------------------------------------------- Flow Field

## 打穿建築 b 的額外路徑成本（不含走進那一格的成本）。
func building_path_cost(b: Building) -> float:
	return BUILDING_BASE_COST + b.max_hp * BUILDING_HP_COST


## 走進格子 c 的地面成本（不算建築）：空地 1，緊貼岩石或水再加 NEAR_SOLID_COST。走不了是 INF。
func _ground_cost(c: Vector2i) -> float:
	if not _walkable(c):
		return INF
	for dir in DIRS:
		var n: Vector2i = c + dir
		if in_bounds(n) and not _walkable(n):
			return 1.0 + NEAR_SOLID_COST
	return 1.0


## 走進格子 c 的總成本：地面成本，加上打穿格上建築的成本（核心是目標，不加）。
func _cell_cost(c: Vector2i) -> float:
	var cost := _ground_cost(c)
	var b := building_at(c)
	if b != null and b != core and cost < INF:
		cost += building_path_cost(b)
	return cost


## 一張 Flow Field（像 Mindustry）：建築可打穿但很貴，所有敵人照它走；擋路的建築就打掉。
## 缺口夠近就自然繞過去，牆越硬，願意繞的路越遠。
func recompute_flow() -> void:
	flow_dirty = false
	route_cost.clear()
	_dijkstra(flow)


## Dijkstra：從核心往外擴散，算出每格走到核心的最小成本。
func _dijkstra(field: PackedFloat64Array) -> void:
	field.fill(INF)
	if core == null:
		return
	var sources: Array[int] = []
	var starts: Array[float] = []
	for y in core.size:
		for x in core.size:
			sources.append(idx(core.pos + Vector2i(x, y)))
			starts.append(0.0)
	_dijkstra_from(field, sources, starts)


## 走到這些格子就算到了路線點（和 _follow_route 的判斷相同：距離 <= WAYPOINT_RADIUS）。
func _arrival_cells(waypoint: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var r := int(ceil(WAYPOINT_RADIUS))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := waypoint + Vector2i(dx, dy)
			if in_bounds(c) and _walkable(c) and Vector2(c).distance_to(Vector2(waypoint)) <= WAYPOINT_RADIUS:
				cells.append(c)
	return cells


## 路線點的成本場：和 flow 同樣的成本（建築可打穿，成本依耐久）。
## 終點是整個抵達範圍。擴散時每格的成本算在「出發格」上（field[n] = field[c] + 成本(n)），
## 所以抵達格的初值是「走進它的成本 − 1」（只扣掉每格都有的基本步費）：空地 0，貼著岩石或水 1；
## 有建築再加 building_path_cost()，旁邊的空格就是打穿它的 1 + building_path_cost()。
func _route_cost_field(waypoint: Vector2i) -> PackedFloat64Array:
	if not route_cost.has(waypoint):
		var field := PackedFloat64Array()
		field.resize(w * h)
		field.fill(INF)
		var sources: Array[int] = []
		var starts: Array[float] = []
		for c in _arrival_cells(waypoint):
			sources.append(idx(c))
			starts.append(_cell_cost(c) - 1.0)
		_dijkstra_from(field, sources, starts)
		route_cost[waypoint] = field
	return route_cost[waypoint]


## Dijkstra：從 sources（起始成本 starts）往外擴散，field 要先填好 INF。
func _dijkstra_from(field: PackedFloat64Array, sources: Array[int], starts: Array[float]) -> void:
	var heap_p: Array[float] = []
	var heap_i: Array[int] = []
	for k in sources.size():
		var i := sources[k]
		if starts[k] < field[i]:
			field[i] = starts[k]
			_heap_push(heap_p, heap_i, starts[k], i)
	while not heap_i.is_empty():
		var top := _heap_pop(heap_p, heap_i)
		var d: float = top[0]
		var ci: int = top[1]
		if d > field[ci]:
			continue
		var c := Vector2i(ci % w, ci / w)
		for dir in DIRS:
			var n := c + dir
			if not in_bounds(n):
				continue
			var cost := _cell_cost(n)
			if cost >= INF:
				continue
			var nd := d + cost
			var ni := idx(n)
			if nd < field[ni]:
				field[ni] = nd
				_heap_push(heap_p, heap_i, nd, ni)


func flow_at(c: Vector2i) -> float:
	return flow[idx(c)] if in_bounds(c) else INF


## 在 field 上挑出周圍四格中成本最低的格子（都沒有更低就回傳原格）。
func _best_neighbor(cell: Vector2i, field_at: Callable) -> Vector2i:
	var best := cell
	var best_v: float = field_at.call(cell)
	for dir in DIRS:
		var n := cell + dir
		var v: float = field_at.call(n)
		if v < best_v:
			best_v = v
			best = n
	return best


func _heap_push(hp: Array[float], hi: Array[int], p: float, i: int) -> void:
	hp.append(p)
	hi.append(i)
	var k := hp.size() - 1
	while k > 0:
		var parent := (k - 1) / 2
		if hp[parent] <= hp[k]:
			break
		_heap_swap(hp, hi, k, parent)
		k = parent


func _heap_pop(hp: Array[float], hi: Array[int]) -> Array:
	var result := [hp[0], hi[0]]
	var last := hp.size() - 1
	_heap_swap(hp, hi, 0, last)
	hp.pop_back()
	hi.pop_back()
	var k := 0
	var n := hp.size()
	while true:
		var l := k * 2 + 1
		var r := l + 1
		var m := k
		if l < n and hp[l] < hp[m]:
			m = l
		if r < n and hp[r] < hp[m]:
			m = r
		if m == k:
			break
		_heap_swap(hp, hi, k, m)
		k = m
	return result


func _heap_swap(hp: Array[float], hi: Array[int], a: int, b: int) -> void:
	var tp := hp[a]
	hp[a] = hp[b]
	hp[b] = tp
	var ti := hi[a]
	hi[a] = hi[b]
	hi[b] = ti


# ---------------------------------------------------------------- 敵人與波次

func spawn_enemy(type: String, pos: Vector2, hp_scale: float = 1.0) -> Enemy:
	var d: Dictionary = defs.enemies[type]
	var e := Enemy.new()
	e.id = next_id
	next_id += 1
	e.type = type
	e.pos = pos
	e.max_hp = float(d.hp) * hp_scale
	e.hp = e.max_hp
	e.speed = float(d.speed)
	e.dps = float(d.dps)
	e.radius = float(d.radius)
	e.reward = int(d.reward)
	e.attack_range = maxf(ENEMY_MIN_RANGE, float(d.get("range", ENEMY_DEFAULT_RANGE)) + rng.randf_range(-0.5, 0.5))
	e.reload = maxf(float(d.get("reload", ENEMY_DEFAULT_RELOAD)), TICK)
	e.shot_damage = float(d.get("damage", e.dps * e.reload))
	e.offset = Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22))
	enemies.append(e)
	return e


func _update_enemy(e: Enemy, dt: float) -> void:
	var cell := Vector2i(floori(e.pos.x), floori(e.pos.y))
	e.animation_time += dt
	e.is_moving = false
	e.cooldown = maxf(e.cooldown - dt, 0.0)
	# 建築蓋在敵人腳下：朝它開火
	var here := building_at(cell)
	if here != null:
		_enemy_shoot(e, here)
		return
	if _follow_route(e, cell, dt):
		return
	if not _walk_field(e, cell, flow, dt):
		_move_toward(e, Vector2(cell) + Vector2(0.5, 0.5), dt)   # 走不到核心（地形封死）：原地待命


## 沿成本場 field 走一步（第 1 關的核心場和第 2 關的路線點場共用，像 Mindustry 的地面單位）：
## 下一格有建築擋路就停下來打它（核心也是）；路是空的就走過去，射程內有建築順便開火、不停下。
## 回傳 false 代表周圍沒有更低的格子（已經到了，或走不到）。
func _walk_field(e: Enemy, cell: Vector2i, field: PackedFloat64Array, dt: float) -> bool:
	var next := _best_neighbor(cell, func(c): return field[idx(c)] if in_bounds(c) else INF)
	if next == cell:
		return false
	var blocker := building_at(next)
	if blocker != null:
		# 站在自己的格子裡打它（射程下限 ENEMY_MIN_RANGE 保證打得到）
		_move_toward(e, Vector2(cell) + Vector2(0.5, 0.5) + e.offset, dt)
		_enemy_shoot(e, blocker)
		return true
	if e.cooldown <= TIME_EPS:   # 冷卻中不會開火，不必搜尋
		var passing := nearest_building(e.pos, e.attack_range)
		if passing != null:
			_enemy_shoot(e, passing)
	_move_toward(e, Vector2(next) + Vector2(0.5, 0.5) + e.offset, dt)
	return true


## 敵人還有路線點時朝下一個點走，規則和第一關相同（_walk_field）。
## 回傳 false 代表路線走完了，改用 Flow Field 攻向核心。
func _follow_route(e: Enemy, cell: Vector2i, dt: float) -> bool:
	while not e.route.is_empty() and Vector2(cell).distance_to(Vector2(e.route[0])) <= WAYPOINT_RADIUS:
		e.route.remove_at(0)
	if e.route.is_empty():
		return false
	if not _walk_field(e, cell, _route_cost_field(e.route[0]), dt):
		e.route.clear()
		return false
	return true


## 找出離 from 最近、且在 max_range 格內的建築（距離從建築中心算，同距離時取先掃到的，結果固定）。
func nearest_building(from: Vector2, max_range: float) -> Building:
	var ri := int(ceil(max_range)) + 1
	var cx := floori(from.x)
	var cy := floori(from.y)
	var best: Building = null
	var best_d := INF
	for y in range(cy - ri, cy + ri + 1):
		for x in range(cx - ri, cx + ri + 1):
			var b := building_at(Vector2i(x, y))
			if b == null or b == best:
				continue
			var dist := from.distance_to(b.center())
			if dist <= max_range + float(b.size) * 0.5 and dist < best_d:
				best_d = dist
				best = b
	return best


## 敵人朝建築 b 發射一顆子彈（冷卻結束且在射程內才會發射）。
func _enemy_shoot(e: Enemy, b: Building) -> void:
	if e.cooldown > TIME_EPS:
		return
	var tc := b.center()
	if e.pos.distance_to(tc) > e.attack_range + float(b.size) * 0.5:
		return
	e.cooldown = e.reload
	projectiles.append({"pos": e.pos, "from": e.pos, "tid": b.id, "dmg": e.shot_damage, "kind": e.type})
	e.shot_heading = Vector2.UP.angle_to(tc - e.pos)
	e.heading = e.shot_heading
	e.shot_at = e.animation_time


## 攻擊姿勢的長度（秒）。和裝填時間無關，裝填很快的敵人也會擺完整個姿勢。
const SHOT_POSE_TIME := 0.24


## 距離最近一次開火過了幾秒。
static func since_shot(e: Enemy) -> float:
	return e.animation_time - e.shot_at


## 敵人現在面向哪裡：剛開火的 SHOT_POSE_TIME 秒內面向目標，其餘時間面向行進方向（畫面與死亡特效共用）。
static func facing(e: Enemy) -> float:
	return e.shot_heading if since_shot(e) < SHOT_POSE_TIME else e.heading


## 子彈追著目標建築飛行；抵達時造成傷害，目標已被拆掉則子彈消失。
func _update_projectiles(dt: float) -> void:
	var live: Array = []
	for p in projectiles:
		var b: Building = buildings.get(p.tid)
		if b == null:
			continue
		var tc := b.center()
		var step_len := ENEMY_BULLET_SPEED * dt
		if p.pos.distance_to(tc) <= step_len:
			var acid: bool = p.kind == "brute"
			var duration := 0.85 if acid else 0.24
			effects.append({"type": "acid_hit" if acid else "slime_hit", "a": tc,
				"t": duration, "max": duration})
			damage_building(b, p.dmg)
			if state != "playing":
				break
		else:
			p.pos = p.pos.move_toward(tc, step_len)
			live.append(p)
	projectiles = live


func _move_toward(e: Enemy, target: Vector2, dt: float) -> void:
	var step := e.pos.move_toward(target, e.speed * dt) - e.pos
	if not step.is_zero_approx():
		e.heading = Vector2.UP.angle_to(step)
		e.is_moving = true
		e.distance_walked += step.length()
	e.pos += step


func start_next_wave() -> void:
	if wave >= max_wave or state != "playing":
		return
	wave += 1
	wave_timer = float(rules.wave_interval)
	var hp_scale := 1.0 + float(rules.hp_growth) * (wave - 1)
	if rules.has("wave_list"):
		var entry: Dictionary = rules.wave_list[wave - 1]
		for type in entry.enemies:
			for i in int(entry.enemies[type]):
				spawn_queue.append({"type": type, "hp": float(entry.get("hp", hp_scale))})
		return
	var wv: Dictionary = rules.waves
	var crawlers := int(wv.crawler_base) + wave * int(wv.crawler_per_wave)
	var brutes := maxi(0, wave - int(wv.brute_start_wave) + 1) * int(wv.brute_per_wave)
	if wave == max_wave:
		brutes += int(wv.final_bonus_brutes)
	for i in crawlers:
		spawn_queue.append({"type": "crawler", "hp": hp_scale})
	for i in brutes:
		spawn_queue.append({"type": "brute", "hp": hp_scale})


func _update_waves(dt: float) -> void:
	if wave < max_wave:
		wave_timer -= dt
		if wave_timer <= 0.0:
			start_next_wave()
	# 出生冷卻一律隨時間遞減（佇列空的時候也是），提前開波不會縮短間隔。
	# 連續出怪時保留跨步的剩餘時間（間隔不是步長的整數倍也不會被捨到下一步，平均剛好是 spawn_interval）；
	# 佇列空著時不累積，下一波的第一隻照舊立刻出生。
	var fresh := spawn_timer <= 0.0   # 冷卻已歸零（佇列閒置過）：這一隻從頭計間隔，不拿這一步的時間當額度
	spawn_timer -= dt
	if not spawn_queue.is_empty() and not spawns.is_empty():
		if spawn_timer <= TIME_EPS:
			var interval := float(rules.spawn_interval)
			spawn_timer = interval if fresh else maxf(spawn_timer + interval, 0.0)
			var s: Dictionary = spawn_queue.pop_front()
			var at := spawn_rr % spawns.size()
			var turn := spawn_rr / spawns.size()
			spawn_rr += 1
			var e := spawn_enemy(s.type, Vector2(spawns[at]) + Vector2(0.5, 0.5), s.hp)
			if at < spawn_routes.size() and not spawn_routes[at].is_empty():
				e.route = spawn_routes[at][turn % spawn_routes[at].size()].duplicate()
	else:
		spawn_timer = maxf(spawn_timer, 0.0)
	if wave >= max_wave and spawn_queue.is_empty() and enemies.is_empty():
		state = "won"


# ---------------------------------------------------------------- 主迴圈

func ordered_buildings() -> Array:
	if _order_dirty:
		_ordered = buildings.values().filter(func(b): return not b.site)   # 工地完工前不運作
		_ordered.sort_custom(func(a, b): return a.pos.y < b.pos.y or (a.pos.y == b.pos.y and a.pos.x < b.pos.x))
		_by_type.clear()
		for b in _ordered:   # 依類型分組（保持位置順序），每個 tick 就不用掃全部建築好幾遍
			if not _by_type.has(b.type):
				_by_type[b.type] = []
			_by_type[b.type].append(b)
		_logistics = _ordered.filter(func(b): return LOGISTICS_TYPES.has(b.type))
		_turrets = _ordered.filter(func(b): return b.type == "turret" or b.type == "cannon")
		_order_dirty = false
		power_dirty = true   # 建築變了（新蓋、拆掉、工地完工）：電網要重算
	return _ordered


## 某個類型的建築，位置順序。
func buildings_of(type: String) -> Array:
	ordered_buildings()
	return _by_type.get(type, [])


func step(dt: float = TICK) -> void:
	if state != "playing":
		return
	time += dt
	tick_no += 1
	if flow_dirty:
		recompute_flow()
	_update_construction(dt)   # 先施工：這一步完工的建築這一步就開始運作
	ordered_buildings()
	if not _boosted.is_empty():   # 只處理有加速標記的建築
		for b in _boosted:
			b.boost = maxf(b.boost - dt, 0.0)
		_boosted = _boosted.filter(func(b): return b.boost > 0.0)
	# 0. 水：水管和儲水槽只送出本步開始時的水量（一步一格），幫浦再注入
	var tanks: Array = buildings_of("tank")
	var tank_start: Array = tanks.map(func(b): return b.water)
	var pipes: Array = buildings_of("pipe")
	if not pipes.is_empty():
		var carried := {}
		for b in pipes:
			if b.water > 0.0:
				carried[b] = b.water
		for b in carried:
			_transfer_pipe(b, carried[b])
	for b in buildings_of("pump"):
		_update_pump(b, dt)
	for i in tanks.size():
		_update_tank(tanks[i], dt, tank_start[i])
	# 1. 物流：先在格內推進，再依位置順序交貨（與建造順序無關）
	for b in buildings_of("conveyor"):
		_move_conveyor(b, dt)
	for b in _logistics:
		match b.type:
			"conveyor": _transfer_conveyor(b)
			"drill": _update_drill(b, dt)
			"smelter": _update_smelter(b, dt)
			"router": _push_out(b)
	# 交叉器在物流之後一起出貨：分流器已經送完、熔爐已經加工，下游的狀態不看左右擺放（更新順序）
	for b in buildings_of("junction"):
		_update_junction(b)
	# 電力：發電機燒這一步送到的煤，再算每個電網的滿足率（用電建築這一步照它運作）
	_update_power(dt)
	# 2. 戰鬥：本步送到的彈藥一律可用。機槍塔與加農砲依位置順序一起更新（與原本相同）
	for b in _turrets:
		_update_turret(b, dt)
	for b in buildings_of("spark_tower"):
		_update_spark_tower(b, dt)
	for b in buildings_of("mender"):
		_update_mender(b, dt)
	for e in enemies:
		if e.hp <= 0.0:
			continue   # 這一步已被砲塔擊殺的敵人不再行動
		_update_enemy(e, dt)
		if state != "playing":
			break
	if state == "playing":
		_update_projectiles(dt)
	var alive: Array = []
	for e in enemies:
		if e.hp > 0.0:
			alive.append(e)
		else:
			kills += 1
			resources["copper"] = resources.get("copper", 0) + e.reward
			if e.type == "brute":
				effects.append({"type": "flower_death", "a": e.pos, "radius": e.radius,
					"heading": facing(e), "t": 0.56, "max": 0.56})
			else:
				effects.append({"type": "boom", "a": e.pos, "t": 0.25, "max": 0.25})
	enemies = alive
	if state == "playing":
		_update_waves(dt)
	var live_fx: Array = []
	for fx in effects:
		fx.t -= dt
		if fx.t > 0.0:
			live_fx.append(fx)
	effects = live_fx
