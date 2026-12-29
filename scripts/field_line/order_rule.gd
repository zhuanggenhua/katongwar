extends Resource
## 一条命令只改变选择任务的方式。所有距离按两军共用的一个步兵肩宽计。
enum Kind { TURN, SEAL, WRAP, RALLY }

@export_enum("侧翼转向", "封口", "正面拦截", "重新整队") var kind: int
@export_group("兵力分配")
## 取消后在下一次决策撤销这条命令。
@export var enabled := true
## 数值较大的规则优先调用尚未接敌的士兵。
@export_range(0,100,1) var priority := 50
## 每岗人数上限。截击按完整预备分队筛选，人数超额的分队不拆用。
@export_range(3,24,1) var limit := 12
@export_group("触发与退出")
## 转向看最近敌距，整队看平均离心距离，封口与正面拦截看越过两肩的深度。
@export_range(.5,10.,.1, "suffix:肩宽") var threshold := 2.
## 最短执行时间。实际接敌、目标阵亡、关闭规则可提前中断。
@export_range(.2,6.,.1, "suffix:秒") var hold := 1.
