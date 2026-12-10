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
##   --from=N          start the turret search at N (the result is then "first win from N", not "fewest");
##                     the search starts at 0 turrets when cannons are placed, else at 1
##   --only-current    skip the baseline
##   --baseline=PATH   compare with another defs file (default: the v0.4.1 file below), e.g.
##                     --baseline=res://tools/defs_pre20.json (main before the second balance round, #20:
##                     data/defs.json at commit 024e167; Level 1 numbers equal v0.5.0, and it has Level 2)
##   --cannons=N       place N cannons first (ammo refilled too), then search the turret count;
##                     compare with 0 to see what cannons are worth
##   --level=N         use level N's map, spawns and waves (default: the rules map and waves, = Level 1)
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
var from_given := false
var cannons := 0
var level_index := -1   ## -1: no level (the rules map and waves); otherwise an index into defs.levels
var baseline_path := BASELINE_PATH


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
			if not n.is_valid_int() or int(n) < 0 or int(n) > MAX_TURRETS:
				_die("--from needs a whole number from 0 to %d: %s" % [MAX_TURRETS, arg])
				return
			start_k = int(n)
			from_given = true
		elif arg == "--only-current":
			only_current = true
		elif arg.begins_with("--cannons="):
			var n := arg.trim_prefix("--cannons=")
			if not n.is_valid_int() or int(n) < 0 or int(n) > 8:
				_die("--cannons needs a whole number from 0 to 8: %s" % arg)
				return
			cannons = int(n)
		elif arg.begins_with("--level="):
			var n := arg.trim_prefix("--level=")
			if not n.is_valid_int() or int(n) < 1 or int(n) > file_defs.levels.size():
				_die("--level needs a level number from 1 to %d: %s" % [file_defs.levels.size(), arg])
				return
			level_index = int(n) - 1
		elif arg.begins_with("--baseline="):
			baseline_path = arg.trim_prefix("--baseline=")
		elif arg.begins_with("--set="):
			var e := _apply_set(cur, arg)
			if e != "":
				_die(e)
				return
		else:
			_die("unknown option: %s" % arg)
			return
	if not from_given and cannons > 0:
		start_k = 0   # cannons alone may already hold
	err = Defs.validate(cur)
	if err == "":
		err = _sim_preconditions(cur)
	if err != "":
		_die("the --set values make the defs invalid: " + err)
		return
	var a := {}
	if not only_current:
		var old := Defs.load_defs(baseline_path)
		# an old baseline (v0.4.1) has no levels or categories: check only what it has; a newer one is checked fully
		err = Defs.validate(old, old.has("levels"))
		if err == "" and level_index >= 0 and (not old.has("levels") or old.levels.size() <= level_index):
			err = "it has no level %d" % (level_index + 1)
		if err == "":
			err = _sim_preconditions(old)
		if err != "":
			_die("the baseline %s is invalid: %s" % [baseline_path, err])
			return
		a = _report("baseline: %s" % baseline_path.get_file(), old)
		if a.status == "error":
			return
	var b := _report("current defs" + (" with --set" if cur != file_defs else ""), cur)
	if b.status == "error":
		return
	print("")
	if a.is_empty():
		print("no baseline (--only-current)")
	elif a.status == "won" and b.status == "won" and a.fewest and b.fewest:
		print("fewest turrets   baseline %d  ->  current %d" % [a.k, b.k])
		print("copper drills overall   baseline %.1f  ->  current %.1f" % [a.drills, b.drills])
		print("copper drills for ammo in the busiest %ds   baseline %.1f  ->  current %.1f" % [int(WINDOW), a.peak_drills, b.peak_drills])
		if a.coal_drills > 0.0 or b.coal_drills > 0.0:
			print("coal drills overall   baseline %.1f  ->  current %.1f" % [a.coal_drills, b.coal_drills])
			print("coal drills for cannons in the busiest %ds   baseline %.1f  ->  current %.1f" % [int(WINDOW), a.peak_coal_drills, b.peak_coal_drills])
	else:
		print("not compared: both configs need a fewest-turret count (full search, no timeouts)")
	quit(0)


