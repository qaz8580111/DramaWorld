class_name NpcBeat
extends Resource
## NPC 命运节点：NPC 自己的"行为主线"由这些节点组成。
## 每个节点有年龄窗口、条件、权重与效果；玩家选择与世界标签会改变条件命中率。

@export var id: String = ""
@export var title: String = ""
@export var text: String = ""
@export var age_min: int = 0
@export var age_max: int = 120
@export var weight: float = 10.0
@export var conditions: Dictionary = {}
@export var effects: Dictionary = {}
@export var player_event_kind: String = ""
@export var once: bool = true
@export var cooldown: int = 0


static func from_dict(raw: Dictionary) -> NpcBeat:
	var beat := NpcBeat.new()
	beat.id = str(raw.get("id", ""))
	beat.title = str(raw.get("title", ""))
	beat.text = str(raw.get("text", ""))
	beat.age_min = int(raw.get("age_min", 0))
	beat.age_max = int(raw.get("age_max", 120))
	beat.weight = float(raw.get("weight", 10.0))
	beat.player_event_kind = str(raw.get("player_event_kind", ""))
	beat.once = bool(raw.get("once", true))
	beat.cooldown = int(raw.get("cooldown", 0))

	var conditions_value: Variant = raw.get("conditions", {})
	if conditions_value is Dictionary:
		beat.conditions = conditions_value.duplicate(true)

	var effects_value: Variant = raw.get("effects", {})
	if effects_value is Dictionary:
		beat.effects = effects_value.duplicate(true)

	return beat
