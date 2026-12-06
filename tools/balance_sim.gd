extends SceneTree
## Headless balance report: compares the current defs with the old (v0.4.1) numbers.
## Run:  godot --headless --path . -s tools/balance_sim.gd
##
## For each config it finds the fewest turrets (placed near the core on the real map, ammo refilled
## every tick so only firepower matters) that survive all waves, then estimates how much copper that
## defense costs over a game and how many copper drills are needed to pay for it.
## This is a rough guide for tuning, not a replacement for playtesting.

const Defs = preload("res://scripts/defs.gd")
const World = preload("res://scripts/world.gd")

const MAX_TURRETS := 16
const TIME_CAP := 1200.0
const WINDOW := 40.0   ## seconds; the busiest window of this length sets the ammo supply needed

## v0.4.1 numbers, so the report always shows old vs new.
const OLD := {
	"buildings.drill.time": 1.4,
	"buildings.wall.cost.copper": 6,
	"enemies.crawler.hp": 30, "enemies.crawler.dps": 10,
	"enemies.brute.hp": 140, "enemies.brute.dps": 30,
}


var start_k := 1


## Options (after "--"):  --from=N  start the turret search at N
##                         --only-current  skip the v0.4.1 baseline
##                         --set=path=value  try a value without editing defs.json, e.g. --set=enemies.brute.hp=175
func _initialize() -> void:
	var cur := Defs.load_defs()
	var only_current := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):
			start_k = maxi(1, int(arg.trim_prefix("--from=")))
		elif arg == "--only-current":
			only_current = true
		elif arg.begins_with("--set="):
			var kv := arg.trim_prefix("--set=").split("=")
			_set_path(cur, kv[0], float(kv[1]))
			print("set %s = %s" % [kv[0], kv[1]])
	var a := {"drills": NAN, "turrets": 0}
	if not only_current:
		var old := cur.duplicate(true)
		for k in OLD:
			_set_path(old, k, OLD[k])
		old.rules.ore_layout = World.ORE_LAYOUT_V041.duplicate(true)
		a = _report("old (v0.4.1)", old)
	var b := _report("current defs", cur)
	print("")
	print("drills needed  old %.1f  ->  current %.1f   (x%.2f)" % [a.drills, b.drills, b.drills / maxf(a.drills, 0.01)])
	print("min turrets    old %d  ->  current %d" % [a.turrets, b.turrets])
	print("ammo drills    old %.1f  ->  current %.1f" % [a.get("ammo_drills", NAN), b.get("ammo_drills", NAN)])
	quit(0)


func _set_path(d: Dictionary, path: String, value) -> void:
	var parts := path.split(".")
	var node: Dictionary = d
	for i in parts.size() - 1:
		node = node[parts[i]]
	node[parts[-1]] = value


func _report(label: String, defs: Dictionary) -> Dictionary:
	print("== %s" % label)
	var probe := _make_world(defs)
	var ore := _ore_stats(probe)
	print("copper ore tiles %d, mean distance to core centre %.1f, nearest %.1f" % [ore.count, ore.mean, ore.nearest])
	var best := {}
	for k in range(start_k, MAX_TURRETS + 1):
		var r := _run(defs, k)
		print("  turrets %2d: %-4s t=%5.0fs core %4.0f/%d  turrets left %d  shots %d" % [
			k, r.state, r.time, r.core_hp, int(defs.buildings.core.hp), r.turrets_left, r.shots])
		if r.state == "won":
			best = r
			best["turrets"] = k
			break
	if best.is_empty():
		print("  no win with up to %d turrets" % MAX_TURRETS)
		return {"drills": INF, "turrets": MAX_TURRETS + 1}
	var tdef: Dictionary = defs.buildings.turret
	var shots_per_copper := float(tdef.ammo.copper)
	var need: int = best.turrets * int(tdef.cost.copper) + ceili(best.shots / shots_per_copper)
	var have: int = int(defs.rules.start_resources.copper) + int(best.reward)
	var per_drill: float = best.time / float(defs.buildings.drill.time)
	var drills := maxf(float(need - have), 0.0) / per_drill
	print("  copper: defense %d (turrets + ammo), start + kill rewards %d, one drill makes %.0f per game -> %.1f drills" % [
		need, have, per_drill, drills])
	print("  copper by wave 1 from 4 drills: %d" % int(4 * float(defs.rules.first_wave_delay) / float(defs.buildings.drill.time)))
	# ammo has to arrive while the turrets are firing: copper per second in the busiest window
	var peak_copper_s: float = best.peak_shots / shots_per_copper / WINDOW
	var ammo_drills: float = peak_copper_s * float(defs.buildings.drill.time)
	print("  busiest %ds: %d shots = %.2f copper/s -> %.1f drills just to keep turrets fed" % [int(WINDOW), best.peak_shots, peak_copper_s, ammo_drills])
	return {"drills": drills, "turrets": best.turrets, "ammo_drills": ammo_drills}


