extends SceneTree
## 第 3 關的平衡模擬（headless，不用人玩）：一個「機器人」在核心附近蓋好兵工廠和砲塔，
## 用固定的收入餵它們，然後一路模擬到贏、輸或時間到，印出結果。
## 它只測戰鬥和節奏（兵種對敵方基地、蟲子對我方核心），不測挖礦和輸送帶，所以真人的結果會不同；
## 拿它來比較不同數值，真正的試玩紀錄還是要人玩。
##
## 用法：godot --headless --path . -s res://tools/assault_sim.gd -- --income=4 --alloy=0.4 --light=2 --heavy=1 --turrets=6
##   --income   每秒的銅（兵工廠和砲塔共用）    --alloy    每秒的合金（重型兵工廠用）
##   --light    輕型兵工廠的數量                 --heavy    重型兵工廠的數量
##   --turrets  核心旁的我方砲塔數量             --limit    最長模擬幾秒（預設 1800）
##   --seed     地圖種子

const World = preload("res://scripts/world.gd")
const Defs = preload("res://scripts/defs.gd")


func _initialize() -> void:
	var opt := {"income": 4.0, "alloy": 0.4, "light": 2.0, "heavy": 1.0, "turrets": 6.0, "limit": 1800.0, "seed": float(World.DEFAULT_SEED)}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=")
			if opt.has(kv[0]):
				opt[kv[0]] = float(kv[1])
	var defs := Defs.load_defs()
	var problem := Defs.validate(defs)
	if problem != "":
		printerr("FAILED: " + problem)
		quit(1)
		return
	var w := World.new(defs, World.DEFAULT_W, World.DEFAULT_H, int(opt.seed), true, defs.levels[2])
	if w.error != "":
		printerr("FAILED: " + w.error)
		quit(1)
		return
	w.resources.copper = 100000
	w.resources.ingot = 1000
	var factories: Array = []
	var heavies: Array = []
	var turrets: Array = []
	for i in int(opt.light):
		var b := _put(w, "factory", factories + heavies + turrets)
		if b != null:
			factories.append(b)
	for i in int(opt.heavy):
		var b := _put(w, "heavy_factory", factories + heavies + turrets)
		if b != null:
			heavies.append(b)
	for i in int(opt.turrets):
		var b := _put(w, "turret", factories + heavies + turrets)
		if b != null:
			turrets.append(b)
	w.finish_all_sites()
	w.resources.copper = 0
	w.resources.ingot = 0
	var copper := 0.0
	var alloy := 0.0
	var limit := float(opt.limit)
	var peak := 0
	while w.state == "playing" and w.time < limit:
		copper += float(opt.income) * World.TICK
		alloy += float(opt.alloy) * World.TICK
		# 被蟲子打爆的建築不再餵（offer() 不檢查建築還在不在）
		factories = factories.filter(func(b): return w.buildings.has(b.id))
		heavies = heavies.filter(func(b): return w.buildings.has(b.id))
		turrets = turrets.filter(func(b): return w.buildings.has(b.id))
		for t in turrets:   # 先補砲塔的彈藥（守住核心優先，像真人玩家），剩下的銅才給兵工廠
			if copper >= 1.0 and w.offer(t, "copper", Vector2i(-1, -1)):
				copper -= 1.0
		for f in factories:
			if copper >= 1.0 and w.offer(f, "copper", Vector2i(-1, -1)):
				copper -= 1.0
		for f in heavies:
			if alloy >= 1.0 and w.offer(f, "ingot", Vector2i(-1, -1)):
				alloy -= 1.0
			elif copper >= 1.0 and w.offer(f, "copper", Vector2i(-1, -1)):
				copper -= 1.0
		w.step()
		peak = maxi(peak, w.units.size())
	var enemy_hp := 0.0
	for c in w.enemy_cores:
		enemy_hp += c.hp
	var result: String = w.state if w.state != "playing" else "timeout"
	print("result=%s time=%d:%02d waves=%d/%d units_built=%d units_lost=%d peak_units=%d kills=%d enemy_core_hp=%d player_core_hp=%d factories=%d+%d turrets=%d income=%.1f alloy=%.1f" % [
			result, int(w.time) / 60, int(w.time) % 60, w.wave, w.max_wave, w.units_built, w.units_lost, peak, w.kills, ceili(enemy_hp), ceili(w.core.hp),
			factories.size(), heavies.size(), turrets.size(), float(opt.income), float(opt.alloy)])
	quit(0)


## 核心附近（距離 3 到 9 格）第一個放得下 type、而且和已經放的建築隔開一格的地方。
func _put(w: World, type: String, taken: Array) -> World.Building:
	var center := w.core.center()
	for r in range(3, 10):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := Vector2i(floori(center.x) + dx, floori(center.y) + dy)
				var apart := true
				for b in taken:
					if maxi(absi(b.pos.x - c.x), absi(b.pos.y - c.y)) < 2:
						apart = false
				if apart and w.can_place(type, c) == "" and w.place(type, c):
					return w.building_at(c)
	return null