## Things the report relies on that Defs.validate() does not require.
func _sim_preconditions(defs: Dictionary) -> String:
	var t := float(defs.buildings.drill.time)
	if not is_finite(t) or t <= 0.0:
		return "buildings.drill.time must be a positive number"
	var level := _level(defs)
	if cannons == 0 and _turret_problem(defs) != "":   # with cannons, turret limits only matter once the search adds one
		return _turret_problem(defs)
	if cannons > 0:
		if not defs.buildings.has("cannon") or not Defs.allowed_in_level(defs, "cannon", level):
			return "cannons cannot be built on this level"
		var cdef: Dictionary = defs.buildings.cannon
		var per_ingot := int(cdef.ammo.get("ingot", 0))
		if per_ingot <= 0:
			return "the cannon must use alloy (ingot) as ammo for this report"
		if per_ingot > int(defs.rules.max_ammo):
			return "rules.max_ammo (%d) is below the shots one alloy gives (%d), so cannons can never reload" % [int(defs.rules.max_ammo), per_ingot]
		for item in cdef.cost:
			if item != "copper" and item != "ingot" and int(cdef.cost[item]) > 0:
				return "the report only prices copper and alloy, but cannons also cost %s" % item
	return ""


## Why turrets can't be part of the search on this level, or "".
func _turret_problem(defs: Dictionary) -> String:
	if not Defs.allowed_in_level(defs, "turret", _level(defs)):
		return "turrets cannot be built on this level (add --cannons=N to try cannons only)"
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


## A smelter batch takes whole simulation steps (progress resets when it finishes), like World._update_smelter().
func _batch_time(defs: Dictionary) -> float:
	return ceili(float(defs.buildings.smelter.time) / World.TICK - 1.0e-6) * World.TICK


## Why alloy can't be made on this level with this recipe, or "" when smelters can supply it.
func _alloy_problem(defs: Dictionary) -> String:
	if not defs.buildings.has("smelter") or not Defs.allowed_in_level(defs, "smelter", _level(defs)):
		return "smelters cannot be built on this level"
	if not Defs.allowed_in_level(defs, "drill", _level(defs)):
		return "drills cannot be built on this level, so the smelter gets no copper or coal"
	var sdef: Dictionary = defs.buildings.smelter
	if int(sdef.output.get("ingot", 0)) <= 0:
		return "the smelter does not make alloy"
	for item in sdef.input:
		if item != "copper" and item != "coal" and int(sdef.input[item]) > 0:
			return "the smelter needs %s, which this report cannot price (only copper and coal from drills)" % item
	var batch := 0
	for item in sdef.output:
		batch += int(sdef.output[item])
	if batch > World.BUFFER_CAP:
		return "one smelter batch (%d) does not fit its output buffer (%d)" % [batch, World.BUFFER_CAP]
	for item in sdef.input:
		if int(sdef.input[item]) > World.BUFFER_CAP:
			return "the smelter needs %d %s per batch, more than its input buffer holds (%d)" % [int(sdef.input[item]), item, World.BUFFER_CAP]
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


func _level(defs: Dictionary) -> Dictionary:
	return defs.levels[level_index] if level_index >= 0 else {}


func _world(defs: Dictionary) -> World:
	return World.new(defs, World.DEFAULT_W, World.DEFAULT_H, World.DEFAULT_SEED, true, _level(defs))