func _make_world(defs: Dictionary) -> World:
	return World.new(defs)   # the real game map: 48x32, default seed


func _ore_stats(w: World) -> Dictionary:
	var cc := w.core.center()
	var n := 0
	var sum := 0.0
	var nearest := INF
	for y in w.h:
		for x in w.w:
			if w.get_terrain(Vector2i(x, y)) == World.T_COPPER:
				var dist := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(cc)
				n += 1
				sum += dist
				nearest = minf(nearest, dist)
	return {"count": n, "mean": sum / maxf(n, 1), "nearest": nearest}


func _run(defs: Dictionary, k: int) -> Dictionary:
	var w := _make_world(defs)
	w.resources["copper"] = 1000000
	var cc := w.core.center()
	var cells: Array = []
	for y in w.h:
		for x in w.w:
			var c := Vector2i(x, y)
			var dist := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(cc)
			if dist >= 3.0 and dist <= 7.0 and float(x) < cc.x and w.can_place("turret", c) == "":
				cells.append(c)
	cells.sort_custom(func(p, q):
		return absf(p.y + 0.5 - cc.y) * 2.0 + absf(p.x + 0.5 - cc.x) < absf(q.y + 0.5 - cc.y) * 2.0 + absf(q.x + 0.5 - cc.x))
	var placed: Array = []
	for c in cells:
		if placed.size() >= k:
			break
		# leave a gap between turrets so they don't wall off the core by themselves
		var ok := true
		for p in placed:
			if absi(p.x - c.x) + absi(p.y - c.y) < 2:
				ok = false
		if ok and w.place("turret", c):
			placed.append(c)
	var reward_total := 0
	var window_shots := {}
	var max_ammo := int(defs.rules.max_ammo)
	var shots := 0
	while w.state == "playing" and w.time < TIME_CAP:
		for b in w.buildings.values():
			if b.type == "turret":
				b.ammo = max_ammo
		var before: int = int(w.resources.copper)
		var alive := w.enemies.size()
		var turret_shots := {}
		for b in w.buildings.values():
			if b.type == "turret":
				turret_shots[b.id] = b.shots
		w.step()
		var tick_shots := 0
		for b in w.buildings.values():
			if b.type == "turret":
				tick_shots += b.shots - int(turret_shots.get(b.id, b.shots))
		shots += tick_shots
		var bucket := int(w.time / WINDOW)
		window_shots[bucket] = int(window_shots.get(bucket, 0)) + tick_shots
		var gained: int = w.resources.copper - before
		if gained > 0:
			reward_total += gained
	var left := 0
	for b in w.buildings.values():
		if b.type == "turret":
			left += 1
	return {"state": w.state if w.state != "playing" else "cap", "time": w.time, "core_hp": w.core.hp if w.core else 0.0,
		"turrets_left": left, "shots": shots, "reward": reward_total,
		"peak_shots": window_shots.values().max() if not window_shots.is_empty() else 0}
