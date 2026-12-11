extends SceneTree
## CoreForge 原創美術產生器：所有貼圖都由這個腳本用程式畫出來（不使用外部素材）。
## 風格參考團隊的素材方向：橄欖灰軍用金屬、斜切邊角、鉚釘、黃黑警示條；食人花甲蟲、橘色爬蟲；像素風礦物。
##
## 檢查（預設，不寫檔）：assets/ 下的 PNG 剛好是這個腳本的輸出（不多也不少），逐像素相同；否則回傳 1：
##   godot --headless --path . -s tools/art_gen.gd
## 重新產生（覆寫 assets/ 下的 PNG，必須明確指定）：
##   godot --headless --path . -s tools/art_gen.gd -- --write
##
## 圖集排版必須和 scripts/game.gd 一致：
##   crawler-walk.png   8 格 × 64×64，朝上（Rect2(frame * 64, 0, 64, 64)）
##   brute-flower.png   4×4 格，朝上；列 0 走路、列 1 吐酸（用第 0、3 格）、列 2 死亡、列 3 待機
##   ore-veins.png      2×2：欄 = 變化，列 0 銅、列 1 煤
##   conveyor.png       4 格橫排 × 128，朝上（往上走）；V 形紋每格往上移 1/4 週期
##   conveyor-corner.png 4 格橫排 × 128，從左邊進、往上出（轉軸在左上角）；右轉時左右翻過來畫
##   pipe-arm.png       管身從中心往上到邊緣；每個接口轉過去畫一次，pipe-hub.png 蓋在中心
##   pump-rotor.png、drone.png：葉輪、機身（朝上），位置和大小見 scripts/sprite_layout.gd
##   terrain.png        4×3 格 × 128×128：欄 = 變化，列 0 地面、列 1 岩石、列 2 水（每格上下左右無縫相接）
##   ore-icons.png      2×2：銅 (0,0)、煤 (1,0)、合金 (0,1)
##   miner-drill.png    8 格橫排，轉一圈的三分之一（鑽頭三重對稱，循環無接縫）
##   turret-head.png    朝上，轉軸在 53.5% 高，兩根砲管在中線 ±1.4/38 寬、頂端在 14% 高
##   cannon-head.png    朝上，轉軸在 62% 高，砲口在 12% 高
##   factory.png、heavy-factory.png：中間的組裝坑（遊戲在上面畫生產中的兵種），位置見 scripts/sprite_layout.gd
##   unit-light.png、unit-heavy.png：俯視、朝上（砲口在上），中心是兵種的位置
##   container.png：存量表（遊戲在上面畫各種物品的存量條）、unloader.png：中間的物品槽（遊戲畫目前選的物品顏色），位置見 sprite_layout.gd

const GameScript = preload("res://scripts/weapon_heads.gd")   ## 砲頭幾何和畫面程式共用（這個檔不載入貼圖，沒有圖也能重建）
const Layout = preload("res://scripts/sprite_layout.gd")      ## 火光、水位、水道、旋翼的位置，和畫面程式共用
const SS := 2   ## 超取樣倍數：先畫大兩倍再縮小，邊緣自然平滑

# 調色盤（橄欖灰金屬）
const M_SHADOW := Color("1b1e19")
const M_DARK := Color("2d312a")
const M_BASE := Color("454b40")
const M_MID := Color("5a6153")
const M_LIGHT := Color("79806f")
const M_HI := Color("9ca290")
const RIVET := Color("a7ad9b")
const HAZARD_Y := Color("d8ad2f")
const HAZARD_K := Color("1d1d1a")
const COPPER_ACCENT := Color("ed9d4d")
const CANNON_ACCENT := Color("79c9ff")
const CORE_GLOW := Color("5fd3ff")


## 畫布：座標用「設計單位」（輸出像素），內部乘上 SS。
class Canvas:
	var img: Image
	var k: float

	func _init(w: int, h: int, scale: int) -> void:
		k = scale
		img = Image.create_empty(w * scale, h * scale, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

	func _put(x: int, y: int, c: Color) -> void:
		if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
			return
		if c.a >= 1.0:
			img.set_pixel(x, y, c)
		else:
			img.set_pixel(x, y, img.get_pixel(x, y).blend(c))

	func rect(x: float, y: float, w: float, h: float, c: Color) -> void:
		var r := Rect2i(roundi(x * k), roundi(y * k), roundi(w * k), roundi(h * k))
		if c.a >= 1.0:
			img.fill_rect(r, c)
			return
		for py in range(r.position.y, r.end.y):
			for px in range(r.position.x, r.end.x):
				_put(px, py, c)

	## 斜面方塊：上、左亮，下、右暗。
	func bevel(x: float, y: float, w: float, h: float, t: float, base: Color, light: Color, dark: Color) -> void:
		rect(x, y, w, h, base)
		poly(PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w - t, y + t), Vector2(x + t, y + t)]), light)
		poly(PackedVector2Array([Vector2(x, y), Vector2(x + t, y + t), Vector2(x + t, y + h - t), Vector2(x, y + h)]), light.lerp(base, 0.35))
		poly(PackedVector2Array([Vector2(x, y + h), Vector2(x + t, y + h - t), Vector2(x + w - t, y + h - t), Vector2(x + w, y + h)]), dark)
		poly(PackedVector2Array([Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x + w - t, y + h - t), Vector2(x + w - t, y + t)]), dark.lerp(base, 0.3))

	## 斜切四角的方塊（八角形）。
	func chamfer(x: float, y: float, w: float, h: float, cut: float, c: Color) -> void:
		poly(octagon(x, y, w, h, cut), c)

	static func octagon(x: float, y: float, w: float, h: float, cut: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x + cut, y), Vector2(x + w - cut, y), Vector2(x + w, y + cut), Vector2(x + w, y + h - cut),
			Vector2(x + w - cut, y + h), Vector2(x + cut, y + h), Vector2(x, y + h - cut), Vector2(x, y + cut)])

	func poly(pts: PackedVector2Array, c: Color) -> void:
		var scaled := PackedVector2Array()
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in pts:
			var q := p * k
			scaled.append(q)
			lo = lo.min(q)
			hi = hi.max(q)
		for py in range(floori(lo.y), ceili(hi.y) + 1):
			for px in range(floori(lo.x), ceili(hi.x) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(px + 0.5, py + 0.5), scaled):
					_put(px, py, c)

	## 旋轉的橢圓（angle 弧度，0 = rx 沿 x 軸）。
	func ellipse(cx: float, cy: float, rx: float, ry: float, angle: float, c: Color) -> void:
		var rr := maxf(rx, ry) * k
		var ca := cos(angle)
		var sa := sin(angle)
		for py in range(floori(cy * k - rr), ceili(cy * k + rr) + 1):
			for px in range(floori(cx * k - rr), ceili(cx * k + rr) + 1):
				var dx := (px + 0.5) / k - cx
				var dy := (py + 0.5) / k - cy
				var u := dx * ca + dy * sa
				var v := -dx * sa + dy * ca
				if (u * u) / (rx * rx) + (v * v) / (ry * ry) <= 1.0:
					_put(px, py, c)

	func circle(cx: float, cy: float, r: float, c: Color) -> void:
		ellipse(cx, cy, r, r, 0.0, c)

	func ring(cx: float, cy: float, r0: float, r1: float, c: Color) -> void:
		for py in range(floori((cy - r1) * k), ceili((cy + r1) * k) + 1):
			for px in range(floori((cx - r1) * k), ceili((cx + r1) * k) + 1):
				var d := Vector2((px + 0.5) / k - cx, (py + 0.5) / k - cy).length()
				if d >= r0 and d <= r1:
					_put(px, py, c)

	## 球面明暗的圓：左上亮、右下暗。
	func shaded_circle(cx: float, cy: float, r: float, base: Color) -> void:
		for py in range(floori((cy - r) * k), ceili((cy + r) * k) + 1):
			for px in range(floori((cx - r) * k), ceili((cx + r) * k) + 1):
				var d := Vector2((px + 0.5) / k - cx, (py + 0.5) / k - cy)
				if d.length() <= r:
					var lit := clampf(-(d.x + d.y) / (r * 1.6), -1.0, 1.0)
					_put(px, py, base.lightened(lit * 0.35) if lit > 0.0 else base.darkened(-lit * 0.35))

	func line(a: Vector2, b: Vector2, width: float, c: Color) -> void:
		var n := (b - a).orthogonal().normalized() * width * 0.5
		poly(PackedVector2Array([a + n, b + n, b - n, a - n]), c)

	## 黃黑斜紋警示條。
	func hazard(x: float, y: float, w: float, h: float, period: float) -> void:
		for py in range(roundi(y * k), roundi((y + h) * k)):
			for px in range(roundi(x * k), roundi((x + w) * k)):
				var band := floori(((px + py) / k) / period)
				_put(px, py, HAZARD_Y if band % 2 == 0 else HAZARD_K)

	func rivet(cx: float, cy: float, r: float) -> void:
		circle(cx + r * 0.25, cy + r * 0.25, r, M_SHADOW)
		circle(cx, cy, r, RIVET)
		circle(cx - r * 0.3, cy - r * 0.3, r * 0.4, Color.WHITE.lerp(RIVET, 0.5))

	## 金屬髒污：已經畫過的像素隨機變亮或變暗一點（固定種子，結果可重現）。
	func grime(rng: RandomNumberGenerator, amount: float) -> void:
		for py in img.get_height():
			for px in img.get_width():
				var c := img.get_pixel(px, py)
				if c.a <= 0.0:
					continue
				var n := rng.randf_range(-amount, amount)
				img.set_pixel(px, py, c.lightened(n) if n > 0.0 else c.darkened(-n))

	func finish() -> Image:
		var out := img.duplicate()
		out.resize(img.get_width() / int(k), img.get_height() / int(k), Image.INTERPOLATE_LANCZOS)
		return out


# ---------------------------------------------------------------- 建築

const BELT := Color("23251f")       ## 輸送帶橡膠
const TREAD := Color("3b3e34")      ## V 形紋
const TREAD_HI := Color("5a5e50")
const WATER_DEEP := Color("1d4560")
const WATER_HI := Color("6cc6f2")
const FIRE_DARK := Color("3a1a10")
const JUNCTION_ACCENT := Color("d8a640")
const POWER := Color("f2c14e")      ## 電力的顏色（節點、線圈、連線）
const MEND := Color("7fe3a0")       ## 修理信標的綠色
const LIGHT_UNIT := Color("4de0d0") ## 輕型兵種／兵工廠的青色（和 defs.json units.light.color 同色系）
const HEAVY_UNIT := Color("4fb3ff") ## 重型兵種／兵工廠的藍色（units.heavy.color）
const ALLOY := Color("8fd8ff")      ## 合金的顏色（items.ingot.color）
const TRACK := Color("26281f")      ## 履帶、輪胎