func _report(label: String, defs: Dictionary) -> Dictionary:
	var where := "level %d" % (level_index + 1) if level_index >= 0 else "rules map (Level 1)"
	print("== %s, %s, %d cannon%s" % [label, where, cannons, "" if cannons == 1 else "s"])
	var probe := _world(defs)
	if probe.error != "":
		_die("cannot build the map for %s: %s" % [label, probe.error])
		return {"status": "error"}
	var ore := _ore_stats(probe)
	print("copper ore tiles %d, mean distance to core centre %.1f, nearest %.1f" % [ore.count, ore.mean, ore.nearest])
	var r := {}
	var timeouts := 0
	var max_k := MAX_TURRETS
	var turret_problem := _turret_problem(defs)
	if turret_problem != "":
		max_k = 0
		print("  cannons only: %s" % turret_problem)
	for k in range(start_k, max_k + 1):
		var run := _run(defs, k)
		if run.state == "short":
			print("  only %d cannon(s) and %d turret(s) fit near the core (asked for %d and %d); stopping the search" % [run.placed_cannons, run.placed_turrets, cannons, k])
			break
		print("  turrets %2d: %-7s t=%5.0fs core %4.0f/%d  turrets left %d  shots %d%s" % [
			k, run.state, run.time, run.core_hp, int(defs.buildings.core.hp), run.turrets_left, run.shots,
			"  cannon shots %d" % run.cannon_shots if cannons > 0 else ""])
		if run.state == "timeout":
			timeouts += 1
		if run.state == "won":
			r = run
			r["k"] = k
			break
	if r.is_empty():
		print("  no win with %d..%d turrets%s" % [start_k, max_k, " (%d runs timed out)" % timeouts if timeouts > 0 else ""])
		return {"status": "none", "from": start_k}
	# "fewest" only when every smaller count was tried and actually lost
	r["from_k"] = start_k
	r["undetermined"] = timeouts > 0
	var lowest := 0 if cannons > 0 else 1
	if start_k <= lowest and timeouts == 0:
		print("  fewest turrets: %d" % r.k)
	elif timeouts > 0:
		print("  won with %d turrets; fewest undetermined (%d smaller runs timed out)" % [r.k, timeouts])
	else:
		print("  first win searching from %d turrets: %d" % [start_k, r.k])
	var tdef: Dictionary = defs.buildings.turret
	var drill_t := float(defs.buildings.drill.time)
	var per_drill := _mined(r.time, drill_t)   # copper (or coal) one drill makes over the game
	var start: Dictionary = Defs.level_rules(defs, _level(defs)).start_resources
	var start_cu := int(start.get("copper", 0))
	var build: int = r.k * int(tdef.cost.get("copper", 0))
	var build_alloy := 0
	if cannons > 0:
		build += cannons * int(defs.buildings.cannon.cost.get("copper", 0))
		build_alloy = cannons * int(defs.buildings.cannon.cost.get("ingot", 0))
	# Two views of the build cost: everything at once with only the start copper, and over the whole
	# game, where kill rewards (paid into the core) can also pay for building.
	print("  build %d copper: %d short with only the start copper (%d); %d short with start + all kill rewards (%d)" % [
		build, maxi(build - start_cu, 0), start_cu, maxi(build - start_cu - int(r.reward), 0), start_cu + int(r.reward)])
	# Ammo cannot come from the core: guns only reload from items delivered by belts.
	var ammo := 0
	for shots in r.turret_shots:
		ammo += ceili(float(shots) / float(tdef.ammo.copper))
	var game_short: int = maxi(build - start_cu - int(r.reward), 0) + ammo
	var coal_needed := 0
	var peak_coal_drills := 0.0
	var supply_ok := true
	if cannons > 0:
		var cdef: Dictionary = defs.buildings.cannon
		var ammo_alloy := 0
		for shots in r.cannon_shots_each:   # each cannon loads whole alloy
			ammo_alloy += ceili(float(shots) / float(cdef.ammo.ingot))
		var make_alloy := maxi(build_alloy - int(start.get("ingot", 0)), 0) + ammo_alloy
		var problem := _alloy_problem(defs)
		if problem != "":
			supply_ok = false
			print("  cannons: build %d alloy + ammo %d alloy (%d shots), but %s, so this defense cannot be supplied" % [build_alloy, ammo_alloy, r.cannon_shots, problem])
		else:
			var sdef: Dictionary = defs.buildings.smelter
			var per_batch := int(sdef.output.ingot)
			var batches := ceili(float(make_alloy) / float(per_batch))   # smelters work in whole batches
			var alloy_cu := batches * int(sdef.input.get("copper", 0))
			coal_needed = batches * int(sdef.input.get("coal", 0))
			game_short += alloy_cu
			print("  cannons: build %d alloy (%d from the start stock) + ammo %d alloy (%d shots) -> %d smelter batches = %d copper + %d coal" % [
				build_alloy, mini(build_alloy, int(start.get("ingot", 0))), ammo_alloy, r.cannon_shots, batches, alloy_cu, coal_needed])
			var alloy_s := float(r.peak_cannon_shots) / float(cdef.ammo.ingot) / WINDOW
			peak_coal_drills = alloy_s * float(sdef.input.get("coal", 0)) / per_batch * maxf(drill_t, World.TICK)
			print("  busiest %ds for cannons alone: %d shots = %.2f alloy/s -> %.1f smelters (%.3f s per batch), %.1f coal drills" % [
				int(WINDOW), r.peak_cannon_shots, alloy_s, alloy_s * _batch_time(defs) / per_batch, _batch_time(defs), peak_coal_drills])
	var out := {"status": "won", "from": r.from_k, "k": r.k, "drills": INF, "peak_drills": INF, "coal_drills": INF,
		"peak_coal_drills": INF, "undetermined": r.undetermined, "fewest": start_k <= lowest and timeouts == 0}
	if not supply_ok:
		return out
	if per_drill <= 0:
		print("  a drill makes nothing in %.0f s, so drills cannot supply the %d copper needed" % [r.time, game_short])
		return out
	var drills := float(game_short) / float(per_drill)
	print("  ammo %d copper, all from drills; one drill makes %d per game -> %.1f copper drills overall%s" % [
		ammo, per_drill, drills, " (+ %.1f coal drills)" % (float(coal_needed) / float(per_drill)) if coal_needed > 0 else ""])
	# the busiest window counts turret copper and the copper inside cannon alloy in the same 40 s
	var peak_copper_s: float = float(r.peak_copper) / WINDOW
	var peak_drills := peak_copper_s * maxf(drill_t, World.TICK)
	print("  busiest %ds: %.1f copper%s = %.2f copper/s -> %.1f copper drills just to keep the guns fed" % [
		int(WINDOW), r.peak_copper, " (turret ammo + copper in cannon alloy)" if cannons > 0 else " of turret ammo", peak_copper_s, peak_drills])
	print("  copper mined by 4 drills before wave 1 (not counting belt travel): %d" % (4 * _mined(float(Defs.level_rules(defs, _level(defs)).first_wave_delay), drill_t)))
	out.drills = drills
	out.peak_drills = peak_drills
	out.coal_drills = float(coal_needed) / float(per_drill)
	out.peak_coal_drills = peak_coal_drills
	return out


