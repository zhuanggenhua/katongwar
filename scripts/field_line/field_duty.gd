extends RefCounted
## GF 树、阵位分配和脚点运动共用的命令类型。数值顺序也是应急分支优先级。
enum Kind { EXIT, FLEE, FORM, FALL, RESCUE, COVER }
