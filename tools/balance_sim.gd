extends SceneTree
## Headless balance report: compares the current defs with the v0.4.1 balance numbers.
## Run:  godot --headless --path . -s tools/balance_sim.gd
##
## For each config it searches for the fewest turrets (placed near the core on the real map, ammo
## refilled every tick so only firepower matters) that survive all waves, then estimates the copper
## that defense costs and how many copper drills it needs. A rough guide for tuning, not a
## replacement for playtesting: real players also use walls and cannons.
##
## Options (after "--"):
##   --from=N          start the turret search at N (the result is then "first win from N", not "fewest")
##   --only-current    skip the v0.4.1 baseline
##   --set=path=value  try a number without editing defs.json, e.g. --set=enemies.brute.hp=200
##                     (applies to the current config only; the path must name an existing number)

const Defs = preload("res://scripts/defs.gd")
const World = preload("res://scripts/world.gd")

const MAX_TURRETS := 16
const WINDOW := 40.0          ## seconds; the busiest window of this length sets the ammo supply needed
const CLEAR_TIME := 400.0     ## extra time after the last wave starts before a run counts as a timeout

## The baseline is the full v0.4.1 definitions file, saved next to this tool, so neither editing
## data/defs.json nor --set changes it. (It has no ore_layout, so the v0.4.1 ore positions are used.)
const BASELINE_PATH := "res://tools/defs_v041.json"

var start_k := 1


func _initialize() -> void:
	var file_defs := Defs.load_defs()
	var err := Defs.validate(file_defs)
	if err != "":
		_die("defs.json is invalid: " + err)
		return
	var cur := file_defs.duplicate(true)
	var only_current := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):
			var n := arg.trim_prefix("--from=")
			if not n.is_valid_int() or int(n) < 1 or int(n) > MAX_TURRETS:
				_die("--from needs a whole number from 1 to %d: %s" % [MAX_TURRETS, arg])
				return
			start_k = int(n)
		elif arg == "--only-current":
			only_current = true
		elif arg.begins_with("--set="):
			var e := _apply_set(cur, arg)
			if e != "":
				_die(e)
				return
		else:
			_die("unknown option: %s" % arg)
			return
	err = Defs.validate(cur)
	if err == "":
		err = _sim_preconditions(cur)
	if err != "":
		_die("the --set values make the defs invalid: " + err)
		return
	var a := {}
	if not only_current:
		var old := Defs.load_defs(BASELINE_PATH)
		err = Defs.validate(old, false)   # the baseline is the old v0.4.1 format: no levels or categories
		if err == "":
			err = _sim_preconditions(old)
		if err != "":
			_die("the v0.4.1 baseline %s is invalid: %s" % [BASELINE_PATH, err])
			return
		a = _report("baseline: v0.4.1 (%s)" % BASELINE_PATH.get_file(), old)
		if a.status == "error":
			return
	var b := _report("current defs" + (" with --set" if cur != file_defs else ""), cur)
	if b.status == "error":
		return
	print("")
	if a.is_empty():
		print("no baseline (--only-current)")
	elif a.status == "won" and b.status == "won" and a.from == 1 and b.from == 1 and not a.undetermined and not b.undetermined:
		print("fewest turrets   baseline %d  ->  current %d" % [a.k, b.k])
		print("drills overall   baseline %.1f  ->  current %.1f" % [a.drills, b.drills])
		print("drills for ammo in the busiest %ds   baseline %.1f  ->  current %.1f" % [int(WINDOW), a.peak_drills, b.peak_drills])
	else:
		print("not compared: both configs need a fewest-turret count (search from 1, no timeouts)")
	quit(0)


## Things the report relies on that Defs.validate() does not require.
func _sim_preconditions(defs: Dictionary) -> String:
	var t := float(defs.buildings.drill.time)
	if not is_finite(t) or t <= 0.0:
		return "buildings.drill.time must be a positive number"
	var tdef: Dictionary = defs.buildings.turret
	var per_copper := int(tdef.ammo.get("copper", 0))
	if per_copper <= 0:
		return "the turret must use copper as ammo for this report"
	if per_copper > int(defs.rules.max_ammo):
		return "rules.max_ammo (%d) is below the shots one copper gives (%d), so turrets can never reload" % [int(defs.rules.max_ammo), per_copper]
	for item in tdef.cost:
		if item != "copper" and int(tdef.cost[item]) > 0:
			return "the report only prices copper, but turrets also cost %s" % item
	return ""