## Copper one drill makes in secs: one per drill.time, and never more than one per simulation step.
func _mined(secs: float, drill_t: float) -> int:
	var ticks := int(floorf(secs / World.TICK + 1.0e-6))
	return mini(int(floorf(secs / drill_t + 1.0e-6)), ticks)


## Every enemy of every wave, by the same formula as World.start_next_wave().
func _total_enemies(defs: Dictionary) -> int:
	var rules := Defs.level_rules(defs, _level(defs))
	if rules.has("wave_list"):
		var count := 0
		for entry in rules.wave_list:
			for type in entry.enemies:
				count += int(entry.enemies[type])
		return count
	var wv: Dictionary = rules.waves
	var n := 0
	for wave in range(1, int(rules.max_wave) + 1):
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
	var w := _world(defs)   # the real game map, default seed
	w.resources["copper"] = 1000000
	w.has_drone = false   # the sim places a fixed defense: no build range and no construction
	w.resources["ingot"] = 1000000
	var cc := w.core.center()
	var cells: Array = []
	for y in w.h:
		for x in w.w:
			var c := Vector2i(x, y)
			var dist := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(cc)
			# Level 1 enemies come from the left; other levels from several sides, so use every side there
			if dist >= 3.0 and dist <= 7.0 and (level_index >= 1 or float(x) < cc.x) \
					and (w.can_place("turret", c) == "" or w.can_place("cannon", c) == ""):
				cells.append(c)
	cells.sort_custom(func(p, q):
		return absf(p.y + 0.5 - cc.y) * 2.0 + absf(p.x + 0.5 - cc.x) < absf(q.y + 0.5 - cc.y) * 2.0 + absf(q.x + 0.5 - cc.x))
	var turrets: Array = []
	var guns: Array = []   # cannons, placed first on the best cells
	for c in cells:
		if guns.size() >= cannons:
			break
		var free := true
		for g in guns:
			if absi(g.pos.x - c.x) + absi(g.pos.y - c.y) < 2:
				free = false
		if free and w.place("cannon", c):
			guns.append(w.building_at(c))
	for c in cells:
		if turrets.size() >= k:
			break
		if w.building_at(c) != null:
			continue
		# leave a gap between turrets so they don't wall off the core by themselves
		var ok := true
		for t in turrets + guns:
			if absi(t.pos.x - c.x) + absi(t.pos.y - c.y) < 2:
				ok = false
		if ok and w.place("turret", c):
			turrets.append(w.building_at(c))
	w.finish_all_sites()   # the sim compares firepower: the defense starts built (build time is not part of it)
	if guns.size() < cannons or turrets.size() < k:
		return {"state": "short", "placed_cannons": guns.size(), "placed_turrets": turrets.size()}
	w.resources["copper"] = int(Defs.level_rules(defs, _level(defs)).start_resources.get("copper", 0))   # so kill rewards can be measured
	var reward := 0
	var max_ammo := int(defs.rules.max_ammo)
	# time limit: the last wave starts, every queued enemy spawns, then CLEAR_TIME to finish
	var rules := Defs.level_rules(defs, _level(defs))
	var cap := float(rules.first_wave_delay) + float(rules.wave_interval) * (int(w.max_wave) - 1) \
			+ float(rules.spawn_interval) * _total_enemies(defs) + CLEAR_TIME
	var window_ticks := int(round(WINDOW / World.TICK))
	var ring := PackedInt32Array()
	ring.resize(window_ticks)
	var ring_sum := 0
	var peak := 0
	var gun_ring := PackedInt32Array()
	gun_ring.resize(window_ticks)
	var gun_sum := 0
	var gun_peak := 0
	# copper per tick in one window: turret ammo plus the copper inside the alloy cannons fire
	var cu_per_turret_shot := 1.0 / float(defs.buildings.turret.ammo.get("copper", 1))
	var cu_per_cannon_shot := 0.0
	if cannons > 0 and defs.buildings.has("smelter") and int(defs.buildings.smelter.output.get("ingot", 0)) > 0:
		var sdef: Dictionary = defs.buildings.smelter
		cu_per_cannon_shot = float(sdef.input.get("copper", 0)) / float(sdef.output.ingot) / float(defs.buildings.cannon.ammo.ingot)
	var cu_ring := PackedFloat64Array()
	cu_ring.resize(window_ticks)
	var cu_sum := 0.0
	var cu_peak := 0.0
	var tick := 0
	while w.state == "playing" and w.time < cap:
		var before_shots: Array = []
		var before_gun: Array = []
		for g in guns:
			if w.buildings.has(g.id):
				g.ammo = max_ammo
			before_gun.append(g.shots)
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
		var gun_shots := 0
		for i in guns.size():
			gun_shots += guns[i].shots - int(before_gun[i])
		gun_sum += gun_shots - gun_ring[slot]
		gun_ring[slot] = gun_shots
		gun_peak = maxi(gun_peak, gun_sum)
		var tick_cu := tick_shots * cu_per_turret_shot + gun_shots * cu_per_cannon_shot
		cu_sum += tick_cu - cu_ring[slot]
		cu_ring[slot] = tick_cu
		cu_peak = maxf(cu_peak, cu_sum)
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
	var cannon_total := 0
	var cannon_each: Array = []
	for g in guns:
		cannon_total += g.shots
		cannon_each.append(g.shots)
	var state := w.state if w.state != "playing" else "timeout"
	return {"state": state, "time": w.time, "core_hp": w.core.hp if w.core else 0.0,
		"turrets_left": left, "shots": total, "turret_shots": per_turret, "reward": reward, "peak_shots": peak,
		"cannon_shots": cannon_total, "cannon_shots_each": cannon_each, "peak_cannon_shots": gun_peak, "peak_copper": cu_peak}