## 護欄：一條直的金屬條（左亮右暗）加鉚釘。
func _rail(cv: Canvas, x: float, y: float, w: float, h: float, rivets: Array) -> void:
	cv.rect(x, y, w, h, M_BASE)
	cv.rect(x, y, 3, h, M_LIGHT)
	cv.rect(x + w - 3, y, 3, h, M_DARK)
	for ry: float in rivets:
		cv.rivet(x + w * 0.5, ry, 2.4)


## 輸送帶（直、朝上）：4 格動畫。兩側護欄、中間橡膠帶，V 形紋（尖端朝前）每格往上移 8（週期 32，上下接得起來）。
func conveyor() -> Image:
	var strip := Image.create_empty(128 * Layout.BELT_FRAMES, 128, false, Image.FORMAT_RGBA8)
	for f in Layout.BELT_FRAMES:
		var cv := Canvas.new(128, 128, SS)
		cv.rect(16, 0, 96, 128, BELT)
		var shift := f * 32.0 / Layout.BELT_FRAMES
		for i in range(-1, 6):
			var y := i * 32.0 - shift
			cv.line(Vector2(24, y + 15), Vector2(64, y), 7, TREAD)
			cv.line(Vector2(64, y), Vector2(104, y + 15), 7, TREAD)
			cv.line(Vector2(26, y + 12.5), Vector2(64, y - 2.0), 2, TREAD_HI)
			cv.line(Vector2(64, y - 2.0), Vector2(102, y + 12.5), 2, TREAD_HI)
		cv.rect(16, 0, 4, 128, M_SHADOW)
		cv.rect(108, 0, 4, 128, M_SHADOW)
		_rail(cv, 0, 0, 16, 128, [20.0, 64.0, 108.0])
		_rail(cv, 112, 0, 16, 128, [20.0, 64.0, 108.0])
		strip.blit_rect(cv.finish(), Rect2i(0, 0, 128, 128), Vector2i(f * 128, 0))
	return strip


## 輸送帶轉角（從左邊進、往上出，轉軸在左上角）：四分之一圓的帶子（半徑 0.12～0.88 格），
## 內外兩圈護欄，右下角是底板。4 格動畫：橫紋沿弧線往出口（角度變小）移。
func conveyor_corner() -> Image:
	var strip := Image.create_empty(128 * Layout.BELT_FRAMES, 128, false, Image.FORMAT_RGBA8)
	var r_in := 128.0 * 0.12
	var r_out := 128.0 * 0.88
	for f in Layout.BELT_FRAMES:
		var cv := Canvas.new(128, 128, SS)
		cv.bevel(0, 0, 128, 128, 6, M_BASE, M_LIGHT, M_DARK)   # 底板（帶子外面露出來的角）
		cv.rivet(112, 112, 3.0)
		cv.ring(0, 0, r_out, r_out + 16, M_MID)
		cv.ring(0, 0, r_out + 13, r_out + 16, M_DARK)
		cv.ring(0, 0, r_in, r_out, BELT)
		var period := (PI * 0.5) / 3.0   # 一個轉角 3 條紋；每格往出口（角度變小）移 1/4 週期
		for i in range(-1, 5):
			var th := i * period - f * period / Layout.BELT_FRAMES
			var d := Vector2.from_angle(th)
			cv.line(d * (r_in + 6.0), d * (r_out - 6.0), 7, TREAD)
			var dh := Vector2.from_angle(th - 0.035)
			cv.line(dh * (r_in + 8.0), dh * (r_out - 8.0), 2, TREAD_HI)
		cv.ring(0, 0, r_in, r_in + 4, M_SHADOW)
		cv.ring(0, 0, r_out - 4, r_out, M_SHADOW)
		cv.circle(0, 0, r_in, M_BASE)
		cv.ring(0, 0, r_in - 3, r_in, M_LIGHT)
		strip.blit_rect(cv.finish(), Rect2i(0, 0, 128, 128), Vector2i(f * 128, 0))
	return strip


