class_name NpcArchetype
extends Resource
## NPC 原型的静态数据模型：职业/性格/寿命/颜色等。
## 具体个体在 NpcWorld 生成时从原型复制并随机化。

@export var id: String = ""
@export var role: String = "过客"
@export var weight: float = 10.0
@export var traits: Dictionary = {}
@export var lifespan_min: int = 70
@export var lifespan_max: int = 100
@export var health_min: int = 60
@export var health_max: int = 95
@export var mood_min: int = 40
@export var mood_max: int = 80
@export var wealth_min: int = 10
@export var wealth_max: int = 70
@export var color: String = "#8aa69a"
@export var initial_opinion: int = 0


static func from_dict(raw: Dictionary) -> NpcArchetype:
	var archetype := NpcArchetype.new()
	archetype.id = str(raw.get("id", ""))
	archetype.role = str(raw.get("role", "过客"))
	archetype.weight = float(raw.get("weight", 10.0))
	archetype.color = str(raw.get("color", "#8aa69a"))
	archetype.initial_opinion = int(raw.get("initial_opinion", 0))

	var traits_value: Variant = raw.get("traits", {})
	if traits_value is Dictionary:
		archetype.traits = traits_value.duplicate(true)

	_apply_range(raw, "lifespan", archetype, "lifespan_min", "lifespan_max", 70, 100)
	_apply_range(raw, "health", archetype, "health_min", "health_max", 60, 95)
	_apply_range(raw, "mood", archetype, "mood_min", "mood_max", 40, 80)
	_apply_range(raw, "wealth", archetype, "wealth_min", "wealth_max", 10, 70)
	return archetype


## 兼容 JSON 中的 [min, max] 数组写法。
static func _apply_range(raw: Dictionary, key: String, target: NpcArchetype, field_min: String, field_max: String, fallback_min: int, fallback_max: int) -> void:
	var value: Variant = raw.get(key, null)
	if value is Array and value.size() >= 2:
		target.set(field_min, int(value[0]))
		target.set(field_max, int(value[1]))
	else:
		target.set(field_min, fallback_min)
		target.set(field_max, fallback_max)