func _die(msg: String) -> void:
	printerr("balance_sim: " + msg)
	quit(2)


## Returns an error message, or "" when the value was applied.
func _apply_set(d: Dictionary, arg: String) -> String:
	var body := arg.trim_prefix("--set=")
	var eq := body.rfind("=")
	if eq <= 0 or eq == body.length() - 1:
		return "--set needs path=value: %s" % arg
	var path := body.substr(0, eq)
	var value := body.substr(eq + 1)
	if not value.is_valid_float():
		return "--set value is not a number: %s" % arg
	# path parts are dictionary keys or, inside lists, indexes from 0 (e.g. rules.ore_layout.copper.0.1)
	var parts := path.split(".")
	var node = d
	for i in parts.size():
		var key = _step_key(node, parts[i])
		if key == null:
			return "--set path does not exist: %s" % path
		if i < parts.size() - 1:
			node = node[key]
		else:
			if typeof(node[key]) != TYPE_FLOAT and typeof(node[key]) != TYPE_INT:
				return "--set path is not a number: %s" % path
			node[key] = float(value)
	print("set %s = %s" % [path, value])
	return ""


## The key for one path part: the part itself for a dictionary, an in-range index for a list, else null.
func _step_key(node, part: String):
	if typeof(node) == TYPE_DICTIONARY:
		return part if node.has(part) else null
	if typeof(node) == TYPE_ARRAY and part.is_valid_int() and int(part) >= 0 and int(part) < node.size():
		return int(part)
	return null


func _report(label: String, defs: Dictionary) -> Dictionary:
	print("== %s" % label)
	var probe := World.new(defs)
	if probe.error != "":
		_die("cannot build the map for %s: %s" % [label, probe.error])
		return {"status": "error"}
	var ore := _ore_stats(probe)
	print("copper ore tiles %d, mean distance to core centre %.1f, nearest %.1f" % [ore.count, ore.mean, ore.nearest])
	var r := {}
	var timeouts := 0
	for k in range(start_k, MAX_TURRETS + 1):
		var run := _run(defs, k)
		print("  turrets %2d: %-7s t=%5.0fs core %4.0f/%d  turrets left %d  shots %d" % [
			k, run.state, run.time, run.core_hp, int(defs.buildings.core.hp), run.turrets_left, run.shots])
		if run.state == "timeout":
			timeouts += 1
		if run.state == "won":
			r = run
			r["k"] = k
			break
	if r.is_empty():
		print("  no win with %d..%d turrets%s" % [start_k, MAX_TURRETS, " (%d runs timed out)" % timeouts if timeouts > 0 else ""])
		return {"status": "none", "from": start_k}
	# "fewest" only when every smaller count was tried and actually lost
	r["from_k"] = start_k
	r["undetermined"] = timeouts > 0
	if start_k == 1 and timeouts == 0:
		print("  fewest turrets: %d" % r.k)
	elif timeouts > 0:
		print("  won with %d turrets; fewest undetermined (%d smaller runs timed out)" % [r.k, timeouts])
	else:
		print("  first win searching from %d turrets: %d" % [start_k, r.k])
	var tdef: Dictionary = defs.buildings.turret
	var drill_t := float(defs.buildings.drill.time)
	var per_drill := _mined(r.time, drill_t)   # copper one drill makes over the game
	var start_cu := int(defs.rules.start_resources.get("copper", 0))
	var build: int = r.k * int(tdef.cost.get("copper", 0))
	# Two views of the build cost: all turrets at once with only the start copper, and over the whole
	# game, where kill rewards (paid into the core) can also pay for building.
	print("  build %d copper: %d short with only the start copper (%d); %d short with start + all kill rewards (%d)" % [
		build, maxi(build - start_cu, 0), start_cu, maxi(build - start_cu - int(r.reward), 0), start_cu + int(r.reward)])
	# Ammo cannot come from the core: turrets only reload from copper delivered by belts from drills.
	var ammo := 0
	for s in r.turret_shots:
		ammo += ceili(float(s) / float(tdef.ammo.copper))
	var game_short: int = maxi(build - start_cu - int(r.reward), 0) + ammo
	var out := {"status": "won", "from": r.from_k, "k": r.k, "drills": INF, "peak_drills": INF, "undetermined": r.undetermined}
	if per_drill <= 0:
		print("  a drill makes no copper in %.0f s, so drills cannot supply the %d copper needed" % [r.time, game_short])
		return out
	var drills := float(game_short) / float(per_drill)
	print("  ammo %d copper, all from drills; one drill makes %d per game -> %.1f drills overall" % [ammo, per_drill, drills])
	var peak_copper_s: float = float(r.peak_shots) / float(tdef.ammo.copper) / WINDOW
	var peak_drills := peak_copper_s * maxf(drill_t, World.TICK)
	print("  busiest %ds: %d shots = %.2f copper/s -> %.1f drills just to keep turrets fed" % [int(WINDOW), r.peak_shots, peak_copper_s, peak_drills])
	print("  copper mined by 4 drills before wave 1 (not counting belt travel): %d" % (4 * _mined(float(defs.rules.first_wave_delay), drill_t)))
	out.drills = drills
	out.peak_drills = peak_drills
	return out