## 分流器：方形底板，中間一個圓形轉盤，四邊各一個出口（銅色箭頭朝外）。
func router() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 14, M_SHADOW)
	cv.bevel(5, 5, 118, 118, 6, M_BASE, M_LIGHT, M_DARK)
	for a in 4:
		var d := Vector2.from_angle(a * PI * 0.5)
		var n := Vector2(-d.y, d.x)
		var port := Vector2(64, 64) + d * 46.0
		cv.poly(PackedVector2Array([port - n * 15 - d * 10, port + n * 15 - d * 10, port + n * 15 + d * 12, port - n * 15 + d * 12]), M_SHADOW)
		var tip := Vector2(64, 64) + d * 56.0
		cv.poly(PackedVector2Array([tip, tip - d * 14 + n * 11, tip - d * 14 - n * 11]), COPPER_ACCENT)
		cv.poly(PackedVector2Array([tip - d * 3, tip - d * 12 + n * 6, tip - d * 12 - n * 6]), COPPER_ACCENT.lightened(0.25))
	cv.circle(64, 64, 32, M_SHADOW)
	cv.shaded_circle(64, 64, 29, M_MID)
	cv.ring(64, 64, 25, 29, M_LIGHT)
	cv.circle(64, 64, 18, Color("1f221c"))
	for i in 6:
		var a := TAU * i / 6.0
		cv.rivet(64 + cos(a) * 26.5, 64 + sin(a) * 26.5, 1.8)
	_rivets_square(cv, 14, 128, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 110
	cv.grime(rng, 0.05)
	return cv.finish()


## 交叉器：下層一條橫的輸送帶，上層一座直的天橋（有影子、兩側護欄），四角琥珀色角框。
func junction() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(1, 1, 126, 126, 8, M_SHADOW)
	cv.rect(0, 36, 128, 56, BELT)
	cv.rect(0, 36, 128, 4, M_DARK)
	cv.rect(0, 88, 128, 4, M_DARK)
	for x: float in [8.0, 18.0, 102.0, 112.0]:
		cv.rect(x, 44, 4, 40, TREAD)
	cv.rect(98, 0, 9, 128, Color(0, 0, 0, 0.4))   # 天橋的影子：投在右邊的下層帶子上
	cv.rect(32, 0, 64, 128, M_MID)
	cv.rect(38, 0, 52, 128, Color("3f443a"))
	for y: float in [8.0, 18.0, 102.0, 112.0]:
		cv.rect(44, y, 40, 4, M_LIGHT.darkened(0.2))
	_rail(cv, 30, 0, 9, 128, [])
	_rail(cv, 89, 0, 9, 128, [])
	cv.rect(30, 58, 68, 12, M_SHADOW)
	cv.hazard(32, 60, 64, 8, 6.0)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var p := Vector2(6 + corner.x * 116, 6 + corner.y * 116)
		var sx := 1.0 if corner.x == 0.0 else -1.0
		var sy := 1.0 if corner.y == 0.0 else -1.0
		cv.line(p, p + Vector2(22 * sx, 0), 6, JUNCTION_ACCENT)
		cv.line(p, p + Vector2(0, 22 * sy), 6, JUNCTION_ACCENT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 111
	cv.grime(rng, 0.04)
	return cv.finish()


## 熔爐：厚重的爐身，中間是爐口（遊戲依進度在上面畫火光），右上煙囪，下面一條警示帶。
func smelter() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 12, M_SHADOW)
	cv.bevel(5, 5, 118, 118, 7, Color("4d4639"), Color("6e6552"), Color("2f2a22"))
	var w: Rect2 = Layout.SMELTER_WINDOW
	var win := Rect2(w.position * 128.0, w.size * 128.0)
	cv.chamfer(win.position.x - 7, win.position.y - 7, win.size.x + 14, win.size.y + 14, 6, M_SHADOW)
	cv.chamfer(win.position.x - 4, win.position.y - 4, win.size.x + 8, win.size.y + 8, 5, Color("8c4a3f"))
	cv.rect(win.position.x, win.position.y, win.size.x, win.size.y, FIRE_DARK)
	cv.circle(100, 24, 13, M_SHADOW)   # 煙囪
	cv.ring(100, 24, 9, 13, M_LIGHT)
	cv.circle(100, 24, 8, Color("151612"))
	cv.circle(28, 24, 9, M_DARK)       # 進料口
	cv.ring(28, 24, 6, 9, COPPER_ACCENT.darkened(0.2))
	cv.rect(12, 100, 104, 14, M_SHADOW)
	cv.hazard(14, 102, 100, 10, 7.0)
	for x: float in [14.0, 114.0]:
		cv.rivet(x, 64, 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 112
	cv.grime(rng, 0.05)
	return cv.finish()


## 幫浦底座：方形機座，中間一口圓井（看得到水），兩側油壓缸。葉輪另外一張，遊戲轉著畫。
func pump_base() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(3, 3, 122, 122, 16, M_SHADOW)
	cv.bevel(6, 6, 116, 116, 6, M_BASE, M_LIGHT, M_DARK)
	for x: float in [14.0, 98.0]:
		cv.chamfer(x, 22, 16, 84, 4, M_DARK)
		cv.rect(x + 5, 26, 6, 76, M_HI)
		cv.rect(x + 5, 26, 2, 76, Color.WHITE.lerp(M_HI, 0.5))
	cv.circle(64, 64, 38, M_SHADOW)
	cv.ring(64, 64, 33, 38, Color("5d7890"))
	cv.circle(64, 64, 33, WATER_DEEP)
	cv.ring(64, 64, 26, 30, Color(WATER_HI, 0.25))
	_rivets_square(cv, 14, 128, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 113
	cv.grime(rng, 0.04)
	return cv.finish()


## 幫浦葉輪：三片彎曲的葉片加中心軸。
func pump_rotor() -> Image:
	var cv := Canvas.new(64, 64, SS)
	for i in 3:
		var a := TAU * i / 3.0
		var tip := Vector2(32, 32) + Vector2.from_angle(a) * 28.0
		var bend := Vector2(32, 32) + Vector2.from_angle(a + 0.5) * 16.0
		cv.line(Vector2(32, 32), bend, 9, M_LIGHT)
		cv.line(bend, tip, 7, M_LIGHT)
		cv.line(bend, tip, 2.5, M_HI)
	cv.circle(32, 32, 10, M_SHADOW)
	cv.shaded_circle(32, 32, 8, M_MID)
	cv.circle(32, 32, 3, WATER_HI)
	return cv.finish()


## 水箱：鐵桶加箍，中間一扇直的觀察窗（遊戲在裡面畫水位）。
func tank() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 22, M_SHADOW)
	cv.chamfer(5, 5, 118, 118, 20, Color("4a5560"))
	cv.chamfer(5, 5, 118, 10, 6, Color("6c7a88"))
	for y: float in [26.0, 64.0, 102.0]:   # 箍
		cv.rect(8, y - 5, 112, 10, Color("323b44"))
		cv.rect(8, y - 5, 112, 3, Color("6c7a88"))
	var g: Rect2 = Layout.TANK_GLASS
	var glass := Rect2(g.position * 128.0, g.size * 128.0)
	cv.rect(glass.position.x - 6, glass.position.y - 6, glass.size.x + 12, glass.size.y + 12, M_SHADOW)
	cv.rect(glass.position.x - 3, glass.position.y - 3, glass.size.x + 6, glass.size.y + 6, Color("8fa2b3"))
	cv.rect(glass.position.x, glass.position.y, glass.size.x, glass.size.y, Color("161d24"))
	for y in 5:   # 刻度
		var ty := glass.position.y + glass.size.y * (y + 1) / 6.0
		cv.rect(glass.end.x + 4, ty - 1, 7, 2, Color("c9d4de"))
	for p: Vector2 in [Vector2(18, 64), Vector2(110, 64), Vector2(64, 12), Vector2(64, 116)]:
		cv.rivet(p.x, p.y, 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 114
	cv.grime(rng, 0.04)
	return cv.finish()


## 水管的一段（從中心往上到邊緣）：圓管的明暗、靠邊的法蘭；中間是水道（有水時遊戲畫成藍色）。
func pipe_arm() -> Image:
	var cv := Canvas.new(128, 128, SS)
	var half := 24.0
	for i in int(half * 2):
		var t := (i + 0.5) / (half * 2.0)
		var col := Color("8a949f").lerp(Color("3c434c"), (t - 0.3) / 0.7) if t > 0.3 else Color("a9b2bc").lerp(Color("8a949f"), t / 0.3)
		cv.rect(64 - half + i, 0, 1, 64, col)
	cv.rect(64 - half - 6, 0, half * 2 + 12, 10, Color("4c545e"))   # 法蘭
	cv.rect(64 - half - 6, 0, half * 2 + 12, 3, Color("aab3bd"))
	cv.rect(64 - half - 6, 8, half * 2 + 12, 2, M_SHADOW)
	var core := 128.0 * Layout.PIPE_CORE
	cv.rect(64 - core * 0.5 - 2, 0, core + 4, 64, Color("1c2026"))
	cv.rect(64 - core * 0.5, 0, core, 64, Color("2a2e36"))
	return cv.finish()


## 水管中心的接頭：圓形法蘭和螺栓，中間水道。
func pipe_hub() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.circle(64, 64, 31, M_SHADOW)
	cv.shaded_circle(64, 64, 29, Color("78828f"))
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		cv.circle(64 + cos(a) * 22, 64 + sin(a) * 22, 3.2, Color("3c434c"))
		cv.circle(64 + cos(a) * 22 - 1, 64 + sin(a) * 22 - 1, 1.6, Color("c3cbd3"))
	var core := 128.0 * Layout.PIPE_CORE
	cv.circle(64, 64, core * 0.5 + 3, Color("1c2026"))
	cv.circle(64, 64, core * 0.5 + 1, Color("2a2e36"))
	return cv.finish()


## 燃煤發電機：厚重機身，中間爐口（遊戲燒煤時畫火光），左上進煤口，右邊兩組銅線圈，下面警示帶。
func generator() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 12, M_SHADOW)
	cv.bevel(5, 5, 118, 118, 7, M_BASE, M_LIGHT, M_DARK)
	var w: Rect2 = Layout.GENERATOR_WINDOW
	var win := Rect2(w.position * 128.0, w.size * 128.0)
	cv.chamfer(win.position.x - 6, win.position.y - 6, win.size.x + 12, win.size.y + 12, 5, M_SHADOW)
	cv.chamfer(win.position.x - 3, win.position.y - 3, win.size.x + 6, win.size.y + 6, 4, Color("8c4a3f"))
	cv.rect(win.position.x, win.position.y, win.size.x, win.size.y, FIRE_DARK)
	for i in 3:   # 爐口的格柵
		var x := win.position.x + win.size.x * (i + 1) / 4.0
		cv.rect(x - 1.5, win.position.y, 3, win.size.y, Color("2a1510"))
	cv.chamfer(14, 14, 34, 24, 5, M_DARK)   # 進煤口
	cv.rect(18, 18, 26, 16, Color("161613"))
	for i in 3:
		cv.rect(20, 21 + i * 5, 22, 2, Color("2b2b26"))
	for y: float in [20.0, 34.0]:   # 銅線圈
		cv.rect(80, y - 4, 34, 10, M_SHADOW)
		for k in 6:
			cv.rect(82 + k * 5.2, y - 3, 3.4, 8, COPPER_ACCENT.darkened(0.1 if k % 2 == 0 else 0.3))
	cv.circle(97, 51, 5, M_SHADOW)
	cv.circle(97, 51, 3.4, POWER)
	cv.rect(12, 100, 104, 14, M_SHADOW)
	cv.hazard(14, 102, 100, 10, 7.0)
	_rivets_square(cv, 11, 128, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 120
	cv.grime(rng, 0.05)
	return cv.finish()


## 電力節點：小底座上一根短柱，頂端是發光的接線頭（連線從中心畫出去）。
func power_node() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(22, 22, 84, 84, 16, M_SHADOW)
	cv.bevel(26, 26, 76, 76, 6, M_BASE, M_LIGHT, M_DARK)
	for p: Vector2 in [Vector2(34, 34), Vector2(94, 34), Vector2(34, 94), Vector2(94, 94)]:
		cv.rivet(p.x, p.y, 2.6)
	cv.circle(64, 64, 22, M_SHADOW)
	cv.shaded_circle(64, 64, 19, M_MID)
	cv.ring(64, 64, 13, 16, POWER.darkened(0.35))
	cv.circle(64, 64, 11, POWER)
	cv.circle(60, 60, 4.5, Color("fff4c8"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 121
	cv.grime(rng, 0.04)
	return cv.finish()


## 電弧塔：八角底座上一座線圈塔（一圈圈銅線，從上面看是同心圓），頂端一顆金屬球（電弧從這裡射出）。
func spark_tower() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(3, 3, 122, 122, 18, M_SHADOW)
	cv.chamfer(6, 6, 116, 116, 16, M_BASE)
	cv.chamfer(6, 6, 116, 8, 4, M_LIGHT)
	cv.chamfer(16, 16, 96, 96, 12, M_DARK)
	var tip: Vector2 = Layout.SPARK_TIP * 128.0
	for i in 4:   # 線圈：外大內小，銅色和暗色交替
		var r := 44.0 - i * 8.0
		cv.circle(tip.x, tip.y, r, M_SHADOW)
		cv.ring(tip.x, tip.y, r - 5.0, r - 1.0, COPPER_ACCENT.darkened(0.15 + 0.1 * (i % 2)))
	cv.circle(tip.x, tip.y, 14, M_SHADOW)
	cv.shaded_circle(tip.x, tip.y, 12, Color("b9c4cc"))
	cv.circle(tip.x - 4, tip.y - 4, 3.5, Color.WHITE)
	for p: Vector2 in [Vector2(14, 64), Vector2(114, 64), Vector2(64, 14), Vector2(64, 114)]:
		cv.rect(p.x - 5, p.y - 5, 10, 10, M_DARK)
		cv.rect(p.x - 3, p.y - 3, 6, 6, POWER.darkened(0.3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 122
	cv.grime(rng, 0.04)
	return cv.finish()


## 修理信標：方形底座，中間一個綠色十字發射器，四角是放射狀的導管。
func mender() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 14, M_SHADOW)
	cv.bevel(5, 5, 118, 118, 6, M_BASE, M_LIGHT, M_DARK)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var a := Vector2(64, 64) + corner * 22.0
		var b := Vector2(64, 64) + corner * 46.0
		cv.line(a, b, 9, M_SHADOW)
		cv.line(a, b, 5, MEND.darkened(0.45))
	cv.circle(64, 64, 30, M_SHADOW)
	cv.shaded_circle(64, 64, 27, M_MID)
	cv.ring(64, 64, 22, 26, MEND.darkened(0.3))
	cv.circle(64, 64, 21, Color("1b2a20"))
	cv.rect(57, 47, 14, 34, MEND)
	cv.rect(47, 57, 34, 14, MEND)
	cv.rect(59, 49, 4, 30, Color("d8ffe4"))
	_rivets_square(cv, 13, 128, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	cv.grime(rng, 0.04)
	return cv.finish()


## 建造無人機（俯視、朝上）：X 形機臂、四個旋翼護圈、中間機身和發光核心。旋翼由遊戲轉著畫。
func drone() -> Image:
	var cv := Canvas.new(64, 64, SS)
	var off := 64.0 * Layout.DRONE_ROTOR
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var hub := Vector2(32, 32) + corner * off
		cv.line(Vector2(32, 32), hub, 7, M_SHADOW)
		cv.line(Vector2(32, 32), hub, 4, M_MID)
		cv.ring(hub.x, hub.y, 9.5, 12.5, M_SHADOW)
		cv.ring(hub.x, hub.y, 10, 12, M_LIGHT)
		cv.circle(hub.x, hub.y, 9.5, Color(0.1, 0.12, 0.1, 0.45))
		cv.circle(hub.x, hub.y, 2.6, M_HI)
	cv.chamfer(20, 20, 24, 24, 6, M_SHADOW)
	cv.chamfer(21.5, 21.5, 21, 21, 5, M_BASE)
	cv.chamfer(21.5, 21.5, 21, 5, 3, M_LIGHT)
	cv.rect(24, 40, 16, 3, HAZARD_Y)
	cv.circle(32, 32, 7, Color("1d4a5c"))
	cv.circle(32, 32, 5.5, CORE_GLOW)
	cv.circle(31, 31, 2.5, Color("e9fbff"))
	return cv.finish()


func _rivets_square(cv: Canvas, inset: float, size: float, r: float) -> void:
	for p: Vector2 in [Vector2(inset, inset), Vector2(size - inset, inset), Vector2(inset, size - inset), Vector2(size - inset, size - inset)]:
		cv.rivet(p.x, p.y, r)


func wall() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 10, M_SHADOW)
	cv.bevel(5, 5, 118, 118, 6, M_BASE, M_LIGHT, M_DARK)
	# 四塊斜切的裝甲板，中間留一條警示帶
	for q: Vector2 in [Vector2(14, 14), Vector2(66, 14), Vector2(14, 76), Vector2(66, 76)]:
		cv.chamfer(q.x, q.y, 48, 38, 7, M_DARK)
		cv.chamfer(q.x + 2, q.y + 2, 44, 34, 6, M_MID)
		cv.rect(q.x + 6, q.y + 6, 36, 3, M_LIGHT)
	cv.rect(10, 56, 108, 16, M_SHADOW)
	cv.hazard(12, 58, 104, 12, 7.0)
	for x: float in [24.0, 64.0, 104.0]:
		cv.rivet(x, 64, 3.2)
	_rivets_square(cv, 11, 128, 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	cv.grime(rng, 0.05)
	return cv.finish()


func turret_base() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(3, 3, 122, 122, 18, M_SHADOW)
	cv.chamfer(6, 6, 116, 116, 16, M_BASE)
	cv.chamfer(6, 6, 116, 8, 4, M_LIGHT)
	cv.chamfer(16, 16, 96, 96, 12, M_DARK)
	cv.chamfer(19, 19, 90, 90, 11, M_MID)
	# 轉台座圈
	cv.circle(64, 64, 36, M_SHADOW)
	cv.ring(64, 64, 30, 35, M_LIGHT)
	cv.circle(64, 64, 29, Color("26291f"))
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		cv.rivet(64 + cos(a) * 32.5, 64 + sin(a) * 32.5, 2.2)
	for p: Vector2 in [Vector2(10, 64), Vector2(118, 64), Vector2(64, 10), Vector2(64, 118)]:
		cv.rect(p.x - 5, p.y - 5, 10, 10, M_DARK)
		cv.rect(p.x - 3, p.y - 3, 6, 6, COPPER_ACCENT.darkened(0.35))
	_rivets_square(cv, 22, 128, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 102
	cv.grime(rng, 0.05)
	return cv.finish()


func turret_head() -> Image:
	var cv := Canvas.new(128, 128, SS)
	var px := 64.0
	var py := 128.0 * GameScript.TURRET_HEAD_PIVOT
	var off := 128.0 * GameScript.TURRET_BARREL_OFFSET / GameScript.TURRET_HEAD_SIZE
	var top := py - 128.0 * GameScript.TURRET_BARREL_LENGTH / GameScript.TURRET_HEAD_SIZE
	# 後方的彈藥箱
	cv.bevel(px - 17, py + 6, 34, 30, 4, M_BASE, M_LIGHT, M_DARK)
	cv.rect(px - 12, py + 28, 24, 4, COPPER_ACCENT.darkened(0.2))
	# 兩根細砲管（在旋轉中心前方）
	for s: float in [-1.0, 1.0]:
		var bx := px + s * off
		cv.rect(bx - 3.2, top + 2, 6.4, py - top - 10, M_SHADOW)
		cv.rect(bx - 2.2, top + 2, 4.4, py - top - 10, M_LIGHT)
		cv.rect(bx - 0.8, top + 2, 1.2, py - top - 10, M_HI)
		cv.rect(bx - 4, top - 1, 8, 7, M_DARK)   # 砲口制退器
		cv.rect(bx - 3, top, 6, 2, M_MID)
	cv.rect(px - 8, py - 30, 16, 6, M_DARK)   # 砲管箍
	# 圓形砲塔本體
	cv.circle(px, py, 25, M_SHADOW)
	cv.shaded_circle(px, py, 23, M_MID)
	cv.ring(px, py, 15, 17, M_DARK)
	cv.shaded_circle(px, py, 14, M_BASE)
	cv.rect(px - 18, py - 2, 36, 4, COPPER_ACCENT)
	cv.circle(px, py, 5, M_DARK)
	cv.rivet(px, py, 2.4)
	for s: float in [-1.0, 1.0]:   # 側面散熱片
		for i in 3:
			cv.rect(px + s * 19 - 1.5, py - 8 + i * 6, 3, 3.5, M_SHADOW)
	var rng := RandomNumberGenerator.new()
	rng.seed = 103
	cv.grime(rng, 0.04)
	return cv.finish()


func cannon_base() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 30, M_SHADOW)
	cv.chamfer(5, 5, 118, 118, 28, M_BASE)
	cv.chamfer(12, 12, 104, 104, 24, M_MID)
	cv.chamfer(16, 16, 96, 96, 22, M_BASE)
	# 四個斜角的警示三角
	for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var o := Vector2(64, 64) + c * 46
		cv.poly(PackedVector2Array([o, o - Vector2(c.x * 16, 0), o - Vector2(0, c.y * 16)]), HAZARD_K)
		cv.poly(PackedVector2Array([o - c * 2, o - Vector2(c.x * 11, c.y * 2), o - Vector2(c.x * 2, c.y * 11)]), HAZARD_Y)
	cv.circle(64, 64, 38, M_SHADOW)
	cv.ring(64, 64, 32, 37, M_LIGHT)
	cv.ring(64, 64, 31, 32, CANNON_ACCENT.darkened(0.3))
	cv.circle(64, 64, 30, Color("22251c"))
	for i in 12:
		var a := TAU * i / 12.0
		cv.rivet(64 + cos(a) * 34.5, 64 + sin(a) * 34.5, 1.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 104
	cv.grime(rng, 0.05)
	return cv.finish()


func cannon_head() -> Image:
	var cv := Canvas.new(128, 128, SS)
	var px := 64.0
	var py := 128.0 * GameScript.CANNON_HEAD_PIVOT
	var tip := py - 128.0 * GameScript.CANNON_MUZZLE / GameScript.CANNON_HEAD_SIZE
	# 粗砲管
	cv.rect(px - 9, tip + 6, 18, py - tip - 12, M_SHADOW)
	cv.rect(px - 7.5, tip + 6, 15, py - tip - 12, M_MID)
	cv.rect(px - 3, tip + 6, 4, py - tip - 12, M_HI)
	cv.rect(px - 9, tip + 26, 18, 5, M_DARK)
	cv.rect(px - 12, tip - 2, 24, 12, M_SHADOW)   # 砲口
	cv.rect(px - 10, tip, 20, 8, M_LIGHT)
	cv.rect(px - 6, tip + 2, 12, 4, M_SHADOW)
	# 方形砲塔
	cv.chamfer(px - 28, py - 22, 56, 50, 10, M_SHADOW)
	cv.chamfer(px - 26, py - 20, 52, 46, 9, M_BASE)
	cv.chamfer(px - 26, py - 20, 52, 8, 4, M_LIGHT)
	cv.chamfer(px - 18, py - 12, 36, 30, 6, M_MID)
	for s: float in [-1.0, 1.0]:
		cv.rect(px + s * 22 - 2, py - 10, 4, 26, CANNON_ACCENT.darkened(0.15))
	cv.circle(px, py, 7, M_DARK)
	cv.rivet(px, py, 3)
	for p: Vector2 in [Vector2(-15, -9), Vector2(15, -9), Vector2(-15, 15), Vector2(15, 15)]:
		cv.rivet(px + p.x, py + p.y, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 105
	cv.grime(rng, 0.04)
	return cv.finish()


func miner_base() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(3, 3, 122, 122, 12, M_SHADOW)
	cv.bevel(6, 6, 116, 116, 5, M_BASE, M_LIGHT, M_DARK)
	# 四支斜撐
	for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		cv.line(Vector2(64, 64) + c * 50, Vector2(64, 64) + c * 26, 10, M_DARK)
		cv.line(Vector2(64, 64) + c * 50, Vector2(64, 64) + c * 26, 6, M_MID)
	# 齒輪狀的鑽座
	cv.circle(64, 64, 44, M_SHADOW)
	for i in 16:
		var a := TAU * i / 16.0
		var d := Vector2(cos(a), sin(a))
		cv.line(Vector2(64, 64) + d * 36, Vector2(64, 64) + d * 46, 7, M_LIGHT)
	cv.circle(64, 64, 38, M_MID)
	cv.ring(64, 64, 30, 33, M_DARK)
	cv.circle(64, 64, 29, Color("2a2a20"))
	for p: Vector2 in [Vector2(10, 32), Vector2(118, 96)]:
		cv.hazard(p.x - 5, p.y - 14, 10, 28, 5.0)
	_rivets_square(cv, 13, 128, 2.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 106
	cv.grime(rng, 0.05)
	return cv.finish()


## 鑽頭動畫：8 格，三葉鑽頭，每格轉 15°（三重對稱，8 格剛好轉 120°，循環無接縫）。
func miner_drill() -> Image:
	var sheet := Image.create_empty(128 * 8, 128, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	for f in 8:
		var cv := Canvas.new(128, 128, SS)
		var spin := deg_to_rad(15.0 * f)
		var c := Vector2(64, 64)
		for b in 3:
			var a := spin + TAU * b / 3.0
			var pts := PackedVector2Array()
			for i in 9:   # 彎曲的刀片：沿螺旋往外
				var t := i / 8.0
				pts.append(c + Vector2.from_angle(a + t * 0.9) * (14 + t * 28))
			for i in range(8, -1, -1):
				var t := i / 8.0
				pts.append(c + Vector2.from_angle(a + t * 0.9 + 0.75 - t * 0.45) * (14 + t * 25))
			cv.poly(pts, Color("3a3220"))
			var inner := PackedVector2Array()
			for p in pts:
				inner.append(c + (p - c) * 0.9)
			cv.poly(inner, Color("d7bd52"))
		cv.circle(64, 64, 16, M_SHADOW)
		cv.shaded_circle(64, 64, 14, Color("8a8f7e"))
		cv.circle(64, 64, 5, M_SHADOW)
		sheet.blit_rect(cv.finish(), Rect2i(0, 0, 128, 128), Vector2i(f * 128, 0))
	return sheet


## 核心堡壘（3×3 格，256×256）：四座角塔、城牆、中央反應爐。
func core() -> Image:
	var cv := Canvas.new(256, 256, SS)
	cv.chamfer(2, 2, 252, 252, 26, M_SHADOW)
	cv.chamfer(6, 6, 244, 244, 24, M_BASE)
	cv.chamfer(6, 6, 244, 10, 6, M_LIGHT)
	# 城牆上的垛口
	for i in 10:
		var t := 40.0 + i * 18.0
		for r: Rect2 in [Rect2(t, 10, 10, 8), Rect2(t, 238, 10, 8), Rect2(10, t, 8, 10), Rect2(238, t, 8, 10)]:
			cv.rect(r.position.x, r.position.y, r.size.x, r.size.y, M_DARK)
	cv.chamfer(26, 26, 204, 204, 18, M_SHADOW)
	cv.chamfer(29, 29, 198, 198, 17, M_MID)
	# 內院的面板格線
	cv.rect(56, 56, 144, 144, M_DARK)
	for i in 4:
		for j in 4:
			cv.bevel(58 + i * 35.5, 58 + j * 35.5, 33, 33, 3, M_BASE, M_LIGHT.darkened(0.1), M_DARK)
	# 四座角塔
	for c: Vector2 in [Vector2(46, 46), Vector2(210, 46), Vector2(46, 210), Vector2(210, 210)]:
		cv.chamfer(c.x - 30, c.y - 30, 60, 60, 12, M_SHADOW)
		cv.bevel(c.x - 27, c.y - 27, 54, 54, 5, M_MID, M_HI, M_DARK)
		cv.circle(c.x, c.y, 17, M_SHADOW)
		cv.ring(c.x, c.y, 13, 16, M_LIGHT)
		cv.shaded_circle(c.x, c.y, 12, M_BASE)
		cv.circle(c.x, c.y, 3.5, CORE_GLOW)
		for d: Vector2 in [Vector2(-20, -20), Vector2(20, -20), Vector2(-20, 20), Vector2(20, 20)]:
			cv.rivet(c.x + d.x, c.y + d.y, 2.4)
	# 四邊中央的警示帶與大門
	for r: Rect2 in [Rect2(108, 26, 40, 12), Rect2(108, 218, 40, 12), Rect2(26, 108, 12, 40), Rect2(218, 108, 12, 40)]:
		cv.hazard(r.position.x, r.position.y, r.size.x, r.size.y, 6.0)
	# 中央反應爐
	cv.circle(128, 128, 52, M_SHADOW)
	cv.ring(128, 128, 44, 51, M_LIGHT)
	for i in 4:
		var a := PI / 4.0 + TAU * i / 4.0
		cv.line(Vector2(128, 128) + Vector2.from_angle(a) * 30, Vector2(128, 128) + Vector2.from_angle(a) * 50, 9, M_DARK)
	cv.circle(128, 128, 42, Color("14262e"))
	for i in 14:   # 由外而內越來越亮的光暈
		var t := i / 13.0
		cv.circle(128, 128, 40.0 - t * 30.0, CORE_GLOW.darkened(0.7 - t * 0.7).lerp(Color.WHITE, maxf(t - 0.6, 0.0)))
	for i in 12:
		var a := TAU * i / 12.0
		cv.rivet(128 + cos(a) * 47.5, 128 + sin(a) * 47.5, 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 107
	cv.grime(rng, 0.04)
	return cv.finish()


# ---------------------------------------------------------------- 敵人

## 爬蟲：橘色昆蟲，朝上。8 格走路，六隻腳交替擺動。
func crawler() -> Image:
	var sheet := Image.create_empty(64 * 8, 64, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	var outline := Color("2b1505")
	var shell := Color("cf7a1e")
	var shell_dark := Color("8f4b12")
	var shell_hi := Color("f4b14e")
	for f in 8:
		var cv := Canvas.new(64, 64, 4)
		var phase := TAU * f / 8.0
		# 腳：三對，左右交替（三腳步態）
		for pair in 3:
			for side: float in [-1.0, 1.0]:
				var swing := sin(phase + pair * PI + (0.0 if side < 0.0 else PI)) * 0.42
				var hip := Vector2(32 + side * 4, 24 + pair * 5.5)
				var base_a := deg_to_rad(-40.0 + pair * 40.0)   # 前腳往前，後腳往後
				var dir := Vector2(side * cos(base_a + swing), sin(base_a + swing))   # 左右只鏡射 x，相位差保留（三腳步態）
				var knee := hip + dir * 9
				var foot := knee + Vector2(side * 3.0, dir.y * 6.0 + 2.0)
				cv.line(hip, knee, 3.2, outline)
				cv.line(knee, foot, 2.6, outline)
				cv.line(hip, knee, 1.6, shell_dark)
				cv.line(knee, foot, 1.2, shell_dark)
		# 觸角
		var wave := sin(phase * 2.0) * 1.5
		for side: float in [-1.0, 1.0]:
			cv.line(Vector2(32 + side * 2, 13), Vector2(32 + side * (7 + wave), 4), 1.6, outline)
		# 身體：腹部、胸部、頭（先畫外框）
		var bob := sin(phase * 2.0) * 0.6
		cv.ellipse(32, 41 + bob, 10.5, 14.5, 0, outline)
		cv.ellipse(32, 26, 8.2, 7.2, 0, outline)
		cv.ellipse(32, 15, 6.8, 5.8, 0, outline)
		cv.ellipse(32, 41 + bob, 9, 13, 0, shell)
		for i in 3:   # 腹部的節紋
			cv.ellipse(32, 36 + bob + i * 6, 8.0 - i, 1.1, 0, shell_dark)
		cv.ellipse(29, 36 + bob, 2.5, 5, 0.2, shell_hi)
		cv.ellipse(32, 26, 6.8, 5.8, 0, shell)
		cv.ellipse(30, 24.5, 2.2, 1.6, 0, shell_hi)
		cv.ellipse(32, 15, 5.4, 4.5, 0, shell_dark)
		for side: float in [-1.0, 1.0]:
			cv.circle(32 + side * 2.6, 13.5, 1.3, Color("ffe27a"))   # 眼睛
			cv.line(Vector2(32 + side * 2.5, 10), Vector2(32 + side * 4.5, 6.5), 1.8, outline)   # 大顎
		sheet.blit_rect(cv.finish(), Rect2i(0, 0, 64, 64), Vector2i(f * 64, 0))
	return sheet


## 甲蟲（食人花）：4×4 格，每格 128，朝上（嘴巴偏上方）。
## 列 0 走路（葉子擺動）、列 1 吐酸（張嘴）、列 2 死亡（縮小枯萎）、列 3 待機（呼吸）。
func brute() -> Image:
	var sheet := Image.create_empty(128 * 4, 128 * 4, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	for row in 4:
		for f in 4:
			var leaf_swing := 0.0
			var petal_turn := 0.0
			var mouth := 1.0
			var scale := 1.0
			var wilt := 0.0
			match row:
				0:
					leaf_swing = sin(TAU * f / 4.0) * 0.22
					petal_turn = sin(TAU * f / 4.0) * 0.06
				1:
					mouth = [1.6, 1.4, 1.2, 1.7][f]
					leaf_swing = 0.08
				2:
					scale = [1.0, 0.8, 0.55, 0.3][f]
					wilt = f / 3.0
					mouth = 0.6
				3:
					scale = 1.0 + sin(TAU * f / 4.0) * 0.03
			var cv := Canvas.new(128, 128, SS)
			_flower(cv, leaf_swing, petal_turn, mouth, scale, wilt, row == 1 and f == 3)
			sheet.blit_rect(cv.finish(), Rect2i(0, 0, 128, 128), Vector2i(f * 128, row * 128))
	return sheet


func _flower(cv: Canvas, leaf_swing: float, petal_turn: float, mouth: float, scale: float, wilt: float, drip: bool) -> void:
	var c := Vector2(64, 64)
	var leaf := Color("4c8a2b").lerp(Color("6b5a2a"), wilt)
	var leaf_dark := Color("2c5418").lerp(Color("3d321a"), wilt)
	var petal := Color("c8338c").lerp(Color("6e3a52"), wilt)
	var petal_dark := Color("7a1552").lerp(Color("3c2230"), wilt)
	var petal_hi := Color("f27cc0").lerp(Color("8a6070"), wilt)
	# 五片葉子
	for i in 5:
		var a := -PI / 2.0 + TAU * i / 5.0 + PI / 5.0 + leaf_swing * (1.0 if i % 2 == 0 else -1.0)
		var p := c + Vector2.from_angle(a) * 36 * scale
		cv.ellipse(p.x, p.y, 22 * scale, 9 * scale, a, leaf_dark)
		cv.ellipse(p.x, p.y, 20 * scale, 7.5 * scale, a, leaf)
		cv.line(c + Vector2.from_angle(a) * 18 * scale, c + Vector2.from_angle(a) * 54 * scale, 1.6 * scale, leaf_dark)
	# 八片花瓣
	for i in 8:
		var a := TAU * i / 8.0 + petal_turn
		var p := c + Vector2.from_angle(a) * 24 * scale
		cv.ellipse(p.x, p.y, 15 * scale, 10 * scale, a, petal_dark)
		cv.ellipse(p.x, p.y, 13.5 * scale, 8.5 * scale, a, petal)
		var q := c + Vector2.from_angle(a) * 27 * scale
		cv.ellipse(q.x, q.y, 6 * scale, 3 * scale, a, petal_hi)
	# 嘴（偏上方）與牙齒
	var m := c + Vector2(0, -3) * scale
	var mr := 13.0 * scale * mouth
	cv.circle(m.x, m.y, mr + 3 * scale, petal_dark)
	cv.circle(m.x, m.y, mr, Color("3a0a1c"))
	cv.circle(m.x, m.y + mr * 0.25, mr * 0.55, Color("6e1230"))
	var teeth := 10
	for i in teeth:
		var a := TAU * i / teeth
		var o := m + Vector2.from_angle(a) * mr
		var inward := (m - o).normalized()
		var side := inward.orthogonal() * 2.4 * scale
		cv.poly(PackedVector2Array([o + side, o - side, o + inward * 5.5 * scale]), Color("f3ecd8").lerp(Color("9a9080"), wilt))
	if drip:
		cv.circle(m.x, m.y - mr * 0.3, 4 * scale, Color("bc50fa"))
		cv.circle(m.x - 3, m.y - mr * 0.5, 2 * scale, Color("e2a6ff"))


# ---------------------------------------------------------------- 礦物（像素風）

## 小像素圖：logical × logical，最後用最近鄰放大 scale 倍。
func _pixel_canvas(logical: int) -> Image:
	var im := Image.create_empty(logical, logical, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	return im


func _upscale(im: Image, scale: int) -> Image:
	var out := im.duplicate()
	out.resize(im.get_width() * scale, im.get_height() * scale, Image.INTERPOLATE_NEAREST)
	return out


## 礦脈 2×2（每格 32 像素放大 4 倍 = 128）：欄 = 變化，列 0 銅（暗岩 + 橘色礦塊）、列 1 煤（淺岩 + 黑色礦塊）。
func ore_veins() -> Image:
	var atlas := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for row in 2:
		for variant in 2:
			var rng := RandomNumberGenerator.new()
			rng.seed = 200 + row * 10 + variant
			var im := _pixel_canvas(32)
			var rock := Color("3b3f45") if row == 0 else Color("a3a7ae")
			for y in 32:
				for x in 32:
					# 邊緣不規則：靠角落的像素有機會留空，透出地面
					var edge := mini(mini(x, 31 - x), mini(y, 31 - y))
					if edge == 0 and rng.randf() < 0.55:
						continue
					if edge <= 1 and mini(x, 31 - x) + mini(y, 31 - y) < 3:
						continue
					var n := rng.randf_range(-0.08, 0.08)
					im.set_pixel(x, y, rock.lightened(n) if n > 0.0 else rock.darkened(-n))
			var chunks := 4 + variant
			for i in chunks:
				var cx := rng.randi_range(5, 26)
				var cy := rng.randi_range(5, 26)
				var w := rng.randi_range(3, 6)
				var h := rng.randi_range(2, 4)
				for y in range(cy - h, cy + h):
					for x in range(cx - w, cx + w):
						if x < 2 or y < 2 or x > 29 or y > 29:
							continue
						var u := float(x - cx) / w
						var v := float(y - cy) / h
						if u * u + v * v > 1.0:
							continue
						var col: Color
						if row == 0:
							col = Color("f0a040") if u + v < -0.3 else (Color("c86a1c") if u + v < 0.5 else Color("8a4214"))
						else:
							col = Color("4a4d55") if u + v < -0.4 else (Color("1c1d22") if u + v < 0.5 else Color("0c0c10"))
						im.set_pixel(x, y, col)
			atlas.blit_rect(_upscale(im, 4), Rect2i(0, 0, 128, 128), Vector2i(variant * 128, row * 128))
	return atlas


## 地形 4×3（每格 32 像素放大 4 倍 = 128）：列 0 地面、列 1 岩石、列 2 水；欄 = 4 種變化。
## 和礦脈同樣的像素風。遊戲裡相鄰兩格一定是不同變化，所以 4 種變化共用同樣的邊界（Wang tile 的做法）：
## 雜訊在邊界上的網格點、跨邊界的石塊都用同一個種子；各變化自己的石子、裂縫、波光只畫在格子裡面、不碰邊界。
## 任兩種變化上下左右接起來都沒有接縫。
func terrain() -> Image:
	var atlas := Image.create_empty(512, 384, false, Image.FORMAT_RGBA8)
	for variant in 4:
		atlas.blit_rect(_upscale(_ground_tile(variant), 4), Rect2i(0, 0, 128, 128), Vector2i(variant * 128, 0))
		atlas.blit_rect(_upscale(_rock_tile(variant), 4), Rect2i(0, 0, 128, 128), Vector2i(variant * 128, 128))
		atlas.blit_rect(_upscale(_water_tile(variant), 4), Rect2i(0, 0, 128, 128), Vector2i(variant * 128, 256))
	return atlas


## 32×32 的平滑雜訊（0..1），cells 必須整除 32，邊緣環繞。第 0 列、第 0 欄的網格點用 edge_seed（所有變化相同），
## 其餘用 rng：格子邊上的值只由共用的網格點決定，不同變化接起來也連續。
func _noise32(rng: RandomNumberGenerator, cells: int, edge_seed: int) -> PackedFloat32Array:
	var shared := RandomNumberGenerator.new()
	shared.seed = edge_seed
	var g := PackedFloat32Array()
	for gy in cells:
		for gx in cells:
			g.append(shared.randf() if gy == 0 or gx == 0 else rng.randf())
	var out := PackedFloat32Array()
	out.resize(32 * 32)
	for y in 32:
		for x in 32:
			var fx := float(x) * cells / 32.0
			var fy := float(y) * cells / 32.0
			var x0 := int(fx)
			var y0 := int(fy)
			var tx := fx - x0
			var ty := fy - y0
			tx = tx * tx * (3.0 - 2.0 * tx)
			ty = ty * ty * (3.0 - 2.0 * ty)
			var x1 := (x0 + 1) % cells
			var y1 := (y0 + 1) % cells
			var top := lerpf(g[y0 * cells + x0], g[y0 * cells + x1], tx)
			var bottom := lerpf(g[y1 * cells + x0], g[y1 * cells + x1], tx)
			out[y * 32 + x] = lerpf(top, bottom, ty)
	return out


func _wrap_set(im: Image, x: int, y: int, col: Color) -> void:
	im.set_pixel(posmod(x, 32), posmod(y, 32), col)


## 地面：暗灰藍的碎石地，深淺斑塊、小石子（亮面 + 影子），有的有裂縫。保持暗色，建築才看得清楚。
func _ground_tile(variant: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300 + variant
	var im := _pixel_canvas(32)
	var big := _noise32(rng, 4, 310)
	var small := _noise32(rng, 8, 320)
	var dark := Color("1f2329")
	var light := Color("2f343c")
	for y in 32:
		for x in 32:
			var v := big[y * 32 + x] * 0.6 + small[y * 32 + x] * 0.4
			var col := dark.lerp(light, clampf((v - 0.25) * 1.6, 0.0, 1.0))
			var j := rng.randf()
			if j < 0.07:
				col = col.darkened(0.12)
			elif j < 0.13:
				col = col.lightened(0.05)
			im.set_pixel(x, y, col)
	for i in 3 + variant % 3:   # 小石子（亮面 + 右下影子），不碰邊界
		var px := rng.randi_range(2, 27)
		var py := rng.randi_range(2, 28)
		var two := rng.randf() < 0.5
		im.set_pixel(px, py, Color("3b4049"))
		if two:
			im.set_pixel(px + 1, py, Color("343842"))
			im.set_pixel(px + 2, py + 1, Color("191c21"))
		im.set_pixel(px + 1, py + 1, Color("1d2025"))
		im.set_pixel(px, py + 1, Color("23272d"))
	if variant % 2 == 1:   # 裂縫：隨機走幾步，不碰邊界
		var cx := rng.randi_range(3, 16)
		var cy := rng.randi_range(4, 27)
		for i in rng.randi_range(6, 10):
			im.set_pixel(cx, cy, Color("1a1d22"))
			im.set_pixel(cx, cy + 1, Color("2f333b"))
			cx += 1
			cy = clampi(cy + rng.randi_range(-1, 1), 3, 27)
	return im


## 一顆圓石（左上亮、右下暗、深色外框），中心 (cx, cy)，超出格子的部分環繞到對邊。
func _stone(im: Image, rng: RandomNumberGenerator, cx: float, cy: float, rx: float, ry: float) -> void:
	var shade := rng.randf_range(-0.05, 0.05)
	for y in range(int(floor(cy - ry)) - 1, int(cy + ry) + 2):
		for x in range(int(floor(cx - rx)) - 1, int(cx + rx) + 2):
			var u := (x + 0.5 - cx) / rx
			var v := (y + 0.5 - cy) / ry
			var d := u * u + v * v
			if d > 1.0:
				continue
			var col: Color
			if d > 0.78 and (u + v) > -0.2:
				col = Color("2a2d33")   # 右下外框（陰影側）
			elif d > 0.84:
				col = Color("363a42")   # 左上外框
			else:
				var lit := clampf(0.55 - (u + v) * 0.45, 0.0, 1.0)
				col = Color("454a53").lerp(Color("6b717c"), lit)
				if u + v < -0.75 and d < 0.5:
					col = Color("7d8490")   # 亮點
				col = col.lightened(shade) if shade > 0.0 else col.darkened(-shade)
				if rng.randf() < 0.08:
					col = col.darkened(0.08)
			_wrap_set(im, x, y, col)


## 岩石：擠在一起的圓石塊，石塊之間是暗色碎石。
## 先畫這個變化自己的石塊（只在格子裡面），再蓋上所有變化共用的「邊界石」（中心在格線上，環繞到對邊），
## 所以任兩種變化接起來，跨過格線的石塊都是完整的一顆。
func _rock_tile(variant: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 400 + variant
	var im := _pixel_canvas(32)
	var n := _noise32(rng, 8, 410)
	for y in 32:
		for x in 32:
			im.set_pixel(x, y, Color("30343b").lerp(Color("3a3e46"), n[y * 32 + x]))
	var spots: Array = []   # 內部：2×2 的格子各一顆（位置抖動），畫的順序打亂
	for gy in 2:
		for gx in 2:
			spots.append(Vector2(10.0 + gx * 12.0 + rng.randf_range(-2.0, 2.0), 10.0 + gy * 12.0 + rng.randf_range(-2.0, 2.0)))
	for i in range(spots.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var t: Vector2 = spots[i]
		spots[i] = spots[k]
		spots[k] = t
	for spot: Vector2 in spots:
		# 半徑不超過離邊界的距離：內部石塊碰不到格子最外一圈
		var room := minf(minf(spot.x, 32.0 - spot.x), minf(spot.y, 32.0 - spot.y)) - 1.5
		_stone(im, rng, spot.x, spot.y, minf(rng.randf_range(5.5, 7.5), room), minf(rng.randf_range(4.5, 6.5), room))
	var edge := RandomNumberGenerator.new()   # 邊界石：所有變化同一個種子
	edge.seed = 420
	_stone(im, edge, 0.0, 0.0, 5.5, 4.5)   # 四個角
	for k in 2:   # 左右邊界上兩顆、上下邊界上兩顆
		_stone(im, edge, 0.0, 9.0 + k * 13.0 + edge.randf_range(-1.5, 1.5), edge.randf_range(4.0, 5.0), edge.randf_range(4.0, 5.5))
		_stone(im, edge, 9.0 + k * 13.0 + edge.randf_range(-1.5, 1.5), 0.0, edge.randf_range(4.0, 5.5), edge.randf_range(3.5, 4.5))
	return im


## 水：深淺不一的藍，幾道像素波光（左邊一點最亮），波光不碰邊界。
func _water_tile(variant: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + variant
	var im := _pixel_canvas(32)
	var big := _noise32(rng, 4, 510)
	var small := _noise32(rng, 8, 520)
	for y in 32:
		for x in 32:
			var v := big[y * 32 + x] * 0.7 + small[y * 32 + x] * 0.3
			im.set_pixel(x, y, Color("1e4a68").lerp(Color("2a668b"), clampf((v - 0.2) * 1.5, 0.0, 1.0)))
	for i in 4 + variant % 2:
		var length := rng.randi_range(3, 6)
		var px := rng.randi_range(2, 29 - length)
		var py := rng.randi_range(2, 28)
		for k in length:
			im.set_pixel(px + k, py, Color("3a7fa8"))
		im.set_pixel(px, py, Color("5ea6cf"))
		im.set_pixel(px + 1, py + 1, Color("1b4560"))
	return im


## 物品圖示 2×2（每格 16 像素放大 4 倍 = 64）：銅 (0,0)、煤 (1,0)、合金 (0,1)。
func ore_icons() -> Image:
	var atlas := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	# 銅：三根尖頂晶柱（左、右在後，中間最高在前）；左面亮、右面暗
	var cu := _pixel_canvas(16)
	var cu_out := Color("4a1808")
	var cu_faces := [Color("ffb36a"), Color("e0702a"), Color("a2401a")]
	for spec in [[1, 5, 13], [10, 6, 13], [5, 1, 14]]:
		var x0: int = spec[0]
		var top: int = spec[1]
		var bottom: int = spec[2]
		cu.set_pixel(x0 + 2, top, cu_out)
		cu.set_pixel(x0 + 1, top + 1, cu_out)
		cu.set_pixel(x0 + 2, top + 1, Color("ffe0b0"))
		cu.set_pixel(x0 + 3, top + 1, cu_out)
		for y in range(top + 2, bottom):
			cu.set_pixel(x0, y, cu_out)
			cu.set_pixel(x0 + 4, y, cu_out)
			for i in 3:
				cu.set_pixel(x0 + 1 + i, y, cu_faces[i])
		for x in range(x0, x0 + 5):
			cu.set_pixel(x, bottom, cu_out)
	cu.set_pixel(6, 4, Color("ffe0b0"))   # 中間晶柱的反光
	cu.set_pixel(6, 5, Color("ffe0b0"))
	atlas.blit_rect(_upscale(cu, 4), Rect2i(0, 0, 64, 64), Vector2i(0, 0))
	# 煤：三塊圓滾的黑色煤塊
	var co := _pixel_canvas(16)
	for lump: Array in [[Vector2(5.5, 9.5), 3.6], [Vector2(10.5, 8.0), 4.2], [Vector2(8.0, 12.0), 3.4]]:
		var c: Vector2 = lump[0]
		var r: float = lump[1]
		for y in 16:
			for x in 16:
				var d := Vector2(x + 0.5, y + 0.5) - c
				if d.length() > r:
					continue
				var col := Color("0e0f14")
				if d.length() > r - 0.9:
					col = Color("050507")
				elif d.x + d.y < -r * 0.6:
					col = Color("5a6175")
				elif d.x + d.y < 0.0:
					col = Color("272a34")
				co.set_pixel(x, y, col)
	atlas.blit_rect(_upscale(co, 4), Rect2i(0, 0, 64, 64), Vector2i(64, 0))
	# 合金：上窄下寬的金屬錠（上面最亮、正面漸暗）
	var ing := _pixel_canvas(16)
	var rows := [
		"................",
		"................",
		"................",
		"................",
		"....OOOOOOOO....",
		"...OHHHHHWHHO...",
		"..OHHHHHHHWHHO..",
		".OOOOOOOOOOOOOO.",
		".OLLWLLLLLLLLLO.",
		".OMMMMMMMMMMMMO.",
		".OMMMMMMMMMMMMO.",
		".ODDDDDDDDDDDDO.",
		".OOOOOOOOOOOOOO.",
		"................",
		"................",
		"................",
	]
	var ing_cols := {"O": Color("26303e"), "H": Color("dbe9f7"), "W": Color("ffffff"), "L": Color("b3c8df"), "M": Color("8aa3c2"), "D": Color("5f7898")}
	for y in 16:
		for x in 16:
			var ch: String = rows[y][x]
			if ing_cols.has(ch):
				ing.set_pixel(x, y, ing_cols[ch])
	atlas.blit_rect(_upscale(ing, 4), Rect2i(0, 0, 64, 64), Vector2i(0, 64))
	return atlas


# ---------------------------------------------------------------- 產生／檢查

## 兵工廠共用的骨架：厚底座、中間的組裝坑（遊戲在坑裡畫生產中的兵種和進度）、下方出口閘門。
func _factory_frame(cv: Canvas, accent: Color, heavy: bool) -> void:
	cv.chamfer(2, 2, 124, 124, 14 if heavy else 12, M_SHADOW)
	cv.bevel(5, 5, 118, 118, 8 if heavy else 6, M_BASE, M_LIGHT, M_DARK)
	var b: Rect2 = Layout.FACTORY_BAY
	var bay := Rect2(b.position * 128.0, b.size * 128.0)
	cv.chamfer(bay.position.x - 7, bay.position.y - 7, bay.size.x + 14, bay.size.y + 14, 7, M_SHADOW)
	cv.chamfer(bay.position.x - 4, bay.position.y - 4, bay.size.x + 8, bay.size.y + 8, 6, M_DARK.lerp(accent, 0.18))
	cv.rect(bay.position.x, bay.position.y, bay.size.x, bay.size.y, Color("161a1c"))
	for i in range(1, 4):   # 坑底的格線
		var gx := bay.position.x + bay.size.x * i / 4.0
		var gy := bay.position.y + bay.size.y * i / 4.0
		cv.rect(gx - 0.75, bay.position.y, 1.5, bay.size.y, Color("232a2e"))
		cv.rect(bay.position.x, gy - 0.75, bay.size.x, 1.5, Color("232a2e"))
	for side: float in [-1.0, 1.0]:   # 坑兩側的燈條
		var x := bay.get_center().x + side * (bay.size.x * 0.5 + 2.5)
		for k in 4:
			var y := bay.position.y + 6 + k * (bay.size.y - 12) / 3.0
			cv.rect(x - 1.5, y - 2.5, 3, 5, accent.darkened(0.15 if k % 2 == 0 else 0.35))
	# 出口閘門：坑下方的警示帶，中間一道門縫
	var gate_y := bay.end.y + 9
	cv.rect(bay.position.x - 2, gate_y, bay.size.x + 4, 13, M_SHADOW)
	cv.hazard(bay.position.x, gate_y + 2, bay.size.x, 9, 6.0)
	cv.rect(bay.get_center().x - 7, gate_y + 1, 14, 11, Color("1a1d1a"))
	cv.rect(bay.get_center().x - 5, gate_y + 5, 10, 3, accent)


## 輕型兵工廠：單層裝甲，青色燈，左上一個銅料斗，右上一盞狀態燈。
func factory() -> Image:
	var cv := Canvas.new(128, 128, SS)
	_factory_frame(cv, LIGHT_UNIT, false)
	cv.chamfer(17, 9, 28, 18, 4, M_SHADOW)   # 銅料斗（避開左上角的鉚釘）
	cv.rect(20, 12, 22, 12, Color("161613"))
	for i in 3:
		cv.rect(22 + i * 7, 14, 4, 8, COPPER_ACCENT.darkened(0.1 + 0.12 * i))
	for i in 3:   # 頂部散熱孔
		cv.rect(52 + i * 9, 11, 6, 13, M_DARK)
		cv.rect(52 + i * 9, 11, 6, 3, M_SHADOW)
	cv.circle(105, 17, 7, M_SHADOW)
	cv.circle(105, 17, 5, LIGHT_UNIT)
	cv.circle(103.5, 15.5, 2, Color("e6fffb"))
	_rivets_square(cv, 11, 128, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 124
	cv.grime(rng, 0.045)
	return cv.finish()


## 重型兵工廠：加厚的外框和兩側的裝甲肋，藍色燈，上方兩個料斗（銅、合金）。
func heavy_factory() -> Image:
	var cv := Canvas.new(128, 128, SS)
	_factory_frame(cv, HEAVY_UNIT, true)
	for side: float in [9.0, 111.0]:   # 兩側的裝甲肋
		for k in 4:
			var y := 32.0 + k * 17.0
			cv.chamfer(side, y, 8, 12, 2, M_SHADOW)
			cv.rect(side + 1.5, y + 1.5, 5, 9, M_MID)
	for spot: Array in [[19.0, COPPER_ACCENT], [81.0, ALLOY]]:   # 銅料斗、合金料斗（避開上方兩角的鉚釘）
		var x: float = spot[0]
		var col: Color = spot[1]
		cv.chamfer(x, 9, 28, 18, 4, M_SHADOW)
		cv.rect(x + 3, 12, 22, 12, Color("161613"))
		for i in 3:
			cv.rect(x + 5 + i * 7, 14, 4, 8, col.darkened(0.1 + 0.12 * i))
	cv.chamfer(52, 10, 24, 15, 3, M_SHADOW)   # 中間的狀態燈
	cv.rect(55, 13, 18, 9, Color("10181f"))
	cv.rect(57, 15, 6, 5, HEAVY_UNIT)
	cv.rect(65, 15, 6, 5, HEAVY_UNIT.darkened(0.45))
	_rivets_square(cv, 12, 128, 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 125
	cv.grime(rng, 0.05)
	return cv.finish()


## 輕型兵種（俯視、朝上）：四輪偵察車，車身窄、前面一根短槍管，青色的座艙條和車燈。
func unit_light() -> Image:
	var cv := Canvas.new(64, 64, SS)
	for p: Vector2 in [Vector2(17, 19), Vector2(47, 19), Vector2(17, 46), Vector2(47, 46)]:   # 四個輪子
		cv.chamfer(p.x - 5, p.y - 7, 10, 14, 3, M_SHADOW)
		cv.chamfer(p.x - 4, p.y - 6, 8, 12, 2.5, TRACK)
		for k in 3:
			cv.rect(p.x - 4, p.y - 4 + k * 4, 8, 1.2, Color("3a3d33"))
	cv.line(Vector2(32, 15), Vector2(32, 3), 6, M_SHADOW)   # 槍管
	cv.line(Vector2(32, 15), Vector2(32, 4), 3.5, M_HI)
	cv.chamfer(20, 12, 24, 42, 7, M_SHADOW)   # 車身
	cv.chamfer(21.5, 13.5, 21, 39, 6, M_BASE)
	cv.chamfer(21.5, 13.5, 21, 6, 3, M_LIGHT)
	cv.chamfer(25, 24, 14, 11, 3, Color("123a37"))   # 座艙
	cv.rect(26.5, 25.5, 11, 3, LIGHT_UNIT)
	cv.rect(26, 44, 12, 4, HAZARD_Y)
	for x: float in [24.0, 40.0]:   # 車燈
		cv.circle(x, 15.5, 1.8, Color("e6fffb"))
	cv.circle(32, 39, 2.2, RIVET)
	return cv.finish()


## 重型兵種（俯視、朝上）：兩條履帶夾著車身，中間的砲塔加一根長砲管，藍色燈。
func unit_heavy() -> Image:
	var cv := Canvas.new(64, 64, SS)
	for x: float in [6.0, 47.0]:   # 履帶
		cv.chamfer(x - 1, 8, 13, 50, 4, M_SHADOW)
		cv.chamfer(x, 9, 11, 48, 3.5, TRACK)
		for k in 11:
			cv.rect(x + 1, 11 + k * 4.3, 9, 1.6, Color("44483d"))
	cv.chamfer(15, 12, 34, 44, 6, M_SHADOW)   # 車身
	cv.bevel(16.5, 13.5, 31, 41, 3, M_BASE, M_LIGHT, M_DARK)
	cv.rect(19, 49, 26, 3.5, HAZARD_Y)
	cv.rect(19, 50.2, 26, 1.2, HAZARD_K)
	cv.line(Vector2(32, 30), Vector2(32, 1.5), 7.5, M_SHADOW)   # 砲管
	cv.line(Vector2(32, 30), Vector2(32, 2.5), 4.5, M_MID)
	cv.rect(28.5, 2, 7, 4, M_HI)   # 砲口
	cv.circle(32, 33, 12, M_SHADOW)   # 砲塔
	cv.shaded_circle(32, 33, 10.5, M_MID)
	cv.ring(32, 33, 7, 8.5, HEAVY_UNIT.darkened(0.35))
	cv.circle(32, 33, 4, HEAVY_UNIT)
	cv.circle(30.8, 31.8, 1.5, Color("e6f4ff"))
	for p: Vector2 in [Vector2(20, 17), Vector2(44, 17), Vector2(20, 45), Vector2(44, 45)]:
		cv.rivet(p.x, p.y, 1.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 126
	cv.grime(rng, 0.04)
	return cv.finish()


## 倉庫：加固的貨櫃，十字綁帶、四角護片，下方一個存量表（遊戲依存量畫三條物品色條）。
func container() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(2, 2, 124, 124, 10, M_SHADOW)
	cv.bevel(5, 5, 118, 118, 7, Color("4b5143"), Color("6f7764"), Color("2e322a"))
	for i in 7:   # 貨櫃的波紋鐵板
		var x := 16.0 + i * 14.0
		cv.rect(x, 14, 5, 64, Color("3d4237"))
		cv.rect(x + 5, 14, 2, 64, Color("5d6553"))
	cv.line(Vector2(14, 14), Vector2(114, 78), 7, M_SHADOW)   # 十字綁帶
	cv.line(Vector2(114, 14), Vector2(14, 78), 7, M_SHADOW)
	cv.line(Vector2(14, 14), Vector2(114, 78), 4, Color("8a7a4a"))
	cv.line(Vector2(114, 14), Vector2(14, 78), 4, Color("8a7a4a"))
	cv.chamfer(52, 37, 24, 18, 4, M_SHADOW)   # 綁帶扣
	cv.rect(55, 40, 18, 12, Color("a8945a"))
	for p: Vector2 in [Vector2(5, 5), Vector2(103, 5), Vector2(5, 103), Vector2(103, 103)]:   # 四角護片
		cv.chamfer(p.x, p.y, 20, 20, 5, M_SHADOW)
		cv.rect(p.x + 3, p.y + 3, 14, 14, M_MID)
		cv.rivet(p.x + 10, p.y + 10, 2.4)
	var g: Rect2 = Layout.CONTAINER_GAUGE
	var gauge := Rect2(g.position * 128.0, g.size * 128.0)
	cv.chamfer(gauge.position.x - 5, gauge.position.y - 5, gauge.size.x + 10, gauge.size.y + 10, 4, M_SHADOW)
	cv.rect(gauge.position.x - 2, gauge.position.y - 2, gauge.size.x + 4, gauge.size.y + 4, M_DARK)
	cv.rect(gauge.position.x, gauge.position.y, gauge.size.x, gauge.size.y, Color("15181a"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 127
	cv.grime(rng, 0.05)
	return cv.finish()


## 卸貨器：方形底座，四邊各一個往外的箭頭（物品往四周送），中間的圓槽（遊戲畫目前選的物品顏色）。
func unloader() -> Image:
	var cv := Canvas.new(128, 128, SS)
	cv.chamfer(6, 6, 116, 116, 14, M_SHADOW)
	cv.bevel(9, 9, 110, 110, 6, M_BASE, M_LIGHT, M_DARK)
	for k in 4:   # 往外的箭頭
		var dir := Vector2.UP.rotated(k * PI / 2.0)
		var side := Vector2(-dir.y, dir.x)
		var tip := Vector2(64, 64) + dir * 50.0
		var base := Vector2(64, 64) + dir * 34.0
		cv.poly(PackedVector2Array([tip, base + side * 13.0, base - side * 13.0]), M_SHADOW)
		cv.poly(PackedVector2Array([tip - dir * 3.0, base + side * 9.0 + dir * 1.5, base - side * 9.0 + dir * 1.5]), HAZARD_Y.darkened(0.15))
	var slot: Vector2 = Layout.UNLOADER_SLOT * 128.0
	cv.circle(slot.x, slot.y, 24, M_SHADOW)
	cv.shaded_circle(slot.x, slot.y, 21, M_MID)
	cv.ring(slot.x, slot.y, 15, 18, M_DARK)
	cv.circle(slot.x, slot.y, 14, Color("15181a"))
	for p: Vector2 in [Vector2(20, 20), Vector2(108, 20), Vector2(20, 108), Vector2(108, 108)]:
		cv.rivet(p.x, p.y, 2.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 128
	cv.grime(rng, 0.04)
	return cv.finish()


func outputs() -> Dictionary:
	return {
		"res://assets/buildings/wall-armor.png": wall(),
		"res://assets/buildings/turret-base.png": turret_base(),
		"res://assets/buildings/turret-head.png": turret_head(),
		"res://assets/buildings/cannon-base.png": cannon_base(),
		"res://assets/buildings/cannon-head.png": cannon_head(),
		"res://assets/buildings/miner-base.png": miner_base(),
		"res://assets/buildings/miner-drill.png": miner_drill(),
		"res://assets/buildings/core-fortress.png": core(),
		"res://assets/enemies/crawler-walk.png": crawler(),
		"res://assets/enemies/brute-flower.png": brute(),
		"res://assets/resources/ore-veins.png": ore_veins(),
		"res://assets/resources/ore-icons.png": ore_icons(),
		"res://assets/terrain/terrain.png": terrain(),
		"res://assets/buildings/conveyor.png": conveyor(),
		"res://assets/buildings/conveyor-corner.png": conveyor_corner(),
		"res://assets/buildings/router.png": router(),
		"res://assets/buildings/junction.png": junction(),
		"res://assets/buildings/smelter.png": smelter(),
		"res://assets/buildings/pump-base.png": pump_base(),
		"res://assets/buildings/pump-rotor.png": pump_rotor(),
		"res://assets/buildings/tank.png": tank(),
		"res://assets/buildings/pipe-arm.png": pipe_arm(),
		"res://assets/buildings/pipe-hub.png": pipe_hub(),
		"res://assets/drone/drone.png": drone(),
		"res://assets/buildings/generator.png": generator(),
		"res://assets/buildings/power-node.png": power_node(),
		"res://assets/buildings/spark-tower.png": spark_tower(),
		"res://assets/buildings/mender.png": mender(),
		"res://assets/buildings/factory.png": factory(),
		"res://assets/buildings/heavy-factory.png": heavy_factory(),
		"res://assets/units/unit-light.png": unit_light(),
		"res://assets/units/unit-heavy.png": unit_heavy(),
		"res://assets/buildings/container.png": container(),
		"res://assets/buildings/unloader.png": unloader(),
	}


## assets/ 下所有檔案（遞迴，含隱藏檔與隱藏資料夾），res:// 路徑保留實際大小寫。
func _asset_files(dir: String) -> Array:
	var found: Array = []
	var d := DirAccess.open(dir)
	if d == null:
		return found
	d.include_hidden = true
	for f in d.get_files():
		found.append(dir.path_join(f))
	for sub in d.get_directories():
		found.append_array(_asset_files(dir.path_join(sub)))
	return found


## 檢查：assets/ 下只能有腳本畫的圖（和 Godot 為它們產生的 .import），不多也不少，而且逐像素相同。
func _check(images: Dictionary) -> int:
	var bad := 0
	var on_disk := _asset_files("res://assets")
	for path in on_disk:
		var own: String = path.trim_suffix(".import")
		if not images.has(own):
			printerr("not drawn by tools/art_gen.gd: ", path)
			bad += 1
	for path in images:
		if not on_disk.has(path):
			printerr("missing (or wrong letter case): ", path)
			bad += 1
			continue
		var im: Image = images[path]
		var old := Image.load_from_file(ProjectSettings.globalize_path(path))
		if old == null:
			printerr("cannot read: ", path)
			bad += 1
			continue
		old.convert(Image.FORMAT_RGBA8)
		if old.get_size() != im.get_size() or old.get_data() != im.get_data():
			printerr("differs from tools/art_gen.gd: ", path)
			bad += 1
	if bad == 0:
		print("ART OK: ", images.size(), " images match tools/art_gen.gd")
	return bad


## 重新產生：先把整批寫到暫存資料夾，全部成功才替換正式檔；替換途中失敗就把已替換的還原。
func _write(images: Dictionary) -> int:
	var tmp := OS.get_temp_dir().path_join("coreforge-art-%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_recursive_absolute(tmp) != OK:
		printerr("cannot create ", tmp)
		return 1
	var staged := {}
	var i := 0
	for path in images:
		var file := tmp.path_join("%02d.png" % i)
		i += 1
		if (images[path] as Image).save_png(file) != OK:
			printerr("cannot save ", file)
			return 1
		staged[path] = file
	var backups := {}   # 正式檔路徑 -> 原本的內容（原本沒有就是 null）
	for path in staged:
		var target := ProjectSettings.globalize_path(path)
		backups[target] = FileAccess.get_file_as_bytes(target) if FileAccess.file_exists(target) else null
		var ok := DirAccess.make_dir_recursive_absolute(target.get_base_dir()) == OK
		ok = ok and DirAccess.copy_absolute(staged[path], target) == OK
		if not ok:
			printerr("cannot replace ", path, "; restoring the files replaced so far")
			for restored in backups:
				if backups[restored] == null:
					DirAccess.remove_absolute(restored)
				else:
					var f := FileAccess.open(restored, FileAccess.WRITE)
					if f != null:
						f.store_buffer(backups[restored])
			return 1
		print("wrote ", path, " ", (images[path] as Image).get_size())
	for file in staged.values():
		DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(tmp)
	return 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a != "--write" and a != "--check":
			printerr("unknown argument: ", a, " (use --write to regenerate; no argument or --check only checks)")
			quit(2)
			return
	if args.has("--write") and args.has("--check"):
		printerr("use either --write or --check, not both")
		quit(2)
		return
	var images := outputs()
	quit(1 if (_write(images) if args.has("--write") else _check(images)) > 0 else 0)
