extends Resource
## 各军单独保存。保持滞回区间，避免一拍退、下一拍又冲。
const LIMITS := {"rout":Vector2(5,35),"withdraw":Vector2(36,55),"rally":Vector2(56,90),"minimum":Vector2(30,90)}
@export_range(5,35,1) var rout := 22.
@export_range(36,55,1) var withdraw := 44.
@export_range(56,90,1) var rally := 60.
@export_range(30,90,1) var minimum := 60.
## 从同翼选择接替队。
@export var cover := true
## 被合围时派同侧援军接应。
@export var rescue := true

## 相邻分队连续失守后，缩短阵线并向友军靠拢。
@export var contract := true
## 为受威胁的侧端分派就近机动队。
@export var flank_guard := true
## 撤退掩护启用时，允许预备队主动接替正面久战的分队。
@export var rotate := true

func valid() -> bool:
	for key: String in LIMITS:
		var v := float(get(key))
		if not is_finite(v) or v<LIMITS[key].x or v>LIMITS[key].y: return false
	return true
