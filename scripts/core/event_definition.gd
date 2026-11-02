class_name EventDefinition
extends Resource
## 随机事件的运行期数据模型。
## 事件由 EventGenerator 在运行期组合生成，不再从 JSON 事件池读取；
## 该 Resource 只负责 UI 展示所需的结构。

@export var id: String = ""
@export var title: String = ""
@export var description: String = ""
@export var age_min: int = 0
@export var age_max: int = 120
@export var weight: float = 10.0
@export var tags: PackedStringArray = PackedStringArray()
@export var conditions: Dictionary = {}
@export var once: bool = false
@export var cooldown: int = 0
@export var default_choice_id: String = ""
@export var choices: Array[EventChoiceDefinition] = []


static func from_dict(raw: Dictionary) -> EventDefinition:
	var event := EventDefinition.new()
	event.id = str(raw.get("id", ""))
	event.title = str(raw.get("title", ""))
	event.description = str(raw.get("description", ""))
	event.age_min = int(raw.get("age_min", 0))
	event.age_max = int(raw.get("age_max", 120))
	event.weight = float(raw.get("weight", 10.0))
	event.once = bool(raw.get("once", false))
	event.cooldown = int(raw.get("cooldown", 0))
	event.default_choice_id = str(raw.get("default_choice_id", ""))

	var tags_value: Variant = raw.get("tags", [])
	if tags_value is Array:
		for tag in tags_value:
			event.tags.append(str(tag))

	var conditions_value: Variant = raw.get("conditions", {})
	if conditions_value is Dictionary:
		event.conditions = conditions_value.duplicate(true)

	var choices_value: Variant = raw.get("choices", [])
	if choices_value is Array:
		for choice_raw in choices_value:
			if choice_raw is Dictionary:
				event.choices.append(EventChoiceDefinition.from_dict(choice_raw))

	return event


func get_choice(index: int) -> EventChoiceDefinition:
	if index < 0 or index >= choices.size():
		return null
	return choices[index]


## 超时未选择时采用的兜底选项：优先 default_choice_id，否则最后一项。
func get_default_choice() -> EventChoiceDefinition:
	for choice in choices:
		if choice.id == default_choice_id:
			return choice
	if choices.is_empty():
		return null
	return choices[choices.size() - 1]