## Copper one drill makes in secs: one per drill.time, and never more than one per simulation step.
func _mined(secs: float, drill_t: float) -> int:
	var ticks := int(floorf(secs / World.TICK + 1.0e-6))
	return mini(int(floorf(secs / drill_t + 1.0e-6)), ticks)


## Every enemy of every wave, by the same formula as World.start_next_wave().
func _total_enemies(defs: Dictionary) -> int:
	var wv: Dictionary = defs.rules.waves
	var n := 0
	for wave in range(1, int(defs.rules.max_wave) + 1):
		n += int(wv.crawler_base) + wave * int(wv.crawler_per_wave)
		n += maxi(0, wave - int(wv.brute_start_wave) + 1) * int(wv.brute_per_wave)
	return n + int(wv.final_bonus_brutes)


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
	var w := World.new(defs)   # the real game map: 48x32, default seed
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
	var turrets: Array = []
	for c in cells:
		if turrets.size() >= k:
			break
		# leave a gap between turrets so they don't wall off the core by themselves
		var ok := true
		for t in turrets:
			if absi(t.pos.x - c.x) + absi(t.pos.y - c.y) < 2:
				ok = false
		if ok and w.place("turret", c):
			turrets.append(w.building_at(c))
	w.resources["copper"] = int(defs.rules.start_resources.get("copper", 0))   # so kill rewards can be measured
	var reward := 0
	var max_ammo := int(defs.rules.max_ammo)
	# time limit: the last wave starts, every queued enemy spawns, then CLEAR_TIME to finish
	var cap := float(defs.rules.first_wave_delay) + float(defs.rules.wave_interval) * (int(defs.rules.max_wave) - 1) \
			+ float(defs.rules.spawn_interval) * _total_enemies(defs) + CLEAR_TIME
	var window_ticks := int(round(WINDOW / World.TICK))
	var ring := PackedInt32Array()
	ring.resize(window_ticks)
	var ring_sum := 0
	var peak := 0
	var tick := 0
	while w.state == "playing" and w.time < cap:
		var before_shots: Array = []
		for t in turrets:
			if w.buildings.has(t.id):
				t.ammo = max_ammo
			before_shots.append(t.shots)
		var before: int = int(w.resources.copper)
		w.step()
		# shots come from the same turret objects as before the step, so a turret that fires and is
		# destroyed in the same step still counts
		var tick_shots := 0
		for i in turrets.size():
			tick_shots += turrets[i].shots - int(before_shots[i])
		var slot := tick % window_ticks
		ring_sum += tick_shots - ring[slot]
		ring[slot] = tick_shots
		peak = maxi(peak, ring_sum)
		tick += 1
		reward += maxi(int(w.resources.copper) - before, 0)
	var left := 0
	var per_turret: Array = []
	for t in turrets:
		per_turret.append(t.shots)
		if w.buildings.has(t.id):
			left += 1
	var total := 0
	for s in per_turret:
		total += s
	var state := w.state if w.state != "playing" else "timeout"
	return {"state": state, "time": w.time, "core_hp": w.core.hp if w.core else 0.0,
		"turrets_left": left, "shots": total, "turret_shots": per_turret, "reward": reward, "peak_shots": peak}
