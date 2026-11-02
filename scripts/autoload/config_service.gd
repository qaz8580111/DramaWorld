extends Node
## 配置服务：统一读取 data/config/game_config.json，并提供点路径查询。
## 设计意图：所有数值都可外部调参，脚本内不写死平衡性数据。

const CONFIG_PATH := "res://data/config/game_config.json"

## 兜底配置：即使 JSON 缺失或字段不完整，游戏仍能启动。
const DEFAULT_CONFIG := {
	"seconds_per_year": 60.0,
	"event_timeout_seconds": 45.0,
	"event_chance": 0.9,
	"event_guarantee_gap": 2,
	"first_event_guaranteed": true,
	"consequence_event_chance": 0.75,
	"npc_ripple_chance": 0.15,
	"tag_heat_weight": 0.06,
	"tag_heat_bonus_cap": 1.5,
	"npc_count": 50,
	"npc_replenish": true,
	"npc_beat_chance": 0.38,
	"social_tick_chance": 0.28,
	"leaderboard_size": 20,
	"lifespan": {
		"base": 72,
		"constitution_weight": 0.26,
		"karma_weight": 0.10,
		"random_min": 2,
		"random_max": 12,
		"min": 35,
		"max": 120
	},
	"drift": {
		"health_decline_start_age": 18,
		"health_decline_per_year": 1.1,
		"constitution_factor": 0.5,
		"mood_revert_speed": 1.2
	},
	"mortality": {
		"low_health_threshold": 35,
		"low_health_drain_per_year": 2.5,
		"accident_base_chance": 0.0015,
		"accident_age_start": 45,
		"accident_age_chance": 0.0002,
		"accident_health_start": 50,
		"accident_health_chance": 0.0018,
		"event_damage_multiplier": 1.35
	},
	"npc_drift": {
		"health_decline_start_age": 50,
		"health_decline_per_year": 0.6
	},
	"start_stats": {
		"health": 82,
		"constitution": 55,
		"wealth": 35,
		"mood": 70,
		"reputation": 15,
		"karma": 50
	}
}

## 运行期配置；键值结构与 DEFAULT_CONFIG 合并后的结果。
var data: Dictionary = {}


func _ready() -> void:
	load_config()


## 读取 JSON 并递归合并到兜底配置上。
func load_config() -> void:
	data = DEFAULT_CONFIG.duplicate(true)
	if not FileAccess.file_exists(CONFIG_PATH):
		push_warning("配置文件不存在，使用内置默认配置：%s" % CONFIG_PATH)
		return

	var text := FileAccess.get_file_as_string(CONFIG_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_merge(data, parsed)
	else:
		push_warning("配置文件格式错误，使用内置默认配置：%s" % CONFIG_PATH)


## 支持 "lifespan.base" 这样的点路径读取。
func get_value(path: String, fallback: Variant = null) -> Variant:
	var current: Variant = data
	for part in path.split("."):
		if current is Dictionary and current.has(part):
			current = current[part]
		else:
			return fallback
	return current


func seconds_per_year() -> float:
	return maxf(1.0, float(get_value("seconds_per_year", 60.0)))


func event_timeout_seconds() -> float:
	return maxf(0.0, float(get_value("event_timeout_seconds", 45.0)))


## 递归合并：override 覆盖 base，嵌套字典逐层合并。
func _merge(base: Dictionary, override: Dictionary) -> void:
	for key in override.keys():
		var value: Variant = override[key]
		if value is Dictionary and base.get(key) is Dictionary:
			_merge(base[key], value)
		else:
			base[key] = value
