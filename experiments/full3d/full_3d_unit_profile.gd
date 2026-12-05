class_name Full3dUnitProfile
extends Resource
## 作者模型和动作的只读配置；战斗状态由Unit持有。

@export var title: String = ""
@export var stats: TroopStats
@export var model: PackedScene
## 原LayerLab部件骨骼场景；有值时由表现适配器消费，不运行原单位业务脚本。
@export var native_scene: PackedScene
## 2D原角色整体像素到场地米制的映射，保留场景内原Visual=.6与所有部件比例。
@export_range(0.001,0.2) var canvas_to_world_scale: float = 0.022
@export var hidden_meshes: PackedStringArray = []
@export var shield_mesh: StringName
@export var idle_clip: StringName = &"Idle"
@export var walk_clip: StringName = &"Walking_A"
@export var run_clip: StringName = &"Running_A"
@export var death_clip: StringName = &"Death_A"
@export var hit_clip: StringName = &"Hit_A"
@export var attack_clips: Array[StringName] = []
@export_range(0.0, 1.0) var attack_contact_fraction: float = 0.42
@export_range(0.01, 10.0) var model_scale: float = 1.0
## KayKit原Walking_A接地脚趾在0.133～0.467秒的-Z位移，模型原尺度。
@export_range(0.01, 20.0) var walk_reference_speed: float = 0.79
## Running_A接地脚趾在0.15～0.20秒的-Z位移，模型原尺度。
@export_range(0.01, 20.0) var run_reference_speed: float = 4.50
