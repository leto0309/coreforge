## 砲頭貼圖的幾何（不載入任何貼圖）：scripts/game.gd 用它畫砲頭、算砲口，
## tools/art_gen.gd 用它決定砲管畫在哪裡。兩邊共用，貼圖才會和遊戲算出的砲口對齊。

const TURRET_BARREL_OFFSET := 1.4   ## 機槍塔兩根砲管離中線的距離（像素）
const TURRET_BARREL_LENGTH := 15.0  ## 機槍塔砲口離轉軸的距離（像素）
const TURRET_HEAD_SIZE := 38.0      ## 機槍塔砲頭貼圖畫多大（像素）
const TURRET_HEAD_PIVOT := 0.535    ## 轉軸在貼圖高度的哪裡（由上往下 0..1）
const CANNON_HEAD_SIZE := 30.0
const CANNON_HEAD_PIVOT := 0.62
const CANNON_MUZZLE := 15.0         ## 加農砲砲口離轉軸的距離（像素）
