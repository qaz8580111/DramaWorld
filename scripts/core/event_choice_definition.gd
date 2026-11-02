class_name EventChoiceDefinition
extends Resource
## 事件选项的静态数据模型。
## JSON 只是作者格式，运行期统一转成 Resource，便于 UI 与检查器展示。

@export var id: String = ""
@export var text: String = ""
@export var outcome: String = ""
@export var tags: PackedStringArray = PackedStringArray()
@export var effects: Dictionary = {}
@export var npc_effects: Dictionary = {}
## 延迟后果种子：{kind, delay_years, intensity, chance, npc_id, tags}
@export var consequences: Array[Dictionary] = []
## 致死概率：0~1，结算时先掷生死，死亡则跳过收益直接终局（危机事件专用）。
@export var death_risk: float = 0.0
## 致死结局文本：判定死亡时作为死因，生成期已填充好 NPC/环境/凶器占位符。
@export var death_outcome: String = ""
## 选择后留下的隐患：{name, kind, tags, years, lethality, chance, notice}
@export var hazard_grants: Array[Dictionary] = []


static func from_dict(raw: Dictionary) -> EventChoiceDefinition:
	var choice := EventChoiceDefinition.new()
	choice.id = str(raw.get("id", ""))
	choice.text = str(raw.get("text", ""))
	choice.outcome = str(raw.get("outcome", ""))

	var tags_value: Variant = raw.get("tags", [])
	if tags_value is Array:
		for tag in tags_value:
			choice.tags.append(str(tag))

	var effects_value: Variant = raw.get("effects", {})
	if effects_value is Dictionary:
		choice.effects = effects_value.duplicate(true)

	var npc_value: Variant = raw.get("npc_effects", {})
	if npc_value is Dictionary:
		choice.npc_effects = npc_value.duplicate(true)

	var consequence_value: Variant = raw.get("consequences", [])
	if consequence_value is Array:
		for item in consequence_value:
			if item is Dictionary:
				choice.consequences.append(item.duplicate(true))

	choice.death_risk = clampf(float(raw.get("death_risk", 0.0)), 0.0, 1.0)
	choice.death_outcome = str(raw.get("death_outcome", ""))

	var hazard_value: Variant = raw.get("hazard_grants", [])
	if hazard_value is Array:
		for item in hazard_value:
			if item is Dictionary:
				choice.hazard_grants.append(item.duplicate(true))

	return choice
