## 建築貼圖上「遊戲會在上面畫東西」的位置（不載入任何貼圖）：tools/art_gen.gd 照它畫框，
## scripts/game.gd 照它畫火光、水位、水管裡的水、無人機旋翼。兩邊共用，才會對齊。
## 矩形和比例都以一格（或貼圖邊長）為 1。

const BELT_FRAMES := 4                                ## 輸送帶動畫格數（直的、轉角都是）
const BELT_FPS := 19.2                                ## 每秒換幾格：V 形紋每格前進 1/16 格，約 1.2 格／秒
const SMELTER_WINDOW := Rect2(0.25, 0.34, 0.5, 0.34)  ## 熔爐爐口：火光畫在這裡
const TANK_GLASS := Rect2(0.36, 0.17, 0.28, 0.66)     ## 水箱的觀察窗：水位畫在這裡
const PIPE_CORE := 0.14                               ## 水管中間的水道寬（有水時畫成藍色）
const PUMP_ROTOR := 0.5                               ## 幫浦葉輪貼圖畫多大（一格的比例）
const DRONE_SIZE := 30.0                              ## 無人機機身貼圖畫多大（像素）
const GENERATOR_WINDOW := Rect2(0.3, 0.42, 0.4, 0.28)  ## 發電機爐口：燒煤時的火光畫在這裡
const SPARK_TIP := Vector2(0.5, 0.5)                  ## 電弧塔頂端的球：電弧從這裡射出（也是充好電時發光的地方）
const FACTORY_BAY := Rect2(0.28, 0.24, 0.44, 0.44)    ## 兵工廠的組裝坑：生產中的兵種和進度畫在這裡
const CONTAINER_GAUGE := Rect2(0.2, 0.7, 0.6, 0.16)   ## 倉庫的存量表：三種物品的存量條畫在這裡
const UNLOADER_SLOT := Vector2(0.5, 0.5)              ## 卸貨器的物品槽中心：目前選的物品顏色畫在這裡（半徑 UNLOADER_SLOT_R）
const UNLOADER_SLOT_R := 0.11
const UNIT_SPRITE := 1.45                             ## 兵種貼圖的邊長 = 碰撞直徑 × 這個倍數
const DRONE_ROTOR := 0.25                             ## 旋翼中心離機身中心（機身貼圖邊長的比例，x、y 各這麼多）
